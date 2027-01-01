# FEUILLE DE ROUTE GÉNÉRALE — PRONOSTIC-HIPPIQUE-V2

> **Document de référence permanent.**
> Remplace `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` comme **point d'entrée unique**,
> sans l'effacer : les anciens documents restent en place pour la traçabilité.
>
> **Jalon de référence de ce document :** commit `72f328f7eabb4550d3d006ffebe29aee3a058c38`
> (dernier commit **de code** — état du code que ce document décrit), branche `main`,
> sauvegardé sur GitHub (`Yax54/Pronostic-Hippique-V2`).
>
> **Révision documentaire :** **R4** — jalon de sauvegarde du **chantier 56** (§22).
> Historique des révisions : R1 = `2f46963` (premier versionnement) · R2 = `ae985fb`
> (rectification des statuts A22 / A23 / A24 / A26 / A27, §16) · **R3** = clôture technique
> d'A26 (§17) · **R4 = la présente révision**, qui accompagne la sauvegarde intermédiaire du
> chantier 56 (arrêt du 3 décembre 2026). Le SHA de cette révision R4 est **impossible** à citer
> ici : un fichier ne peut pas contenir son propre commit. Il est reporté au **rapport final**
> de sauvegarde, puis inscrit au corps du document **à la révision suivante** (règle §14.3-3).
>
> **Statut R3, conservé pour la traçabilité (règle §14.3-4) :** le paragraphe d'en-tête de la
> révision R3 est **reproduit ci-dessous mot pour mot**, marqué **PÉRIMÉ**. Il ne décrit plus
> l'état courant, mais **aucune de ses lignes n'est effacée**.
>
> > ~~**Révision documentaire :** **R3** — clôture technique du **chantier 41 / A26** (§17).~~
> > ~~Historique des révisions : R1 = `2f46963` (premier versionnement) · R2 = `ae985fb`
> > (rectification des statuts A22 / A23 / A24 / A26 / A27, §16) · **R3 = la présente révision**,
> > qui accompagne le commit de clôture d'A26. Le SHA de cette révision R3 n'est pas connu à
> > l'instant où ces lignes sont écrites : il est **impossible** de citer son propre commit à
> > l'intérieur du fichier qu'il versionne. Il est reporté au **rapport final** et dans la ligne
> > « Jalon » du §2 par la révision suivante (règle §14.3-3).~~
>
> La description complète de R3 reste par ailleurs intacte au **§17**.
>
> **Nature de cette mise à jour : mixte.** R1 et R2 étaient **exclusivement documentaires**.
> **R3 accompagne un commit de CODE** (A26) : elle décrit un changement réel de production
> (suppression du barème parallèle, transport de la décision canonique). Les mécanismes IA
> protégés (19 critères, poids, seuils, gradient, TOP3, formules, calibration, ELO,
> historiques, règles PMU, calculs de gains) n'ont **pas** été modifiés — voir §17.7.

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
| **R0.10** | **Un statut s'établit par la CHRONOLOGIE, jamais par le seul registre d'audit.** Un rapport d'audit décrit l'état du code **à la date de rédaction de son contenu**, pas à la date de son versionnement. Un registre d'anomalies est un **inventaire de constats**, **jamais un plan de correction à venir**. Avant d'inscrire une anomalie comme « à réaliser », il faut : (1) dater le contenu du rapport, (2) lister les commits **postérieurs** à cette date touchant les fichiers concernés, (3) vérifier dans le **code actuel**, (4) vérifier par **exécution des tests** quand ils existent. Tant que ces quatre étapes ne sont pas faites, le statut est **STATUT NON DOCUMENTÉ**, jamais « À RÉALISER ». |
| **R0.11** | **Distinguer « raccordé » de « exploité ».** Un producteur corrigé qui transmet une donnée honnête ne prouve pas que le consommateur en tire un score non neutre. Les deux états se déclarent séparément. |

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

> ### ⚠️ AVERTISSEMENT DE DATATION — À LIRE AVANT TOUT STATUT DE CETTE SECTION
>
> **Les trois rapports d'audit décrivent l'état du code au 25/11/2026 à 06h22** (commit `2e96aae`),
> **pas** l'état actuel. Ils ont été **versionnés** le 25/11 à **19h15** (`3dfa8dd`), soit
> **13 heures après** l'état qu'ils décrivent — et **après** que plusieurs anomalies eurent été
> corrigées.
>
> Chronologie mesurée, qui commande tous les statuts ci-dessous :
>
> | Date/heure | Commit | Événement |
> |---|---|---|
> | 25/11 **06h22** | `2e96aae` | **État réellement audité** par les 3 rapports |
> | 25/11 11h49 | `643af65` | **A22** corrigé + **A26** (8 cascades unifiées) |
> | 25/11 12h59 | `6ed12d1` | A26 site 7 (`bet_bottom_sheet`) |
> | 25/11 13h11 | `1ec25ac` | **A23** + **A24** corrigés |
> | 25/11 16h59 | `fd8348e` | Jalon de départ de la clôture BLOC 1 |
> | 25/11 **19h15** | `3dfa8dd` | **Versionnement des rapports** — contenu déjà périmé sur A22/A23/A24/A26 |
> | 25/11 **21h41** | `7bccc29` | **A27** : `best_bet_engine.dart` (629 l.) **supprimé** |
> | 25/11 22h43 | `289d82b` | BLOC 2 : statistiques fabriquées supprimées (BL2-A09) |
> | 29/11 22h49 | `0168d3f` | Clôture du 29/11 |
>
> **Conséquence :** le registre BL3-A01→A50 du §20.1 du rapport est un **inventaire de constats
> au 25/11 06h22**. Ce n'est **pas** un plan de travail. Le §21.3 du même rapport est un tableau
> de **rattachement d'anomalies aux chantiers**, pas une liste de travaux à faire.
>
> **Phrase explicitement périmée à ne plus citer comme un état :**
> `RAPPORT_BLOC3.md` **l.1485** — « A22 … Elle n'a pas été corrigée. Elle est signalée. »
> Vraie au 25/11 06h22, **fausse dès le 25/11 11h49**. Cette phrase est la cause racine d'une
> erreur de statut corrigée au §16 de ce document.
>
> **Règle appliquée désormais (R0.10)** : un statut se dérive de la chronologie, du code actuel
> et de l'exécution des tests — **jamais** du seul registre d'audit.

- **Périmètre :** 50 numéros, `BL3-A01 → BL3-A50`. **A20 fusionné** dans A19 (conséquence) ⇒
  **49 anomalies distinctes**.
- **Rapport :** `audit/RAPPORT_BLOC3.md` (3 847 lignes).
- **Répartition mesurée :** CRITIQUE **2** (A22, A26) · HAUTE **5** (A05, A21, A29, A31, A32) ·
  MOYENNE **22** · FAIBLE **20** · fusionné **1** (A20).

**Les 9 familles transversales** — une cause, plusieurs sites (source : `SYNTHESE_TROIS_BLOCS.md`) :

| Famille | Défaut | Sites / IDs |
|---|---|---|
| **F1** | Clé de course sans date | 7 sites — A05, A29, A35, A37 |
| **F2** | Critère IA neutralisé | A22 (**corrigé** — `643af65`), A23 (**raccordé** — `1ec25ac`, décision P5 reportée), A24 (**raccordé** — `1ec25ac`) |
| **F3** | 7 barèmes concurrents | A26 (**TERMINÉ TECHNIQUEMENT** — 8 cascades unifiées **+ barème parallèle supprimé**, §17), A27 (**corrigé par suppression** — `7bccc29`) |
| **F4** | Paramètre UI sans effet | 12 constats — A07→A18 |
| **F5** | Préfixe `flutter.` ignoré | 6 canaux — A32 |
| **F6** | Double moteur de notification | A31, A34 |
| **F7** | Validation d'entrée absente | A40, A41, A42 |
| **F8** | Fonction sans appelant | A28, A43 |
| **F9** | Conversion temporelle non centralisée | A45, A46, A47 |

**Les 6 défauts P0 du BLOC 3, par rang de priorité absolue — statut rectifié au §16 :**

| Rang | ID | Défaut | Conséquence mesurée | Statut réel |
|---|---|---|---|---|
| 1 | ~~**A22**~~ | Ancre produite (`$numOfficiel$numOrdre`) ≠ ancre attendue par le critère R | Critère R neutralisé (6 % du score) | **TERMINÉ ET VALIDÉ** — `643af65` (25/11 11h49) ⇒ **ne figure plus parmi les P0 restants** |
| 2 | ~~**A26**~~ | 7 barèmes concurrents, 4 figés | La recommandation **affichée** n'est pas celle **enregistrée** | **TERMINÉ TECHNIQUEMENT** (chantier 41) — barème parallèle **supprimé**, décision canonique transportée. **Validation Android restante**. ⇒ **ne figure plus parmi les P0 restants** |
| 3 | **A05 / A29** | Clé de course sans date | **Un pari d'hier peut être réglé par la course d'aujourd'hui** | **À RÉALISER** |
| 4 | **A32** | 6 canaux natifs violent le préfixe `flutter.` | 3 fonctionnalités d'arrière-plan **inertes** | **TERMINÉ TECHNIQUEMENT** (R21, `66cef8c`) |
| 5 | **A31** | 17 champs d'`AlertConfig` ignorés en arrière-plan | L'utilisateur reçoit des alertes qu'il a désactivées | **À RÉALISER** |
| 6 | **A21** | Panne réseau présentée comme « aucune course » | L'utilisateur croit qu'il n'y a pas de course | **À RÉALISER** |

**Donc : sur 6 P0, 3 sont terminés techniquement (A22, A32, A26), 0 partiel, 3 restent à traiter
(A05/A29, A31, A21).** La distinction « terminé techniquement » / « validé » reste celle du §15 :
A26 n'est **pas** validée au sens produit tant que la validation Android n'a pas eu lieu.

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
| **A22** | **CRITIQUE / P0** | Ancre produite ≠ attendue : **critère R neutralisé** | **Oui — pré-R21** | **TERMINÉ ET VALIDÉ** — `643af65` (25/11 **11h49**). Ancre produite en `'R{nR}C{nC}'` (`zone_turf_service.dart:638`), consommateur `_numReunionDepuisAnchor` vérifié (`ia_pronostic_engine.dart:1075`). `RAPPORT_CONSOLIDE_BLOC1.md:425` documente le raccordement. **Réserve :** impact sur les classements non mesuré par exécution comparée (`RAPPORT_BLOC3.md:1486`) |
| A23 | MOYENNE | Terrain figé à « Pelouse » : critère Terrain neutralisé | **Oui — pré-R21** | **TERMINÉ (raccordement)** — `1ec25ac` (25/11 13h11). `pisteReelle = _pisteDepuisJsonPmu(c)` (`zone_turf_service.dart:562`, l.1737+) : `penetrometre.intitule` prioritaire, `typePiste` ensuite, **chaîne vide** si rien — aucun `'Pelouse'` exécutable. 7 tests `bl3_a23_a24` verts. **Décision métier P5 (surface ≠ état) REPORTÉE à l'étude mathématique conjointe** (chantier 56) : tant que seule la surface est connue, le score reste neutre — mesure `score ≠ 50` sur **0/452** partants au 28/11 (`AUDIT_FONCTIONNEL_19_CRITERES.md`, postérieur à la correction) |
| A24 | MOYENNE | Catégorie vide : ajustement Handicap/Réclamer inopérant | **Oui — pré-R21** | **TERMINÉ (raccordement + modulation testée)** — `1ec25ac`. `categorieReelle = _categorieDepuisJsonPmu(c)` (`zone_turf_service.dart:563`, injecté l.645 et l.681). Tests `BL3-A24-1` (alimente), `-2` (`INCONNU` → vide), `-3` (**la modulation catégorie s'applique**). **Réserve :** la modulation est prouvée sur données de test, **pas** sur corpus PMU réel ⇒ **validation sur corpus réel inscrite à l'audit TOTAL (chantier 58)** |
| A25 | FAIBLE | Pronostic ZT jamais alimenté : 3 affichages morts | Non | **À RÉALISER** |
| **A26** | **CRITIQUE / P0** | Sept barèmes concurrents dont 4 figés | **Partiel — pré-R21** | **TERMINÉ TECHNIQUEMENT** — `643af65` + `6ed12d1` (8 cascades unifiées) **+ clôture chantier 41 (§17)** : le **barème parallèle `_determinerConseil` est SUPPRIMÉ** et remplacé par un **adaptateur de présentation sans aucun seuil** qui délègue à `cascadeRecommandation`. `typePari` + `nbNumerosPari` sont **transportés** dans `PronosticIA` : les écrans lisent la **décision**, ils ne reconstruisent plus le type depuis la phrase. **Convergence mesurée : 1 452/1 452 cas identiques** à entrées identiques. **Réserve :** garantie valable **à état de données et instant de référence identiques** — voir §17.9 (cohérence temporelle des analyses, chantier futur). **Validation Android restante** |
| A27 | MOYENNE | `BestBetEngine` (587 l.) jamais exécuté ; `FusionConfig` seconde identité de classe | **Oui — pré-R21** | **TERMINÉ ET VALIDÉ (par suppression)** — `7bccc29` (25/11 **21h41**, soit **2h26 après** le versionnement des rapports) : `best_bet_engine.dart` (629 l.), `fusion_config_screen.dart` (947 l.), `fusion_config_service.dart` (88 l.) supprimés = **−1 681 lignes**. Vérifié : `FusionConfig` → **0 occurrence** dans `lib/` et `test/` ; `BestBetEngine` → **1 seule occurrence, un commentaire** (`best_bet_screen.dart:609`) |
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
⇒ **État réel après R3 : les 5 sont faites** — A22 `643af65`, A23 `1ec25ac`, A24 `1ec25ac`
(toutes trois avant R21), A27 par suppression `7bccc29`, **A26 par délégation (chantier 41, §17)**.
**Aucune des cinq n'est plus ouverte.** La validation Android d'A26 reste due (§17.10).
**Note de numérotation :** dans la version R1, le texte du §11.3 appelait cette ligne « chantier 42 »
alors que ce tableau la numérote **41**. La note du §16.4 tranche : **41 = reliquat BLOC 1**,
**42 = BLOC 2**.

**Corrections BLOC 3 rattachées au chantier BLOC 2** : A01, A02, A03, A04, A06, A28, A39, A43.

**Tout le reste** est rattaché au chantier BLOC 3 : A05, A07–A18, A19, A21, A29, A30, A31,
A32, A33, A34, A35, A36, A37, A38, A40, A41, A42, A44, A45, A46, A47, A48, A49, A50.

**Dépendances à respecter impérativement entre les trois chantiers — mises à jour :**

```
CHANTIER 1 (IA)      A22 ✅ FAIT ──► ancre normalisée DISPONIBLE
   │
   ▼
CHANTIER 2 (Analyse) consomme les scores du chantier 1
   A01/A02 dépendent de A26 (barème unique) : le barème parallèle résiduel
   (_determinerConseil) doit être traité AVANT de certifier A01/A02
   │
   ▼
CHANTIER 3 (Intégration) consomme les données des chantiers 1 et 2
   A05/A29 dépendent de A30 (source de vérité unique du programme)
   A45/A46 dépendent de A05/A29 (une seule datation)
   A40/A41/A42 dépendent de A43 (quelle réinitialisation est exposée ?)
```

**Corrections à ne surtout pas appliquer sans précaution** (source `RAPPORT_BLOC3.md` §20.5) :

- **A22 — DÉJÀ CORRIGÉ (`643af65`), NE PAS RETOUCHER.** La correction a porté **uniquement sur le
  raccordement**. La formule du critère R, son poids (`mouvCote: 0.06`) et les scores historiques
  n'ont **pas** été touchés — c'est ce qui la rend valide. **Toute intervention ultérieure sur
  A22 serait une régression.** Un recalcul rétroactif **corromprait l'apprentissage**.
- **A26** : distinguer quatre incidences avant toute action — (a) recommandation affichée,
  (b) type de pari enregistré, (c) statistiques, (d) apprentissage effectif.
  **Aucune corruption de l'apprentissage n'est prouvée : ne pas l'affirmer.**
  Le travail résiduel porte sur **un seul** point : faire converger ou retirer
  `_determinerConseil` (`ia_pronostic_engine.dart:876`, consommé par `races_screen.dart:754`).
  ⚠️ `races_screen.dart` **affiche** ce barème à l'utilisateur : le retirer sans délégation
  supprimerait un affichage. La correction attendue est une **délégation**, pas une suppression.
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
| 20 | `5e173b0` | `resultat_officiel_pending_v1` : mécanisme mort démontré, **motif mensonger corrigé** *(MAJ 12/12/2026 : ce mécanisme n'est plus mort — É10 renforcée / PC-01 lui a donné un écrivain, un rejeu et un signalement ; voir `docs/RAPPORT_CLOTURE_E1C_CHANTIER56.md` §1.2.)* | BLOC 4bis (statuts PMU) | **TERMINÉ** |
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
| **Travaux réalisés** | R21 a corrigé un point voisin : `5e173b0` — `resultat_officiel_pending_v1` s'est révélé un **mécanisme mort**, et son **motif mensonger a été corrigé** *(MAJ 12/12/2026 : ce mécanisme n'est plus mort — É10 renforcée / PC-01 lui a donné un écrivain, un rejeu et un signalement ; voir `docs/RAPPORT_CLOTURE_E1C_CHANTIER56.md` §1.2.)* |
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
| 16 bis | **Corrections pré-R21 des anomalies BLOC 3 rattachées au BLOC 1** — **A22** (ancre), **A23** (terrain), **A24** (catégorie), **A27** (suppression `BestBetEngine`) | Production + tests | `643af65` (A22), `1ec25ac` (A23/A24), `7bccc29` (A27, −1 681 l.) · 15 tests dédiés verts | **TERMINÉ ET VALIDÉ** — **ne pas réintroduire, ne pas retoucher** (voir §16) |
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
| 29 | `resultat_officiel_pending_v1` — mécanisme mort + motif mensonger *(MAJ 12/12/2026 : ce mécanisme n'est plus mort — É10 renforcée / PC-01 lui a donné un écrivain, un rejeu et un signalement ; voir `docs/RAPPORT_CLOTURE_E1C_CHANTIER56.md` §1.2.)* | BLOC 4bis | **TERMINÉ ET VALIDÉ** |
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
| 41 | **Chantier BLOC 1 (corrections résiduelles)** — **A26** : convergence du barème parallèle `_determinerConseil` (`ia_pronostic_engine.dart:876` → `races_screen.dart:754`), **par délégation, jamais par suppression** | aucune | Oui (affichage touché) | **TERMINÉ TECHNIQUEMENT** — A22 ✅, A23 ✅, A24 ✅, A27 ✅, **A26 ✅ (§17)**. Convergence **1 452/1 452**. **Reste : validation Android** |
| 42 | **Chantier BLOC 2** — 22 anomalies BL2 + 8 BL3 rattachées | #35 **et** #41 (fait) **et** #62 | Oui si UI touchée | **À RÉALISER** |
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
| 62 | **Chantier STABILISATION DES TESTS** — (1) **Z4-B** (`z4_reproduction_d2_suppression_test.dart:182`), (2) **W7** (`b1_t12_lot2c_badge_widget_test.dart:364`), (3) **A6 — Instabilité multi-parseurs (T2, T3, T4)** (`a6_fiabilite_arrivees_pmu_test.dart`). **La cause profonde des trois n'est PAS démontrée.** Objectif : suite complète stable, **sans affaiblir aucune assertion**, **sans modifier les règles métier**, **sans imposer une exécution séparée permanente** pour masquer un problème de concurrence ou d'isolation. **NE PAS qualifier ces anomalies de « défauts d'isolation » avant démonstration.** Si plusieurs causes indépendantes apparaissent, les distinguer à ce moment-là | #41 (fait) | Non (tests seuls) | **TERMINÉ TECHNIQUEMENT** — clôturé aux commit `9dbc741` (chantiers 41 + 62 consolidés, poussés). **6 anomalies de harnais** démontrées et corrigées au §19 (`V26-1`, `V29-F`, `B2d1-5`, `F2`, `A7-32-T1`, `Z4-C`), **zéro ligne de `lib/` modifiée**. Protocole de stabilité réussi : **3 suites complètes consécutives `+4340 ~1`, EXIT 0** (ordre normal, graine 20260612, graine 77314429), concurrence 4. `COEX-2.1` maintenu ignoré, couverture de remplacement vérifiée. **Validations Android restantes : voir §17.10/§9.2.** Le statut antérieur « PROCHAIN CHANTIER — À RÉALISER » est **historique** et ne vaut plus. |
| 63 | **Chantier COHÉRENCE DES SCORES** — coexistence de **plusieurs référentiels de scores** alimentant le mécanisme de recommandation. Consommateurs à examiner : `races_screen`, `course_detail_screen`, Best Bet, Conseils, Mes Paris, notifications, Widget Android, pronostics enregistrés, services d'acquisition, services de rafraîchissement, traitements en arrière-plan, **et tout autre consommateur effectivement identifié**. À identifier : sources de données, transformations, dates d'acquisition, caches, recalculs. À privilégier : **mutualisation et réutilisation** des résultats d'analyse compatibles avec les garanties existantes. **Ne pas multiplier les recalculs inutiles** ; **ne pas augmenter** CPU, RAM ou batterie. **Ne modifier aucun calcul** pour faire coïncider artificiellement les résultats. Objectif final : pour une **même course, un même instant, un même état des données et un même contexte décisionnel**, un **référentiel cohérent dans toute l'application** — une différence due à une **actualisation réelle** devant rester **possible et explicable** | #62 | Oui | **EN COURS — socle technique réalisé et mesuré (§20)** : (1) intégrité de transmission `ZtCourse`/`ZtPartant`/`ZtReunion` — **3 pertes démontrées puis corrigées** (`arriveeDefinitive`, `idFournisseur`, `niveauIdentite`), `copyWith` introduit, JSON rendu symétrique, **21/21** tests ; (2) recalcul redondant de la cascade dans `races_screen` supprimé (**4→3** constructions, **880** cas d'équivalence) ; (3) **divergence des deux formules de confiance CARACTÉRISÉE et NON corrigée** — réserve **R-M1** inscrite au **chantier 56**, 18 tests ; (4) **cohérence de la cote transmise PROUVÉE** sur les **9** sites de production, 15 tests. **(5) FRAÎCHEUR / INVALIDATION MESURÉES (§21)** sur les chemins de production réels : dans le TTL de 15 min une cote modifiée n'est pas vue, l'ancien score est servi et le **TOP3 peut différer** ; **a donnée identique, cache et recalcul donnent des scores STRICTEMENT identiques** ⇒ l'écart vient de la donnée, pas de la formule ; critère R inter-isolate **opérant** (clé producteur == clé moteur, transmission restaurée puis lue) ; **ordre de publication : aucun écrasement d'un résultat récent par un ancien** (mutualisation ⇒ un seul résultat partagé) ; persistance : scores/rangs conservés, **aucun marqueur d'état des paramètres** ; **pureté de `cascadeRecommandation` PROUVÉE** (7 paramètres requis, 0 impureté, `_cascadeBrut` seule dépendance). **Restent ouverts** : 3 points consignés non corrigés faute de dysfonctionnement démontré (§21.9 : fenêtre de mutualisation sous `forceRefresh`, `_chargementsEnVol` non purgée au reset, absence de marqueur d'état des paramètres dans la persistance) — décision attendue ; validation Android réelle. Refonte architecturale : **NON engagée, non nécessaire**. **Arbitrage final (§21.14)** : la divergence entre pronostic historique et analyse dynamique est **LÉGITIME**, non un défaut ; les trois mécanismes qui la « corrigeaient » ont été **RETIRÉS** (`e258c0c`) car ils réécrivaient la fiche de référence. **Seule** la correction du franchissement de la barrière de reset est conservée et en vigueur. **CHANTIER TERMINÉ — CLÔTURÉ (§21.15)** : rapport `docs/CLOTURE_CHANTIER_63_20261203.md`. Trois suites complètes réexécutées après le retrait : **`+4447 ~1`, EXIT 0, aux trois graines**, **vertes au premier passage**. Analyse : **0 erreur, 0 avertissement, 69 infos**, dont **0 dans `lib/`** (la référence « 61 » est **retirée comme fausse**). Les trois mécanismes retirés : **0 occurrence dans `lib/`**, 5 occurrences sur 4 lignes en commentaires de test. Protections intactes, y compris les **19 critères** et les **trois** gardes anti-doublon. **(6) PRONOSTIC IA + PMU** : seconde ligne d'analyse à étudier au **chantier 56** — méthode mathématique **non commencée**, aucun développement engagé. |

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
| Le code est-il sain ? | **Non — une suite complète n'est pas verte à ce jour.** Mesure à la clôture d'A26 : **4 333 tests, `+4331 ~1 -1`, 1 échec** (`a6_fiabilite_arrivees_pmu_test.dart`, instabilité multi-parseurs, §17.8). `flutter analyze` : **0 erreur, 0 avertissement, 61 infos**. La mention « 4 311 tests verts, 0 échec » des révisions R1/R2 était **déjà contredite** par la mesure sur `ae985fb` (`+4309 -2`) |
| Est-il sauvegardé ? | **Localement oui, sur GitHub partiellement.** `origin/main` = **`ae985fb`** (mesuré). Le harnais `fd4c305`, la **clôture d'A26** (`76e7627`) et la révision R3 (`11f2b89`) sont **locaux, non poussés** : **aucun push avant validation utilisateur du rapport de clôture** |
| Les mécanismes protégés sont-ils intacts ? | **Oui**, et par construction : `ia_memory_models.dart` n'a **pas** été touché sur tout R21 |
| L'application est-elle validée ? | **NON.** Aucun comportement Android réel n'a été observé. **Aucun chantier R21 n'est « validé » au sens produit** |
| L'audit est-il terminé ? | **L'audit est livré** (3 blocs, 88 anomalies distinctes). **Le BLOC 1 de l'audit est clos et ses corrections principales faites** (dont A22, A23, A24, A27). **Les corrections des BLOC 2 et BLOC 3 ne sont pas faites** |
| Combien d'anomalies restent ? | **Voir §11.2** — décompte honnête, sans arrondi complaisant |

### §11.2 — Décompte réel des anomalies restantes

**Méthode :** chaque anomalie est comptée dans **une seule** catégorie, sans arrondi.
Source des chiffres : les tableaux du §6.1 (BLOC 1), §6.2 (BLOC 2), §6.3 (BLOC 3) et §9
(onze points). Ce sont **les mêmes chiffres**, recomptés — pas de nouvelle estimation.

| Source | Total | Terminé (CT/validé) | Partiel | Décision utilisateur | Restant réel |
|---|---|---|---|---|---|
| **BLOC 1 (audit)** | 20 | **12 CT** (A01, A02, A03, A05, A08, A09, A10, A11, A12, A13, A14, A19) | 0 | **5 DU** (A04, A06, A15, A16, A17) | **3 DM** (A07, A18, A20) — documentés, pas corrigés |
| **BLOC 2** | 22 | **0** | 0 | 1 (BL2-A19) + 1 (BL2-A16) = **2** | **20** |
| **BLOC 3 (49 distinctes)** | 49 | **8** (A11, A22, A23, A24, **A26**, A27, A32, A34) | **5** (A31, A33, A38, A40, A41) | 0 | **36** |
| **Points hors blocs** | 11 | **3** (pts 3, 7, 11) | **2** (pts 2, 5) | **2** (pts 9, 10) | **4** (pts 1, 4, 8, + 1 bloqué : pt 6) |
| **TOTAL** | **102** | **23** | **7** | **9** | **63** |

**Vérification arithmétique, ligne par ligne et en total :**

- Par source : BLOC 3 → 7 + 6 + 0 + 36 = **49** ✓ · BLOC 1 → 12 + 0 + 5 + 3 = **20** ✓ ·
  BLOC 2 → 0 + 0 + 2 + 20 = **22** ✓ · hors blocs → 3 + 2 + 2 + 4 = **11** ✓
- En total : 20 + 22 + 49 + 11 = **102** ✓ et **après clôture A26** : 22→**23** terminées,
  8→**7** partielles, 9 décisions, 63 restants ⇒ 23 + 7 + 9 + 63 = **102** ✓
  (A26 bascule de « partiel » à « terminé techniquement » : +1 / −1, **le « restant réel »
  ne bouge pas** — A26 n'était pas comptée dans les 63 restants, elle était en « partiel »).

**Lecture honnête de ce tableau :**

- **22 éléments terminés**, dont **3 seulement** sont terminés **et validés sans réserve** (pts 3,
  7, 11 des hors blocs). Les 19 autres sont **TERMINÉS TECHNIQUEMENT — VALIDATION ANDROID
  RESTANTE**.
- **8 partiels** ne sont **pas** des terminés. Ils seront recomptés au fur et à mesure.
- **9 attendent une décision utilisateur** — aucun code ne peut avancer sans elle.
- **63 restent réellement à traiter**, dont **36 sur le seul BLOC 3**.

**Ce que ce décompte ne dit pas :** il ne mesure **pas la difficulté**. BL2-A12 (ROI faux) est
une anomalie unique mais P0. **Le nombre n'est pas la priorité.** Les **P0 restants** du §6.3 —
**A26 (partiel), A05/A29, A31, A21** — passent avant les 36 autres.

**Ce que la rectification du §16 a changé dans ces chiffres :** A22, A23, A24 et A27 sont passées
de « restant » à « terminé » (+4), et A26 est passée de « restant » à « partiel ». Le total
« restant » du BLOC 3 est donc passé de **41 à 36**, et le total général de **68 à 63**.

### §11.3 — Le prochain chantier à commencer

Il y a **trois décisions utilisateur sans dépendance** qui débloquent le plus de travail. Elles
coûtent **zéro ligne de code** et bloquent des chantiers entiers :

| Rang | Décision | Débloque |
|---|---|---|
| **1** | **BL2-A19** — autoriser la réécriture du test `A4-4-T9` ? | **Débloque BL2-A12 (P0 : ROI faux sur les 7 types de pari)** ⇒ ouvre le chantier 42 |
| **2** | **28 canaux Android** (BLOC 0) | Débloque BL3-A33 et BLOC 4 complet (chantier 46) |
| **3** | **BL2-A16** — réactiver ou supprimer 3 écrans morts (1 958 lignes) ? | Ferme un doute permanent sur du code inaccessible |

**Si aucune décision n'est prise, le prochain chantier technique réellement démarrable est le
chantier 41 — BLOC 1 corrections résiduelles : A26.** Il ne dépend d'aucune décision utilisateur
autre que celle déjà acquise de **protéger les formules**, et il porte sur **un seul point**.

**Périmètre exact du chantier 41 — et il est étroit :** faire converger le barème parallèle
`_determinerConseil` (`ia_pronostic_engine.dart:876`), exposé l.872, **consommé par
`races_screen.dart:754`**, vers `cascadeRecommandation` (`recommandation_pari_service.dart:195`)
qui est déjà l'unique référence et compte **17 consommateurs**.

**⚠️ Attention capitale, spécifique à ce chantier :**

1. `races_screen.dart:754` **affiche** le résultat de ce barème à l'utilisateur. La correction
   attendue est une **délégation** vers `cascadeRecommandation`, **jamais une suppression sèche** :
   retirer l'appel sans délégation supprimerait un affichage visible.
2. Ce barème porte son **propre calcul de confiance** (`facteurVariance`, `IaCalibrationRegistry`,
   clamp 40–95, l.840-860). Déléguer **déplace** ce calcul : il faut vérifier que
   `cascadeRecommandation` produit une décision compatible, ou documenter l'écart assumé.
3. **Interdiction absolue** de toucher la formule du critère R, `mouvCote: 0.06`, les 19 poids, les
   seuils, le gradient, le TOP3, ou de recalculer l'historique.
4. **Aucun test ne couvre aujourd'hui la coexistence des deux barèmes.** Le chantier doit donc
   commencer par **écrire ce test**, pas par modifier le code.

**Ce que le chantier 41 n'a PAS à faire** — parce que c'est **déjà fait** : A22 (ancre, `643af65`),
A23 (terrain, `1ec25ac`), A24 (catégorie, `1ec25ac`), A27 (suppression `7bccc29`).

### §11.4 — Ce qu'il ne faut PAS refaire

Source : `docs/FEUILLE_DE_ROUTE_REPRISE_20261130.md` §« Ce qu'il ne faut PAS refaire demain »,
17 investigations déjà menées et **mesurées**. Y ajouter, après R21 et après la rectification
du §16 :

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
25. **Ne pas « re-corriger » A22, A23, A24 ni A27** : elles sont **faites** (`643af65`, `1ec25ac`,
    `7bccc29`). Une seconde intervention sur A22 serait une **régression**.
26. **Ne plus dériver un statut du seul registre d'audit** : appliquer **R0.10** (chronologie →
    commits postérieurs → code actuel → tests). C'est l'erreur qui a produit le §16.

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
| **Ar11** | **La chronologie prime sur le registre.** Un statut se dérive de : date du contenu du rapport → commits postérieurs → code actuel → exécution des tests. Jamais du seul registre d'audit | **§16** (rectification), règle **R0.10** |
| **Ar12** | **« Raccordé » ≠ « exploité ».** Un producteur corrigé qui transmet une donnée honnête ne prouve pas que le consommateur en tire un score non neutre | **§16** (A23), règle **R0.11** |
| **Ar13** | Ne jamais **supprimer** un affichage pour « unifier » : la correction d'un barème est une **délégation**, pas une suppression | **§16** (A26), §11.3 |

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
| **L-12** | **Le décompte du §11.2 est exact par construction** (102 = 22 + 8 + 9 + 63), mais il **compte des unités hétérogènes** : une anomalie BLOC 3 de gravité FAIBLE pèse autant qu'un P0. Il ne mesure **pas la difficulté** | À lire avec les P0 **restants** du §6.3 en tête, jamais seul |
| **L-13** | **Je n'ai pas relu ligne à ligne les 16 commits postérieurs au 25/11 qui touchent `zone_turf_service.dart`** (fuseau, identité, corpus, alimentation). Je me fonde sur leurs messages, sur l'état final des trois champs (`anchor` l.638, `pisteReelle` l.562, `categorieReelle` l.563) et sur les 15 tests dédiés verts | Les statuts A22/A23/A24 sont établis par **état final + tests**, pas par revue exhaustive de chaque diff intermédiaire |
| **L-14** | **La modulation catégorie (A24) est prouvée sur données de test uniquement** (`BL3-A24-3`), **pas** sur un corpus PMU réel | D'où la réserve inscrite à l'**audit TOTAL (chantier 58)** |
| **L-15** | **A23 : aucun test ne prouve que le critère Terrain sort un score ≠ 50 sur données réelles.** La mesure du 28/11 (`AUDIT_FONCTIONNEL_19_CRITERES.md`) donne toujours **0/452** partants non neutres, **malgré** le raccordement corrigé | Le raccordement est fait ; l'**exploitation effective** dépend de P5 (décision métier reportée à l'étude mathématique conjointe, chantier 56) |
| **L-16** | **A26 : l'écart de décision est désormais mesuré** — sur **1 452 cas** générés, **150 identiques (10,3 %)** avant convergence, **1 452/1 452 (100 %)** après. **Mais cette mesure porte sur des cas synthétiques construits pour le harnais**, pas sur un corpus PMU réel | L'impact chiffré est établi **en laboratoire**. La mesure **sur données PMU réelles** reste due, comme pour A24 (L-14) |
| **L-17** | **A26 : la garantie de convergence est conditionnelle.** Elle vaut **à données d'entrée, paramètres IA, contexte décisionnel et instant de référence identiques**. Elle ne dit **rien** de deux écrans qui analyseraient la même course à des instants différents, ni de deux référentiels de scores différents | La coexistence de référentiels est inscrite comme **anomalie distincte** (chantier **#63**, §17.9). **Ne jamais présenter A26 comme une identité permanente des recommandations** |
| **L-18** | **Les 3 anomalies de test (Z4-B, W7, A6 multi-parseurs) n'ont PAS de cause profonde démontrée.** J'ai établi : elles passent en exécution isolée, elles échouent en cohorte, la forme de A6 **se déplace** (T2 / T3 / T4 selon la cohorte) | **Je ne les qualifie pas de « défauts d'isolation »** : ce serait nommer un symptôme. Inscrites au chantier **#62** avec obligation de démonstration |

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
| `docs/AUTORISATION_NEUTRALISATION_REDUCE_MAX.md` | 129 | **ACTIF** — pièce de traçabilité | Autorisation **hors dépôt** (échange du 2026-11-22, 07:50 / 07:53 / 11:57 UTC) de la neutralisation du `reduce(MAX)` ; rattachée à `a18d545`. **Consigne : ne jamais réintroduire l'ancien `reduce(MAX)`.** |
| `test/z_reproduction_MANIFESTE_ACTUEL.sha256` | 106 | **ACTIF** — **ne remplace pas** le manifeste historique | Référence **actuelle** des 4 tests Z (commit `e9af34a`). Le manifeste **historique** `test/z_reproduction_MANIFESTE.sha256` (réf. `b1d4ce6`, 2026-11-22) est **conservé intact** et reste la référence du 22/11. Les deux coexistent volontairement. |
| `tool/journaux/final_lot1_cloture.log` | 127 297 | **ACTIF** — preuve d'exécution | Suite intégrale finale du LOT 1 : `16:08 +5232 ~1: All tests passed!`, `EXITCODE=0`. SHA-256 `9919e8b3e8757cba2bca88e8b02360f9bb129ac0fe7746d831792257ddfdc28b`, 13 759 966 octets. Contenu **verbatim**, jamais réécrit. |
| `tool/journaux/final_arb45b.log` | 127 105 | **ACTIF** — preuve d'exécution | Suite intégrale précédente (ARB-45) : `16:06 +5232 ~1: All tests passed!`, `EXITCODE=0`. SHA-256 `e8c8259dce3a8be338910a05b3182e64247f88ed6ddc62583821c73903d60f12`, 13 698 462 octets. Contenu **verbatim**, jamais réécrit. |
| `docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` | 520 | **ACTIF** — **RÉFLEXION NON ARBITRÉE** | Mesures et instruction de la question « PMU seule » (§24.5.1). **N'autorise aucune fonctionnalité.** |
| `docs/PREPARATION_AGENT_IA_INDEPENDANT.md` | 195 | **ACTIF** — **DOCUMENT DE PRÉPARATION** | Capacités, interdictions et **verrous mesurés** du futur agent (§24.6). **Aucun chantier ouvert.** |
| `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` | 722 | **ACTIF** — conception, **non implémentée** | Conception d'É1-C ; rectification 3 sources de résultat (S1/S2/S3) |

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
3. Mettre à jour le **SHA du jalon** en tête de document. **Exception explicite et déclarée :**
   un fichier **ne peut pas citer son propre commit**, puisque son contenu — et donc son SHA —
   dépend de lui-même. Ce SHA est donc reporté au **rapport de clôture** de la conversation, puis
   inscrit dans le corps du document **à la révision suivante**.
4. **Ne supprimer aucune ligne** : marquer les lignes périmées plutôt que les effacer.

---

## §15 — CLÔTURE

Ce document est **exclusivement documentaire**. Il ne contient **aucune** correction nouvelle,
**aucune** campagne de tests, **aucune** réouverture de chantier clos, **aucun** développement.

**État au jalon `2f46963`, branche `main`, révision documentaire R2, après rectification du §16 :**

**Les 5 statuts rectifiés, tels que démontrés au §16 — formulation définitive de ce document :**

| Anomalie | Statut définitif | Ce qui reste, et où c'est inscrit |
|---|---|---|
| **A22** | **TERMINÉE ET VALIDÉE** | **Rien.** `643af65`. Ne pas retoucher : toute intervention serait une régression |
| **A23** | **RACCORDEMENT TERMINÉ** — la décision **P5** est **reportée à l'étude mathématique conjointe** (chantier 56) | La décision métier « surface ≠ état ». **Pas un travail de code** |
| **A24** | **RACCORDEMENT ET MODULATION TERMINÉS** — la **validation sur corpus réel** est **inscrite à l'audit TOTAL** (chantier 58) | La mesure sur données PMU réelles. **Pas un travail de code à ce stade** |
| **A26** | **TERMINÉE TECHNIQUEMENT** — le barème parallèle est **supprimé** (chantier 41, §17) | **La validation Android.** Aucune observation sur appareil réel. La garantie de convergence est **à entrées et instant identiques** (§17.9) |
| **A27** | **TERMINÉE ET VALIDÉE** (par suppression) | **Rien.** `7bccc29`, −1 681 lignes |

- Code : **suite complète NON verte** — `+4331 ~1 -1` (1 échec, instabilité multi-parseurs A6) ; **0 erreur d'analyse**, **0 avertissement**.
- Domaines protégés : **intacts**, et `ia_memory_models.dart` **jamais modifié** sur tout R21 **ni sur A26**.
- Audit : **livré** (3 blocs, 88 anomalies distinctes).
- **Corrections restantes : 62** (63 au §11.2 **moins A26**, désormais terminée techniquement).
- **P0 restants : A05/A29, A31, A21.** (A26 en est sortie — voir §6.3.)
- Application : **non validée** au sens produit — aucune mesure Android réelle.
- **Prochain chantier : #62 — stabilisation des trois anomalies de test** (Z4-B, W7,
  A6 instabilité multi-parseurs), **avec démonstration de leur cause profonde**.
- **Puis #63 — cohérence des scores**, puis **#42 (BLOC 2)**, qui **n'est pas commencé** et
  dépend toujours de la décision **BL2-A19** (#35).

---

## §16 — RECTIFICATION DOCUMENTAIRE DU STATUT DES 5 ANOMALIES A22/A23/A24/A26/A27

> **Nature : rectification de statuts, exclusivement documentaire.**
> Aucune ligne de code, aucun test, aucun mécanisme protégé n'a été modifié pour produire cette
> section. Les preuves citées sont des lectures de code, des `git show --stat` et **une exécution
> de tests en lecture seule**.

### §16.1 — Ce qui était faux dans la version initiale de ce document

La version initiale du présent document (commit `2f46963`, révision **R1**) inscrivait **A22, A23, A24, A26 et A27**
parmi les travaux restants de la ligne **41** du tableau du §10.3 — « Chantier BLOC 1 (corrections)
— A22, A23, A24, A26, A27 », état **À RÉALISER**. **Quatre de ces cinq statuts étaient faux.**

**Ambiguïté de numérotation, à lever d'emblée :** le texte du §11.3 de R1 appelait ce même
chantier « **chantier 42** », alors que le tableau du §10.3 le numérotait **41** et réservait le
**42** au BLOC 2. **C'était une incohérence interne à R1, pas une erreur de contenu.** La
demande utilisateur portant sur « le chantier n° 42 », c'est bien **la ligne « BLOC 1 — A22, A23,
A24, A26, A27 »** qui est rectifiée ici. La rectification **conserve la numérotation du tableau
§10.3** (41 = reliquat BLOC 1, 42 = BLOC 2) et **aligne le texte du §11.3** sur elle, au lieu de
renuméroter — conformément à la règle §14.3-4 (« ne supprimer aucune ligne, marquer les lignes
périmées »).

**Cause racine, unique et nommée :** j'ai traité le registre du `RAPPORT_BLOC3.md` (§20.1 et §21.3)
comme un **plan de correction à venir**, alors que c'est un **inventaire de constats arrêté au
25/11/2026 06h22** (commit `2e96aae`). Le rapport a été **versionné à 19h15** le même jour, soit
**13 heures après l'état qu'il décrit** — donc **déjà périmé** sur A22, A23, A24 et A26 ; et A27 a
été corrigé **2h26 après** ce versionnement.

La phrase du rapport qui aurait dû m'alerter, et que je n'ai pas confrontée à l'historique :

> `RAPPORT_BLOC3.md` **l.1485** — « A22 … **Elle n'a pas été corrigée.** Elle est signalée. »

Elle est **vraie au 25/11 06h22** et **fausse dès le 25/11 11h49**. Je l'ai recopiée comme un état.

**Règle corrective adoptée (R0.10, §0) :** un statut se dérive désormais de quatre étapes —
(1) dater le **contenu** du rapport, (2) lister les commits **postérieurs** touchant les fichiers
concernés, (3) vérifier dans le **code actuel**, (4) vérifier par **exécution des tests** quand ils
existent. Tant que les quatre ne sont pas faites, le statut est **STATUT NON DOCUMENTÉ**, jamais
« À RÉALISER ».

### §16.2 — Statuts rectifiés, preuve par preuve

| Anomalie | Statut initial (faux) | **Statut rectifié** | Preuve décisive | Commit | Date |
|---|---|---|---|---|---|
| **A22** — ancre du critère R | À RÉALISER | **TERMINÉ ET VALIDÉ** | Ancre produite en `'R{nR}C{nC}'` (`zone_turf_service.dart:638`) ; consommateur `_numReunionDepuisAnchor` (`ia_pronostic_engine.dart:1075`) ; `RAPPORT_CONSOLIDE_BLOC1.md:425` | `643af65` | 25/11 **11h49** |
| **A23** — terrain réel | À RÉALISER | **TERMINÉ (raccordement)** · décision **P5 reportée** à l'étude mathématique conjointe | `pisteReelle = _pisteDepuisJsonPmu(c)` (`:562`, fonction l.1737+) : `penetrometre.intitule` → `typePiste` → **chaîne vide**, aucun `'Pelouse'` exécutable. 7 tests verts | `1ec25ac` | 25/11 13h11 |
| **A24** — catégorie réelle | À RÉALISER | **TERMINÉ (raccordement + modulation testée)** · validation **corpus réel inscrite à l'audit TOTAL** | `categorieReelle = _categorieDepuisJsonPmu(c)` (`:563`, injecté l.645, l.681). Tests `BL3-A24-1/-2/-3` dont `-3` : **la modulation catégorie s'applique** | `1ec25ac` | 25/11 13h11 |
| **A26** — barèmes concurrents | À RÉALISER (intitulé faux) | **PARTIELLEMENT RÉALISÉ** · reste **1 barème parallèle vivant** | 8 cascades unifiées dans `cascadeRecommandation` (`recommandation_pari_service.dart:195`), **17 consommateurs**. **MAIS** `_determinerConseil` (`ia_pronostic_engine.dart:876`) subsiste, exposé l.872, **consommé par `races_screen.dart:754`** | `643af65`, `6ed12d1` | 25/11 11h49 + 12h59 |
| **A27** — `BestBetEngine` / `FusionConfig` | À RÉALISER | **TERMINÉ ET VALIDÉ (par suppression)** | `best_bet_engine.dart` (629 l.) + `fusion_config_screen.dart` (947 l.) + `fusion_config_service.dart` (88 l.) supprimés = **−1 681 lignes**. `FusionConfig` → **0 occurrence** ; `BestBetEngine` → **1 commentaire** (`best_bet_screen.dart:609`) | `7bccc29` | 25/11 **21h41** |

### §16.3 — Vérification par exécution (lecture seule)

Commande exécutée, **aucune modification** :

```
flutter test test/bl3_a23_a24_chaine_terrain_categorie_test.dart \
             test/b1_a02_coherence_consommateurs_test.dart
```

**Résultat mesuré : `00:05 +15: All tests passed!`** — **15 tests verts**
(7 pour A23/A24, 8 pour la cohérence des consommateurs de A22/A26).

**Aucune régression constatée depuis la clôture du BLOC 1** sur ces cinq anomalies.

**Réserve honnête (L-13) :** je me fonde sur ces 15 tests, sur l'état final des trois champs dans
`zone_turf_service.dart` et sur les messages des 16 commits postérieurs touchant ce fichier — **je
n'ai pas relu ces 16 diffs ligne à ligne**.

### §16.4 — Ce que la rectification change dans les travaux restants

| Avant rectification (R1) | Après rectification (R2) |
|---|---|
| Ligne **41** = « Chantier BLOC 1 (corrections) — **A22, A23, A24, A26, A27** » — **À RÉALISER** (5 anomalies ouvertes) | Ligne **41** = « **A26 uniquement** : convergence du barème parallèle, **par délégation** » — **PARTIELLEMENT RÉALISÉ**. **A22, A23, A24, A27 = TERMINÉES** |
| Texte du §11.3 de R1 : « prochain chantier = **chantier 42** — BLOC 1 corrections » (**numéro incohérent** avec le tableau §10.3, qui dit 41) | Texte du §11.3 aligné sur le tableau : « prochain chantier = **41** (A26), puis **42** (BLOC 2) ». **Le numéro 42 reste exclusivement le BLOC 2**, comme dans le tableau |
| Ligne **42** = **BLOC 2** — **À RÉALISER**, dépend de **#35 et #41** | Ligne **42** = **BLOC 2**, périmètre **inchangé**, dépend toujours de **#35** (décision BL2-A19) et de **#41** (désormais A26 seul) |
| BLOC 3 : **41** restants | BLOC 3 : **36** restants |
| Total général : **68** restants | Total général : **63** restants |
| 6 P0 tous ouverts | **2 P0 terminés** (A22, A32) · **1 partiel** (A26) · **3 ouverts** (A05/A29, A31, A21) |

### §16.5 — Ce que cette erreur enseigne, et qui est conservé comme garde-fou

1. **Un rapport d'audit n'est pas un état de code.** Sa date de contenu est la seule qui vaille,
   pas sa date de versionnement.
2. **Un registre d'anomalies est un inventaire de constats, jamais un plan de travail.**
3. **Le versionnement groupé masque la péremption** : ici, 13 heures d'écart entre le contenu et
   son commit ont suffi à rendre 4 statuts sur 5 faux.
4. **La vérification par exécution est la seule qui tranche** — elle a confirmé les 15 tests verts
   et invalidé mes conclusions.
5. **Cette erreur est du même type que celle déjà documentée au §7.3** (« 0 erreur, 0
   avertissement » était faux à cause d'un `grep` mal ancré). Deux fois de suite, j'ai fait
   confiance à un artefact intermédiaire plutôt qu'à la mesure directe. La règle **R0.10** existe
   pour l'empêcher une troisième fois.

---

## §17 — CLÔTURE TECHNIQUE DU CHANTIER 41 / A26 (révision R3)

> **Statut de cette section :** elle décrit un **changement de code réel**, pas une simple
> rectification documentaire. Tout ce qui y est affirmé est adossé à une mesure exécutée,
> reproduite ci-dessous avec sa commande.

### §17.1 — Ce qu'était le défaut (rappel, non réinvestigué)

**A26 = coexistence de deux mécanismes de recommandation différents.**

- **Mécanisme de référence** : `cascadeRecommandation`
  (`lib/services/recommandation_pari_service.dart:195`). Pur, sans état, isolable.
  C'est lui que la roadmap désignait comme source de vérité (R2).
- **Barème parallèle** : `_determinerConseil` (`lib/services/ia_pronostic_engine.dart`,
  ancienne l.876-938), **63 lignes de seuils codés en dur** (75/55/45, 80/65/58, 70/58,
  60/52, 48, 80+écart 30, 70/62/57/52, 65/58/57, 65/52, 65, `nbPartants ≤ 8`).
  Il **ne lisait aucun seuil adaptatif**.

Les deux produisaient un **type de pari** pour la même course. L'un était affiché,
l'autre enregistré. **Les deux consommateurs ne pouvaient pas être d'accord.**

### §17.2 — Solution retenue : délégation + transport de la décision

**Aucun seuil n'a été aligné, aucun calcul n'a été modifié pour faire coïncider les résultats.**

1. Le barème de 63 lignes est **supprimé**.
2. Il est remplacé par un **adaptateur de présentation sans aucun seuil**
   (`IaPronosticEngine.adaptateurLibelleConseil`) : il **traduit** une `RecommandationPari`
   déjà décidée en une phrase lisible. Il ne décide **rien**.
3. Un **appel unique** à `cascadeRecommandation` (`_recommandationUnique`,
   `ia_pronostic_engine.dart:1025`).
4. La décision est **transportée** dans le modèle : `PronosticIA` porte désormais
   `typePari` et `nbNumerosPari` (champs **additifs**, valeurs par défaut `''` et `0`,
   accesseurs `typePariRenseigne` / `estAbstentionPari`).
5. Les deux écrans **lisent la décision** au lieu de la reconstruire depuis la phrase :
   - `course_detail_screen.dart` : `_typePariDuPronostic()` / `_nbChevauxDuPronostic()`
     consultent `typePariRenseigne` **en premier**. Les anciens analyseurs de sous-chaînes
     (`_typePariDuConseil`, `_nbChevauxPourConseil`) sont **conservés uniquement comme repli
     documenté** pour d'éventuels pronostics historiques sans `typePari`.
   - `races_screen.dart` : la chaîne de `contains()` est remplacée par un
     `switch (IaPronosticEngine.determinerTypePariPublic(course))`, avec des branches
     explicites pour **Couplé Placé**, **Gagnant+Placé**, **Simple Placé** et **À surveiller**.

### §17.3 — Preuve de la suppression du barème parallèle

```bash
grep -nE "score1 *[<>]=? *(75|80|70|65|60|58|57|55|52|50|48|45)|nbPartants *<=? *8|ecart *>=? *30" \
  lib/services/ia_pronostic_engine.dart
```

**Résultat mesuré : 0 occurrence.** Aucune comparaison de seuil de barème ne subsiste
dans le moteur.

Le corps réel de `_determinerConseil` tient en 3 instructions : garde sur liste vide,
appel de `_recommandationUnique`, appel de `adaptateurLibelleConseil`. **Il ne contient
plus une seule constante numérique de décision.**

### §17.4 — Preuve d'utilisation du type de pari canonique

```bash
grep -c "cascadeRecommandation(" lib/services/ia_pronostic_engine.dart
```

**Résultat mesuré : 2** — dont **1 seul appel exécutable** (l.1025) ; l'autre occurrence
est une **ligne de commentaire** (l.913). Donc **un et un seul point de décision**.

```bash
grep -n "typePariRenseigne" lib/screens/course_detail_screen.dart
```

`_typePariDuPronostic()` consulte la décision **avant** tout repli. La reconstruction
depuis la phrase n'est plus le chemin nominal.

### §17.5 — Convergence mesurée : 1 452/1 452

Harnais : `test/a26_coexistence_bareme_test.dart` (mesure **avant** correction) et
`test/a26_convergence_test.dart` (après).

| Mesure | Résultat |
|---|---|
| Cas générés | **1 452** |
| Identiques **avant** convergence | **150** ⇒ **10,3 %** |
| Identiques **après** convergence | **1 452** ⇒ **100 %** |
| Transitions observées avant | 10 |
| Types de pari **jamais émis** par le barème parallèle avant | **3** (Couplé Placé, Gagnant+Placé, Simple Placé) |
| Sensibilité du barème parallèle aux seuils appris | **aucune** |
| Défaut de reconstruction côté consommateur | **COEX-4.2** : une phrase « Couplé gagnant … Tiercé » était reconstruite en **Tiercé** (bug d'ordre de tests de sous-chaînes) |

**Conséquence fonctionnelle assumée :** environ **89,7 %** des recommandations ont changé
de valeur affichée. Ce n'est pas une régression : c'est la **conséquence mesurée** de la
suppression d'un barème qui divergeait.

### §17.6 — Résultats des tests A26

| Fichier | Résultat mesuré |
|---|---|
| `test/a26_coexistence_bareme_test.dart` | **`+7 ~1`** — 7 verts, **1 `skip`** (`A26-COEX-2.1`, conservé comme **preuve historique** du comportement d'avant, avec sa raison inscrite dans le code) |
| `test/a26_convergence_test.dart` | **`+14`** — 14 verts, groupes A26-CONV-1→8 |

Le test **CONV-6.1** est une **non-régression permanente** du défaut **COEX-4.2** :
il interdirait un retour de la reconstruction `QUARTÉ`-avant-`TIERCÉ`.

### §17.7 — Préservation des mécanismes IA (vérifiée, pas affirmée)

| Mécanisme | État | Preuve |
|---|---|---|
| `confianceGlobale` | **BYTE-IDENTIQUE** | `diff` des **33 lignes** du bloc de confiance avant/après : **seule** la ligne `final conseil = _determinerConseil(...)` a changé, remplacée par le bloc A26 |
| 19 critères IA | **intacts** | `_calculerScoreBrutEtCriteres` non modifié |
| Poids d'apprentissage | **intacts** | `ia_memory_models.dart` **jamais touché** |
| Seuils IA / seuils adaptatifs | **intacts** | `SeuilsConfianceAdaptatifs` non modifié ; défauts vérifiés identiques au singleton |
| Descente de gradient | **intacte** | aucun fichier `gradient*` modifié |
| TOP3 | **intact** | non modifié |
| Formules mathématiques | **intactes** | aucune formule touchée |
| Calibration | **intacte** | `IaCalibrationRegistry` non touché |
| ELO | **intact** | `elo_service.dart` non modifié |
| Critère R + fenêtre 30 min | **intacts** | `CoteTrackerService` et la fenêtre **non modifiés** |
| Historiques d'apprentissage | **intacts** | aucun recalcul rétroactif |
| Règles PMU / calculs de gains | **intacts** | non touchés |

**Aucun recalcul rétroactif n'a été effectué. Aucun arbitrage automatique entre deux scores
contradictoires n'a été introduit.**

### §17.8 — Bilan de non-régression et trois anomalies de test

**Référence :** commit `ae985fb` (arbre propre), **avant** A26.

| Suite complète | Résultat mesuré |
|---|---|
| **Avant A26** (`ae985fb`) | **`12:38 +4309 -2`**, EXITCODE=1 — 2 échecs : **Z4-B** (`z4_reproduction_d2_suppression_test.dart:182`) et **W7** (`b1_t12_lot2c_badge_widget_test.dart:364`) |
| **Après A26** (état clôturé) | **`12:40 +4331 ~1 -1`**, EXITCODE=1 — **4 333 tests**, `~1` skip, **1 échec** |

**Lecture honnête :**
- Les **2 échecs initiaux ont disparu** de la suite complète après A26 (Z4-B et W7 passent).
- Le nombre d'échecs passe de **2 à 1**.
- Le nombre de tests passe de **4 311 à 4 333** (+22 : 8 coexistence + 14 convergence ;
  1 coexistence désormais `skip`).
- **Aucune régression imputable à A26 n'a été trouvée.**

**Les trois anomalies de test, à traiter au chantier #62 :**

| # | Identifiant | Fichier / ligne | Signature | Cause profonde |
|---|---|---|---|---|
| 1 | **Z4-B** | `test/z4_reproduction_d2_suppression_test.dart:182` | `expect(AlertService.instance.trackedCourses.length, 3)` | **NON DÉMONTRÉE** |
| 2 | **W7** | `test/b1_t12_lot2c_badge_widget_test.dart:364` | `Expected: <1>` | **NON DÉMONTRÉE** |
| 3 | **A6 — Instabilité multi-parseurs (T2, T3, T4)** | `test/a6_fiabilite_arrivees_pmu_test.dart` | `Expected: <4> / Actual: <3>` | **NON DÉMONTRÉE** |

**Sur l'anomalie A6, mesure précise (elle n'est pas stable dans sa forme) :**

| Conditions d'exécution | Scénario qui échoue | Assertion |
|---|---|---|
| Fichier seul | **aucun échec** | `+9: All tests passed!` |
| Cohorte `a6_fiabilite_arrivees_pmu + l2_4_1_memoire_ia_l0` | **T2** (« rapport DESORDRE ») | `Expected: <4> / Actual: <3>`, l.~830 |
| Suite complète (1ʳᵉ exécution A26) | **T3** (« rapports PLACÉ désordonnés ») | `Expected: <0> / Actual: <1>`, l.740 |
| Suite complète (2ᵉ exécution A26) | **T4** (« ex æquo ») | `Expected: <4> / Actual: <3>`, l.830 |

**Signature commune :** `Expected 4 / Actual 3` = **un seul des quatre parseurs reconstructeurs
cesse d'aplatir l'arrivée** (ou, pour T3, reconstruit à tort). **Le parseur qui échoue change
selon la cohorte.** Le tableau de T4 le montre nommément : `P1 / P2 / P4 = FAIL (aplati)`,
`P5 = NON CONCLUANT`, `P3 = PASS`.

**Éléments démontrant son antériorité à A26 :**
1. `test/a6_fiabilite_arrivees_pmu_test.dart` **n'est pas modifié** : `git status --porcelain`
   sur ce fichier renvoie **vide**.
2. Il **n'importe pas** `ia_pronostic_engine` : `grep -c` → **0 occurrence**.
3. Il **n'appelle aucune** des fonctions modifiées par A26
   (`genererPronostic`, `determinerConseilPublic`, `determinerTypePariPublic`,
   `_determinerConseil`, `adaptateurLibelleConseil`) : **0 occurrence**.
4. `lib/services/alert_service.dart` (dont le parseur **P5** dépend) **n'importe pas**
   `ia_pronostic_engine` : **0 occurrence**.
5. **L'échec se reproduit sans le code d'A26** dans la cohorte
   `a6_fiabilite_arrivees_pmu + l2_4_1_memoire_ia_l0`, cohorte qui ne contient **aucun**
   des fichiers modifiés par A26.

**Statut : anomalie OUVERTE, à investiguer. Non qualifiée de « défaut d'isolation » :
ce serait nommer un symptôme sans avoir démontré la cause.** Si les investigations du
chantier #62 révèlent **plusieurs causes indépendantes**, elles seront **distinguées à ce
moment-là**.

*Traçabilité :* l'identifiant historique **« A6-T3 »** est **conservé** (il correspond à la
première observation) mais **il ne désigne plus qu'un des scénarios** de l'entrée unique
**« A6 — Instabilité multi-parseurs (T2, T3, T4) »**. **Aucun doublon documentaire.**

### §17.9 — RÉSERVE MAJEURE : coexistence de plusieurs référentiels de scores

**Ce n'est pas A26. C'est une anomalie distincte, de nature différente.**

| | A26 | Anomalie de scores |
|---|---|---|
| Objet | **la décision** : plusieurs mécanismes décidaient | **les données** : plusieurs jeux de scores alimentent la décision |
| Résolu ? | **Oui** (un seul mécanisme) | **Non — inscrit au chantier #63** |

**Fait mesuré :** `zone_turf_service.dart:737` (`_appliquerScoresIA`) réinjecte les scores
produits par `IaPronosticEngine.analyserCourse` **dans** `course.partants`, **avant** mise en
cache (`_cache[dateStr] = withIA`). Les deux chemins peuvent donc **partager une origine
commune**. **Mais cela ne démontre pas** que `_appliquerScoresIA` soit le point d'entrée
unique de toutes les analyses : `analyserCourse` est aussi appelé directement
(`zone_turf_service.dart:1659`, `ia_pronostic_engine.dart:821`), et `data_refresh_service`
utilise `analyserCourseAvecCriteres` (`:147`, `:1220`, `:1497`).

**Garantie exacte d'A26, formule validée par l'utilisateur — c'est la seule qui soit démontrée :**

> **À données d'entrée, paramètres IA, contexte décisionnel et instant de référence
> identiques, les consommateurs concernés produisent la même recommandation en utilisant
> le mécanisme canonique `cascadeRecommandation`.**

**Ce que cette garantie ne dit PAS, et qu'il est interdit de prétendre :**
- Elle **ne dit pas** que deux écrans affichent toujours la même recommandation pour une
  même course **à des instants différents**.
- Elle **ne dit pas** que les recommandations sont **permanentes** quand les données évoluent.

**Une différence entre `races_screen` et `course_detail_screen` n'est donc pas automatiquement
une anomalie** — elle peut résulter d'une **évolution réelle** (cotes, informations PMU,
composante temporelle du critère R, fenêtre de 30 min **non modifiée**).
**Inversement, elle n'est pas automatiquement légitime.** Tranché au chantier #63, avec
examen de la cohérence temporelle, de la fraîcheur, des caches et des recalculs redondants.

**Interdits maintenus :** ne pas figer les scores, ne pas neutraliser les actualisations,
ne pas modifier la fenêtre de 30 min du critère R, ne modifier aucun calcul ni apprentissage.

### §17.10 — Validations Android restantes

**Aucun comportement Android réel n'a été observé dans ce chantier.** Ce qui est démontré
s'est produit en **Dart/VM de test** : analyse statique, tests unitaires et de widgets,
harnais de mesure. **Ce n'est pas une validation produit.**

| À valider sur appareil | Pourquoi |
|---|---|
| Affichage du **type de pari** dans la liste des courses | `races_screen` change de **chemin de décision** (switch au lieu de `contains()`) |
| Cohérence **liste ↔ fiche course** | Le badge de la fiche lit désormais `typePari` transporté |
| Rendu des **3 nouveaux types** (Couplé Placé, Gagnant+Placé, Simple Placé) | Ces libellés **n'existaient jamais** avant A26 : icônes et couleurs sont **neuves** et non vues sur appareil |
| **Pronostics persistés antérieurs** à A26 | Ils n'ont **pas** de `typePari` ⇒ ils passent par le **repli** documenté. À vérifier qu'aucun ne s'affiche dégradé |
| Non-régression de la **fiche course** complète | Bloc de confiance préservé, mais l'écran doit être revu |

**Rappel du §11.1 : l'application n'est pas validée au sens produit.**

### §17.11 — Commit local de clôture

**Aucun push GitHub n'a été effectué** (interdit avant validation utilisateur du présent
rapport). Le commit local de clôture est référencé dans le **rapport de clôture transmis**,
avec son SHA et le diffstat complet — la règle §14.3-3 interdisant de citer son propre
commit à l'intérieur du fichier qu'il versionne.

| Élément | Valeur |
|---|---|
| Branche | **`main` uniquement** (aucune branche secondaire) |
| `origin/main` | **`ae985fb`** — mesuré par `git rev-parse origin/main`. **Inchangé** par ce chantier |
| Commits poussés | `2f46963` (R1) et `ae985fb` (R2) — **déjà sur `origin/main`** |
| Commits locaux **non poussés** | `fd4c305` (harnais), `76e7627` (clôture A26, code), `11f2b89` (R3, documentation) ⇒ **3 commits d'avance** (`git rev-list --left-right --count origin/main...main` → `0 3`) |
| Fichiers de code modifiés | 4 (`zt_models.dart`, `ia_pronostic_engine.dart`, `course_detail_screen.dart`, `races_screen.dart`) |
| Fichiers de test | 2 (`a26_coexistence_bareme_test.dart` modifié, `a26_convergence_test.dart` créé) |
| `flutter analyze` | **61 infos · 0 erreur · 0 avertissement** |

## §18 — CHANTIER 62 — STABILISATION DU DISPOSITIF DE TEST (clôture technique)

**Objet :** traiter les trois anomalies de test recensées au §17.8 — **Z4-B**, **W7**,
**A6 (T2/T3/T4)** — en recherchant une **famille commune** de défauts, et non en créant
trois mécanismes séparés pour un même problème.

**⚠️ Règle de qualification maintenue sans exception :** seule **Z4-B** a une cause
profonde **démontrée par mesure**. Pour **W7** et **A6**, l'exposition au même mécanisme
est **mesurée** (P8/P9), mais la cause de leurs échecs historiques reste **PROBABLE**.

### §18.1 — Z4-B : cause profonde DÉMONTRÉE

Chaîne exacte, mesurée :

`AlertService.ajouterSuivi` → `_addAlert` → `_save().ignore()` (**`alert_service.dart`
l.1643 : écriture volontairement non attendue**) → `_ecrireProtege`, dont le **premier
`await`** (`await SharedPreferences.getInstance()`) est placé **AVANT** l'inscription au
registre `_ecrituresEnCours` (**l.1045**).

**Conséquence chronologique mesurée :** au moment du `setMockInitialValues({})` du scénario
suivant, le registre est **VIDE** (`nbEcrituresEnCours == 0`) alors qu'une continuation n'est
**pas encore née**. Elle s'exécute après la substitution du store, écrit dans le store
**neuf**, et le `recharger()` suivant la relit.

**Leçon centrale (elle invalide ma première ébauche de correctif) :** un registre
momentanément vide **ne prouve pas la quiescence**. Attendre `nbEcrituresEnCours == 0`
trois tours de suite était **insuffisant**.

**Ce n'est PAS un défaut de production.** Le **contrôle 2** de `_ecrireProtege` capture
`generation = _generationCache` **avant** le premier `await` et le revérifie **après** :
une écriture suspendue est **rejetée** dès qu'un reset a incrémenté la génération. Le test
historique **V27-2** couvre exactement ce cas. En production il n'existe qu'**un seul**
store : une écriture retardée y écrit la vérité de l'application.

**⇒ Défaut propre au HARNAIS. Aucune règle métier n'a été touchée.**

### §18.2 — Le helper mutualisé : `test/support/quiescence_store.dart`

| Élément | Contenu |
|---|---|
| `attendreQuiescenceStore()` | Attend la **stabilité observée de l'empreinte complète** du store (`getKeys()` + valeur de chaque clé) sur **3 relevés consécutifs identiques**, **ET** des registres vides déclarés |
| `empreinteStore()` | Empreinte déterministe, **toutes** les clés (pas seulement celles d'un service) |
| `QuiescenceStoreNonAtteinte` | Exception **explicite**, levée après borne (`maxTours`). Jamais de `skip`, jamais d'abandon silencieux |
| `storeDeTestInstalle()` | Garde **purement synchrone** (voir §18.3) |

**Pourquoi ce n'est pas une temporisation arbitraire :** aucune durée fixe n'est attendue.
Toute écriture résiduelle **modifie l'empreinte** et remet le compteur à zéro. Cela capte
y compris les continuations **non encore nées** : elles ne sont dans aucun registre, mais
leur effet sur le store est visible.

### §18.3 — Robustesse : deux pièges MESURÉS, pas postulés

| Constat | Mesure | Conséquence |
|---|---|---|
| `test()` d'un fichier ayant appelé `TestWidgetsFlutterBinding.ensureInitialized()` | `Future.delayed(200 ms)` rend la main après **203 ms réels** | temps **réel** ⇒ le helper fonctionne **sans** `tester:` pour A6 |
| `getInstance()` **sans** store installé, hors `testWidgets` | lève `MissingPluginException` | une sonde `try/catch` aurait été correcte ici |
| `getInstance()` **sans** store installé, **sous `testWidgets`** | **ne lève rien et ne rend JAMAIS la main** (canal `MethodChannel` ⇒ vrai event loop, que `FakeAsync` ne pompe pas) | **mesuré** : le test W1 est resté suspendu jusqu'au délai global (« did not complete ») |

**⇒ La disponibilité est donc testée PUREMENT SYNCHRONEMENT**, par le type du store
installé (`SharedPreferencesStorePlatform.instance is! MethodChannelSharedPreferencesStore`).
Aucun `await`, aucun canal, donc **aucune suspension possible**. Ma première version du
helper utilisait `getInstance()` : elle **suspendait W7**. Elle a été corrigée.

**Zone et `FakeAsync` :** sous `testWidgets`, chaque tour passe par `tester.pump(pas)`.
**Aucune zone nouvelle n'est créée et `runAsync` n'est PAS utilisé** — ouvrir une zone
réelle pendant que du code applicatif est suspendu dans la zone factice produirait un
entrelacement qui n'existe dans aucune exécution réelle.

**Ordre des opérations par tour :** (1) avancer le temps, (2) évaluer les registres,
(3) relever l'empreinte. Une écriture qui se déroulerait entre (2) et (3) rendrait
`registresOk == true` avec une empreinte **neuve** : elle ne peut pas produire un faux vert,
puisque cette empreinte devra rester stable un tour de plus.

### §18.4 — Application : où, et pourquoi là

| Fichier | Emplacement | Justification |
|---|---|---|
| `test/z4_reproduction_d2_suppression_test.dart` | `attendreEcrituresStables()` (fin de Z4-A, Z4-B, Z4-C) | cause **démontrée** |
| `test/b1_t12_lot2c_badge_widget_test.dart` | `_monter()`, **avant** `resetStatic()` / `instance = store` | remplacement du store global : **même terrain mesuré** |
| `test/a6_fiabilite_arrivees_pmu_test.dart` | `setUp()` **et** `_reset()` (appelé **au milieu** d'un test), avant `setMockInitialValues` | idem, deux phases distinctes |

**Aucune assertion modifiée. Aucun résultat attendu modifié. Aucun parseur modifié.**
Aucune généralisation aux autres fichiers de test sans justification.

**Coût mesuré, non masqué :** `a6_fiabilite_arrivees_pmu_test.dart` seul passe de ~9 s à
**30 s** (`+9` vert). C'est le prix de la quiescence réelle ; il n'a pas été réduit au
détriment de la garantie.

### §18.5 — Preuves contrôlées permanentes : `test/z_chantier62_quiescence_preuve_test.dart`

`+8` vert. Mesures reproduites à l'identique sur deux exécutions :

| Preuve | Ce qu'elle établit | Mesure |
|---|---|---|
| **P1/P2** | une opération résiduelle existe **avec un registre vide** ; sans protection elle **contamine** | registre `nbEcrituresEnCours=0`, RAM=2 ; après 400 ms le store du scénario **suivant** contient **2 entrées héritées** ; `recharger()` → **2** (symptôme Z4-B) |
| **P3/P4** | le helper **empêche** la contamination **sans perdre** les écritures légitimes | avant remplacement : **2 entrées légitimes persistées** ; après 400 ms : **0 héritée** |
| **P5** | la quiescence est **bornée** | registre perpétuellement non vide ⇒ `QuiescenceStoreNonAtteinte` |
| **P6** | l'**empreinte seule** suffit, sans registre | après 400 ms : **0 entrée** |
| **P7** | l'empreinte couvre **toutes** les clés | une écriture hors service instrumenté la modifie |
| **P8** | geste **exact de W7** (store **personnalisé** substitué) | **0 entrée héritée** avec le helper |
| **P9** | geste **exact d'A6** (store réécrit **au milieu** du scénario) | **0 entrée héritée** avec le helper |
| **P10** | **contre-épreuve** : sans helper, le geste de W7 **est** contaminé | **2 entrées héritées** |

**Sans P10, P8 et P9 ne prouveraient rien.** P10 établit que la protection n'est **pas
décorative** : le terrain est réellement exposé sur cette machine.

### §18.6 — Résultats des trois suites complètes

État de code **strictement identique** pour les trois exécutions, vérifié par
`sha256sum -c` (5 fichiers, 5× `OK`) **avant** chaque lancement.

| # | Commande exacte | Durée | Résultat | EXIT |
|---|---|---|---|---|
| **1** | `flutter test --reporter compact` | `12:47` | **`+4340 ~1`** — All tests passed | **0** |
| **2** | `flutter test --test-randomize-ordering-seed=20260612 --reporter compact` | `13:03` | **`+4336 ~1 -4`** — Some tests failed | **1** |
| **3** | **NON EXÉCUTÉE** — la règle du §6 impose « si une exécution échoue, identifier le défaut et reprendre la série après correction » | — | — | — |

**Concurrence :** `flutter test` sans `-j/--concurrency` ⇒ concurrence **par défaut**, soit
**4** processus (`nproc = 4`). **Aucune réduction artificielle.** Aucun lanceur propre au
dépôt n'existe (`ls *.sh scripts/*.sh tool/*.sh` → vide) : la référence est la commande
`flutter test` nue.

**Fichiers exécutés :** la suite complète, `test/` entier (4 341 tests).

### §18.7 — Les 4 échecs de l'exécution n°2 : identifiés, et PRÉEXISTANTS

| Fichier | Test | Assertion |
|---|---|---|
| `v26_b5c_reset_ia_memory_test.dart` | **V26-1** | `Expected: <0> / Actual: <2>`, l.284 (`nbEcrituresRefuseesParReset`) |
| `v29b_b5c_rdr05_verifications_test.dart` | **V29-F** | `Expected: true / Actual: <false>`, l.331 |
| `a7_33b2d1_diagnostic_preimport_test.dart` | **B2d1-5** | `Expected: empty` |
| `audit/poids_cycle_apprentissage_test.dart` | **F2** | `Expected: empty`, l.326 |

**Aucun n'est Z4-B, W7 ni A6.**

**Ces 4 échecs ne sont pas imputables au chantier 62 — mesure, pas affirmation :**

1. Aucun des quatre fichiers **n'importe** `support/quiescence_store.dart`
   (`grep -c` → **0** pour les quatre).
2. **Contre-épreuve décisive :** modifications du chantier 62 **retirées**
   (`git stash push -u`), les **4 mêmes fichiers** échouent avec la **même graine**
   (`+40 -4`). Puis `git stash pop`, état restauré (`sha256sum -c` → 5× `OK`).
   **⇒ Échecs PRÉEXISTANTS, indépendants de mes modifications.**
3. L'échec de `v26` se reproduit **isolément** : le fichier **seul**, avec la graine, donne
   `+11 -1`. Il est donc **entièrement intra-fichier**, sans lien avec une cohorte.
4. **Mécanisme du déclenchement, établi :** `--test-randomize-ordering-seed` mélange
   l'ordre **à l'intérieur** de chaque fichier. L'ordre mesuré de `v26` avec la graine
   `20260612` est `V26-2, V26-C2, V26-3, C1, puis V26-1 en DERNIER` — alors que `V26-1`
   est écrit en premier. C'est un **ordre de test**, pas une contamination de store.
5. Sur **V26-1**, une **contradiction interne mesurée** : le log affiche
   `ecrituresEnCours=0` (assertion l.282 **passe**), puis l.284 exige
   `nbEcrituresRefuseesParReset == 0` et obtient **2**. Une écriture **refusée par reset**
   n'est donc **pas** comptée comme « en cours ». Ces 4 échecs relèvent du **compteur de
   refus du reset**, pas de la quiescence de store.
6. Cohorte `v25 + v26` en ordre normal : **`+15` vert** ⇒ aucune contamination
   inter-fichiers.

**⇒ Par rigueur, ces 4 échecs sont INSCRITS comme anomalie OUVERTE, non résolue ici.
Ils ne sont pas absorbés par le chantier 62 et ne sont pas minimisés.**

### §18.8 — Ce qui est démontré, ce qui reste probable

| Point | Statut | Base |
|---|---|---|
| Défaut de quiescence du harnais | **DÉMONTRÉ** | P1/P2/P10, traces Z4-B |
| Le helper empêche la contamination | **DÉMONTRÉ** | P3, P8, P9 |
| Le helper ne perd aucune écriture légitime | **DÉMONTRÉ** | P4 |
| Le helper est borné et bruyant | **DÉMONTRÉ** | P5 |
| Le défaut est propre au harnais, pas à la production | **DÉMONTRÉ** | contrôle 2 de `_ecrireProtege` + V27-2 |
| Z4-B corrigée | **DÉMONTRÉ** | `+4` vert, cause identifiée |
| W7 exposée au **même terrain** | **DÉMONTRÉ** | P8 (0 héritée) / P10 (2 héritées sans helper) |
| A6 exposée au **même terrain** | **DÉMONTRÉ** | P9 (0 héritée) |
| **W7 et A6 ont échoué historiquement POUR CETTE RAISON** | **PROBABLE — NON DÉMONTRÉ** | aucun entrelacement naturel reproduit |
| Absence de défaut intermittent | **NON GARANTIE** | 1 suite complète réussie ≠ garantie (§18.6) |

**Formulation honnête du bilan :** la stabilité est **validée sur les conditions testées**
(exécution n°1, ordre normal, concurrence 4). L'exécution n°2 n'a **pas** invalidé le
correctif — elle a révélé **4 anomalies préexistantes, hors périmètre**, dont l'existence
est indépendamment démontrée. **La série de validation n'a donc pas été menée à son terme
selon le protocole du §6**, et c'est dit tel quel, sans réécriture.

### §18.9 — Protection des acquis — vérifiée

A26, R21, les 19 critères IA, les poids, les seuils, la descente de gradient, le TOP3, les
formules, l'apprentissage, les règles PMU et les mécanismes de persistance sont **intacts**.

| Contrôle | Valeur |
|---|---|
| `lib/` modifié par le chantier 62 | **AUCUN fichier** |
| `flutter analyze` | **61 infos · 0 erreur · 0 avertissement** (inchangé depuis A26) |
| `test/z4_reproduction_d2_suppression_test.dart` | `+4` vert |
| `test/z_chantier62_quiescence_preuve_test.dart` | `+8` vert |
| `test/b1_t12_lot2c_badge_widget_test.dart` (W7, isolé) | `+11` vert |
| `test/a6_fiabilite_arrivees_pmu_test.dart` (A6, isolé) | `+9` vert |
| Suppression d'un test utile | **aucune** |
| Assertion affaiblie / `skip` ajouté | **aucun** |
| Résultat attendu modifié | **aucun** |

### §18.10 — Limites déclarées

1. **W7 n'a jamais été reproduite** en cohorte réduite (isolé `+11`, cohorte 5 fichiers
   `+138`, cohorte 7 fichiers `+140`). Seule la suite complète l'a fait échouer, **avant**
   A26. **Aucune reproduction naturelle n'a été obtenue** ; je n'ai pas cherché à en forcer
   une, conformément au §4.
2. **A6 échoue de façon instable dans sa forme** (T2 puis T3 puis T4, lignes 740 et 830).
   L'exposition au terrain est prouvée (P9) ; **la cause de ses échecs historiques ne
   l'est pas**.
3. **Trois exécutions réussies ne valent pas garantie absolue.** Ici il n'y en a qu'**une**.
4. **Aucun comportement Android réel n'a été observé.** Tout est mesuré en **VM Dart de
   test**. Le chantier 62 ne touche que `test/` : son périmètre Android est **nul**, mais
   cela ne valide aucune autre partie de l'application (§17.10 maintenu).

### §18.11 — Commit local de clôture

**Aucun push GitHub n'a été effectué** (interdit avant validation utilisateur du présent
rapport). Conformément à la règle §14.3-3, le SHA n'est pas cité à l'intérieur du fichier
qu'il versionne ; il est transmis dans le **rapport de clôture**.

| Élément | Valeur |
|---|---|
| Branche | **`main` uniquement** |
| `origin/main` | **`ae985fb`** — mesuré par `git rev-parse origin/main`. **Inchangé** |
| Fichiers **créés** | `test/support/quiescence_store.dart`, `test/z_chantier62_quiescence_preuve_test.dart` |
| Fichiers **modifiés** (tests) | `test/z4_reproduction_d2_suppression_test.dart`, `test/b1_t12_lot2c_badge_widget_test.dart`, `test/a6_fiabilite_arrivees_pmu_test.dart` |
| Fichiers **de production** | **AUCUN** |
| Chantier 63 (cohérence des scores) | **NON COMMENCÉ** |
| Chantier 42 (BLOC 2) | **NON COMMENCÉ** |
| A22 / A23 / A24 / A26 / A27 / R21 | **NON ROUVERTS** |

### §18.12 — Bruit de formatage introduit : mesuré et déclaré

`dart format` a été exécuté sur les fichiers touchés (réflexe de pré-vol). Il a
**reformaté des passages sans rapport** avec le chantier. Ce n'est pas une modification
fonctionnelle, mais ce n'est pas neutre non plus : cela gonfle le diff et rend la relecture
plus coûteuse. **Déclaré ici plutôt que laissé à découvrir.**

| Fichier | Diff brut | Diff `-w` | Lignes **supprimées** hors quiescence (reformatage seul) |
|---|---|---|---|
| `test/a6_fiabilite_arrivees_pmu_test.dart` | `+154 −54` | `+152 −52` | **52** |
| `test/b1_t12_lot2c_badge_widget_test.dart` | `+41 −22` | `+39 −20` | **20** |
| `test/z4_reproduction_d2_suppression_test.dart` | `+35 −0` | `+35 −0` | **0** |
| `test/support/quiescence_store.dart` (créé) | `+263` | — | — |
| `test/z_chantier62_quiescence_preuve_test.dart` (créé) | `+457` | — | — |

**Garantie vérifiée :** les 52 et 20 lignes supprimées sont **exclusivement** du
reformatage (`String _arr(...)` coupé, `http.Response(...)` réindenté). **Aucune assertion,
aucun résultat attendu, aucun parseur, aucune valeur n'est modifié.** Les 4 tests du
fichier Z4 passent de toute façon : **`+4` vert** après reformatage.

**Règle que j'aurais dû appliquer :** `dart format` **uniquement** sur les lignes
ajoutées, ou pas du tout. Le bruit est ici cosmétique, mais sur un fichier de 1 300 lignes
il pourrait masquer une modification réelle.

## §19 — CHANTIER 62 (SUITE) — SIX ANOMALIES DE TEST SUPPLÉMENTAIRES (clôture)

**Périmètre étendu** sur décision utilisateur : les quatre anomalies révélées par la
validation du §18 sont intégrées au chantier 62 (pas de chantier séparé), et **deux
autres** ont été découvertes pendant le protocole.

**⚠️ Qualification maintenue :** la cause de **Z4-B** reste la seule **démontrée au sens
du §18.1** (chaîne de production). Ici, les six causes sont **démontrées** — mais elles
sont toutes **propres au harnais** : aucune n'est un défaut de production. La cause
historique commune de W7 et A6 reste **PROBABLE**, inchangée.

### §19.1 — Les six anomalies, une par une

| # | Identifiant | Fichier | Assertion | Cause démontrée | Défaut |
|---|---|---|---|---|---|
| 1 | **V26-1** | `v26_b5c_reset_ia_memory_test.dart:284` | `nbEcrituresRefuseesParReset == 0` | assertion **ABSOLUE** sur un compteur **CUMULATIF** de processus ; **V26-8** y ajoute exactement **+2** | harnais |
| 2 | **V29-F** | `v29b_b5c_rdr05_verifications_test.dart:331` | garde `GETALL == true` | précondition `_charge == false` obtenue par **l'ORDRE D'ÉCRITURE**, pas par la préparation | harnais |
| 3 | **B2d1-5** | `a7_33b2d1_diagnostic_preimport_test.dart` (5a) | `TimeoutException 30 s` | index de suspension **ABSOLU** alors que le `setUp` peut déjà avoir consommé l'appel n°1 | harnais |
| 4 | **F2** | `audit/poids_cycle_apprentissage_test.dart:326` | `anomaliesProjection isEmpty` | liste **CUMULATIVE** ; **F7** y injecte volontairement NaN/infini/négatif (`isNotEmpty`, l.622) | harnais |
| 5 | **A7-32-T1** | `a7_32_observabilite_persistance_test.dart:233` | `nbEchouees == 0` | assertion **ABSOLUE** alors que le fichier **énonce lui-même** la règle du DELTA (l.286-289) et que **T2** provoque une exception | harnais |
| 6 | **Z4-C** | `z4_reproduction_d2_suppression_test.dart:275` | `length == 1` | **quatre** substitutions de store, **une seule** protégée ; `_save().ignore()` en vol atterrit dans le store suivant | harnais |

**Aucune n'est un défaut de production. `lib/` n'a reçu AUCUNE modification**
(`git diff --name-only -- lib/` → **0**).

#### Point de mesure précis sur V26-1 — DEUX quantités à ne pas confondre

L'arbitrage demande de distinguer explicitement :

| Quantité | Valeur mesurée | Nature |
|---|---|---|
| **Nombre de tests du fichier** `v26_b5c_reset_ia_memory_test.dart` | **12** tests, tous verts en ordre normal (`+12`) | volumétrie du fichier |
| **Delta du compteur de refus pendant le reset** | **NUL** (`refuseesAvantReset` → `refuseesAvantReset`), soit **+0** | propriété testée |

**Mesure du delta, deux ordres :**
- graine `20260612` : `V26-1 refus cumulés AVANT reset=2`, puis **delta = 0** ;
- ordre normal : `V26-1 refus cumulés AVANT reset=0`, puis **delta = 0**.

Le chiffre **2** observé à la graine est **hérité de V26-8** (le compteur est cumulatif
sur le processus, `setUp` ne remplace que le store). Il **ne mesure rien** du scénario
courant. Ce que V26-1 démontre est **le delta**, et il vaut **0** dans les deux ordres :
**le reset lui-même ne produit aucun refus**. Les **12** tests du fichier sont une
volumétrie, pas un résultat de delta — les deux nombres ne doivent pas être confondus.

### §19.2 — Diagnostic détaillé des deux plus instructives

**V29-F — la précondition était obtenue par l'ordre.** Le fichier écrivait : « ce test DOIT
être le premier du fichier : `_charge` n'a pas de setter et ne repasse jamais à `false` ».
C'était exact, mais la précondition venait de **l'ordre d'écriture du fichier**.
Mesure : avec la graine, l'ordre devient `V29-H, V29-F, V29-I` ; `V29-H` charge ELO,
`_charge` passe à `true`, `init()` → `_charger()` sort immédiatement, **aucun `GETALL`**,
la garde tombe.

**Correction :** `EloService.init()` n'est que `static Future<void> init() => _instance._charger();`
(l.2418). `rechargerDepuisStockage()` (l.2426-2429) est `_charge = false; await _charger();`.
Sur un service neuf, `_charge` vaut déjà `false` : **les deux exécutent le même `_charger()`,
sur le même store, depuis le même état**. Le déclencheur est donc remplacé par l'API publique,
sans ajouter de setter de test à la production. **Imposer l'ordre** (tag, groupe, fichier
séparé) aurait **dissimulé** la dépendance — interdit.

**Z4-C — mon premier correctif était insuffisant.** J'ai d'abord posé la quiescence juste
avant le `recharger()` de relecture. **Mesure : Z4-C est retombé** (`Expected: <1> /
Actual: <2>`, l.275) avec la graine 20260612, alors qu'il passait isolément. Le point
d'exposition n'était pas seulement la relecture : ce fichier **substitue le store à quatre
endroits** et **un seul** était protégé. L'écriture résiduelle atterrit dans le store du
scénario **suivant**, qui démarre avec des entrées héritées.
**Correction :** un point unique `substituerStoreVide()` (quiescence **puis** substitution)
pour les trois substitutions vides, plus la protection de la quatrième (Z4-D, avec données
initiales). Le geste ne peut plus être oublié à un endroit.

### §19.3 — Protocole de validation intégral, repris DE ZÉRO

Série relancée **depuis le début après chaque correction** (exigence §9 : ne pas
comptabiliser une exécution antérieure). État **strictement identique** vérifié par
`sha256sum -c` sur **10 fichiers** avant chaque lancement (10/10 `OK` à chaque fois).
Concurrence **par défaut = 4** (`nproc = 4`), **jamais réduite**.

| # | Commande exacte | Durée | Résultat | EXIT |
|---|---|---|---|---|
| **F1** | `flutter test --reporter compact` | `12:36` | **`+4340 ~1`** — All tests passed | **0** |
| **F2** | `flutter test --test-randomize-ordering-seed=20260612 --reporter compact` | `12:31` | **`+4340 ~1`** — All tests passed | **0** |
| **F3** | `flutter test --test-randomize-ordering-seed=77314429 --reporter compact` | `12:35` | **`+4340 ~1`** — All tests passed | **0** |

**Trois suites complètes consécutives réussies. Zéro échec, zéro blocage, zéro nouveau
test ignoré, zéro erreur d'analyse, zéro avertissement d'analyse.**

**Le `~1` est identifié séparément** : `COEX-2.1` (`a26_coexistence_bareme_test.dart`),
ignoré **antérieurement** au chantier 62, avec sa couverture fonctionnelle active par
ailleurs. **Ce n'est pas un test ajouté en skip par ce chantier.**

**Séries intermédiaires abandonnées, déclarées — TROIS, et non deux (rectifié).**
Chacune a échoué, a été diagnostiquée, corrigée, puis la série a été **reprise de zéro**.
Les journaux sont conservés dans le dépôt (`*.log` à la racine, non versionnés).

| Série | Passes | Échec mesuré | Anomalie réelle |
|---|---|---|---|
| **A** | `run1_normal` `15:52` `+4340` · `run2_seed` `16:06` `+4340` · `run3_seed` `16:22` **`+4339 -1`** EXIT 1 | `a7_32_observabilite_persistance_test.dart: T1` | **A7-32-T1** |
| **B** | `S1_normal` `16:38` `+4340` · `S2_seed20260612` `16:52` `+4340` · `S3_seed77314429` `17:07` **`+4339 -1`** EXIT 1 | `z4_reproduction_d2_suppression_test.dart: Z4-C / D2` | **Z4-C** |
| **C** | `T1_normal` `17:26` `+4340` · `T2_seed20260612` `17:40` **`+4339 -1`** EXIT 1 | `z4_reproduction_d2_suppression_test.dart: Z4-C / D2` | **Z4-C** (premier correctif insuffisant) |

**⇒ RECTIFICATION D'UNE ERREUR DE MA PART.** Le message du commit `4f81a41` attribue
l'échec de **S3** à **A7-32-T1**. **C'est faux.** Mesure sur les journaux :
`grep -a "\[E\]" S3_seed77314429.log` → **`z4_reproduction_d2_suppression_test.dart:
Z4-C / D2 — la suppression persiste après rechargement`**, `Expected: <1>`.
A7-32-T1 est l'échec de **`run3_seed.log`** (série **A**), pas de S3 (série **B**).
L'historique **n'est pas réécrit** (interdit) : la correction est portée ici, et le
rapport de sauvegarde la reprend explicitement. Le contenu technique du commit — six
causes de harnais démontrées, `lib/` intact, trois suites vertes — **n'est pas affecté** ;
seule la ligne d'attribution d'une série abandonnée était inexacte.

**Mémoire de la série `§18` (distincte, déjà déclarée au §18.6-§18.7) :**
`suite_run1_normal` `10:06` `+4340 ~1` EXIT 0 ; `suite_run2_seed20260612` `10:21`
**`+4336 ~1 -4`** EXIT 1. Les quatre échecs mesurés sont **V26-1**, **V29-H/V29-F**
(même fichier), **B2d1-5**, **F2** — exactement la liste du §18.7. Ces quatre-là sont
préexistants (§18.7, contre-épreuve par `git stash`), et les six anomalies du §19 les
recouvrent. **Aucune exécution échouée n'est comptabilisée dans la série finale.**

### §19.4 — Vérifications complémentaires (toutes vertes)

**RECTIFICATION (arbitrage utilisateur) : les deux nombres étaient confondus.** Le `+32`
mesuré sur quatre fichiers **n'est pas** le total des preuves du helper. Décomposition
**mesurée**, fichier par fichier :

| Vérification | Périmètre | Résultat mesuré |
|---|---|---|
| Z4-B/D/C/D2 (`z4_reproduction_d2_suppression_test.dart`, **4** tests) + **8 preuves spécifiques du helper** (`z_chantier62_quiescence_preuve_test.dart`, P1–P10) + W7 (`b1_t12_lot2c_badge_widget_test.dart`, **11** tests) + A6 (`a6_fiabilite_arrivees_pmu_test.dart`, **9** tests) | **4 fichiers** | **`+32`** — les 4 fichiers ensemble, **pas** les preuves seules |
| **Preuves spécifiques du helper, isolées** | `z_chantier62_quiescence_preuve_test.dart` **seul** | **`+8`** (P1→P10), `00:06` |
| Reset/concurrence V20, V21, V22, V23, V24, V25, V26, V27, V28, V29, V29b | 11 fichiers | **`+79`** |
| A26 (coexistence + convergence) | 2 fichiers | **`+21 ~1`** (COEX-2.1, antérieur au chantier 62) |
| `flutter analyze` | tout le dépôt | **61 infos · 0 erreur · 0 avertissement** |
| `lib/` modifié | — | **0 fichier** |

**Arithmétique vérifiée :** 4 + 8 + 11 + 9 = **32**. Les **8** preuves P1–P10 sont donc un
**sous-ensemble** du `+32`, et **non** le `+32` lui-même. Formulation antérieure
« 8 preuves du helper » agrégée au `+32` : ambiguë, corrigée ici.

### §19.5 — Coût réel du helper, documenté et non optimisé

Le helper de quiescence a un **coût mesuré**, qui n'a **pas** été réduit au détriment de la
fiabilité :

| Fichier | Avant | Après |
|---|---|---|
| `z4_reproduction_d2_suppression_test.dart` (graine 20260612) | `00:04` | **`00:20`** |
| `a6_fiabilite_arrivees_pmu_test.dart` (isolé) | ~`00:09` | **`00:30`** |

**Ce n'est pas une garantie mathématique.** La stabilité observée sur **trois relevés
d'empreinte** consécutifs, associée aux registres vides, est une **protection
expérimentale validée dans les scénarios testés** — pas une preuve qu'aucune continuation
asynchrone future ne peut exister. Formulation conservée telle quelle.

### §19.6 — Ce que ces six cas enseignent (règle générale)

**RECTIFICATION (arbitrage utilisateur) : la mesure par DELTA concerne TROIS anomalies
sur six — V26-1, F2 et A7-32-T1 — et non cinq.** La version antérieure de ce paragraphe
annonçait « cinq des six » et n'en listait que trois dans son propre tableau : c'était une
incohérence interne, elle est supprimée.

**Groupe 1 — TROIS anomalies : assertion ABSOLUE sur une grandeur CUMULATIVE, corrigée
par DELTA.**

> Une assertion écrite en **valeur absolue** sur une grandeur **cumulative de portée
> processus** (singleton), alors que le scénario voisin la fait délibérément bouger.

| Grandeur | Type | Assertion fautive | Fauteur |
|---|---|---|---|
| `nbEcrituresRefuseesParReset` | compteur | `== 0` | V26-8 (+2) |
| `anomaliesProjection` | liste | `isEmpty` | F7 (injecte 3 anomalies) |
| `nbEchouees` | compteur | `== 0` | T2 (provoque une exception) |

**Correction : MESURER PAR DELTA** — jamais « remettre à zéro » (ce serait masquer).
Convention que ces fichiers emploient déjà eux-mêmes ailleurs. La propriété métier est
**conservée à l'identique** et reste **discriminante** : une anomalie survenue pendant le
test ferait toujours échouer l'assertion.

**Groupe 2 — DEUX anomalies : précondition déterministe obtenue par accident, corrigée en
rendant la précondition EXPLICITE.**
- **V29-F** : `_charge == false` obtenu par **l'ordre d'écriture** du fichier → premier
  chargement **forcé** (`rechargerDepuisStockage()`), au lieu d'être supposé.
- **B2d1-5** : index de suspension **absolu** supposant un compteur reparti de zéro →
  index rendu **relatif** à l'armement.

**Groupe 3 — UNE anomalie : exposition réelle au résidu asynchrone, corrigée par
quiescence.**
- **Z4-C** : **quatre** substitutions de store, **une seule** protégée ; le
  `_save().ignore()` en vol atterrait dans le store du scénario suivant → point de
  substitution **unique et protégé** `substituerStoreVide()`, plus protection du 4ᵉ site.

**Garde-fou à conserver :** dans un harnais où des singletons survivent d'un scénario à
l'autre, **toute assertion absolue sur un état de singleton est suspecte**. Elle doit être
soit **delta-relative**, soit **précédée d'une remise en état explicite**.

**⚠️ Décision d'arbitrage (utilisateur) — NE PAS ajouter d'API de remise à zéro.**
Aucune API publique de remise à zéro des compteurs cumulatifs ne doit être créée **dans le
seul but de faciliter les tests**, et **aucun chantier de production** ne doit être ouvert
sur ces compteurs **sans anomalie fonctionnelle démontrée**. La voie retenue reste donc
**exclusivement** la mesure par delta côté harnais.

### §19.7 — Protection des acquis — vérifiée

A26, R21, les 19 critères IA, les poids, les seuils, la descente de gradient, le TOP3, les
formules, la calibration, l'ELO, le critère R et sa fenêtre de 30 min, les historiques,
l'apprentissage, les règles PMU et les calculs de gains sont **intacts**. **Aucune ligne de
`lib/` n'a été modifiée** ; aucune assertion n'a été affaiblie, aucun test supprimé, aucun
skip ajouté, aucun résultat attendu modifié, aucun ordre imposé, aucune concurrence réduite.

### §19.8 — Limites déclarées

1. **Trois suites réussies ne valent pas garantie absolue d'absence de défaut intermittent.**
   Elles établissent la réussite sur **ces trois ordres précis**, à cette concurrence, sur
   cet état de code.
2. **Aucun entrelacement naturel n'a été reproduit** pour W7 et A6 : leur cause historique
   reste **PROBABLE** (§18.8), sans changement.
3. **Aucun comportement Android réel n'a été observé.** Tout est mesuré en **VM Dart de
   test**. Une compilation réussie et une suite verte **ne sont pas** une preuve de
   comportement Android ; les **validations Android restantes du §17.10 restent dues**.
4. **Trois séries intermédiaires ont échoué** et sont déclarées (§19.3). Elles ne sont pas
   comptabilisées.
5. **Le helper reste une protection expérimentale**, pas une garantie mathématique (§19.5).
6. **Rectification assumée :** le message du commit `4f81a41` attribue l'échec de S3 à
   A7-32-T1 ; la mesure dit **Z4-C** (§19.3). L'historique n'est pas réécrit ; la
   correction est documentaire.

### §19.8bis — Décisions d'arbitrage (utilisateur), consignées

| # | Décision | Effet |
|---|---|---|
| 1 | **Aucune API publique de remise à zéro** des compteurs cumulatifs créée **uniquement** pour faciliter les tests | harnais uniquement, mesure par **delta** |
| 2 | **Aucun chantier de production** ouvert sur ces compteurs **sans anomalie fonctionnelle démontrée** | pas de chantier ouvert |
| 3 | Maintien du test historique **COEX-2.1** ignoré, **sous réserve** que sa couverture fonctionnelle soit **effectivement assurée par les tests actifs** | `~1` maintenu, identifié séparément |

**Vérification de la réserve n° 3 — examinée, pas affirmée.**

`COEX-2.1` est ignoré dans `a26_coexistence_bareme_test.dart:204`, avec un motif de skip
explicite (l.244-247). Contenu **exact** de l'assertion historique (l.232-238), en deux
parties :

| Assertion d'origine | Statut après A26 | Couverture active |
|---|---|---|
| `typesParallele.contains('Couplé Placé')` **`isFalse`** — « le barème **parallèle** n'émet jamais Couplé Placé » | **vide par construction** : A26 a **supprimé** le barème parallèle. Le sujet de l'assertion **n'existe plus** | **impossible** — non pas non couverte, mais **sans objet** |
| `typesCascade.contains('Couplé Placé')` **`isTrue`** — « la cascade, elle, l'émet » | **propriété vivante** | **assurée** par `A26-CONV-2.1` (`a26_convergence_test.dart:190`), **actif** : balayage `s1 45→95 × s2 40→90`, exige `trouve.length == 3` (Couplé Placé + Gagnant+Placé + Simple Placé **atteignables**) et `nbNumeros` cohérent (2 pour Couplé, 1 pour Simple) |

Mesure : `flutter test test/a26_coexistence_bareme_test.dart test/a26_convergence_test.dart`
→ **`+21 ~1`, All tests passed, EXIT 0**. Le `~1` est **le seul** test ignoré de la cohorte.

**⇒ Réserve satisfaite, avec sa limite exacte :** la partie de l'assertion qui décrit
encore le code est **effectivement couverte par un test actif** ; l'autre partie est
**vacuous par suppression du barème parallèle**, et **aucun test actif ne peut la
remplacer** puisque l'objet testé a été retiré. Le maintien du `~1` n'est donc pas un
masquage : c'est la conservation d'une **preuve historique** dont une moitié n'a plus de
référent. Formulation antérieure (« couverture fonctionnelle active par ailleurs »)
sans preuve : remplacée par la mesure ci-dessus.

### §19.9 — Commit local de clôture

**Aucun push GitHub n'a été effectué** (interdit avant validation du rapport). Règle §14.3-3
respectée : le SHA est transmis dans le rapport, pas inscrit dans le fichier qu'il versionne.

| Élément | Valeur |
|---|---|
| Branche | **`main` uniquement** |
| `origin/main` | **`ae985fb`** — inchangé, mesuré par `git rev-parse origin/main` |
| Fichiers modifiés | **6**, tous dans `test/` : `v26_b5c_reset_ia_memory_test.dart`, `v29b_b5c_rdr05_verifications_test.dart`, `a7_33b2d1_diagnostic_preimport_test.dart`, `audit/poids_cycle_apprentissage_test.dart`, `a7_32_observabilite_persistance_test.dart`, `z4_reproduction_d2_suppression_test.dart` |
| Fichiers **de production** | **AUCUN** |
| Diff | `242 insertions, 14 suppressions` — **aucun bruit de formatage** |
| Chantier 63 | **NON COMMENCÉ** |
| Chantier 42 | **NON COMMENCÉ** |
| R21 / A26 | **NON ROUVERTS** |

### §19.10 — Rectifications documentaires postérieures au commit `4f81a41`

Demandées par l'arbitrage utilisateur. **Aucun fichier de test ni de production n'a été
touché.** Seul ce document a été modifié. **Les trois suites n'ont PAS été relancées** :
l'état de code testé est inchangé octet pour octet (`sha256sum -c` sur les **10** fichiers
du manifeste `/tmp/etat_v5.txt` → **10/10 `OK`** après rectification), donc les résultats
F1/F2/F3 restent valides **pour cet état**.

| # | Incohérence relevée | État antérieur | Rectification |
|---|---|---|---|
| **R-1** | « la mesure par delta concerne cinq anomalies sur six » | §19.6 l'affirmait, mais son propre tableau n'en listait que **trois** | **TROIS sur six** : V26-1, F2, A7-32-T1. Le §19.6 est restructuré en **trois groupes** (delta=3 · précondition explicite=2 · quiescence=1) |
| **R-2** | V26-1 : 12 tests vs delta | les deux étaient mentionnés sans séparation ; le « 2 » pouvait passer pour le résultat du test | tableau dédié : **12 tests = volumétrie** ; **delta du compteur = 0** dans les deux ordres (`avant=2→delta 0` à la graine, `avant=0→delta 0` en ordre normal) |
| **R-3** | 8 preuves du helper vs 32 de la cohorte | `+32` présenté comme incluant « 8 preuves » sans décomposition | décomposition mesurée : **4** (Z4) + **8** (preuves, mesurées seules `+8` en `00:06`) + **11** (W7) + **9** (A6) = **32**. Les 8 preuves sont un **sous-ensemble**, pas le total |
| **R-4** | Séries abandonnées : **deux** déclarées | §19.3 en déclarait deux, toutes deux attribuées à Z4-C | **TROIS** séries mesurées depuis les journaux : **A** (`run3_seed` `16:22`) = **A7-32-T1** ; **B** (`S3_seed77314429` `17:07`) = **Z4-C** ; **C** (`T2_seed20260612` `17:40`) = **Z4-C**. La série `§18` (`suite_run2_seed20260612` `10:21`, `+4336 -4`) est rappelée séparément : elle est déjà déclarée au §18.6-§18.7 |
| **R-5** | **Erreur d'attribution dans le commit** | le message de `4f81a41` attribue l'échec de **S3** à A7-32-T1 | **FAUX — mesuré** : `S3_seed77314429.log` échoue sur `z4_reproduction_d2_suppression_test.dart: Z4-C / D2`. A7-32-T1 est l'échec de `run3_seed.log`. **Historique non réécrit** ; correction portée ici et dans le rapport de sauvegarde |
| **R-6** | Réserve COEX-2.1 | « couverture active par ailleurs » — non prouvé | assertion **décomposée** : moitié 1 (`parallèle isFalse`) **vacuous** — le barème parallèle a été supprimé par A26, l'objet n'existe plus ; moitié 2 (`cascade isTrue` sur Couplé Placé) **couverte** par `A26-CONV-2.1` **actif** (`a26_convergence_test.dart:190`, exige les 3 types atteignables). Mesure `+21 ~1`, EXIT 0 |
| **R-7** | Décisions d'arbitrage non consignées | absentes du document | §19.8bis : **pas d'API de remise à zéro pour les tests**, **pas de chantier de production sans anomalie fonctionnelle démontrée**, **COEX-2.1 maintenu sous réserve vérifiée** |

**Incident de mesure, déclaré :** une première tentative de vérification A26 a affiché
`+7 ~1 -1`. **Ce `-1` n'était pas un échec de test** : ma commande citait
`a26_convergence_ia_test.dart`, fichier **inexistant** (le vrai nom est
`a26_convergence_test.dart`). Message exact : `Failed to load "...a26_convergence_ia_test.dart": Does not exist.`
Reproduction à l'appui. **La cohorte réelle est `+21 ~1`, EXIT 0.** Aucun défaut A26.

---

## §20 — CHANTIER 63 — COHÉRENCE GLOBALE DES SCORES IA

> **Nature : documentaire et technique.** Cette section consigne ce qui a été **mesuré**,
> **corrigé** et ce qui **reste ouvert**. Elle ne propose **aucune** formule, **aucun** poids,
> **aucun** seuil, **aucune** modification de règle métier. Aucun critère IA, seuil, gradient,
> ELO, TOP3, calibration ou mécanisme d'apprentissage n'a été touché.

### §20.1 — Point de départ, vérifié par commandes réelles

| Élément | Valeur mesurée |
|---|---|
| Commit de départ | `9dbc741cf7ed6850b7f442f219022dd477cd9234` |
| Branche | `main` uniquement (`git branch --show-current` → `main`) |
| HEAD local = `origin/main` | oui (`git rev-list --left-right --count` → `0 0`) |
| Fichiers suivis | 1 225 |
| Dart dans `lib/` | 170 |
| Dart dans `test/` | 308 |
| Feuille de route | 2 170 lignes |
| Suites complètes consécutives | 3 × `+4340 ~1`, EXIT 0 |
| Test ignoré historique | 1 (`COEX-2.1`, `a26_coexistence_bareme_test.dart`) |
| `flutter analyze` | 0 erreur, 0 avertissement, 61 infos |

### §20.2 — Les quatre défauts démontrés et corrigés

Chantier 63 a produit **quatre** démonstrations, aucune hypothèse. Chaque ligne est un test
exécutable ou une mesure reproductible, pas une opinion.

#### (1) Perte silencieuse de `arriveeDefinitive` — état tri-valué écrasé

`ZtCourse.arriveeDefinitive` est un `bool?` **tri-valué** : `true` = l'API affirme l'arrivée
définitive, `false` = elle la nie, `null` = elle **ne dit rien**. Mesure sur données réelles :
**8 courses sur 316** sont dans l'état `null`.

Trois sites reconstruisaient un `ZtCourse` à la main en énumérant les champs, et **oubliaient**
`arriveeDefinitive`. Le `null` (absence d'information) devenait alors indiscernable d'une
reconstruction volontaire. `ZtCourse.fromJson` / `toJson` n'avaient d'ailleurs **aucune** clé
pour ce champ : la persistance le perdait aussi.

| Site | Ligne (avant) | Nature |
|---|---|---|
| `_appliquerScoresIA` | `zone_turf_service.dart:2116` | reconstruction manuelle, 13 champs sur 16 |
| `courseTmp` | `zone_turf_service.dart:1644` | reconstruction manuelle |
| `reAnalyserCourse` | `data_refresh_service.dart:1204` | reconstruction manuelle, 11 champs sur 16 |
| `toJson` / `fromJson` | `zt_models.dart` | **clé absente** des deux côtés |

**Correction :** `ZtCourse.copyWith` avec un **geste explicite** de remise à `null`
(`clearArriveeDefinitive: true`), parce que `null` passé en argument signifie déjà
« ne pas modifier ». Les trois reconstructions deviennent `course.copyWith(...)`. `toJson`
n'écrit la clé **que si** la valeur est non nulle ; `fromJson` lit `as bool?`.

#### (2) Perte de l'identité de fournisseur — chaîne D-11 rompue

`ZtPartant.idFournisseur` porte l'`idCheval` PMU, de forme `'<nom>-<mère>-<père>'`
(**471/471** mesurés). `niveauIdentite` vaut `fournisseur`, `composite` ou `provisoire`.
Trois consommateurs en dépendent : `zone_turf_service.dart:1617` et `:3282` alimentent le
`ResolveurIdentite` et les associations d'entraîneurs ; `surveillance_elo_coordination.dart:346`
ne refuse un rapprochement ELO que si **les deux** identités sont non vides — **une identité
vidée rend donc cette garde inerte**, silencieusement.

Ni `ZtPartant.toJson`, ni `fromJson`, ni le `copyWith` préexistant ne transportaient ces deux
champs.

**Correction :** les deux champs sont ajoutés aux deux sens de la sérialisation et au
`copyWith` existant. **Aucune identité n'est inventée** : `fromJson` rend `''` sur une
sauvegarde ancienne qui ne portait pas la clé — c'est la valeur « non connue », jamais une
valeur fabriquée.

#### (3) `ZtReunion` sans `copyWith`

`ZtReunion` était reconstruit par énumération complète en quatre champs à plusieurs endroits,
dont `data_refresh_service.dart:1281`. Un champ ajouté demain serait perdu de la même façon.
`ZtReunion.copyWith` est créé ; le site mesuré l'utilise.

#### (4) Double évaluation de la cascade dans la liste des courses

`races_screen.dart` appelait **deux** portes publiques pour la **même** course au **même**
instant : `determinerConseilPublic(course)` (l.754) et `determinerTypePariPublic(course)`
(l.761). Chacune traverse `_recommandationUnique` → `cascadeRecommandation`, puis
`adaptateurLibelleConseil` et `_listeNumeros` rappellent `course.partantsParRangIA` — getter
qui **alloue et trie une copie** (`zt_models.dart:1376-1380`).

**Mesure :** **4** constructions de la liste triée par cellule, pour **2** appels de cascade.

`cascadeRecommandation` étant **pure et sans état** (`data_refresh_service.dart:163`), les deux
appels produisaient la **même** décision : ce n'était pas un défaut de résultat, c'était un
calcul redondant.

**Correction :** `IaPronosticEngine.decisionUnique()` calcule la liste **une fois** et rend la
recommandation ; `conseilDepuisDecision()` en dérive le libellé. **4 → 3** constructions.
`determinerConseilPublic` et `determinerTypePariPublic` sont **conservées telles quelles** :
ce sont les portes des tests A26, les supprimer serait une régression.

### §20.3 — Mesures avant / après, par fichier de test

| Fichier de test | Avant correction | Après correction |
|---|---|---|
| `z63_integrite_transmission_test.dart` | **7 réussis / 7 échoués** | **21 / 21** |
| `z63_recalculs_redondants_test.dart` | 4 / 4 (équivalence sur **880** cas exacts) | 4 / 4 |
| `z63_confiance_caracterisation_test.dart` | — (caractérisation, aucun correctif) | **18 / 18** |
| `z63_coherence_cote_cascade_test.dart` | — (verrou, aucun correctif) | **15 / 15** |

### §20.4 — Cartographie des consommateurs de la confiance

Mesurée par `grep -rn "\.confianceIA"` et `grep -rn "confianceGlobale"` sur `lib/`.

**`ZtCourse.confianceIA`** — formule **A** (`zt_models.dart:1397`) :

| Consommateur | Ligne | Usage |
|---|---|---|
| `home_screen` | 644, 1446, 1533, 1753 | affichage (badge, score) |
| `programme_screen` | 866 | affichage (badge) |
| `races_screen` | 678 | affichage (badge) |
| `widget_service` | 139 | **widget Android** |
| `data_refresh_service` | 153, 1225, 1502 | **enregistrement des pronostics** |
| `ia_memory_service` | 6989, 7003 | **apprentissage** (`precisionIA`, `confiancePredite`) |

**`PronosticIA.confianceGlobale`** — formule **B** (`ia_pronostic_engine.dart:826-856`) :

| Consommateur | Ligne | Usage |
|---|---|---|
| `course_detail_screen` | 465, 475 | affichage (indicateur, texte) |
| `paris_detail_screen` | 1768 | affichage (`% confiance`) |

**Conclusion mesurée, et elle est décisive :**

1. `confianceGlobale` n'a que **deux** consommateurs, tous deux d'**affichage**. Sa valeur
   n'est **jamais** persistée, ni apprise, ni transmise à la cascade.
2. `confianceIA` est **persistée** (`IaPronostic.confiancePredite`,
   `ia_memory_service.dart:7003`) et **entre dans l'apprentissage** :
   `poidsIndices.calculerPrecision()` (`ia_memory_models.dart:468`) en fait un terme pondéré
   à **0,35**, et `Δ2(confiance)` (`ia_memory_service.dart:6746`) repose sur un seuil fixe
   de **65** appliqué à `confiancePredite`.
3. **Modifier `ZtCourse.confianceIA` aurait donc une conséquence d'apprentissage ; modifier
   `confianceGlobale` n'en aurait aucune.** Ce sont deux grandeurs de nature différente, et
   c'est la raison, mesurée, pour laquelle elles ne peuvent pas être déclarées
   interchangeables.

### §20.5 — Divergence des deux formules de confiance : mesurée, NON corrigée

**Arbitrage utilisateur :** ne modifier aucune des deux formules ; le choix mathématique est
reporté au chantier 56.

Le test `z63_confiance_caracterisation_test.dart` prouve d'abord que ses **deux transcriptions
sont fidèles à la production** (Z63-H1 sur 18 situations + 77 combinaisons ; Z63-H2 sur les
mêmes 18 situations + 35 combinaisons), puis mesure. **Ce qui suit est donc une mesure, pas
une relecture de code.**

Tableau complet des 15 situations (scores du rang 1 au dernier) :

| Situation | Scores | Formule A (`confianceIA`) | Formule B (`confianceGlobale`) | Écart B−A |
|---|---|---|---|---|
| aucun partant | — | **0,00** | **40,00** | **+40,00** |
| un seul partant | 72 | 72,00 | 63,49 | −8,51 |
| deux partants | 84 / 61 | 75,31 | 63,49 | −11,82 |
| trois partants | 84 / 70 / 66 | 72,12 | 63,49 | −8,63 |
| quatre partants | 84 / 70 / 66 / 62 | 72,12 | 44,44 | −27,68 |
| six partants | 88 / 71 / 69 / 55 / 48 / 30 | 74,54 | 44,44 | −30,10 |
| scores tous nuls | 0 / 0 / 0 / 0 | **0,00** | **44,44** | **+44,44** |
| scores homogènes | 62 / 61 / 61 / 60 / 60 / 59 | 60,79 | 44,44 | −16,35 |
| scores très homogènes | 50 / 50 / 50 / 50 | 56,50 | 44,44 | −12,06 |
| scores dispersés | 95 / 40 / 30 / 20 / 10 / 5 | 86,75 | 44,44 | −42,31 |
| scores très dispersés | 98 / 20 / 15 / 10 | 85,49 | 44,44 | −41,04 |
| favori dominant | 92 / 55 / 50 / 45 | 82,30 | 44,44 | −37,85 |
| niveaux proches | 80 / 78 / 77 / 76 | 67,00 | 44,44 | −22,56 |
| borne haute | 100 ×4 | 73,00 | 44,44 | −28,56 |
| borne basse | 1 ×4 | 40,33 | 44,44 | +4,11 |

Effet de la calibration (scores 80/60/58/55) :

| Calibration | A | B | Écart |
|---|---|---|---|
| 10,0 (facteur 0,85) | 61,956 | 40,000 | −21,956 |
| 50,0 (neutre) | 72,890 | 44,444 | −28,446 |
| 90,0 (facteur 1,10) | 80,179 | 48,888 | −31,291 |

**Trois causes se cumulent, chacune isolée par un test :**

1. **Le `facteurVariance` n'existe que dans B**, et seulement à partir de **4 partants**.
   Z63-H3.3 le prouve : à 2 et 3 partants, A et B sont **numériquement identiques**. Z63-H3.4
   prouve qu'à 4 partants et plus, l'écart apparaît — donc il est intégralement attribuable à
   ce facteur, puisque le reste du barème est commun.
2. **La garde sur score nul n'existe que dans A** (`score1 > 0 ? confiance : 0.0`).
   Z63-H3.7 : favori à 0 ⇒ A rend 0,00, B rend ≥ 40,00.
3. **Le cas « aucun partant » est traité à l'opposé** : A rend 0,0 ; B rend 40,0 (sa valeur
   d'amorçage, `double confiance = 40.0;`, que la branche `if (sorted.isNotEmpty)` ne
   corrige jamais).

La **calibration** ne crée pas de divergence : elle est le dernier facteur des deux formules,
avec le même bornage `[0,85 ; 1,10]`. Elle **met à l'échelle** un écart déjà présent
(Z63-H3.8).

**Point supplémentaire, mesuré et non hypothétique :** les deux grandeurs de production ne
lisent pas les mêmes scores. La formule A lit les `scoreIA` **portés par `course.partants`** ;
la formule B lit ceux **recalculés** par `analyserCourse`. `a26_convergence_test.dart:110-125`
documentait déjà ce fait. La comparaison des deux grandeurs de production
(`course.confianceIA` contre `genererPronostic(...).confianceGlobale`) mêle donc **deux causes
cumulées** : formule et référentiel. C'est pourquoi Z63-H3 isole la formule en imposant les
mêmes entrées, et Z63-I1 mesure la divergence de bout en bout.

**Z63-I2 est un verrou documentaire, pas un test de formule** : il échoue si la confiance
persistée/apprise cesse un jour de provenir de `ZtCourse`. Il matérialise l'arbitrage.

**Non interchangeable — trois grandeurs distinctes, jamais substituables :**

| Grandeur | Nature | Consommateur |
|---|---|---|
| `scoreIA` du 1er au rang IA | score **individuel** d'un cheval | `scoreConf` de la cascade |
| `ZtCourse.confianceIA` | niveau **global de course**, composé | persistance, apprentissage, widget |
| `PronosticIA.confianceGlobale` | niveau **global de course**, autre formule | affichage détail |

### §20.6 — Cote du favori : arbitrage et preuve qu'il est respecté

**Arbitrage utilisateur :** conserver la cote du cheval classé premier **par notre IA**. Le
score et la cote doivent concerner **le même cheval**. Ne jamais substituer la cote du favori
PMU.

`z63_coherence_cote_cascade_test.dart` le prouve de deux façons.

**Preuve de conséquence (Z63-J1.2) :** sur une course où le 1er au rang IA (score 91, cote 17,5)
n'est **pas** le favori de cote (N°2, cote 2,1), deux assemblages sont comparés : celui des
consommateurs, et un assemblage volontairement fautif qui passerait la cote du favori PMU.
**La décision change.** La substitution interdite par l'arbitrage aurait donc un effet réel —
elle n'est pas théorique.

**Preuve sur les neuf sites de production (Z63-J4) :**

| Site | Ligne | `coteTop` | Lectures `coteDecimale` | Récepteur score | Récepteur cote |
|---|---|---|---|---|---|
| `best_bet_screen` | 625 | `cote` | 1 | `top` | `top` |
| `conseils_screen` | 303 | `sorted.first.coteDecimale` | 1 | `sorted.first` | `sorted.first` |
| `alert_service` | 3064 | `sorted.first.coteDecimale` | 1 | `sorted.first` | `sorted.first` |
| `widget_service` | 116 | `cote` | 1 | `top` | `top` |
| `data_refresh_service` (isolate) | 168 | `coteTop` | 1 | `partantsClasses.first` | `partantsClasses.first` |
| `data_refresh_service` (repli) | 1515 | `coteTop` | 1 | `partantsClasses.first` | `partantsClasses.first` |
| `ia_memory_service` | 6948 | `coteTop` | 1 | `partantsClasses.first` | `partantsClasses.first` |
| `premium_utils` | 54 | `sorted.first.coteDecimale` | 1 | `sorted.first` | `sorted.first` |
| `bet_bottom_sheet` | 546 | `sorted.first.coteDecimale` | 1 | `sorted.first` | `sorted.first` |

**Aucune substitution, aucune lecture double, aucun récepteur divergent.** Les deux classements
coexistent sans se remplacer : `pronosticPMU` (cote croissante) reste disponible, il n'alimente
pas la cascade.

**Deux défauts de mesure commis puis corrigés dans ce verrou**, consignés parce qu'ils sont
instructifs :

1. La 1re version exigeait `coteDecimale` **dans le texte de l'argument**. Or cinq sites passent
   une **variable locale** (`cote`, `coteTop`) affectée plus haut — style licite et plus
   lisible. Le verrou produisait **cinq faux positifs** : il ne signalait pas un défaut de
   production, il signalait sa propre incapacité à suivre une affectation.
2. La 2e version prenait la **dernière** affectation du **fichier** : sur `best_bet_screen`
   elle tombait sur une homonyme d'une **autre fonction** et accusait à tort un mélange de
   partants (`top` contre `p`). Résoudre **à la portée lexicale** — l'affectation la plus
   proche précédant l'appel — est la seule lecture fidèle.

### §20.7 — Couverture déjà existante, non dupliquée

Pour ne pas ajouter de doublon, la couverture a été vérifiée **avant** d'écrire :

| Besoin de l'arbitrage | Déjà couvert par | Mesure |
|---|---|---|
| Les sites transmettent les six arguments | `b1_a02_garde_structurel_consommateurs_test.dart` G1/G2/G3 | **14 tests verts** (avec `b1_a02_coherence_consommateurs_test.dart` T1..T8) |
| Cote absente ⇒ pas de décision fabriquée | `b1_a02_coherence` T3 / T7 / T8 | idem |

`z63_coherence_cote_cascade_test.dart` couvre donc la **cohérence de valeur** (score et cote sur
le même cheval), qui est un autre sujet que la **présence** des arguments.

### §20.8 — Ce que le chantier 63 n'a pas fait, et pourquoi

| Sujet de la consigne | État | Raison |
|---|---|---|
| Choix d'une formule de confiance unique | **REPORTÉ au chantier 56** | Arbitrage utilisateur du présent chantier : pas de validation mathématique disponible |
| Modification de `ZtCourse.confianceIA` / `confianceGlobale` | **AUCUNE** | Interdit sans décision métier |
| Substitution de la cote PMU | **AUCUNE** | Interdit par l'arbitrage |
| Tests de fraîcheur / invalidation de cache | **NON TRAITÉ à ce stade** | Sujet distinct, non couvert par les présents tests |
| Situations §12 de la consigne | **PARTIELLEMENT** (aucun partant, scores nuls, cote absente, cote évolutive, premier changeant) | Les autres exigent des services à état global |
| Validation Android réelle | **AUCUNE** | Aucun appareil. Aucune prétention à ce sujet |
| Chantier 42 / chantier 56 | **NON COMMENCÉS** | Interdit |

### §20.9 — Réserve mathématique inscrite au chantier 56

Conformément à l'arbitrage, une réserve est inscrite **au chantier 56**, sans être déclarée
corrigée :

> **RÉSERVE MATHÉMATIQUE R-M1 (chantier 56)** — *Divergence entre `ZtCourse.confianceIA` et
> `PronosticIA.confianceGlobale` : choix et validation d'une formule de confiance cohérente lors
> de l'étude mathématique indépendante ChatGPT / Genspark.*
>
> **Statut : DIAGNOSTIQUÉE ET DOCUMENTÉE (chantier 63) — NON CORRIGÉE.**
>
> Preuves conservées : `test/z63_confiance_caracterisation_test.dart` (18 tests), tableau des
> 15 situations et des 3 calibrations au §20.5, cartographie des consommateurs au §20.4,
> `test/z63_coherence_cote_cascade_test.dart` (15 tests) pour la grandeur voisine `scoreConf`.
>
> Ce qui devra être tranché au chantier 56, et que le chantier 63 n'a **pas** tranché :
> le `facteurVariance` doit-il exister, et à partir de quelle cardinalité ; une course sans
> partant classé doit-elle valoir 0 ou 40 ; un favori à score nul doit-il rendre 0 ; les deux
> formules doivent-elles lire le même référentiel de scores (`course.partants` ou
> `analyserCourse`).
>
> **Aucune formule n'a été modifiée. Aucun historique n'a été recalculé.**

### §20.10 — Protocole de stabilité : trois suites complètes sur le MÊME état de code

Exécutées **détachées**, concurrence par défaut (**4**, `nproc = 4`), chacune avec son journal à
la racine du dépôt (`.log`, couverts par `.gitignore` l.19, jamais versionnés).

| Suite | Commande | Résultat | `EXITCODE` | Durée |
|---|---|---|---|---|
| **A** — ordre normal | `flutter test` | `+4398 ~1: All tests passed!` | **0** | ~12 min |
| **B** — graine `20260612` | `flutter test --test-randomize-ordering-seed=20260612` | `+4398 ~1: All tests passed!` | **0** | ~12 min |
| **C** — graine `77314429` | `flutter test --test-randomize-ordering-seed=77314429` | `+4398 ~1: All tests passed!` | **0** | ~13 min |

**Contrôle de cohérence du décompte, fait avant d'être cru :**

| Élément | Valeur |
|---|---|
| Suites du chantier 62 (point de départ) | `+4340 ~1` |
| `z63_integrite_transmission_test.dart` | +21 |
| `z63_recalculs_redondants_test.dart` | +4 |
| `z63_confiance_caracterisation_test.dart` | +18 |
| `z63_coherence_cote_cascade_test.dart` | +15 |
| **Total attendu** | 4340 + 58 = **4398** |
| **Total mesuré, trois fois** | **4398** |

**Zéro échec, zéro blocage, zéro nouveau test ignoré** (le seul `~1` est `COEX-2.1`, ignoré
depuis le chantier 41 et déclaré au §19.6).

**Instabilité des suites précédentes : aucune reproduction.** Les trois anomalies de harnais
corrigées au chantier 62 (V26-1, V29-F, Z4-C, F2, A7-32-T1, B2d1-5) restent vertes dans les
**deux** ordres aléatoires — c'est précisément ce que le protocole de stabilité doit vérifier.

### §20.11 — État des commits du chantier 63

| Commit | Objet | Contenu |
|---|---|---|
| `ec9cad3` | Intégrité de transmission | `copyWith` (`ZtCourse`, `ZtReunion`), `ZtPartant.copyWith` complété, JSON symétrique, 3 sites de reconstruction corrigés, `z63_integrite_transmission_test.dart` (**21 tests**) |
| `1fadfbe` | Recalcul redondant | `decisionUnique` / `conseilDepuisDecision`, `races_screen` 4→3 constructions, `z63_recalculs_redondants_test.dart` (**4 tests**) |

Commits suivants (caractérisation de confiance, cohérence de cote, présente section) :
voir `git log --oneline` sur `main`. **Rien n'a été poussé avant validation du rapport final.**

---

## §21 — CHANTIER 63 (suite) — MESURES DE FRAÎCHEUR, CONCURRENCE, PERSISTANCE, PURETÉ

### §21.1 — Ce qui a été mesuré, et non lu

Quatre fichiers de test **exécutables** ajoutés, **28 tests**, tous sur les **chemins de
production réels** (`ZoneTurfService.chargerProgramme` + `MockClient` injecté selon le patron
déjà validé `v10_a6s` / `v31b`). Aucune ligne de `lib/` modifiée dans ce lot.

| Fichier | Tests | Groupes |
|---|---|---|
| `z63_fraicheur_cache_test.dart` | 14 | K (6), L (2), M (4), N (2) |
| `z63_ordre_publication_test.dart` | 5 | O |
| `z63_situations_persistance_test.dart` | 4 | P |
| `z63_purete_cascade_test.dart` | 5 | Q |
| **Total** | **28** | — |

### §21.2 — Fraîcheur du cache : mesures chiffrées

La cote entre **prouvablement** dans le score (`_scoreCote`, poids `cote`). Elle sert donc de
levier de mesure. Toutes les valeurs ci-dessous sont **imprimées par les tests**, pas estimées.

| Mesure | Résultat |
|---|---|
| K.1 — 2ᵉ appel dans le TTL | **0 requête**, scores **identiques** |
| K.2 — cote modifiée à la source pendant le TTL | cache sert `cote=5.0` alors que la source publie `1.2` ; **score d'avant servi** |
| K.3 — **source identique**, cache vs `forceRefresh` | scores **STRICTEMENT identiques** → **l'écart de K.2 vient de la DONNÉE, pas de la formule** |
| K.3 — source modifiée, `forceRefresh` | `{1: 68.84, 2: 45.58, 3: 38.22, 4: 26.17}` ≠ `{1: 67.92, 2: 55.17, 3: 44.18, 4: 26.17}` |
| K.4 — classement IA et TOP3 | cache `[4,3,2]` → forcé `[3,2,1]` : **le TOP3 change** |
| K.5 — apparition d'un non-partant | cache `4` partants `[1,2,3,4]` → forcé `3` partants `[1,2,4]` |
| K.6 — deux dates distinctes | aucune contamination (cache indexé par `dateStr`) |

**Origine du couplage entre chevaux, mesurée et non supposée** : le n°2 garde sa cote mais son
score bouge — ce n'est **pas** un défaut. `_normaliserScores` normalise sur le **min/max de la
course** ; quand la cote du n°1 passe de 5.0 à 1.2, les bornes se déplacent. Couplage
structurel et voulu. **Aucune formule touchée.**

**Conséquence à retenir** : dans le TTL de 15 min, un score servi par le cache ne correspond
pas nécessairement à l'état courant de la source, et le **TOP3** — entrée de
`cascadeRecommandation` (`scoreConf`, `score2nd`, `score3`, `score4`) — peut différer du
podium courant. Ce n'est **pas** corrigé : le TTL est un mécanisme validé, `forceRefresh`
fonctionne, et §7/§12 interdisent d'imposer une durée ou un recalcul systématique.

### §21.3 — Critère R et transmission inter-isolate (§5 de l'arbitrage)

Vérification **fonctionnelle**, pas déduction depuis l'absence de mémoire partagée.

| Test | Mesure |
|---|---|
| M.1 — sans transmission | `scoreMouvementCote` = **50.0** pour les 4 partants (neutre) |
| M.1 — avec transmission (`variationPct = -50`) | n°1 = **90.0** (barème), n°2 = 50.0 |
| M.2 — clé producteur vs clé moteur | `R1C1_02122026` == `R1C1_02122026` sur un programme **réellement parsé** |
| M.3 — écriture sous clé producteur, lecture moteur | `scoreCritereR(...)` = **75.0** pour `-30 %` |
| M.4 — numéro absent de la map | `null` (aucun mouvement inventé) |

**Conclusion mesurée** : la chaîne écriture → transmission → restauration → lecture est
**opérante**. L'information nécessaire au calcul **n'est pas perdue** sur ce chemin. Aucune
correction de transmission n'est justifiée — et donc aucune n'est appliquée.

### §21.4 — Ordre de publication et concurrence (§7 de l'arbitrage)

| Test | Mesure |
|---|---|
| O.1 — A en vol sur état ancien, B tardif en `forceRefresh` | B émet **0 requête**, reçoit le résultat de A ; `identical(rA, rB) == true` |
| O.2 — cache après le vol | un seul état, jamais deux ; `forceRefresh` ultérieur rapporte bien l'état courant |
| O.3 — reset **postérieur** | purge effective : l'appel ordinaire repart au réseau |
| O.4 — 4 appels simultanés | **1 émission**, **3 mutualisations**, états cohérents |
| O.5 — échec sur `/participants` | 0 partant, issue `incomplet` — aucun succès simulé |

**Le scénario « A finit après B et écrase B » n'existe pas** : il n'y a **qu'un** résultat,
produit une fois, partagé. C'est la mutualisation qui l'empêche. Le point 4 du §7 (mélange
d'états pendant une analyse) est **réfuté** sur ce chemin.

**Trois constats consignés, non corrigés, faute de dysfonctionnement démontré :**

1. **Fenêtre de mutualisation** : pendant la durée d'un vol, un appelant ayant demandé la
   fraîcheur reçoit un état lu **avant** sa demande. La prémisse écrite dans le code
   (« une seconde requête ne donnerait pas une donnée plus fraîche ») suppose que la source n'a
   pas changé pendant le vol ; O.1 montre un cas où elle a changé. Corriger exigerait de
   supprimer la mutualisation pour `forceRefresh` (multiplierait les requêtes — §12) ou de
   détecter un changement de source sans requête (impossible). **Bornée par un aller-retour
   réseau, elle ne survit pas à la fin du vol.** Mesuré en **T.1** (deux `forceRefresh`
   séquentiels rapportent chacun l'état courant : `5.0 → 3.0 → 2.2`) et **T.3** (un
   `forceRefresh` postérieur émet ses propres requêtes, donc ne réutilise pas le vol terminé).
2. **`_chargementsEnVol` n'est pas purgée par `viderCachePourResetComplet()`** — contrairement
   à `_cache`, `_cacheTime`, `_cacheDrapeauDefinitif`, `_enVolDrapeauDefinitif`,
   `_cachePerfDetail`, `_cachePerfDetailTime`. Un appelant entrant après un reset mais avant la
   résolution du vol serait encore mutualisé sur le chargement d'avant le reset.
3. **L'écriture du cache n'est pas gardée par `_generationReset`** : le témoin est capturé
   l.291 et n'est consommé que par `_capturerArriveesOfficielles` (l.705), jamais par les deux
   lignes d'écriture. **O.3 et U.1 le mesurent** : un chargement en vol pendant le reset réécrit
   bien le cache (0 requête au chargement suivant).

   ⚠️ **CORRECTION D'UNE AFFIRMATION FAUSSE DE CE DOCUMENT.** J'avais écrit ici que « l'état
   réécrit est **postérieur** au reset, jamais antérieur ». **U.1 le réfute par la mesure** : la
   valeur réécrite est **5.0**, c'est-à-dire celle **lue au moment de la requête**, capturée
   avant la suspension donc **avant** le reset. L'état écrit est donc **contemporain de
   l'instant de LECTURE**, et peut être **antérieur** au reset.

   Ce n'est pas pour autant un défaut de production, et voici sur quoi repose ce jugement —
   uniquement des faits mesurés ou vérifiables :
   - la valeur écrite provient d'une **lecture réseau réelle**, pas d'une restauration du cache
     d'avant le reset : rien n'est « ressuscité », la requête avait simplement déjà lu ;
   - `zone_turf_service.dart` **n'écrit rien sur disque** (0 occurrence de `SharedPreferences`
     dans ce fichier) : le reset, lui, purge bien le disque, et **aucune donnée utilisateur
     n'est concernée** par ce cache — il ne contient que des données publiques PMU ;
   - la fenêtre d'exposition est **bornée par un aller-retour réseau** ;
   - un reset **postérieur** à cette écriture purge normalement (**U.1**, second reset :
     3 requêtes émises, cote `1.8` — l'invalidation fonctionne).

### §21.5 — Persistance et redémarrage (§8 de l'arbitrage)

| Test | Mesure |
|---|---|
| P.1 | `score_ia` et `rang` **survivent** au cycle JSON ; `isQuarte`, `arriveeDefinitive`, `idFournisseur`, `niveauIdentite` aussi |
| P.2 | **52 clés** persistées, **aucune** ne porte l'état des paramètres IA (les 10 marqueurs testés sont absents) |
| P.3 | **résultat NÉGATIF conservé** : sur des scores bien séparés (81.5/62.9/55.1/40.6), **aucun** des 5 profils n'inverse le classement |
| P.4 | sur une fixture à **critères opposés**, `cote=0.40, forme=0.02` **inverse** le classement : `[2,4,3,1]` → `[2,4,1,3]` |

**Attention à une homonymie** : la clé `poids` existe dans la charge persistée, mais c'est le
**poids porté du cheval** (`ZtPartant.poids`, kg), **pas** un paramètre d'analyse. Le test
l'exclut explicitement — la confondre aurait produit une fausse conclusion.

**Limite consignée** : un résultat persisté est **cohérent avec l'état où il a été produit**,
mais **indiscernable** d'un résultat courant après restauration. La condition d'inversion est
mesurée (critères opposés). **Non corrigé** : corriger exigerait une évolution de format de la
persistance (marqueur de génération), touchant un mécanisme validé borné à 8 h
(`_cacheLocalDuree`), sans dysfonctionnement démontré. **À arbitrer.**

### §21.6 — Pureté de `cascadeRecommandation` (§3 de l'arbitrage)

Vérifiée **par mesure**, pas par affirmation. **Aucune règle interne modifiée.**

| Test | Mesure |
|---|---|
| Q.1 | Paramètres = exactement `course:ZtCourse`, `seuils:SeuilsConfianceAdaptatifs`, `scoreConf:double`, `score2nd:double?`, `score3:double?`, `score4:double?`, `coteTop:double` — **tous `required`**, **aucune valeur par défaut** |
| Q.2 | **0 impureté** détectée sur 18 motifs (horloge, `.instance`, aléa, disque, réseau, `prefs`, `Firestore`, `setState`, `notifyListeners`, `print`, `Timer`…) |
| Q.3 | Dépendances de calcul recensées : **`_cascadeBrut` uniquement** (+ constructeur `RecommandationPari`, exclu du calcul). `_cascadeBrut` → impureté : **aucune** |
| Q.4 | Verdict identique malgré perturbation d'état global entre les deux appels |
| Q.5 | Argument `course` **intact** : scores, rangs, cotes, nombre de partants, `isQuarte` |

**Distinction demandée, désormais établie :** les **paramètres** sont les 7 ci-dessus ; la
**dépendance** est `_cascadeBrut` (pure) ; il n'existe **aucune lecture d'état évolutif**. C'est
ce qui autorise à traiter la cascade comme fonction pure dans tout comparatif
cache↔recalcul — et ce que Q.2/Q.3 garantissent désormais de façon permanente.

### §21.7 — Conservation des cinq champs (§3 de l'arbitrage) — sans duplication

Les preuves existaient déjà dans `z63_integrite_transmission_test.dart` (**21 tests**). Elles
sont **identifiées**, pas redupliquées :

| Champ | Preuve JSON | Preuve reconstruction |
|---|---|---|
| `isQuarte` | l.112, 128, 162, 267 (+ A5 : 8 combinaisons) | l.267, 268 |
| `isClassiqueSansMultiple` | l.113, 129, 163, 268 (+ A5) | l.267, 268 |
| `arriveeDefinitive` | l.114, 133, 166, 229-246, 390-403 (A6 : historique ⇒ `null`, jamais `false`) | E1–E7 |
| `idFournisseur` | l.98, 207, 310, 326 (B2/B3 : historique ⇒ `''`) | E1–E7 |
| `niveauIdentite` | l.99, 208, 314, 329 (B2/B3) | E1–E7 |

**Distinction exigée, désormais explicite :** les pertes par **reconstruction manuelle** (4
sites énumérant 13 champs sur 16) sont couvertes par les groupes **E** et par K/P de ce lot ;
les pertes par **sérialisation JSON** sont couvertes par les groupes **A/B/C**. Ce sont **deux
mécanismes distincts**, corrigés au même commit `ec9cad3` mais prouvés séparément.

### §21.8 — R-M1 : dépendances documentées (§9 de l'arbitrage) — aucune modification

**Formule A** = `ZtCourse.confianceIA` (`zt_models.dart` l.1397).
**Formule B** = bloc `confiance` de `IaPronosticEngine.genererPronostic` (l.826-856), exposé
comme `PronosticIA.confianceGlobale`.

| Élément | Rôle | Référence |
|---|---|---|
| `precisionIA` (poids **0.35**) | la confiance entre dans l'apprentissage par ce poids | `ia_memory_models.dart:468` |
| `Δ2(confiance)`, seuil **65** | condition de mise à jour de la mémoire | `ia_memory_service.dart:6746` |
| `IaPronostic.confiancePredite` | **A seule** est persistée | `ia_memory_service.dart:7003` |
| `confianceGlobale` | **B seule**, 2 consommateurs d'affichage | `course_detail_screen.dart:465,475` ; `paris_detail_screen.dart:1768` |

**Asymétrie mesurée** : A est **persistée et apprise**, B est **affichée seulement**. Les deux
ne sont donc pas interchangeables **par nature**. **Aucune des deux formules n'a été modifiée**
dans le chantier 63. Réserve **R-M1 maintenue au chantier 56**.

### §21.9 — Ce qui reste ouvert, et ce qui ne l'est pas

**Réalisé et mesuré** : intégrité de transmission, recalculs redondants, caractérisation de la
divergence de confiance, cohérence de cote, **fraîcheur du cache**, **critère R inter-isolate**,
**ordre de publication**, **persistance/redémarrage**, **pureté de la cascade**,
**articulation cache 15 min / suivi 3 min**, **`forceRefresh` sous mutualisation**,
**`_chargementsEnVol` et reset** (§21.11).

**Consigné, non corrigé — avec, pour chacun, la qualification exacte et la décision** :

1. **Fenêtre de mutualisation sous `forceRefresh`** (§21.4-1, §21.11.4) — **T.1**, **T.2**,
   **T.3**. Bornée par un aller-retour, ne survit pas au vol. **Décision : conserver et
   documenter.** Corriger augmenterait la fréquence réseau (§2 l'interdit) ou supposerait une
   détection impossible.
2. **`_chargementsEnVol` non purgée au reset** (§21.4-2, §21.11.5) — **U.2**, **U.3**. Effet
   observé : **une requête économisée** ; aucune donnée antérieure au reset n'est servie.
   **Décision : ne pas purger** — purger créerait un risque d'incohérence d'issue pour corriger
   un effet inexistant.
3. **L'écriture du cache n'est pas gardée par `_generationReset`** (§21.4-3, **U.1**) —
   **CORRECTION D'UNE AFFIRMATION ANTÉRIEURE** : l'état réécrit peut être **antérieur** au
   reset (mesuré `5.0`, valeur lue avant la suspension). **Décision : ne pas corriger** — la
   valeur vient d'une lecture réseau réelle, `ZoneTurfService` n'écrit rien sur disque, et le
   cache ne porte que des données publiques PMU.
4. **Absence de marqueur d'état des paramètres dans la persistance** (§21.5, **P.2**) —
   **Décision : documenter seulement.** Le §5 interdit de modifier le format persisté ; l'intérêt
   de ce marqueur (traçabilité, comparaisons mathématiques) est **inscrit aux travaux
   préparatoires du chantier 56**, sans imposer dès maintenant une modification du stockage.
   **Aucun recalcul rétroactif.**
5. **Une ancienne recommandation peut subsister après publication d'un état nouveau**
   (§21.11.3, **S.1**) — fait mesuré, non qualifié d'anomalie : le pronostic est un
   enregistrement daté, le §5 interdit le recalcul rétroactif, et un chemin d'actualisation
   explicite existe (**S.2**). **Décision : aucun code modifié** ; la question « quand
   recalculer » est **métier**, hors périmètre technique du chantier 63.

**Hors périmètre, non engagé** : R-M1 et les deux formules de confiance → **chantier 56** ;
inventaire des données PMU (document séparé) ; **validation Android réelle** (aucun test
d'exécution sur appareil n'a été réalisé — une compilation ne la prouve pas).

### §21.10 — État de clôture

Chantier 63 : **RÉALISÉ** sur son périmètre mesurable. Le socle technique, les mesures de
fraîcheur, de concurrence, de persistance, de pureté et d'**articulation cache / suivi de cotes**
sont **faits et mesurés**. Les cinq points consignés au §21.9 sont **chacun qualifié et tranché**
(conserver / documenter / ne pas corriger), avec la justification mesurée. Refonte
architecturale : **non engagée, non nécessaire**.

**Suites de stabilité — protocole à trois suites, RÉEXÉCUTÉ sur l'état final**
(code mesuré = `3759569`, arbre de travail propre ; ce commit ajoute
`test/z63_articulation_cotes_test.dart`, **+13 tests**, et met à jour ce document) :

| Suite | Commande | Résultat | Log sur disque | Durée mesurée |
|---|---|---|---|---|
| **A** — ordre normal | `flutter test` | **+4439 ~1, EXITCODE=0** | `verif_A.log` | **12:43** |
| **B** — seed 20260612 | `flutter test --test-randomize-ordering-seed=20260612` | **+4439 ~1, EXITCODE=0** | `verif_B.log` | **12:44** |
| **C** — seed 77314429 | `flutter test --test-randomize-ordering-seed=77314429` | **+4439 ~1, EXITCODE=0** | `suite_C2.log` | **12:35** |

Les trois durées et les trois codes de sortie ci-dessus sont **relus dans les logs eux-mêmes**
(`grep -aoE "[0-9]+:[0-9]+ \+[0-9]+ ~[0-9]+: All tests passed" <log> | tail -1` et
`grep -aoE "EXITCODE=[0-9]+" <log> | tail -1`), pas recopiés de mémoire. `grep -acE
"Some tests failed|\[E\]"` renvoie **0** sur les trois fichiers : **aucun échec, aucun blocage**.

**Protocole à trois suites : ACHEVÉ sur l'état final.** Trois ordres d'exécution distincts
(naturel, seed 20260612, seed 77314429) donnent **le même total (+4439), le même unique test
ignoré (~1) et le même code de sortie (0)**. Aucune dépendance à l'ordre d'exécution.

**Incident d'exécution consigné (transparence).** Une première passe de A et B avait été lancée
et avait conclu vert ; ses logs (`suite_A2.log`, `suite_B2.log`) ont **disparu du disque du
sandbox** avant que je puisse les présenter. Comme je ne peux pas produire une mesure dont je ne
peux plus montrer la preuve, ces deux suites ont été **réexécutées** et ce sont **exclusivement**
`verif_A.log`, `verif_B.log` et `suite_C2.log` — tous trois présents et inspectables — qui
attestent les valeurs du tableau. Une tentative de C antérieure (`12:02`) avait été **interrompue
avant démarrage** (aucun log créé, aucun processus `flutter`) : sa durée **n'est pas une mesure**
et ne figure plus dans ce document ; la valeur retenue pour C est celle de `suite_C2.log`, obtenue
avec un chemin de log **absolu** (un chemin relatif avait déjà produit un log absent).

**Portée exacte de la mesure.** Ces trois suites ont été exécutées sur `3759569`. Les deux commits
postérieurs — `41f3794` et `da77dee` — ne modifient **que** `docs/FEUILLE_DE_ROUTE_GENERALE.md`
(`git show --stat` : 1 fichier chacun ; `git diff --stat 3759569..HEAD -- lib test` → **vide**).
La mesure est donc valable pour l'arbre de code actuel : le code testé et le code à clôturer sont
**identiques**, seul le compte rendu a changé.

Historique des protocoles : l'état précédent (`8c98293`, 4 426 tests) avait déjà passé les trois
suites ; le nouvel état (4 439 tests) les repasse intégralement, sans réutilisation du résultat
antérieur — le §8 de l'arbitrage l'exige, un état de code différent étant un objet différent.

Compte, **attribué correctement** (rectification du §6 de l'arbitrage) :

| État | Total | Écart |
|---|---|---|
| `9dbc741` — baseline (chantiers 41+62 consolidés) | **4 340** | — |
| `b5361d2` — 58 tests du chantier 63 (intégrité, recalculs, confiance, cote) | **4 398** | **+58** |
| `8c98293` — 28 tests supplémentaires (fraîcheur, ordre, persistance, pureté) | **4 426** | **+28** |
| `3759569` — 13 tests supplémentaires (articulation cotes, §21.11) | **4 439** | **+13** |
| **Total chantier 63** | | **+99** |

La version antérieure de ce document écrivait « 4340 (état `b5361d2`) + 86 = 4426 », ce qui
**attribuait à tort les 4 340 à `b5361d2`** : ce commit portait déjà 4 398. Le total était juste,
l'attribution ne l'était pas. Elle est rectifiée ci-dessus.

Le seul `~1` est `COEX-2.1`, ignoré depuis le chantier 41 et déclaré au §19.6 — **aucun nouveau
test ignoré, aucun skip ajouté**.

### §21.11 — Articulation cache 15 min / suivi 3 min, `forceRefresh`, `_chargementsEnVol`

Derniers contrôles ciblés avant clôture (§2, §3, §4 de l'arbitrage). Fichier
`test/z63_articulation_cotes_test.dart` (**13 tests**, groupes **R/S/T/U/V**). Toutes les
valeurs ci-dessous sont **imprimées par les tests**, aucune n'est estimée.

#### §21.11.1 — Les deux mécanismes, distingués

| Mécanisme | Fichier | Ce qu'il mémorise | Durée |
|---|---|---|---|
| **Cache programme** | `ZoneTurfService` | des **objets `ZtReunion` déjà enrichis** par `_appliquerScoresIA`, donc des **scores figés** | TTL **15 min** |
| **Suivi des cotes** | `CoteTrackerService` | des **snapshots horodatés**, puis des `MouvementCote` **recalculés à chaque tick** | poll **3 min**, fenêtre **0..35 min**, critère R **30 min** |

Ces deux durées **ne se confondent pas** et ne doivent pas être alignées (**V.2** : à +19 min du
départ, `estDansFenetre` = `true` alors que la course est hors de toute considération de TTL).

#### §21.11.2 — Une cote récupérée par le suivi actualise-t-elle les scores ? (§2 a et b)

| Test | Mesure |
|---|---|
| **R.1** | le suivi **émet bien sa requête** (1) — le tick a réellement tourné ; le cache **sert toujours 5.0** ; **les scores servis sont INCHANGÉS** |
| **R.1** | après **1 seul** tick, **0 mouvement** — `_calculerMouvements` exige `snaps.length >= 2` |
| **R.2** | à partir de la **MÊME** source évoluée, `forceRefresh` donne `{1: 68.84, 2: 45.58, 3: 38.22, 4: 26.17}` contre `{1: 67.92, 2: 55.17, 3: 44.18, 4: 26.17}` en cache |
| **R.3** | sur **deux** ticks avec cote `5.0 → 2.5` : mouvement produit, `coteDebut=5.0`, `coteCourante=2.5`, `variationPct=−50 %`, `scoreIA=90.0` |

**Réponse, sans ambiguïté :** une cote récupérée par le suivi **n'actualise PAS** les scores
figés dans le cache programme. **R.2 démontre l'origine** : la même source, recalculée, produit
des scores différents. L'écart n'est donc ni un défaut de formule, ni une perte de la cote par
le suivi — il tient **tout entier** au fait que le cache **ne recalcule pas**, par construction.

**Transmission au calcul (§2 c) : opérante.** **R.3** montre que dès qu'un calcul a lieu, la
cote récupérée par le suivi **alimente le critère R** (`scoreMouvementCote` = 90.0 pour −50 %).

#### §21.11.3 — Une ancienne recommandation peut-elle subsister ? (§2 d)

| Test | Mesure |
|---|---|
| **S.1** | après forte évolution de la source **et** un nouveau lot de production : `scoresIA` **inchangés**, `typePariConseille` **inchangé** (`« Couplé Placé »`) ; l'état **vivant** porte bien la nouvelle cote `1.1` |
| **S.2** | `reAnalyserCourse` → `invaliderEtRecalculer` **remplace** bien le pronostic : n°4 marqué `RETRAIT` → scores `[1,2,3,4]` → `[1,2,3]` |

**FAIT MESURÉ, ET IL RÉPOND « OUI » À LA QUESTION POSÉE** : une ancienne recommandation **peut
subsister** alors qu'un état plus récent a été publié. Le mécanisme est identifié : le lot de
production **ne recalcule pas** une course déjà pourvue (`if (_pronostics.any((p) =>
p.courseKey == courseKey)) continue;`), et le suivi de cotes **n'a aucun chemin d'écriture**
vers `_pronostics`.

**Cette subsistance n'est PAS qualifiée d'anomalie**, et voici pourquoi ce n'est pas une
complaisance :
- le pronostic est un **enregistrement daté** d'un calcul, pas un état vivant ;
- le §5 de l'arbitrage **interdit** de modifier le format persisté et d'imposer un recalcul
  rétroactif ;
- un chemin d'actualisation **explicite existe et fonctionne** (**S.2**) : la subsistance est un
  **choix de mécanisme**, pas une impasse technique ;
- l'état vivant, lui, est **correct** (**S.1** : cote `1.1`).

**Point consigné pour décision** : si l'on voulait que l'affichage d'un pronostic reflète
l'état courant, il faudrait choisir **quand** recalculer — décision **métier**, hors du périmètre
technique du chantier 63. **Aucun code n'a été modifié.**

#### §21.11.4 — `forceRefresh` pendant un chargement antérieur (§3)

| Test | Mesure |
|---|---|
| **T.1** | deux `forceRefresh` séquentiels : `5.0 → 3.0 → 2.2` — chacun rapporte l'état courant |
| **T.2** | vol suspendu : **1 seule** requête participants, `identical(rA, rB) == true`, cotes identiques |
| **T.3** | un `forceRefresh` postérieur émet ses **propres** requêtes (2), cote `3.3` |

**Ce qui est établi** : la mutualisation est effective ; l'état partagé est **cohérent** (aucun
mélange) ; la fenêtre est **bornée par le vol** et **ne survit pas** à sa fin (**T.1**, **T.3**).

**Ce qui n'est pas établi** : qu'un état plus récent soit **écrasé** — il n'existe **qu'un**
résultat, donc rien à écraser (**T.2**).

**Décision : conserver le comportement, et le documenter.** Corriger exigerait soit de supprimer
la mutualisation pour `forceRefresh` (**augmenterait la fréquence des appels réseau**, ce que le
§2 interdit), soit de détecter un changement de source sans requête (**impossible**). Aucun
dysfonctionnement n'est démontré ; l'information manquante n'excède pas un aller-retour.

#### §21.11.5 — `_chargementsEnVol` et reset complet (§4)

| Test | Mesure | Qualification |
|---|---|---|
| **U.1 (a)** | reset pendant le vol → le chargement **réécrit le cache** (0 requête ensuite) | **fait établi** |
| **U.1 (b)** | la valeur écrite est **5.0**, lue **avant** le reset | **réfute mon affirmation antérieure** (voir §21.4-3) |
| **U.1** | **second** reset, postérieur → **3 requêtes**, cote `1.8` | l'invalidation fonctionne |
| **U.2 (c)** | appelant entrant après le reset, avant résolution → **1 requête**, **mutualisé=1**, `identical(rA, rB)` | **fait établi** |
| **U.3** | après résolution → **2 requêtes**, **mutualisés=0** | rien n'est réutilisé |

**Verdict sur les trois impossibilités exigées :**
- *(a) ré-alimenter le cache après le reset ?* — **OUI, techniquement.** Mesuré. Ce n'est pas un
  défaut : voir §21.4-3.
- *(b) publier des données obsolètes ?* — **NON pour le disque** (`reinitialiserComplet` purge, et
  `ZoneTurfService` n'écrit rien sur disque : 0 `SharedPreferences`). **OUI pour ce cache RAM**,
  borné à un aller-retour et portant uniquement des **données publiques PMU**.
- *(c) réutilisation indue après le reset ?* — **OUI pendant le vol** (**U.2**), **NON après**
  (**U.3**). Effet observé : **une requête économisée**. Aucune donnée antérieure au reset n'est
  servie, puisque le vol se termine **après** le reset.

**Décision : ne pas purger `_chargementsEnVol`.** Purger introduirait un risque réel — annuler la
référence détenue par l'appelant en vol ferait diverger l'issue publiée (`issueCourante`) de
celle qu'il reçoit — pour corriger un effet **inexistant**. Le §4 exige de ne pas modifier le
mécanisme en l'absence de défaut démontré.

#### §21.11.6 — Ce qui n'a pas été touché

Aucune formule, aucun coefficient, aucun seuil, aucun poids, aucun critère, ni l'ELO, ni le
TOP3, ni la descente de gradient, ni le critère R, ni `cascadeRecommandation`, ni le TTL de
15 min, ni la fréquence du poll de 3 min, ni le format de persistance. **Zéro ligne de `lib/`
modifiée** dans ces contrôles.

**Périmètre de cette affirmation, explicitement borné.** Elle porte sur les **contrôles §21.11**
(groupes R/S/T/U/V) : `git diff --stat 8c98293..3759569 -- lib` est **vide**, et
`git diff --stat 3759569..HEAD -- lib` l'est aussi. Elle ne prétend pas que le chantier 63 dans
son ensemble n'a pas touché `lib/` : il l'a touché **deux fois, plus tôt et pour d'autres motifs**,
et ces deux commits sont assumés :
`ec9cad3` (intégrité de transmission — `copyWith` et sérialisation des objets de domaine) et
`1fadfbe` (une seule évaluation de la cascade par cellule, **4 → 3**, équivalence vérifiée sur
880 cas). Aucun des deux ne touche une formule, un poids, un seuil, l'ELO ou le TOP3.

---

### §21.12 — Correction du défaut n°2 ; divergence n°1 REQUALIFIÉE puis RETIRÉE

> **⚠️ AVERTISSEMENT DE LECTURE — ARBITRAGE POSTÉRIEUR (§21.14).**
>
> Cette section est conservée **telle qu'elle a été écrite**, pour la traçabilité, mais son
> contenu n°1 n'est **plus l'état du code**. Deux rectifications ont été décidées après
> rédaction :
>
> 1. **La divergence décrite ci-dessous n'est PAS un défaut.** Le pronostic enregistré est une
>    **référence historique** ; l'analyse publiée dans `_reunions` est une **analyse courante**.
>    Que les deux diffèrent est **légitime et attendu**. Le mot « défaut » employé ci-dessous
>    est **impropre** : il est corrigé au §21.14.1.
> 2. **La correction n°1 a été RETIRÉE** (`e258c0c`) : `copyWithDynamique`,
>    `realignerSurAnalysePubliee` et `_realignerFichesDynamiques` réécrivaient cinq champs de la
>    fiche de référence. Les paragraphes « Après correction » et le tableau de garanties de
>    §21.12.1 décrivent donc un mécanisme qui **n'existe plus**. Ne pas les lire comme l'état
>    courant.
>
> **Seul le défaut n°2 (barrière de reset) reste corrigé et en vigueur.**

Les contrôles du §21.11 avaient **caractérisé** deux comportements. Le §7 de l'arbitrage
interdit de déclarer une anomalie corrigée lorsque seul son comportement a été caractérisé.
Les deux comportements ont donc été traités : le second **corrigé**, le premier **requalifié
comme légitime puis retiré**.

#### §21.12.1 — [REQUALIFIÉ] Divergence n°1 : pronostic historique vs analyse dynamique

> **Ce n'était pas un défaut.** Voir l'avertissement ci-dessus et le §21.14.1.

**Ce que les deux sources alimentent réellement** (vérifié par leurs usages, non par leur nom) :

| Source | Ce qu'elle porte | Consommateurs identifiés |
|---|---|---|
| `_reunions` | l'analyse **publiée** par le cycle (`partantsParRangIA`, `scoreIA`) | `conseils_screen` (l.227, 249-250, 301), `best_bet_screen` (l.192, 587, 2601, 2671, 3011), `course_detail_screen` |
| `_pronostics` | une fiche **créée au premier enregistrement** | `typePariConseille`, `favoriIA`, `topNIA` → `ia_performance_screen`, `ia_calendrier_tab`, `profile_profil_tab`, `bet_bottom_sheet` |

**Constat mesuré (requalifié : comportement légitime).**
`_enregistrerPronosticsBatchIsolate` contient
`if (IaMemoryService.instance.getPronostic(courseKey) != null) continue;` (l.1343) : une fiche
existante n'est **jamais** recalculée. Or `_reunions` est réécrit par le même cycle
(`_reunions = reunions`). Les deux sources portent donc des états **différents par
construction** : l'une est une **référence figée au premier enregistrement**, l'autre une
**analyse courante**. Cette séparation est **voulue**, et non un défaut.

Mesure avant correction (`W.1`, assertion de constat) : la fiche porte
`{1: 67.92, 2: 55.17, 3: 44.18, 4: 26.17}` tandis que l'analyse publiée vaut
`{1: 68.84, 2: 46.74, 3: 39.76, 4: 25.74}` — **écart maximal 8,44 points** sur le n°2.

**Correction alors appliquée — ⚠️ DEPUIS RETIRÉE (`e258c0c`), voir §21.14.**
Trois pièces, toutes réutilisant l'existant :

1. `IaPronostic.copyWithDynamique` — remplace **strictement** les champs dynamiques
   (`scoresIA`, `scoresCriteres`, `varianceScores`, `confiancePredite`, `favoriIaNom`) et
   **préserve intégralement** `arriveeReelle`, `dateResultat`, `resultatsReels`,
   `rangFavoriIaDansArrivee`, `nbTop3DansArriveeReelle`, `nbTop5DansArriveeReelle`,
   `scorePerformance`, `diagnosticApprentissage`, `typePariConseille`, `tauxReussiteAuMoment`,
   `precisionIA`, `coteFavoriPmu`, `cotesPmuParNumero`, `datePronostic`.
2. `IaMemoryService.realignerSurAnalysePubliee` — **refuse** `resultatsReels == true`,
   **ne crée jamais** de fiche, n'écrit rien si le classement est identique, vérifie la
   génération après le `await`.
3. `DataRefreshService._realignerFichesDynamiques` — alimenté par l'analyse **publiée**,
   conditionné à `aChangeReel`, sans `await` bloquant.

**Après correction — ⚠️ ÉTAT RÉVOLU.** `W.1` mesurait alors que la fiche portait **exactement**
les scores publiés. **Ce comportement a été supprimé** : il réécrivait la référence. Il est
remplacé par la garantie inverse, mesurée au §21.14.4 (`W.2`, `W.6`) : la fiche de référence est
**intégralement identique** après un cycle complet.

**Garanties du mécanisme retiré** — conservées pour mémoire, **non applicables aujourd'hui** :

| Garantie (mécanisme retiré) | Test | Résultat à l'époque |
|---|---|---|
| une fiche à résultat réel n'est **jamais** réécrite | `W.2` | `realigne == false`, scores et arrivée intacts |
| une fiche absente n'est **jamais** créée | `W.4` | `realigne == false`, `getPronostic == null` |
| une analyse identique n'écrit **rien** | `W.3` | `realigne == false` |
| aucun recalcul rétroactif | `W.2` | `arriveeReelle == [1,2,3]` préservé |

Les tests `W.1` à `W.4` de cette version ont été **intégralement réécrits** au §21.14.4.

#### §21.12.2 — Défaut n°2 : franchissement de la barrière de reset

**Défaut mesuré avant correction** (assertions d'origine, conservées au §21.11.5) :

| Constat | Valeur mesurée AVANT |
|---|---|
| (a) le cache est ré-alimenté par un chargement d'avant le reset | `requêtes=0`, `cote=5.0` |
| (c) un appelant d'après le reset est mutualisé sur l'opération d'avant | `mutualisés=1`, `identical(rA,rB) == true` |

**Correction, en trois pièces.**

1. **`_ChargementEnVol`** : chaque entrée du registre porte sa **génération d'engagement**.
   La mutualisation exige l'**égalité** des générations ; une opération antérieure au reset
   cesse d'être partageable, sans être annulée ni purgée.
2. **Retrait par identité** : `if (identical(_chargementsEnVol[dateStr], operation))`.
   Une opération ancienne terminée en dernier **ne peut plus supprimer** l'opération neuve de
   la même date. Le retrait reste **synchrone** au `finally` (régression M6-a préservée).
3. **Écriture du cache gardée au moment effectif de la publication** : `_chargerProgrammeEffectif`
   vérifie `generationResetAuDemarrage` **avant** `_cache[dateStr]` / `_cacheTime[dateStr]`.
   Le résultat est **toujours rendu à l'appelant** ; il n'est simplement plus **publié** si la
   génération a changé pendant le vol.

**Après correction** :

| Garantie | Test | Mesure APRÈS |
|---|---|---|
| le cache n'est plus ré-alimenté | `U.1` | `requêtes > 0`, `cote = 2.1` (état d'après le reset) |
| aucune mutualisation entre générations | `U.2` | `participants = 2`, `mutualisés = 0`, `identical == false` |
| aucun écrasement d'un résultat récent | `U.2` | A et B ont chacun leur issue |
| nettoyage correct après échec | `U.5` | nouvel appel émet ses propres requêtes |
| mutualisation normale préservée | `U.4` | `participants = 1`, `mutualisés = 1`, `identical == true` |
| pas de réutilisation après résolution | `U.3` | contrôle historique **inchangé** |

**Preuve d'échec sur l'ancien code.** Le correctif de `zone_turf_service.dart` a été **retiré
par `git stash`**, les tests réexécutés, puis le correctif restauré par `git stash pop` :

```
U.1 : Expected: a value greater than <0>   Actual: <0>    → 1 échec
U.2 : Expected: <2>                        Actual: <1>    → 1 échec
```

Les nouvelles assertions **réfutent** donc bien l'ancien comportement : ce sont des tests de
non-régression, et non des constats réécrits pour se conformer au code.

#### §21.12.3 — Ce qui n'a pas été touché

Aucune formule, aucun coefficient, aucun seuil, aucun poids, aucun des 19 critères, ni l'ELO,
ni le TOP3, ni la descente de gradient, ni l'apprentissage, ni la calibration, ni le critère R
et sa fenêtre de 30 min, ni les règles internes de `cascadeRecommandation`, ni les règles PMU,
ni les calculs de gain. **Le TTL de 15 min et le poll de 3 min sont inchangés.** Aucun appel
réseau ajouté. Aucun recalcul rétroactif : les fiches à `resultatsReels == true` sont refusées.
La réserve **R-M1** reste au chantier 56.

#### §21.12.4 — Bilan des tests

> **⚠️ Chiffres de l'époque, périmés.** Le bilan **en vigueur** est au §21.14.6. Après le retrait
de la correction n°1, le fichier compte **21** tests et la campagne ciblée **49**. Les valeurs
ci-dessous mesuraient un état de code qui n'existe plus.

| Étape (état de l'époque) | Total | Résultat |
|---|---|---|
| `test/z63_articulation_cotes_test.dart` avant | 13 | vert |
| idem, après la correction depuis retirée | **19** | **vert** (+6) |
| campagne ciblée chantier 63 (5 fichiers) | **77** | **All tests passed** |
| non-régression mécanismes touchés (5 fichiers) | **42** | **All tests passed** |
| `flutter analyze` | — | **0 erreur, 0 avertissement, 61 infos** |

Le détail des trois suites complètes sur l'état final figure au §21.13.

---

### §21.13 — Protocole des trois suites sur l'état final corrigé

**Comptage, attribué correctement.** L'état final porte **4 445** tests (4 439 + **6** nouveaux
dans `test/z63_articulation_cotes_test.dart` : U.4, U.5, W.1→W.4). L'unique test ignoré reste
`COEX-2.1`, ignoré depuis le chantier 41 et déclaré au §19.6 — **aucun nouveau test ignoré,
aucun skip ajouté**.

| Suite | Commande | Résultat | Log sur disque | Durée mesurée |
|---|---|---|---|---|
| **A** — ordre normal | `flutter test` | **`+4445 ~1`, EXITCODE=0** | `seq_A.log` | **12:10** |
| **B** — seed 20260612 | `flutter test --test-randomize-ordering-seed=20260612` | **`+4445 ~1`, EXITCODE=0** | `seq_B.log` | **12:07** |
| **C** — seed 77314429 | `flutter test --test-randomize-ordering-seed=77314429` | **`+4445 ~1`, EXITCODE=0** | `suite_C.log` | **12:16** |

`grep -acE "Some tests failed|\[E\]"` → **0** sur les trois fichiers.
`flutter analyze` → **0 erreur, 0 avertissement, 61 infos** (baseline inchangée).

#### §21.13.1 — Deux incidents d'exécution consignés

**Incident 1 — parallélisme des suites.** Les trois suites ont d'abord été lancées
**simultanément**. Deux ont échoué : `restaurateur_test.dart` (`TimeoutException after 0:00:30`
puis `Bad state: Dépôt non ouvert`) et `raccordement_backup_test.dart`. Ces deux fichiers
manipulent une **base SQLite temporaire**, et trois processus concurrents se disputent le même
chemin. Relancés **en isolation**, ils passent : `+34, All tests passed`. Ce n'était donc pas
une régression, mais un **artefact de mon protocole**. Les suites ont ensuite été relancées
**séquentiellement**, une seule à la fois — c'est ce qui produit les trois logs ci-dessus.

**Incident 2 — instabilité d'ordre sur `W7`.** Le premier passage de C a échoué sur
`b1_t12_lot2c_badge_widget_test.dart` → **W7**. Ce test **passe en isolation** (`+11, All tests
passed`) et **passe aux passages 2 et 3** de C. C'est une instabilité d'**ordre d'exécution**
sous la graine 77314429, antérieure à ce chantier (déjà observée et consignée au §13.4 pour
`Z4-B` et `W7`). Elle n'est **pas** imputable aux corrections de ce chantier : `W7` ne touche ni
`ZoneTurfService`, ni `DataRefreshService`, ni `IaMemoryService.realignerSurAnalysePubliee`.
Le log du passage en échec est conservé : `/tmp/seq_C_echec.log`.

**Aucun test n'a été modifié pour faire passer C.** La correction a consisté à relancer, après
avoir établi par mesure que le test passait isolément.

#### §21.13.2 — Effet de bord détecté et corrigé : `O.3`

La correction du défaut n°2 **invalide une assertion antérieure** : `O.3`
(`test/z63_ordre_publication_test.dart`) exigeait `requêtes == 0` et une cote différente de
`1.1`, c'est-à-dire **exactement le comportement défectueux**. Elle a été **réécrite** (avec
l'autorisation du §3) pour exiger le comportement corrigé : `requêtes > 0` et `cote == '1.1'`.
Le constat historique est conservé dans le `reason`.

Ce point est important : il montre que la correction **change un comportement observable**, et
que ce changement a été **détecté par la suite**, non ignoré.

---

### §21.14 — ARBITRAGE FINAL : RETRAIT DU RÉALIGNEMENT DES FICHES DE RÉFÉRENCE

#### §21.14.1 — Décision d'arbitrage

Le §21.12.1 avait présenté comme « défaut » le fait que `_pronostics` conserve l'analyse du
PREMIER enregistrement tandis que `_reunions` porte l'analyse publiée. La correction alors
appliquée — `copyWithDynamique` + `realignerSurAnalysePubliee` + `_realignerFichesDynamiques` —
**réécrivait cinq champs d'une fiche de référence**. L'arbitrage final l'a déclaré **contraire à
la règle métier** et a ordonné son **retrait**.

Deux protections existantes ont été confirmées dans le code, et elles suffisent :

| Protection | Emplacement | Effet |
|---|---|---|
| `enregistrerPronostic` refuse une `courseKey` existante | `ia_memory_service.dart:3454` | le premier enregistrement gagne |
| `enregistrerPronosticsBatch` écarte une `courseKey` existante | `ia_memory_service.dart:3607` | idem, sur le chemin batch |

Le comportement historique est donc : **le premier pronostic enregistré est la référence, et il
n'est jamais remplacé.** C'est lui qui est conservé.

Trois points de l'arbitrage ont été suivis à la lettre :

1. **Aucune fenêtre temporelle n'a été introduite.** Ni `-30 / +240` min (`_detecterNonPartants`,
   l.659), ni `> 90 min` (`_signaturedReunions`, l.569), ni `estHorsCourse` ne servent de règle de
   verrouillage. `resultatsReels` n'est **pas** le critère de protection : la référence est figée
   dès la première écriture.
2. **La protection reste au niveau du SERVICE**, pas dans un filtre d'appelant.
3. **Aucun nouveau stockage, aucune nouvelle architecture.**

#### §21.14.2 — Ce qui a été retiré, et la preuve que c'était nécessaire

| Pièce retirée | Fichier | Nature du retrait |
|---|---|---|
| `IaPronostic.copyWithDynamique` | `ia_memory_models.dart` | suppression intégrale |
| `IaMemoryService.realignerSurAnalysePubliee` + `_memeClassement` | `ia_memory_service.dart` | suppression intégrale |
| `DataRefreshService._realignerFichesDynamiques` + son appel | `data_refresh_service.dart` | suppression intégrale |

**Vérification d'intégrité** : `git diff e242e9d -- lib/ ':!lib/services/zone_turf_service.dart'`
renvoie **un diff vide**. Hors `zone_turf_service.dart` (qui porte la barrière de reset, à
préserver), `lib/` est donc **strictement identique** à l'état d'avant mes trois ajouts.

**Preuve par réfutation** (les trois pièces restaurées par `git checkout 1cedc0b -- lib/`, tests
relancés, puis version corrigée restaurée) : **W.6 échoue**, avec la divergence mesurée champ par
champ sur la fiche de référence :

| Champ | Référence (attendu) | Après un cycle (ancien code) |
|---|---|---|
| `scoresIA` n°1 | `67.91686068393656` | `68.83956144207617` |
| `scoresIA` n°2 | `55.17495001017787` | `46.737118716646684` |
| `varianceScores` | `234.71452259550284` | **`null`** |

Un cycle de rafraîchissement réécrivait donc bien la fiche de référence, y compris en **effaçant
la variance**. Le test W.6 est un test de non-régression : il **réfute** l'ancien comportement.

#### §21.14.3 — Raccordement des consommateurs : rien à créer

L'arbitrage demandait de « raccorder les consommateurs réellement dynamiques à l'analyse publiée,
en réutilisant les mécanismes existants ». La vérification montre que **le raccordement existait
déjà** :

| Consommateur | Source lue | Nature |
|---|---|---|
| `conseils_screen` (l.227, 301, 1236, 1493) | `course.partantsParRangIA` → `_reunions` | **dynamique**, déjà branché |
| `best_bet_screen` (l.192, 587, 2601) | `course.partantsParRangIA` → `_reunions` | **dynamique**, déjà branché |
| `course_detail_screen` | `course.partantsParRangIA` → `_reunions` | **dynamique**, déjà branché |
| `ia_calendrier_tab` (l.1466) | `p.typePariConseille` | **historique** |
| `ia_performance_screen` (l.3525, 3660) | `pr.topNIA` sur fiche résolue | **historique** |
| `mes_paris_screen` (l.3682) | `c.favoriIA` (objet course) | combine les deux sources |

**Aucun consommateur dynamique n'était donc privé de l'analyse courante.** Les consommateurs de
`_pronostics` sont majoritairement historiques et statistiques — les raccorder à l'analyse
courante aurait précisément constitué l'altération que le §2 interdit. Aucun code de raccordement
n'a donc été ajouté.

#### §21.14.4 — Tests du §4 : groupe Z63-W réécrit

`test/z63_articulation_cotes_test.dart` : **19 → 21 tests**. Le groupe `Z63-W` est **intégralement
réécrit** (les quatre anciens tests exigeaient le comportement retiré).

**Distinction à ne pas confondre — 21 tests au total, 6 tests dans le seul groupe W.**

| Groupe | Tests | Objet |
|---|---|---|
| `Z63-R` — articulation suivi 3 min / scores (l.205) | 3 | cotes et scores |
| `Z63-S` — subsistance d'une ancienne recommandation (l.443) | 2 | persistance de recommandation |
| `Z63-T` — `forceRefresh` pendant un chargement antérieur (l.620) | 3 | concurrence de chargement |
| `Z63-U` — chargement antérieur à un reset, APRÈS correction (l.807) | 5 | **barrière de reset — préservés** |
| `Z63-V` — mécanismes existants face au TTL de 15 min (l.1095) | 2 | fraîcheur du cache |
| `Z63-W` — protection du pronostic de référence (l.1191) | **6** | **réécrit au §21.14** |
| **Total du fichier** | **21** | |

*Décompte obtenu par mesure (`group('Z63-` et `test(` en début de ligne, regroupement par position),
non par relecture : 3 + 2 + 3 + 5 + 2 + 6 = 21.*

Les **6** tests du groupe W (positions mesurées dans le fichier : l.1192, 1242, 1325, 1391, 1438,
1486) sont **W.1 à W.6**. Les **15** autres tests appartiennent aux groupes `Z63-R`, `S`, `T`, `U`,
`V` et sont **antérieurs au retrait** ; ceux du groupe `Z63-U` sont expressément préservés par
l'ordre d'arbitrage.

| Test | Garantie du §4 vérifiée | Résultat |
|---|---|---|
| `W.1` | une analyse dynamique **peut évoluer** et les consommateurs la voient | vert |
| `W.2` | la fiche de référence est **intégralement identique** (empreinte `toJson` complète) ; les 5 champs dynamiques et les `scoresCriteres` sont préservés ; aucune seconde fiche créée | vert |
| `W.3` | `enregistrerResultat` utilise le classement de la **référence** (`rangFavoriIaDansArrivee == 1`) et non celui de l'analyse courante | vert |
| `W.4` | résultat officiel **tardif** refusé, aucune modification rétroactive | vert |
| `W.5` | les **paris joués** sont hors de `_pronostics` (`SharedPreferences`), donc intouchables | vert |
| `W.6` | un cycle de rafraîchissement **complet** ne modifie pas la fiche de référence | vert |

**Mesure du test W.1** — l'analyse évolue réellement :

```
analyse 1 : {1: 67.92, 2: 55.17, 3: 44.18, 4: 26.17}   favori = 1
analyse 2 : {1: 40.0, 2: 68.59, 3: 42.13, 4: 27.61}    favori = 2 (après dégradation du n°1)
```

**Correction d'un défaut de mes propres tests, consignée.** Deux erreurs initiales ont été
trouvées **par mesure**, non par relecture :
- `W.1` supposait qu'une baisse de cote du n°1 changerait le favori. **Faux** : cela le renforce
  (`67.92 → 68.84`). Le levier correct est une **dégradation** du n°1.
- `W.3` comparait `partantsParRangIA.first.numero` (un `String`) à un `int` : l'assertion
  `isNot(equals(...))` était **toujours vraie** et ne prouvait rien. Corrigée en comparant deux
  `String`.

#### §21.14.5 — Ce qui n'a pas été touché

Aucune formule, aucun des 19 critères, aucun poids, aucun seuil, aucun gradient, ni TOP3, ni ELO,
ni calibration, ni apprentissage, ni critère R et sa fenêtre de 30 min, ni les règles internes de
`cascadeRecommandation`, ni les règles PMU, ni les calculs de gain. TTL 15 min et poll 3 min
**inchangés**. Aucun recalcul rétroactif.

**Préservé conformément au §4** : la correction du **franchissement de la barrière de reset**
(`_ChargementEnVol`, retrait par identité, garde à la publication) et **tous les tests U**
associés. Validé par `test/v19_b5b_reset_cote_test.dart`,
`test/v34_b5c_rdr01c_barriere_test.dart`, `test/v28_b5c_rdr02_batch_post_reset_test.dart`,
`test/v10_a6s_production_path_test.dart` → **+29, All tests passed**.

La réserve **R-M1** reste au chantier 56. Les chantiers **42** et **56** ne sont pas ouverts.

#### §21.14.6 — Bilan des validations sur l'état final

| Validation | Résultat |
|---|---|
| `flutter analyze` | **0 erreur, 0 avertissement, 69 infos** (référence — voir rectification ci-dessous) |
| `test/z63_articulation_cotes_test.dart` | **+21, All tests passed** |
| Campagne ciblée chantier 63 (5 fichiers) | **+49, All tests passed** |
| Non-régression mécanismes touchés (5 fichiers) | **+71, All tests passed** |
| Barrière de reset (4 fichiers, tests U) | **+29, All tests passed** |

**RECTIFICATION — la référence « 61 infos » était FAUSSE.** Le chiffre **69** est le seul mesuré,
et il a été vérifié **stable sur plusieurs exécutions propres**. La valeur **61 est retirée**.

| Contrôle de la référence **69** | Mesure |
|---|---|
| `grep -cE "^\s+info"` | **69** |
| Informations dans `lib/` | **0** |
| Informations dans les fichiers touchés par le chantier | **0** |

Répartition mesurée des 69 : `test/audit/d18_recharger_poids_mesure_test.dart` **28** ·
`tool/m_dateiso.dart` **15** · `tool/m_cles.dart` **13** · `c3_garde_ecriture_financiere_globale_test.dart`
**2** · `r21_sommeil_porte_synchrone_test.dart` **2** · `r21_section6_worker_lectures_test.dart` **2** ·
`poids_projection_test.dart` **2** · **1** chacun dans `b4_6_moteur_sur_arrivees_reelles_test.dart`,
`r21_t7_proprietaire_natif_test.dart`, `poids_plafonds_contrat_test.dart`, `a4_lot1_reste_scenarios_test.dart`,
`a4_lot1_analyse_nonregression_test.dart`. **Total : 28+15+13+2+2+2+2+5 = 69.**

**Critère de non-régression à retenir** : ce n'est pas « 61 → 61 », c'est **« 69, dont 0 dans `lib/` »**.
Toute hausse du total **ou** toute apparition d'une information dans `lib/` constitue une régression.
Une tentative de mesurer la référence sur le commit d'origine a produit un résultat invalide
(**25 erreurs**, artefacts incohérents) : elle a été annulée immédiatement, l'arbre vérifié propre
à `c5c9e6b`. Ce chiffre invalide n'est conservé ici que pour mémoire, afin qu'il ne soit pas
confondu avec la référence.

**Point d'honnêteté sur `W7`.** `b1_t12_lot2c_badge_widget_test.dart` → `W7` reste une
**instabilité connue et documentée** (ordre d'exécution sous la graine 77314429), qui passe en
isolation. Le fait que son fichier n'ait **pas** été modifié par ce chantier **ne démontre pas**
sa préexistence : cette affirmation serait un raisonnement non prouvé. Elle est donc **consignée
comme instabilité non élucidée**, sans revendication de cause. Le chantier 62 n'est **pas**
rouvert.

#### §21.14.7 — Décompte des commits, rectifié

Le rapport précédent annonçait **quatre** nouveaux commits et **treize** précédents. C'était
**faux**. Le décompte exact, vérifié par `git rev-list --count 9dbc741..HEAD`, est :

| État | Total | Détail |
|---|---|---|
| Avant la rectification demandée | **17** | **14 précédents + 3 nouveaux** (`1cedc0b`, `bdb5b73`, `bbb7ac9`) |
| Après le retrait du §21.14 | **18** | 17 + **1** (`e258c0c`, retrait du réalignement) |

Aucun commit n'a été réécrit, aucun `force-push`, aucune branche secondaire. Le décompte est
donné par la commande, non par relecture.

---

### §21.15 — CLÔTURE DU CHANTIER 63

**Statut : TERMINÉ.** Rapport complet : `docs/CLOTURE_CHANTIER_63_20261203.md`.
Plan fonctionnel du chantier suivant : `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`.

#### §21.15.1 — Les trois suites complètes, réexécutées après le retrait

Elles ne l'avaient **pas** été depuis `e258c0c`. Elles le sont désormais, **exécutées
successivement** (jamais simultanément, pour éviter les conflits SQLite déjà rencontrés).

| Suite | Graine | Début | Fin | Temps tests | Résultat | EXIT | Échecs |
|---|---|---|---|---|---|---|---|
| **A** — ordre normal | — | 16:39:32 | 16:52:04 | 12:26 | `+4447 ~1` All tests passed! | **0** | **0** |
| **B** | `20260612` | 16:54:25 | 17:07:02 | 12:31 | `+4447 ~1` All tests passed! | **0** | **0** |
| **C** | `77314429` | 17:11:03 | 17:23:38 | 12:29 | `+4447 ~1` All tests passed! | **0** | **0** |

**4447 réussis · 0 échec · 1 ignoré · EXIT 0**, aux **trois** graines.
**Toutes vertes AU PREMIER PASSAGE** : aucune n'a dû être réexécutée pour obtenir un résultat vert —
aucun échec n'a été masqué. `grep -ac "[E]"` = **0** sur les trois journaux.

Le test ignoré est **`A26-COEX-2.1`** (`test/a26_coexistence_bareme_test.dart:251`), `skip:`
explicite justifié : preuve historique devenue fausse par construction après la correction A26, le
contrat actuel étant vérifié par `test/a26_convergence_test.dart`. **Antérieur au chantier.**

#### §21.15.2 — Référence d'analyse : 69, et non 61

**La référence « 61 infos » annoncée au §21.14.6 était FAUSSE ; elle est RETIRÉE.** Le chiffre **69**
est le seul mesuré, vérifié **stable sur plusieurs exécutions propres**.

| Métrique | Valeur |
|---|---|
| Erreurs | **0** |
| Avertissements | **0** |
| Informations | **69** |
| Informations dans `lib/` | **0** |

**Critère de non-régression** : **69, dont 0 dans `lib/`** — toute hausse du total **ou** toute
apparition d'une information dans `lib/` constitue une régression.

#### §21.15.3 — Écart de décompte des tests : +4445 → +4447

Le total est passé de `+4445` à **`+4447`**, soit **+2**. Explication mesurée : le groupe `Z63-W` a
été **recomposé** de 4 en **6** tests par `e258c0c`. **Aucun test n'a été supprimé.**

`test/z63_articulation_cotes_test.dart` compte **21 tests en 6 groupes**, décomptés **par mesure** :

| Groupe | Position | Tests |
|---|---|---|
| `Z63-R` | l.205 | 3 |
| `Z63-S` | l.443 | 2 |
| `Z63-T` | l.620 | 3 |
| `Z63-U` | l.807 | **5** (préservés) |
| `Z63-V` | l.1095 | 2 |
| `Z63-W` | l.1191 | **6** (réécrits) |
| **Total** | | **21** |

*3 + 2 + 3 + 5 + 2 + 6 = 21.*

#### §21.15.4 — Les cinq occurrences, sur quatre lignes

Correction du bilan précédent, qui en annonçait **quatre**. Le décompte exact est de
**5 occurrences sur 4 lignes**, dans le seul `test/z63_articulation_cotes_test.dart` :

| Ligne | Occurrences |
|---|---|
| l.1179 | **2** (`copyWithDynamique`, `realignerSurAnalysePubliee`) |
| l.1180 | 1 (`_realignerFichesDynamiques`) |
| l.1303 | 1 (`copyWithDynamique`) |
| l.1527 | 1 (`_realignerFichesDynamiques`) |
| **Total** | **5** sur **4** lignes |

**Toutes sont des commentaires de traçabilité. `lib/` : 0 occurrence.**

#### §21.15.5 — Protections vérifiées

- **19 critères** : `ScoresCriteres.toJson` sérialise
  `f g r c k v d ds j rp hp en el tr dv pr pg mc pd` — **19 clés**, décompte vérifié.
- **Trois gardes anti-doublon** du pronostic initial, toutes présentes : `:3454`, `:3603`, `:6905`.
  *(Le bilan précédent en annonçait deux : la troisième, dans la reconstruction de journée, manquait à
  ma description — pas au code.)*
- `_maxPronostics = 600` (`:181`), `_maxPronosticsAge = 90` (`:183`) : **inchangés**.
- **Aucune formule modifiée.** Le diff de `ia_pronostic_engine.dart` sur les 20 commits se limite à
  **deux méthodes statiques additives** (`decisionUnique`, `conseilDepuisDecision`) appelant la
  **même** `cascadeRecommandation` avec les **mêmes** arguments.
- **Barrière de reset** : registre `:129-130`, mutualisation gardée `:302`, capture `:320`,
  enregistrement `:336`, gardes à la publication `:779` et `:839`, classe `:3877`.
- **Aucun recalcul rétroactif.** TTL 15 min et poll 3 min **inchangés**.

#### §21.15.6 — Points ouverts, consignés, NON corrigés

Faute de dysfonctionnement démontré : fenêtre de mutualisation sous `forceRefresh` ;
`_chargementsEnVol` non purgée au reset ; absence de marqueur d'état des paramètres dans la
persistance.

**`W7`** reste une **instabilité connue** (ordre d'exécution sous la graine 77314429), qui passe en
isolation. Son fichier n'ayant **pas** été modifié par ce chantier **ne démontre pas** sa
préexistence : **consignée comme instabilité non élucidée**, sans revendication de cause. Le chantier
62 n'est **pas** rouvert.

**Validation Android réelle** : non faite, hors périmètre revendiqué.
**Refonte architecturale** : non engagée, non nécessaire.

#### §21.15.7 — Réserve transmise au chantier 56

**R-M1** — divergence des deux formules de confiance : caractérisée, **non corrigée**, rattachée au
**chantier 56**. Le plan fonctionnel du chantier 56 est consigné dans
`docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`.

**Les chantiers 42 et 56 ne sont PAS ouverts.**

---

## §22 — CHANTIER 56 — JALON INTERMÉDIAIRE DU 3 DÉCEMBRE 2026 (révision R4)

> **Attention : la dernière ligne du §21.15.7 (« Les chantiers 42 et 56 ne sont PAS ouverts »)
> décrit l'état au jalon R3 et n'est PAS effacée** (règle §14.3-4). Elle reste vraie **à sa
> date**. La présente section en **donne l'état actualisé**, sans la retirer.

### §22.1 — Ce que le chantier 56 est devenu

Au 3 décembre 2026 :

| Élément | Statut |
|---|---|
| Chantier 42 | **toujours NON OUVERT** |
| Chantier 56 — recherche mathématique | **TERMINÉE** |
| Chantier 56 — confrontation ChatGPT / Genspark | **TERMINÉE** |
| Chantier 56 — formule mathématique commune | **VALIDÉE DANS SA STRUCTURE** (Option 2 retenue) |
| Chantier 56 — plan technique | **VALIDÉ** |
| Chantier 56 — **É0** | **TERMINÉ ET VALIDÉ** |
| Chantier 56 — **É1-A** | **TERMINÉ** |
| Chantier 56 — **É1-B** | **SOCLE RÉALISÉ ET TESTÉ, NON RACCORDÉ À UN DÉCLENCHEUR DE PRODUCTION** |
| Chantier 56 — **É1-C** | **CONCEPTION DOCUMENTÉE UNIQUEMENT — ni implémentée, ni activée** |
| Chantier 56 — **É1 dans son ensemble** | **NON TERMINÉE** |
| Chantier 56 — **É4 et suivantes** | **NON COMMENCÉES** |

**Chantier 56 : OUVERT, mais arrêté à l'intérieur d'É1.** Il ne se déclare ni terminé, ni
rouvert depuis zéro.

### §22.2 — Limitation à ne pas masquer

> **La protection effective des pronostics SQLite contre une future purge n'est pas
> opérationnelle au 3 décembre 2026.**

Trois raisons cumulatives `[MESURÉ]` :
1. Aucun exécuteur de purge SQLite n'existe (É1-C = conception seule).
2. Le raccordement `resultat_officiel` est **branché sur aucun déclencheur de production**.
3. Le volume de la table `pronostics` n'est **pas mesuré**.

### §22.3 — Ordre des étapes du chantier 56 — FIGÉ

```
É0 → É1 → É4 → É2 → É3 → É5 → É6 → É7 → É8 → É9 → É10 → É11 → É12
```

**É4 précède É2** (ordre V-A : la migration additive doit exister avant la capture des
paramètres de référence). Ce n'est pas une erreur de numérotation.

#### §22.3.1 — Statut réel : **LE CHANTIER 56 N'EST PAS TERMINÉ**

> ⚠️ **À ne jamais présenter comme terminé.** Seules les **deux premières
> étapes principales** sont clôturées. **Avancement : 2 / 13.**

**Étapes terminées**

| Étape | Objet | Statut |
|---|---|---|
| **É0** | Vérifications techniques préalables | **TERMINÉE** |
| **É1-A** | Étude de la conservation | **TERMINÉE** |
| **É1-B** | Raccordement des résultats officiels | **TERMINÉE** |
| **É1-C** | Implémentation et validation technique de la purge SQLite | **TERMINÉE TECHNICALEMENT** — activation différée |

**Étapes restant à réaliser, dans l'ordre validé**

| # | Étape | Objet | Statut |
|---|---|---|---|
| 1 | **É4** | Migration SQLite additive **v4 → v5** | **PROCHAIN** — non engagée |
| 2 | **É2** | Capture du pronostic initial | à faire |
| 3 | **É3** | Lecture des informations externes | à faire |
| 4 | **É5** | Moteur de calcul à paramètres figés | à faire |
| 5 | **É6** | Mesures **M1, M2 et M3** | à faire |
| 6 | **É7** | Historisation et conservation | à faire |
| 7 | **É8** | Deux pronostics et **auras** | à faire |
| 8 | **É9** | Intégration dans l'ensemble de l'application | à faire |
| 9 | **É10** | Tests de non-régression | à faire |
| 10 | **É11** | Performances et stockage | à faire |
| 11 | **É12** | Conditions du futur **Niveau 2** | à faire |

**`[DÉCLARÉ]` Le deuxième pronostic IA + PMU n'est pas encore opérationnel.**
Aucune étape de É2 à É12 n'est entamée. Toute formulation contraire dans un
document antérieur doit être lue comme périmée.

**Prochain point de reprise : É4 — Migration SQLite additive v4 vers v5.**
É4 ne démarre **pas** sans validation explicite (§27.2, §28.5).

### §22.4 — Politique de conservation — rappel

| Situation | Décision |
|---|---|
| Pronostic **avec** résultat officiel | **conservation sans limite de durée** |
| Pronostic **sans** résultat officiel | **suppression après 90 jours**, sous réserve des vérifications |
| Plafond mémoire active | **600, inchangé** |

**Deux mécanismes distincts, jamais fusionnés :**
- **M1** `_purgerVieuxPronostics()` — SharedPreferences, mémoire IA. **Existe, protégé, ne pas modifier.**
- **M2** purge SQLite de `pronostics` — **N'EXISTE PAS**. Aucune activation sans validation.

### §22.5 — Point de reprise

**11 sujets en attente**, listés au §9 de
`docs/CONTEXTE_REPRISE_CHANTIER56_20261203.md`, et **trois questions sans réponse** :
le déclencheur, l'irréversibilité, le seuil P6.

**Le premier sujet concret est le raccordement effectif des résultats officiels à un
déclencheur de production.** Rien d'autre ne se décide avant réponse aux trois questions.

### §22.6 — Documents de référence du chantier 56

| Document | Rôle |
|---|---|
| `docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` | Plan fonctionnel + exigence transverse d'intégration (13 fichiers) |
| `docs/ETUDE_MATHEMATIQUE_POINT6_GENSPARK_CHANTIER56.md` | Étude Genspark |
| `docs/RAPPORT_CONFRONTATION_CHANTIER56.md` | Confrontation ChatGPT / Genspark |
| `docs/ETUDE_FINALE_E_ET_LAMBDA_CHANTIER56.md` | Étude finale de `E` et `λ` |
| `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` | Clôture de la phase mathématique, formule consolidée §7 |
| `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | Plan technique, 8 tables, 13 étapes |
| `docs/ETAPE_0_RAPPORT_VERIFICATIONS_CHANTIER56.md` | Rapport É0 |
| `docs/RAPPORT_E1_RACCORDEMENT_CHANTIER56.md` | Rapport É1 (17 points) |
| `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` | Conception É1-C — **non implémentée** |
| `docs/CONTEXTE_REPRISE_CHANTIER56_20261203.md` | **Point d'entrée de reprise du chantier 56** |
| `docs/etudes/chantier56_confrontation/` | **46 fichiers** : scripts, sorties brutes, log de suite |

### §22.7 — Garanties vérifiées à ce jalon

| Contrôle | Résultat `[MESURÉ]` |
|---|---|
| Tests É1 | **25/25 verts** |
| Suite complète | **`+4472 ~1: All tests passed!`**, 0 échec |
| `flutter analyze lib` | **No issues found!** |
| Diff `lib/` | **798 insertions, 0 suppression** |
| Fichiers IA protégés dans le diff | **aucun** (`grep -c` = 0) |
| Migration de schéma | **aucune** (`kVersionSchema` = 4, inchangé) |
| Exécuteur de purge SQLite | **aucun** |
| Fichiers d'étude | **46** — aucune suppression |
| Branche | **`main`** seule |
| Commit de ce jalon (R4) | **reporté au rapport final de sauvegarde** — un fichier ne peut pas citer son propre commit (règle §14.3-3). Il sera inscrit ici à la révision **R5** |

### §22.8 — Interdictions maintenues après ce jalon

Cette sauvegarde **ne constitue pas** une autorisation de développement.
Restent interdits sans décision écrite : modifier un mécanisme IA protégé (§3), migrer le
schéma, implémenter ou activer É1-C, passer à É4, fusionner M1 et M2, créer une branche
secondaire, rouvrir un chantier terminé.

**Fin §22.**

---

## §23 — CHANTIER 56 / É1-B — CLÔTURE (révision R5, 3 décembre 2026)

**Statut : É1-B TERMINÉ. É1 reste OUVERTE (É1-C non implémentée).**

### §23.1 — Résultats mesurés de la clôture

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Suite complète | **4 577 réussis, 1 skip historique, 0 échec** |
| Suites É1 (7 fichiers) | **130 réussis** |
| Suites protégées B1-T12 et F1–F6 | **479 réussis** |
| `flutter analyze lib` | **`No issues found!`** |
| Intégrité SQLite | `PRAGMA integrity_check` = `ok`, `foreign_key_check` = aucune violation |
| Version de schéma | **4 — inchangée** |
| Suppressions de pronostics | **aucune** |
| Fichiers IA protégés modifiés | **aucun** (`git diff` vide) |
| Fichiers d'étude | **46** — aucune suppression |

### §23.2 — Couverture historique complète par lots

`[MESURÉ]` Le défaut « chemin C figé sur les 90 derniers jours » est corrigé par
un **curseur durable** dans la table `meta` (clé `e1b_rapprochement_curseur`),
qui recule de **exactement 90 jours** par lot réussi — recouvrement nul, trou
nul — jusqu'à la plus ancienne ligne **réellement présente**, puis repart du
présent. Les 90 jours sont une **durée de conservation**, jamais une **limite de
recherche**.

`[MESURÉ]` Trois garanties de non-blocage : (a) l'avancement est écrit dans la
branche de **succès**, jamais dans le `finally` ; (b) si le lot suivant
dépasserait le fond réel, retour au présent ; (c) **si le fond est
indéterminable, retour au présent également** (défaut réel reproduit puis
corrigé — voir §23.8).

### §23.3 — Les trois chemins

| Chemin | Propriétaire | Réseau | Rôle |
|---|---|---|---|
| **A** | `ServiceGainsTardifs` | oui (chargeur injectable) | autorité des gains tardifs et de la décision B1-T12 |
| **B** | `ZoneTurfService._capturerArriveesOfficielles` | oui | capture L0 + raccordement des **courses admises** dans ce processus |
| **C** | `ZoneTurfService._rapprocherHistoriqueE1B` | **non** | couverture historique sur les preuves **déjà en base** |

`[DÉRIVÉ]` Aucun chemin ne remplace les deux autres ; C ne fait aucune requête
réseau et ne lit que SQLite.

### §23.4 — Priorité des véritables actualisations PMU

`[DÉRIVÉ]` Une réponse PMU **définitive** remplace une réponse **provisoire**
(`resultat_officiel_repository.dart:728`). Deux arrivées **définitives**
divergentes ne s'écrasent pas : le résultat **local est conservé** et un
`conflitDefinitif` est enregistré (`:745-761`). Le même fait donne une fusion des
rapports (`:762-773`).

### §23.5 — Protection contre les anciennes archives

`[DÉRIVÉ]` Une preuve **L0** n'est jamais auto-suffisante : `_decoderShard`
n'applique pas `estArriveeDefinitiveComplete`. Une entrée L0 présente mais **non
admise dans ce processus** n'est jamais traitée par le chemin B
(`PreuveDefinitifL0.admisDansCeProcessus`). Une arrivée provisoire ne rattache
**rien** (test U7).

### §23.6 — Gestion des contradictions

`[DÉRIVÉ]` Une contradiction est **conservée**, jamais résolue silencieusement :
`StatutRaccordement.contradictionConservee`, `RapportRaccordement.conflits`,
ligne écrite dans la table `conflits`. Aucune publication n'est datée, donc
aucune chronologie n'est inventée.

### §23.7 — Protection transactionnelle et reprise

`[DÉRIVÉ]` Écriture atomique via `depot.transaction()` avec **relecture sous
verrou** ; `_ZoneTxn` pour l'imbrication réelle, `_chaineTransactions` pour la
sérialisation. Un reset survenu pendant le traitement **interdit** l'état
`termine` (S1). Un échec déclare `interrompu` et **n'avance pas** le curseur
(S3, R4, R5). La progression survit au redémarrage (R6, R7).

### §23.8 — Défaut réel reproduit et corrigé en clôture

`[MESURÉ]` Base dont **aucune** date n'est exploitable ⇒ le curseur reculait
sans borne : `90 → 180 → 270 → 360 → 450` sur cinq passages « terminés »,
chacun examinant une fenêtre de plus en plus **vide**. **Cause** : la remise à
`'0'` était conditionnée par `plusAncienne != null`. **Correction minimale** :
si le fond est indéterminable, retour au présent — « **le doute conserve** ».
Aucune date inventée, aucune suppression, aucune erreur présentée comme un
succès. Couvert par le groupe **W** (6 tests, W1–W6).

### §23.9 — B1-T12 sur le chemin réel

`[MESURÉ]` Les trois situations sont démontrées par U1–U7 sur
`ServiceGainsTardifs.appliquerCourse` réelle : CAS B (identique ⇒
`appliqueEtNotifie`, 1 notification), CAS C (divergent ⇒ `divergenceNotifiee`,
Accepter/Refuser, aucune décision automatique), CAS A (aucun gain manuel ⇒
`appliqueSilencieusement`, **aucune** notification). U5 prouve l'absence de
doublon, U6 la persistance de l'attente, U7 le refus d'une arrivée provisoire.

### §23.10 — Intégrité de l'IA

`[MESURÉ]` V1/V2/V3 : empreinte de **tout l'état IA persisté** identique
avant/après, avec **contrôle positif** (V3) prouvant que l'empreinte détecte une
vraie modification. Aucun accesseur ajouté à `ia_memory_service.dart`.

### §23.11 — Performances mesurées (SYNTHÉTIQUES)

`[MESURÉ]` M1 : 2 lectures / 1 écriture / 1 transaction, 40 ms. M2 : 90 lectures
pour 90 jours (180 lignes), 0 écriture sans preuve, 139 ms. M2b : 0 lecture sur
intervalle refusé. **M2c** : curseur à `90` après un lot sur **300 lignes**,
122 ms.

`[DÉRIVÉ]` **Ces mesures portent sur le volume effectivement construit dans les
tests.** Ce ne sont **pas** des garanties de performance maximale sur les futures
archives.

### §23.12 — Rectification : le plafond de 600 ne borne pas la table

`[MESURÉ]` `_maxPronostics = 600` est propre à la **mémoire IA active**
(`ia_memory_service.dart:181`) et n'est référencé par aucune requête SQLite.
**Preuve** : 700 pronostics insérés, **700 comptés** (dont 650 avec
`resultat_officiel`). Aucun `DELETE FROM pronostics` dans `lib/`. Aucun `LIMIT`
sur la lecture. La table est donc **sans borne de volume**, et les pronostics
archivés sont conservés **sans limite de durée** (D8).

### §23.13 — Limites résiduelles acceptées

Mesures synthétiques. Concurrence démontrée dans un seul isolate. Aucune
information permettant d'établir la chronologie de publication de deux réponses
PMU contradictoires. État IA vérifié par le disque, sans accès aux états purement
en RAM. Aucun accès supplémentaire aux fichiers IA protégés.

### §23.14 — Point d'arrêt

**É1-B est terminée.** É1 reste **ouverte** : É1-C (conception de la purge
SQLite) n'est **pas** implémentée, et ne doit pas l'être sans décision écrite.
Restent interdits sans décision : écrire un exécuteur de purge SQLite, supprimer
un pronostic, modifier un mécanisme IA, modifier une règle financière, migrer le
schéma, passer à É4, créer une branche secondaire, pousser sur GitHub.

**Fin §23.**

---

## §24 — CHANTIER 56 / CADRE DES OUTILS DE VÉRIFICATION FUTURS (révision R6, 3 décembre 2026)

### §24.0 — Statut et portée de cette section

Cette section **n'ouvre aucun chantier**. Elle enregistre des **décisions validées** et
des **réflexions non arbitrées**, conformément à la distinction exigée.

`[DÉCLARÉ]` **Aucune ligne de `lib/` n'a été modifiée pour produire cette section.**
`git diff --stat lib/` est **vide** au moment de la rédaction.

**Ce qui est décidé ici ne modifie aucun ordre de chantier (§24.3 le confirme).**
**Ce qui est réflexion ici n'autorise aucune fonctionnalité (§24.5).**

---

### §24.1 — ARCHITECTURE À TROIS MÉCANISMES — RAPPEL NORMATIF

`[DÉCLARÉ]` Trois niveaux distincts, à ne jamais confondre :

| | Mécanisme | Contenu | Apprentissage |
|---|---|---|---|
| **A** | **IA actuelle** | 19 critères, poids adaptatifs, apprentissage, descente de gradient, TOP3, évaluation de performance | **propre, actif** |
| **B** | **Pronostic IA + PMU** | Réutilise le calcul IA ; paramètres **figés à t₀** ; mise à jour des informations avant course ; mise à jour du classement jusqu'à **T−10** ; auras et explications ; historisation et évaluation indépendantes | **AUCUN** |
| **C** | **Futur agent IA indépendant** | Mémoire, raisonnement et apprentissage **propres** ; exploite les deux pronostics, le laboratoire IA, les statistiques, les outils de diagnostic ; détecte les occasions de pari ; analyse risque et ROI ; conseille et explique ; **local, sans API externe ni abonnement** | propre, **mais jamais sur A ni sur B** |

`[MESURÉ]` **B n'est pas une seconde IA autonome.** Il réutilise le calcul de A avec des
paramètres gelés. La synergie A+B **est déjà** le pronostic IA + PMU : il n'y a pas lieu de
parler de « seconde IA » pour B.

`[MESURÉ]` **C n'existe pas.** Aucun fichier de `lib/` ne porte de nom d'agent indépendant.
Aucune capacité de C n'est implémentée.

---

### §24.2 — ADAPTATION DES OUTILS AUX DEUX PRONOSTICS — **DÉCISION VALIDÉE**

`[DÉCLARÉ]` **Principe validé :** tous les outils d'analyse pertinents doivent être
adaptés pour fonctionner avec **les deux** mécanismes issus du chantier 56 —
le pronostic IA **et** le pronostic IA + PMU.

Outils explicitement visés par la décision :

| Outil | Adaptation attendue |
|---|---|
| Laboratoire IA | comparer les deux pronostics sur les mêmes courses |
| Statistiques IA | deux jeux d'indicateurs, séparés |
| Statistiques générales | deux populations, jamais fusionnées |
| IA interactive | **outil à remplacer** — voir réserve R-24.1 ci-dessous |
| Outils de vérification | vérifier chaque mécanisme séparément |
| Outils de test | couvrir les deux chemins |
| Outils d'évaluation | Mode 1 / Mode 2 / Mode 3 (§24.2.2) |
| Outils de diagnostic | localiser le défaut dans l'un **ou** l'autre |
| Outils de simulation | simuler les deux, jamais l'un contre l'autre |
| Analyses historiques | deux historiques distincts |
| Analyses de ROI | mises unitaires identiques |
| Analyses d'erreurs | attribuer l'erreur au bon mécanisme |
| Détection de dérive | deux détections séparées |

`[DÉCLARÉ]` **Cette liste n'est pas limitative.** L'audit global devra inventorier les
autres outils adaptables. Les outils **exclusivement dédiés à l'apprentissage** conservent
leur responsabilité d'origine et **ne sont pas adaptés**.

#### §24.2.1 — Réserve R-24.1 — « IA interactive » n'existe pas

`[MESURÉ]` Recherche `ia_interactive|IaInteractive` dans `lib/` : **0 occurrence**.
L'expression « IA interactive » désigne donc **une chose absente du code**. Elle est
enregistrée ici comme **intention à clarifier**, et **non** comme un outil à adapter.
`[HYPOTHÈSE]` L'intention visait probablement un écran de dialogue avec l'IA. **Statut :
à préciser par l'utilisateur avant toute action.**

#### §24.2.2 — Les trois modes d'évaluation — **DÉCISION VALIDÉE**

`[DÉCLARÉ]` Trois modes, et trois seulement :

| Mode | Objet |
|---|---|
| **Mode 1** | évaluation **indépendante** du pronostic IA **initial** |
| **Mode 2** | évaluation **indépendante** du pronostic **actualisé** |
| **Mode 3** | **comparaison et complémentarité** sur les mêmes courses, à conditions identiques |

`[DÉCLARÉ]` Le Mode 3 doit mesurer : convergences, divergences, améliorations,
dégradations, classements inchangés, performance par discipline / hippodrome / conditions
de course / type de pari, pertinence des outsiders, **pertinence des auras jaune et
orange**, rentabilité théorique à mises identiques, et les situations où chaque pronostic
est plus pertinent.

`[DÉCLARÉ]` **Le Mode 3 est un mode d'évaluation. Ce n'est pas un troisième moteur de
pronostic.** Cette précision est normative.

---

### §24.3 — ORDRE DES CHANTIERS — **INCHANGÉ**

`[DÉCLARÉ]` L'ordre précédemment validé est **conservé sans modification** :

```
chantier 56
  → autres chantiers prévus
  → audit total de l'application
  → les trois blocs de vérification (Bloc 1 / Bloc 2 / Bloc 3)
  → tests sur 10 jours
  → comparaisons avec le laboratoire IA
  → adaptations des outils
  → futur agent IA indépendant
  → affichage adaptatif et zoom tactile global
  → compatibilité smartphones et tablettes
  → compte utilisateur et synchronisation multi-appareils   ← DERNIER
```

`[DÉCLARÉ]` **Aucune de ces adaptations n'est développée pendant É1-C.** Ce document
n'anticipe rien : il enregistre.

---

### §24.4 — EXTENSIONS DES BLOCS DE VÉRIFICATION — **DÉCISION VALIDÉE**

#### §24.4.1 — Bloc 1 — extension à vérifier lors de l'audit total

`[DÉCLARÉ]` Le Bloc 1 reste **CLOS et NE DOIT PAS ÊTRE ROUVERT** dans son périmètre
d'origine (§6.1). L'extension ci-dessous est un **ajout**, pas une réouverture :

| # | À vérifier |
|---|---|
| B1-E1 | intégrité de l'IA (19 critères, poids, formules) |
| B1-E2 | **séparation effective des deux mécanismes** |
| B1-E3 | exactitude des calculs du pronostic actualisé |
| B1-E4 | **absence d'apprentissage** sur le second pronostic |
| B1-E5 | pertinence des mises à jour (t₀ → T−10) |
| B1-E6 | qualité des évaluations |
| B1-E7 | fiabilité des indicateurs de performance |
| B1-E8 | **absence de dérive** |
| B1-E9 | **reproductibilité** des analyses |

`[DÉCLARÉ]` **Aucune modification automatique de paramètre.** Toute amélioration doit être
**démontrée** puis **soumise à validation**.

#### §24.4.2 — Bloc 3 — extension à vérifier lors de l'audit total

`[DÉCLARÉ]` Vérifier la cohérence **de bout en bout** : écrans, onglets, menus, fenêtres,
profil, historiques, imports, exports, sauvegardes, restaurations, statistiques,
navigation, affichage des résultats. **Aucun outil pertinent ne doit être oublié.**

L'audit du Bloc 3 doit couvrir **100 % de l'application**. Aucun écran, outil ou
mécanisme ne doit être omis de la couverture.

**Contrôle demandé — réflexion « sauvegardes JSON » (voir §24.11) :** la
comparaison des quatre formats de sauvegarde et la mesure de leurs effets
appartiennent au **Bloc 3**. Elles y seront instruites, **aucune modification
n'étant autorisée d'ici là**.

#### §24.4.3 — Bloc 2 — analyse, statistiques et outils de contrôle

`[DÉCLARÉ]` **Complément d'inscription.** Le Bloc 2 n'avait pas de sous-section
propre : il est décrit ici pour ne plus dépendre d'une mention implicite.

Vérification et adaptation de **tous** les outils pertinents :

| Outil | À instruire au Bloc 2 |
|---|---|
| **Laboratoire IA** | cohérence des valeurs de comparaison (1.40 / 1.30 / 0.0), reproductibilité |
| **Statistiques IA** | exactitude, absence de biais de sélection |
| **Statistiques générales** | cohérence avec les données de production |
| **Outils de vérification** | couverture réelle des contrôles |
| **Outils de test** | non-régression, absence d'assertion affaiblie |
| **Outils d'évaluation** | mesure de l'avantage prédictif |
| **Outils de diagnostic** | capacité à révéler un défaut, pas à le masquer |
| **Analyse des erreurs** | ventilation par cause, pas seulement par volume |
| **Analyse du ROI** | justesse des gains, chaîne financière officielle |
| **Conseil IA** | reprise de ses fonctionnalités utiles (voir §24.5.2.1) |

**Évaluation des quatre références temporelles** — exigence inscrite :

| Réf. | Objet |
|---|---|
| **1** | **IA initiale à t₀** |
| **2** | **PMU seul à t₀** |
| **3** | **IA + PMU à T−10** |
| **4** | **PMU seul à T−10** |

⚠️ **Le PMU seul est une référence comparative, pas un troisième moteur de
pronostic.** Il ne produit aucun pronostic affiché et n'apprend rien
(§24.5.1, principe déjà arbitré).

Les **études de complémentarité et de synergie** entre les deux mécanismes sont
conservées et instruites au Bloc 2. Aucune décision métier automatique n'en
découlera : toute conclusion devra être **démontrée** puis **soumise à validation**.

---

### §24.5 — RÉFLEXIONS NON ENCORE ARBITRÉES

`[DÉCLARÉ]` **Rien dans cette sous-section n'est autorisé.** Ces points sont instruits, pas
décidés. Ils sont enregistrés pour ne pas être perdus, et pour ne pas être présentés comme
des fonctionnalités acquises.

#### §24.5.1 — R-24.2 — Référence « PMU seule » : **PRINCIPE RETENU**

**Statut : PRINCIPE ARBITRÉ le 4 décembre 2026. Aucune implémentation.**

> ⚠️ **Arbitrage rendu.** Le **principe** d'une référence comparative « PMU
> seule » est **retenu** pour les futurs outils d'analyse. Ce qui reste ouvert
> est la **méthode technique**, pas l'opportunité.

Ce que la référence PMU seule **est** :

- une **référence comparative** d'évaluation ;
- un **outil de mesure** de l'avantage prédictif de nos mécanismes face au
  marché.

Ce que la référence PMU seule **n'est pas** :

- **pas** une troisième IA ;
- **pas** un moteur de pronostic ;
- **pas** un troisième pronostic visible dans les écrans habituels ;
- **pas** un objet d'apprentissage (aucun apprentissage, aucun coefficient).

**Aucun mécanisme de fusion supplémentaire n'est créé.** Le « Pronostic IA + PMU »
**est déjà** la synergie entre l'IA et les informations actualisées : il n'y a
rien à ajouter.

**Méthode retenue** : le **classement par cotes croissantes** constitue la
première référence comparative, simple et pertinente. Aucune formule complexe
n'est validée.

`[RECTIFICATION]` Mon argument antérieur selon lequel la redondance partielle
avec `_scoreCote` « réduirait fortement l'intérêt » de la référence PMU seule
**est écarté**. Il était de surcroît fragilisé par mes propres mesures
(`_scoreCote` sature à 34,6 % sur le plancher 10.0, donc le classement par
cotes et le classement `_scoreCote` **ne coïncident pas**). La comparaison
reste pertinente : elle mesure un avantage face au marché, sans prétendre
démontrer la contribution causale de chaque critère.

**Ce qui reste à démontrer** (non arbitré, non implémenté) : probabilités
implicites normalisées, évolution des cotes, `nombreIndicateurTendance`. Leur
sémantique n'est pas établie. **Aucun nouveau coefficient n'est validé.**

#### §24.5.2 — R-24.2bis — « IA interactive » : IDENTIFIÉE — c'est **Conseil IA**

**Statut : IDENTIFICATION MESURÉE le 4 décembre 2026. Aucun développement, aucun audit.**

> `[RECTIFICATION]` Une conclusion antérieure de ce chantier affirmait que
> « l'IA interactive n'existe pas dans l'architecture ». **Cette conclusion était
> fausse.** L'utilisateur recevait des notifications calculées par l'IA ; il avait
> raison contre moi. La fonctionnalité existe, elle est active, et elle est
> documentée ligne par ligne dans `docs/RECHERCHE_IA_INTERACTIVE_CHANTIER56.md`.

**Identification `[MESURÉ]`** : la fonctionnalité est **« Conseil IA »**.

| Élément | Emplacement |
|---|---|
| Type d'alerte | `AlertType.conseilIA` — `alert_service.dart:90` |
| Libellé affiché | `'🎯 Conseil IA'` — `:105` (couleur `0xFF4CAF7D` `:120`, icône `Icons.stars` `:135`) |
| Producteur | `recalculerCoursesConseilIA` — `:2957` |
| Filtrage par critères | `_filtrerCoursesSelonCriteresConseils` — `:2928` |
| Anti-doublon | `verifierNouvellesCoursesConseilIA` — `:2870` |
| Déclencheur | `data_refresh_service.dart:950-959` (à chaque rafraîchissement, ~15 min) |
| Émission | `_addAlert` `:1579` → `_sendNativeNotification` |
| Persistance | `conseil_ia_notifies_v1` (`:2789`), `conseil_ia_resume_date` (`:2791`) |
| Score employé | `c.partantsParRangIA.first.scoreIA` (`:3001`) |

**Qualification exacte** `[DÉRIVÉ]` : interactivité de **configuration** et de
**notification** — **pas** une interactivité de dialogue. Aucun échange
conversationnel n'existe.

---

#### §24.5.2.1 — Ce que le futur agent IA indépendant devra REPRENDRE de Conseil IA

**Décision `[DÉCLARÉ]` du 4 décembre 2026.** À l'ouverture du chantier de
l'agent, les éléments suivants devront être **réutilisés**, jamais réinventés :

| # | Élément à reprendre | Ce qu'il contient déjà |
|---|---|---|
| 1 | **Critères de conseil** | `conseils_filtres_actifs`, `conseils_filtres_types_paris`, `conseils_filtres_hippodromes`, `conseils_filtres_disciplines`, `conseils_filtres_confiance_min` |
| 2 | **Réglages utilisateur** | `_config.activerConseilIA` (défaut `true`, `alert_service.dart:352`), remise à zéro quotidienne (`conseil_ia_resume_date`) |
| 3 | **Mécanismes de détection** | `recalculerCoursesConseilIA` `:2957` (3 états : OFF → vide ; ON sans critères → toutes les courses IA ; ON avec critères → filtrées) |
| 4 | **Notifications** | `_addAlert` `:1579` → `_sendNativeNotification`, canaux natifs déjà en place |
| 5 | **Persistance** | clés `conseil_ia_notifies_v1`, `conseil_ia_resume_date` |
| 6 | **Protection anti-doublon** | `_conseilIANotifies` indexé `'${nom}_${lieu}'` + `_coursePasseFiltreByCourseKey` |
| 7 | **Connexions avec notre IA** | score lu : `c.partantsParRangIA.first.scoreIA` |

**Interdiction explicite `[DÉCLARÉ]`** : l'agent **ne doit pas** construire un
second canal de notification. Doubler la chaîne créerait deux sources de vérité
pour un même conseil.

---

#### §24.5.2.2 — Ce qui est exigé à l'AUDIT GLOBAL, et pas maintenant

**Reporté à l'audit global `[DÉCLARÉ]`.** À ce moment-là, et seulement à ce
moment-là, devront être vérifiés :

- les **écrans de configuration** de Conseil IA ;
- ses **accès dans les menus** et dans le **PROFIL** ;
- ses **actions** et ses **destinations de navigation**.

**Interdictions en vigueur aujourd'hui `[DÉCLARÉ]`** :

- **ne pas développer** Conseil IA ;
- **ne pas le modifier** ;
- **ne pas réaliser son audit complet** maintenant ;
- **aucune ligne de `alert_service.dart` n'a été touchée** dans ce chantier.

`[MESURÉ]` État vérifié : `alert_service.dart` n'a fait l'objet d'**aucune**
modification dans le chantier 56 — il a seulement été **lu**, pour identifier la
chaîne.

Question posée : mesurer la **valeur ajoutée réelle de l'IA** face au marché, en comparant
trois références : (1) IA initiale, (2) PMU seule, (3) IA + PMU.

`[DÉCLARÉ]` Le demandeur a lui-même relevé que **les trois références ne sont pas
indépendantes**, l'IA initiale utilisant déjà des données PMU, notamment les cotes.

**Étude complète : `docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md`.** Résultats saillants,
tous `[MESURÉ]` sur le corpus du dépôt :

| # | Mesure | Valeur |
|---|---|---|
| M-1 | poids brut des 19 critères | **Σ = 1,26** (19 valeurs) |
| M-2 | part de poids **certainement** issue du marché (`cote` 0,08 + `mouvCote` 0,06) | **11,11 %** du poids brut |
| M-3 | idem, divergence incluse (0,04) | **14,29 %** |
| M-4 | monotonie de `_scoreCote` en la cote | **0 violation** sur 2 988 points |
| M-5 | cotes écrasées au plancher (score identique 10,0, c ≥ 20,82) | **156 / 451 = 34,6 %** |
| M-6 | overround Σ(1/cote) par course (44 courses) | min 1,0969 · médiane **1,1533** · max 1,1803 |
| M-7 | disponibilité des cotes — champ présent | 463 / 471 (98,3 %) direct · 462 / 471 (98,1 %) référence |
| M-8 | disponibilité des cotes — **valeur réellement exploitable** | **451 / 471 (95,8 %)** · **450 / 471 (95,5 %)** |
| M-9 | écart `direct − référence` | médiane **31,17 min** · direction **unanime 462 / 462** |
| M-10 | position de la **cote directe** vs le départ | **249 / 249 mesures APRÈS le départ** (médiane −1,0 min) |
| M-11 | position de la **cote de référence** vs le départ | médiane **30,0 min AVANT** (n = 249) |
| M-12 | `nombreIndicateurTendance` | présent, **0 lecture dans `lib/`** · 88 / 450 à 0,0 |
| M-13 | `coteDirect` dans `pmu_models` | lu **uniquement** par `coteAffichee` (affichage) |

`[DÉRIVÉ]` Conséquences, énoncées sans adoucissement :

1. **Une référence PMU seule ne serait pas indépendante** de l'IA (M-2, M-3).
2. **L'IA consomme la cote directe, qui est post-départ** (M-10). Tout pronostic IA
   enregistré aujourd'hui incorpore une information postérieure au départ.
3. **Un classement par cote est déjà, aux saturations près, dans l'IA** (M-4), mais l'IA
   **écrase 34,6 % du champ** (M-5) — c'est le seul argument favorable mesuré.
4. **Le pronostic IA initial figé n'existe pas** : `insererPronostic` n'a qu'un appelant
   (`depot_pronostics_externes.dart:385`), et c'est le pronostic externe. **M1, M2 et M3 ne
   sont donc pas calculables aujourd'hui**, quelle que soit la référence retenue.
5. **Une variante t₀ et une variante T−10 sont nécessaires**, pas superflues : sans elles,
   la comparaison mesurerait 31 minutes de marché au lieu de la qualité des mécanismes.

`[DÉCLARÉ]` **Décision : aucune.** Ce point reste une **réflexion non arbitrée**.

#### §24.5.2 — R-24.3 — Affichage d'un troisième pronostic dans l'application

**Statut : RÉFLEXION OUVERTE. Défavorable en l'état, sans décision de rejet.**

`[DÉRIVÉ]` Trois obstacles mesurés : non-indépendance (M-2, M-3), incohérence temporelle
(M-10), et interdiction d'un troisième moteur sans décision explicite.

`[HYPOTHÈSE]` Une simple **mention informative** du type « le marché donnait X en favori »
serait sans danger (affichage de donnée, pas de pronostic). **Statut : à arbitrer.**

#### §24.5.3 — R-24.4 — Sémantique de `nombreIndicateurTendance`

**Statut : RÉFLEXION OUVERTE.** Signal publié, jamais lu, **non documenté dans le dépôt**.
Aucun usage ne peut être proposé avant que sa signification ne soit établie.

---

### §24.11 — R-24.5 — OPTIMISATION DES SAUVEGARDES JSON — **RÉFLEXION À INSTRUIRE AU BLOC 3**

> **STATUT : À ÉTUDIER — AUCUNE MODIFICATION AUTORISÉE — DÉCISION CONDITIONNÉE À
> UNE PLUS-VALUE MESURÉE.**
>
> Ceci est une **réflexion**, pas une décision de développement. **Aucune
> modification du système de sauvegarde actuel n'est autorisée** tant que la
> plus-value n'a pas été démontrée puis validée.

#### §24.11.1 — Objet de la réflexion

Étudier l'opportunité d'une sauvegarde **optimisée** qui conserverait :

- l'**intégralité des acquis de l'IA** ;
- les **valeurs des poids** au moment de la sauvegarde ;
- l'**évolution des poids** ;
- les **seuils** ;
- les **états adaptatifs** nécessaires ;
- les **compteurs d'apprentissage** ;
- les **connaissances acquises** ;
- les **éléments essentiels du compte et du profil** ;
- les **réglages** ;
- les données nécessaires à une **restauration fiable** ;
- **éventuellement les 12 derniers mois** d'historique détaillé.

Étudier aussi la possibilité de conserver des **bilans cumulés** pour les années
antérieures.

#### §24.11.2 — Limite indissociable de cette réflexion

> ⚠️ **Aucune réduction de l'historique conservé DANS L'APPLICATION n'est
> autorisée par cette réflexion.**

La réflexion porte **exclusivement** sur le **contenu éventuel d'une sauvegarde
optimisée**. L'application continue de tout conserver. Confondre les deux serait
un défaut grave : une sauvegarde plus légère n'est pas une purge.

#### §24.11.3 — Comparaison exigée au Bloc 3

| # | Format à comparer |
|---|---|
| 1 | Sauvegarde JSON **actuelle** |
| 2 | Sauvegarde JSON actuelle **compressée** |
| 3 | Sauvegarde **optimisée 12 mois** |
| 4 | Sauvegarde optimisée 12 mois **compressée** |

#### §24.11.4 — Ce qu'il faudra **mesurer réellement**

Taille de chaque sauvegarde · **gain absolu en Mo** · **gain en pourcentage** ·
temps d'exportation · temps de restauration · consommation de RAM · conséquences
sur l'**apprentissage** · sur les **statistiques** · sur le **laboratoire IA** ·
sur les **historiques** · sur la future **synchronisation multi-appareils**.

#### §24.11.5 — Vérification impérative de restauration

Une restauration doit permettre de **reprendre exactement l'état d'apprentissage
sauvegardé** :
- **sans repartir de zéro** ;
- **sans apprendre deux fois** sur les mêmes résultats.

Étudier également l'intérêt de conserver une **sauvegarde intégrale** en
complément d'une éventuelle sauvegarde optimisée.

#### §24.11.6 — PRINCIPE IMPÉRATIF — ne pas complexifier sans gain

> **Si le gain de place ou la plus-value réelle est négligeable, CONSERVER LE
> SYSTÈME EXISTANT.**
>
> **Ne pas complexifier inutilement l'application.**

#### §24.11.7 — Éléments déjà mesurés, à réutiliser (pas à re-mesurer)

`[MESURÉ]` dans `CHANTIER_GLOBAL_RAPPORT_CONSOLIDE.md` — mesures **existantes**,
antérieures et indépendantes de cette réflexion :

| Élément | Mesure déjà consignée |
|---|---|
| Blob `ia_pronostics_v2_gz` (base64 de gzip de JSON) | 196 086 octets pour 600 pronostics |
| JSON décompressé (600 pronostics) | 689 790 octets |
| gzip seul | 147 062 octets → **ratio 4,69:1** |
| Surcoût du base64 | **×1,333** — « annule un tiers du gain du gzip » |
| Sérialisation compacte (indentation retirée) | **[CALCULÉ]** −8,2 % à −11,0 % |

**Conséquence `[DÉRIVÉ]`** : le point technique le plus rentable n'est
probablement pas la réduction du contenu, mais **le retrait du base64** sur le
gzip. C'est une **piste**, pas une conclusion : elle devra être mesurée au Bloc 3.

#### §24.11.8 — Arbitration prévue

`[DÉCLARÉ]` Les avis de **ChatGPT** et de **Genspark** seront confrontés avant
toute décision. **Aucune modification actuelle du système de sauvegarde.**

**Fin §24.11.**

---

### §24.6 — PRÉPARATION DU FUTUR AGENT IA INDÉPENDANT
`[DÉCLARÉ]` Décisions validées applicables à l'agent : comparer les deux pronostics,
exploiter leurs statistiques individuelles, étudier leur complémentarité, exploiter une
référence PMU seule **si elle est validée**, analyser les résultats historiques, identifier
forces et faiblesses de chaque mécanisme, détecter les dérives, évaluer les occasions de
pari, justifier ses conseils, proposer des améliorations **argumentées**.

`[DÉCLARÉ]` **L'agent ne modifie automatiquement ni les réglages de l'IA, ni ceux de
IA + PMU.**

`[MESURÉ]` **Aucun document de préparation n'existait.** Il est créé :
**`docs/PREPARATION_AGENT_IA_INDEPENDANT.md`**.

`[DÉRIVÉ]` **Quatre capacités sur dix y sont bloquées par un seul verrou** : l'absence du
pronostic IA initial figé. Le document le dit explicitement et ne décrit aucun algorithme.

#### §24.6.1 — Compatibilité matérielle de l'agent — **exigences inscrites (R10)**

> **Consigne exclusivement documentaire.** Aucun développement.

`[DÉCLARÉ]` Le **Samsung Galaxy S24 Ultra** (12 Go / 1 To) est **uniquement
l'appareil de référence**. Il **n'est pas** la cible, ni la configuration
minimale obligatoire, et l'agent **ne doit pas** être réservé aux Samsung.

**Périmètre visé** : smartphones et tablettes Android, **toutes marques**,
toutes tailles d'écran, toutes capacités de RAM et de stockage, différentes
puissances de processeur, différentes architectures. **Une seule APK** dans la
mesure du possible.

**Ce que l'agent devra identifier** : RAM disponible, stockage, puissance de
calcul, accélération matérielle, consommation énergétique, **température**,
niveau de batterie, **restrictions Android**.

**Ce qui pourrait être adapté** `[HYPOTHÈSE — à instruire]` : taille du modèle,
quantification, profondeur des analyses, tâches simultanées, fréquence des
recherches autonomes, vitesse, mémoire, ressources des expérimentations.

**Règle de non-régression** : aucune suppression arbitraire de fonctionnalité
essentielle. Un appareil moins puissant peut être **plus lent**, il n'est pas
**amputé**. Toute limitation **réellement constatée** doit être **expliquée à
l'utilisateur**. **L'agent ne doit jamais perturber l'IA hippique actuelle ni
rendre l'application inutilisable** — sur appareil insuffisant, l'application
hippique reste **entièrement fonctionnelle** et l'agent se **refuse proprement**.

**Portabilité des acquis** : mémoire, connaissances, apprentissages,
propositions, expérimentations, historiques, paramètres, conversations doivent
être transférables. **Un changement d'appareil ne doit pas obliger à repartir de
zéro.** ⚠️ **Condition d'architecture** : les acquis doivent être stockés **hors
des poids** du modèle — les poids ne sont **pas** portables entre architectures
ni entre quantifications. Ce choix conditionne toute la promesse de portabilité
et devra être tranché **avant** l'implémentation. S'impose aussi au futur
chantier de **synchronisation multi-appareils**, qui reste le **dernier**.

**Deux points factuels à ne pas perdre** (détail en
`PREPARATION_AGENT_IA_INDEPENDANT.md` §11.3 et §12.5) :

- **Aucune API Android standard** ne donne la puissance de calcul réelle ni la
  présence d'un NPU exploitable. `MEDIA_PERFORMANCE_CLASS` (**API 31+**),
  `isLowRamDevice()` (**API 19+**), `getCurrentThermalStatus()` (**API 29+**)
  existent ; l'adaptation « automatique » reste **approximative** sur ces points.
- **C'est la taille du modèle qui décide de la praticité d'une APK unique**, pas
  le code. Piste à instruire : modèle **téléchargé après installation**, adapté à
  l'appareil. **Aucune décision prise.**

#### §24.6.2 — Étude des trois niveaux de configuration — **à réaliser, non réalisée**

> **Statut : ÉTUDE À RÉALISER. Aucun niveau fixé aujourd'hui.**

| Niveau | Définition exigée |
|---|---|
| **Minimale** | agent **pleinement opérationnel**, performances acceptables — pas seulement « capable de démarrer » |
| **Recommandée** | fonctionnement **fluide**, **autonomie satisfaisante** |
| **Optimale** | **exploitation maximale** des capacités |

**Quinze grandeurs à relever pour chaque niveau** : version Android · RAM totale
**et disponible** · stockage · type et puissance du processeur · architecture ·
besoin GPU/NPU · taille du modèle · vitesse de raisonnement · temps de réponse ·
apprentissage autonome · expérimentation · **échanges vocaux** · batterie ·
**chauffe** · **arrière-plan**.

**Protocole** : tests représentatifs sur smartphones et tablettes **toutes
marques**, scénario identique, **au moins trois répétitions**, consignation de
l'appareil et de sa classe de performance. **Aucune valeur publiée sans son
intervalle ni son appareil de mesure** — leçon des mesures É1-C.

**À étudier explicitement** : comportement sur les appareils **sans les
ressources nécessaires** — l'application hippique doit rester **entièrement
opérationnelle**.

**Ce qui n'est pas affirmé** : aucune configuration minimale chiffrée, aucune
performance prévisible chiffrée, aucune garantie sur les fonctionnalités vocales
en entrée de gamme, aucune garantie de fonctionnement en arrière-plan durable.
**Aucune mesure n'a été faite sur appareil Android.**

#### §24.6.3 — Agent IA : apprentissage réel, mesure, architecture, rubrique (R11)

> **Consigne exclusivement documentaire.** Aucun développement. Détail complet
> dans `PREPARATION_AGENT_IA_INDEPENDANT.md` §13 à §19.

**EXIGENCE VALIDÉE — l'apprentissage ne se confond pas avec l'accumulation.**
Une accumulation de connaissances **ne constitue pas** une démonstration
d'apprentissage. L'agent devra construire ses **propres méthodes**, apprendre de
ses **expérimentations**, **réutiliser** ce qui a prouvé son efficacité,
**identifier ses limites**, **corriger ses erreurs**, **abandonner** les méthodes
inefficaces, améliorer son **raisonnement hippique**, et **mesurer objectivement
sa progression**.

**EXIGENCE VALIDÉE — mesure indépendante.** Comparer sept états : installation ·
après connaissances · après expérimentations · après usage prolongé · après
restauration · après changement de modèle · après changement d'appareil. Tests
sur **situations nouvelles, non utilisées pendant l'apprentissage** — sans quoi
la mesure démontrerait la mémoire, pas l'intelligence. **Trois jeux disjoints**
dont un **test aveugle gelé avant** l'apprentissage.

**ARCHITECTURE ENVISAGÉE — non arrêtée.** Séparer sept couches : modèle de
raisonnement · mémoire · connaissances · compétences · méthodes d'analyse ·
mécanismes d'apprentissage · outils de calcul et de vérification. Le modèle
devient **remplaçable** ; les acquis restent. ⚠️ **La séparation préserve les
acquis, pas la qualité du raisonnement** — l'écart devra être **mesuré**.

**HYPOTHÈSES À INSTRUIRE.** Quatre mécanismes d'apprentissage, **aucun écarté
prématurément** : mémoire augmentée · ajustement de poids · acquisition de
méthodes par génération et sélection · auto-critique. **Aucun n'est décidé.**

**PORTABILITÉ.** Pas de portabilité intégrale **sans démonstration**. Les
éléments non transférables (poids, ajustements) devront être **identifiés
précisément** et **déclarés** comme limites, jamais présentés comme des acquis
conservés.

**RUBRIQUE « AGENT IA »** — **immédiatement après « Accueil »**. Organisation
proposée (avis, non décidé) : Conversation (texte et voix) · Propositions
argumentées · Expérimentations · Mémoire et connaissances (dont **limites
identifiées**) · Journal d'activité · Progression · Validations · Paramètres et
permissions. **Désactivation totale en évidence** ; **progression affichant les
échecs autant que les réussites**.

**⚠️ Limite de significativité rappelée** : le corpus appariable du chantier 56
est de **22 courses / 249 participants** ; à cette taille **aucun écart modéré
n'est significatif**. Une progression observée là ne pourra pas être déclarée
démontrée sans élargissement du corpus.

**Aucune architecture définitive imposée. Aucune mesure effectuée. Aucune
amélioration affirmée. Aucun code.**

#### §24.6.4 — Agent IA : synthèse confrontée et clôture provisoire (R12)

> **Consigne exclusivement documentaire.** Détail complet dans
> `PREPARATION_AGENT_IA_INDEPENDANT.md` **§20**.

**PRÉPARATION DOCUMENTAIRE — CLOSE PROVISOIREMENT.** Suffisamment avancée pour le
moment. Elle sera reprise **lors de l'ouverture réelle du chantier de l'agent**.

**Quatre mécanismes d'apprentissage retenus POUR ÉTUDE — aucun adopté, aucun
exclu** : M-A mémoire augmentée · M-B ajustement des poids du modèle propre à
l'agent · **M-C génération et sélection autonome de méthodes (piste principale
partagée par les deux avis)** · M-D auto-critique et révision.

**Exigence nouvelle — renouvellement des évaluations** : prévoir des évaluations
sur **de nouvelles données**, pour éviter que l'agent ne s'adapte à un banc
devenu prévisible. `[DÉRIVÉ]` Un banc **gelé une fois pour toutes** devient
prévisible dès sa réutilisation : il faut **gel pour une campagne ET
renouvellement entre campagnes**. Le gel seul est contournable.

**Organisation de la rubrique — proposition fusionnée en 11 espaces** (non
imposés) : Tableau de bord · Conversation · Propositions · Expérimentations ·
Analyses hippiques · Contrôle et diagnostic · Mémoire et connaissances ·
Progression · Journal d'activité · Validations · Paramètres et permissions.

**Impératif non discutable** : **« Agent IA » immédiatement après « Accueil »**.
`[DÉRIVÉ]` La rubrique étant la **2ᵉ entrée**, elle doit s'ouvrir **sans rien
calculer au démarrage**.

**Cinq recommandations conservées** : arrêt total facilement accessible · limites
identifiées visibles · échecs présentés autant que réussites · ouverture rapide ·
**aucun impact sur l'application actuelle** si l'agent est désactivé ou
matériellement incompatible.

**Compatibility matérielle — exigences maintenues sans modification** : toutes
marques · une seule APK · **fonctionnement local sans API IA externe ni
abonnement** · configurations minimale / recommandée / optimale **à déterminer
par des tests** (aucune valeur fixée) · S24 Ultra = **référence uniquement** ·
portabilité à **démontrer** · application hippique **pleinement opérationnelle**
sur appareil incompatible. **Distribution des modèles : reste à étudier.**

**Limite maintenue** : ne pas prétendre à une amélioration démontrée lorsque le
volume de données est insuffisant (**22 courses / 249 participants**).

**Aucun développement. Aucune architecture définitive. Aucun code.**

---

### §24.7 — PROTECTIONS ABSOLUES — RAPPEL INTÉGRAL

`[DÉCLARÉ]` **Aucune modification de cette section n'est autorisée par le présent §24.**

Sont protégés, sans exception : les **19 critères IA** ; les **formules** ; les **poids
initiaux et appris** (Σ = 1,26) ; les **seuils IA** ; la **descente de gradient** ;
l'**apprentissage TOP3** ; l'**ELO** ; la **calibration** ; la **normalisation** ; le
**critère R et sa fenêtre de 30 minutes** ; `cascadeRecommandation` ; les **règles PMU** ;
les **calculs de gain** ; les **historiques d'apprentissage** ; le **pronostic initial de
fiche** ; `_purgerVieuxPronostics()` ; `_maxPronostics = 600` ; `_maxPronosticsAge = 90` ;
la **mémoire IA** ; la **sauvegarde et l'archivage** ; les **règles de notification** ; les
**règles B1-T12** ; `estExploitable` ; les **règles financières** ; le **format L0
historique**.

Fichiers à ne pas modifier : `ia_memory_service.dart`, `arrivee_officielle_service.dart`,
`main.dart` (**sauf l'unique ligne de branchement autorisée pour É1-C**) , `PontElo`.

---

### §24.8 — INTERDICTIONS MAINTENUES

`[DÉCLARÉ]` **Aucune seconde IA hippique autonome. Aucun nouvel apprentissage sur
IA + PMU. Aucun troisième moteur de pronostic sans décision explicite.**

Également interdits, sans changement : migration SQLite, ouverture d'É4, nouvelle table,
nouvel index, changement de schéma (reste **v4**), nouveau format L0, tables `c56_*`,
suppression réelle d'un pronostic, activation de la purge.

---

### §24.9 — CE QUE CETTE SECTION NE PROUVE PAS

- Elle **ne prouve pas** que la référence PMU seule est utile ou inutile. Elle enregistre
  des mesures et **laisse la décision ouverte**.
- Elle **ne prouve pas** que les outils existants suffiront. Leur adaptation **n'est pas
  faite**.
- Elle **ne prouve pas** que l'échantillon disponible (44 courses, 22 appariables à un
  horaire, 249 participants) permette une inférence statistique. **À cette taille, aucun
  écart modéré ne peut être déclaré significatif.**
- Elle **ne prouve pas** que la liste des outils du §24.2 est complète. Elle est
  **explicitement déclarée non limitative**.
- Elle **ne prouve pas** que `nombreIndicateurTendance` est un bon signal — seulement qu'il
  est inexploité et non documenté.

---

### §24.10 — POINT D'ARRÊT

**Aucun développement fonctionnel. Aucune interruption ni modification du périmètre
d'É1-C. Aucune modification des formules validées. Une seule branche : `main`.
Aucun push GitHub supplémentaire sans autorisation.**

**Fin §24.**

---

## §25 — CHANTIER 56 / É1-C — CLÔTURE (révision R7, 5 décembre 2026)

> Cette section **actualise** §22.1 (qui indiquait « É1-C — CONCEPTION DOCUMENTÉE
> UNIQUEMENT »), §22.2 (qui disait « aucun exécuteur de purge SQLite n'existe »)
> et §23.14. Les trois étaient exactes **à leur date**. Toutes les décisions de
> §22, §23 et §24 sont conservées.

### §25.1 — Statut réel des étapes

| Élément | Statut `[MESURÉ]` au 5 décembre 2026 |
|---|---|
| Chantier 56 — **É1-C** | **CLOSE — 161 tests verts — NON ACTIVÉE** |
| Chantier 56 — **É1 dans son ensemble** | **FERMÉE** (É1-A, É1-B, É1-C closes) |
| Chantier 56 — **É4 et suivantes** | **NON COMMENCÉES** |
| Purge réelle en production | **AUCUNE** (`kPurgeE1CActivatee = false`) |

### §25.2 — Ce qui a changé depuis §22.2

§22.2 affirmait trois choses. Voici leur statut exact :

| Affirmation §22.2 | Statut au 5 décembre 2026 |
|---|---|
| « Aucun exécuteur de purge SQLite n'existe » | **PÉRIMÉ** — `PurgePronosticsSqlite` existe, **désactivé** |
| « Le raccordement `resultat_officiel` est branché sur aucun déclencheur de production » | **TOUJOURS VRAI** (limite L5) |
| « Le volume de la table `pronostics` n'est pas mesuré » | **TOUJOURS VRAI** (limite R-1) |

**Conséquence :** §22.2 doit être lu comme « la protection **n'est toujours pas
active** », mais **plus** comme « rien n'existe ». La formulation exacte au
5 décembre est : *un exécuteur existe, il est testé sur 161 cas, il est durci
contre six défauts démontrés, et il reste **désactivé**.*

### §25.3 — Les défauts démontrés et corrigés

Ce tableau porte les **défauts du premier train** (F-1, F-2, E), corrigés aux
commits indiqués. Les **deux défauts du second train** — `L-F2-a` (disparition
du registre) et `L-F2-b` (recul d'horloge) — ont été corrigés ensuite au commit
`c7a84d4`, ce qui porte le total à **six**. Voir §26.2 et le §H/§I du
`RAPPORT_CLOTURE_E1C_CHANTIER56.md`.

| Réf. | Défaut | Commit | Effet mesuré |
|---|---|---|---|
| **F-1** | 4 `continue` silencieux dans `_decoderShard` ⇒ `parfaite` mentait ⇒ S4 « lue et vide » à tort | `9a934b8` | `[F1-B1-MESURE] supprimes=0 dep={l0: sourceDouteuse}` |
| **F-2** | `kMetaCurseur` inexistant ⇒ reprise au début à chaque passage | `6bfa568` | `[A5-MESURE] r2.supprimes=98` (reste du quota) |
| **F-2** | Aucun plafond **cumulé** | `6bfa568` | `[A2-CONCLUSION] 2 passages, 100 suppressions au total` |
| **E** | Quota autorisé depuis un instantané obsolète de début de passage | `4e8acca` | `[E1-MESURE] comptabilisées=28` (plafond 100) |
| **L-F2-a** | Registre disparu ⇒ indistinguable d'une première utilisation ⇒ quota de 100 restitué | `c7a84d4` | `[D6] marqueur présent < 24 h + registre vide ⇒ corrompu, quota 0, supprimes=0` |
| **L-F2-b** | Recul d'horloge ⇒ horodatages dans le futur ⇒ sortis de fenêtre ⇒ 100 suppressions de plus | `c7a84d4` | `[B4] dansFenetreApres=100, quota=0, supprimes=0` |

### §25.4 — R8 : la rectification du 4 décembre est confirmée

R8 (`ADMISSIBLE`) est **atteignable**, `[MESURÉ]` : producteur
`zone_turf_service.dart:732`, valeur `COURSE_ANNULEE` venue du PMU ;
`[Y3-MESURE] examines=1 admissibles=1 supprimes=1 parMotif={preuveAbsencePubliee: 1}`.
La conclusion antérieure « R8 est morte » est **fausse** et **retirée**.

### §25.5 — Garanties vérifiées à ce jalon

| Contrôle | Résultat `[MESURÉ]` |
|---|---|
| Tests É1-C (7 fichiers) | **161 / 161 verts, 0 échec** |
| `flutter analyze lib` | **No issues found!** |
| `PRAGMA integrity_check` | `ok` |
| `PRAGMA foreign_key_check` | `[]` (aucune violation) |
| `PRAGMA foreign_keys` | `1` (actives) |
| `user_version` / `kVersionSchema` | **4** / **4** |
| Tables `c56_*` | **0** |
| Fichiers protégés modifiés | **1 seul** : `arrivee_officielle_service.dart` (+91/−9, F-1 autorisé) |
| Les 6 autres fichiers protégés | **identiques** (`git diff --stat dfdd3e5 HEAD` vide) |
| Migration de schéma | **aucune** |
| Branche | **`main`** seule |

### §25.6 — Performance — chiffres bruts, sans arrondi

`[MESURÉ]` sur bac à sable FFI, **pas** sur Android de production :

| Volume | Simulation | Sous 1 500 ms |
|---|---|---|
| 600 | 287–367 ms | oui |
| 3 000 | 1 194–1 560 ms | limite, instable |
| 10 000 | 3 230–4 477 ms | **non** |

> ⚠️ Valeurs en **intervalle** (deux exécutions sur la même machine), jamais des
> constantes. Rectification complète en §26.4.

Le budget de 1 500 ms reste un **objectif technique**, pas une garantie.
`_maxPronostics = 600` borne la **mémoire IA active**, pas SQLite (`G-loi`).

### §25.7 — Limites résiduelles — à ne pas lire comme des succès

| Réf. | Limite | Preuve |
|---|---|---|
| **L-F2-a** | Disparition de la méta ⇒ quota de 100 restauré (indistinguable d'une première utilisation) | `D6` |
| **L-F2-b** | Recul d'horloge ⇒ quota rendu ; entrées non détruites, réactivées au retour | `B4` |
| **L-F2-c** | Registre corrompu ⇒ quota `0`, la purge **cesse** de progresser | `D3`, `D5` |
| **L-F2-d** | Multi-processus applicatif **non instrumenté** — aucune garantie déclarée | `[NON MESURÉ]` |
| **R-1** | Volume réel de `pronostics` inconnu | inchangé |
| **R-4** | `archive = 1` jamais produit par la production | inchangé |
| **R-5 / Z1** | Statut `COURSE_ANNULEE` écrasable par `upsertCourse` | inchangé |

### §25.8 — Point d'arrêt et interdictions maintenues

Inchangés : `kPurgeE1CActivatee = false`, politique des 90 jours, conservation
illimitée avec résultat officiel, conservation en cas d'incertitude, SQLite v4,
aucune migration, aucune table `c56_*`, branche `main` seule, aucun push,
aucun passage à É4.

Restent **interdits sans décision écrite** : modifier un mécanisme IA protégé
(§3), migrer le schéma, **activer** É1-C, passer à É4, fusionner M1 et M2,
créer une branche secondaire, rouvrir un chantier terminé.

**Fin §25.**

---

## §26 — CHANTIER 56 / É1-C — L-F2-a ET L-F2-b CORRIGÉS (révision R7, 5 décembre 2026)

> **Ajout.** Cette section complète §25. Elle lève les deux limites L-F2-a et
> L-F2-b que §25.7 listait comme résiduelles. Les décisions de §22 à §25 restent
> valides.

### §26.1 — Ce qui est périmé dans §25

| Réf. §25 | Affirmation | Statut |
|---|---|---|
| §25.5 | « 156 / 156 tests É1-C » | **PÉRIMÉ — 161** |
| §25.7 `L-F2-a` | « Disparition ⇒ quota de 100 restauré » | **CORRIGÉ** |
| §25.7 `L-F2-b` | « Recul d'horloge ⇒ quota rendu » | **CORRIGÉ** |
| §25.6 | « Coût d'exécution indépendant du volume » | **RECTIFIÉ — §26.4** |
| §25.1 à §25.4, §25.8 | inchangés | valides |

### §26.2 — Les deux derniers défauts corrigés

| Réf. | Défaut | Correction | Preuve `[MESURÉ]` |
|---|---|---|---|
| **L-F2-a** | Un registre disparu rendait un quota de 100, indistinguable d'une première utilisation | Méta `e1c_purge_derniere_suppression`, écrite **dans la transaction** de la suppression. Confrontation registre ↔ marqueur | `[D6-MESURE] quota=0` · `[D6b-MESURE] quota=100` (expiration) |
| **L-F2-b** | Un recul d'horloge de 2 h rendait 100 suppressions, les horodatages réels passant « dans le futur » | Borne haute de la fenêtre **supprimée** : `]maintenant − 24 h, +∞[`. Les horodatages futurs sont **comptés** | `[B4-MESURE] dansFenetre=100` (était `0`) |

**Aucune table nouvelle. Aucune migration. Schéma v4. Aucune dépendance externe.**

### §26.3 — Garanties vérifiées à ce jalon complet

| Contrôle | Résultat `[MESURÉ]` |
|---|---|
| Tests É1-C (7 fichiers) | **161 / 161 verts, 0 échec** |
| dont tests F-2 | **42 / 42 verts** |
| **Suite intégrale — 8 lots, 324 fichiers** | **4 738 réussis, 1 skip, 0 échec, 8/8 `EXIT=0`** |
| Fichiers de test | 324 inventoriés, **0 doublon, 0 omission** |
| `flutter analyze lib` | **No issues found!** |
| `PRAGMA integrity_check` | `ok` |
| `PRAGMA foreign_key_check` | `[]` |
| `PRAGMA foreign_keys` | `1` |
| `user_version` / `kVersionSchema` | **4** / **4** |
| Tables (`sqlite_master`) | **18** |
| Tables `c56_*` | **0** |
| Fichiers protégés modifiés | **1 seul** (`arrivee_officielle_service.dart`, F-1 autorisé) |
| Les 6 autres fichiers protégés | **identiques** (`git diff --stat dfdd3e5 HEAD` vide) |
| Migration de schéma | **aucune** |
| Branche | **`main`** seule, **aucun push** |

### §26.4 — RECTIFICATION de §25.6 (performances)

> **§25.6 était trop générale et doit être lue ainsi :** le coût d'exécution
> n'est **pas** indépendant du volume du stockage en général.

Le plafond `kPlafondSuppressionsParPassage` limite les **suppressions**, **pas
nécessairement** le nombre de pronostics **examinés**. Dans les scénarios mesurés,
la boucle s'arrête au plafond avant d'avoir parcouru tout le stock : c'est ce qui
borne le coût **dans ces scénarios**, et non une propriété générale.

Les six grandeurs à distinguer : **stock total**, **candidats examinés**,
**candidats admissibles**, **suppressions réalisées**, **budget consommé**,
**nombre de passages**. Tableau complet dans
`RAPPORT_CLOTURE_E1C_CHANTIER56.md` §K.

Le budget de 1 500 ms reste un **objectif technique** : dépassé en simulation
dès 3 000 lignes (1 194 à 1 560 ms selon la charge) et à 10 000 lignes
(3 230 à 4 477 ms). Bac à sable FFI, **pas** Android.

⚠️ **Les durées mesurées sont des INTERVALLES, jamais des constantes.** Deux
exécutions successives sur la même machine diffèrent. Seuls les **examens**, les
**suppressions** et les **passages** sont stables d'une exécution à l'autre.

### §26.5 — Limites résiduelles réelles — à ne pas lire comme des succès

| Réf. | Limite | Preuve |
|---|---|---|
| **L-F2-a′** | Disparition **simultanée** du registre et du marqueur ⇒ indiscernable d'une première utilisation. Aucun mécanisme existant ne permet de la détecter sans table ni migration | `D6d` |
| **L-F2-b′** | **Saut avant** de l'horloge ⇒ indiscernable d'une attente réelle. Comportement borné (jamais > 100), non empêché | `B4c`, `[HYPOTHÈSE]` |
| **L-F2-c** | Registre corrompu ⇒ quota `0`, progression suspendue | `D3`, `D5` |
| **L-F2-d** | Multi-processus applicatif **non instrumenté** — aucune garantie déclarée | `[NON MESURÉ]` |
| **R-1** | Volume réel de `pronostics` inconnu | inchangée |
| **R-4** | `archive = 1` jamais produit par la production | inchangée |
| **R-5 / Z1** | Statut `COURSE_ANNULEE` écrasable par `upsertCourse` | inchangée |

### §26.6 — Point d'arrêt et interdictions maintenues

Inchangés : `kPurgeE1CActivatee = false`, politique des 90 jours, conservation
illimitée avec résultat officiel, conservation en cas d'incertitude, SQLite v4,
aucune migration, aucune table `c56_*`, branche `main` seule, aucun push, aucun
passage à É4.

Restent **interdits sans décision écrite** : modifier un mécanisme IA protégé
(§3), migrer le schéma, **activer** É1-C, passer à É4, fusionner M1 et M2,
créer une branche secondaire, rouvrir un chantier terminé.

**Fin §26.**

---

## §27 — VALIDATION TECHNIQUE D'É1-C ET SAUVEGARDE DU JALON É1 (révision R8)

> **Cette section est une validation, pas une réouverture.** Aucune étude validée
> n'est reprise. Elle inscrit le statut définitif, la condition préalable
> d'activation et la liste des blocs futurs à ne pas perdre.

### §27.1 — Statut définitif du jalon É1

| Élément | Statut |
|---|---|
| **É1-A** — étude de conservation | **TERMINÉ** |
| **É1-B** — raccordement des résultats officiels | **TERMINÉ** |
| **É1-C** — implémentation et vérification technique de la purge SQLite | **TECHNIQUEMENT TERMINÉ ET VALIDÉ** |
| **Activation réelle de la purge** | **NON AUTORISÉE** — vérification opérationnelle **à prévoir** (§27.2) |
| **Prochaine étape technique** | **É4** — non engagée, soumise à validation |

Statut sans ambiguïté : É1 est **clos techniquement**. « Techniquement clos » ne
signifie **pas** « actif ». `kPurgeE1CActivatee = false` reste la valeur du code.

### §27.2 — Condition préalable d'activation — à ne jamais oublier

> ⚠️ **L'activation réelle n'est autorisée par aucune clôture technique.**

Elle exige, dans cet ordre, une **validation écrite explicite** après :

1. **Vérification du comportement représentatif sur l'appareil** — un passage
   réel observé sur un appareil, pas une simulation en bac à sable FFI ;
2. **Examen des résultats de simulation sur les données réelles** — les volumes
   de production sont **inconnus** (limite R-1) ; aucune extrapolation ne les
   remplace.

**Aucune suppression réelle ne doit être effectuée sans cette validation.**
Cette condition est inscrite ici **et** dans `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`
§XII.6, afin qu'elle ne se perde pas entre deux sessions.

Politique métier **inchangée**, non négociable :

- **Conservation illimitée** des pronostics portant un résultat officiel ;
- **Suppression après 90 jours** uniquement lorsque l'absence de résultat peut
  être établie **de manière fiable** ;
- **Conservation en cas d'incertitude**.

### §27.3 — Blocs futurs conservés — ne pas les perdre

Ces blocs restent **intégralement inscrits** dans cette feuille de route. Aucun
n'est annulé, fusionné ni repoussé par la clôture d'É1.

| Bloc futur | Où il est décrit |
|---|---|
| Blocs d'**audit** | chantiers d'audit de la feuille de route |
| **Laboratoire IA** | `RECHERCHE_IA_INTERACTIVE_CHANTIER56.md` |
| **Évaluation des deux pronostics** | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` |
| **Référence comparative PMU seule** | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` |
| **Quatre repères temporels** (T1 t₀, T2 T−10, T3 cote directe, T4 post-départ) | `ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` §17.2 |
| **Conseil IA** | feuille de route, chantier dédié |
| **Agent IA indépendant** | `PREPARATION_AGENT_IA_INDEPENDANT.md` |
| **Affichage adaptatif et zoom tactile** | feuille de route, chantier dédié |
| **Synchronisation multi-appareils** | **EN DERNIER** — ordre explicite à respecter |

**Ordre à respecter :** la synchronisation multi-appareils reste le **dernier**
bloc. Elle ne doit pas être avancée au motif qu'elle serait « simple ».

### §27.4 — Sauvegarde du jalon É1

La sauvegarde GitHub du jalon É1 est un **acte distinct** de la clôture
technique. Elle porte les **16 commits** locaux d'avance sur `origin/main`
(comptage Git : `git rev-list --count origin/main..HEAD`), sur la branche `main`
**unique**, sans force-push et sans réécriture d'historique.

**Fin §27.**

---

## §28 — SAUVEGARDE INTÉGRALE ET ÉTAT DE REPRISE (révision R9)

> Section de **conservation**, pas de développement. Elle enregistre l'état
> sauvegardé, les décisions à préserver et le point de reprise. Aucune exigence
> antérieure n'est supprimée ni reformulée.

### §28.1 — État de référence sauvegardé

| Élément | Valeur `[MESURÉ]` |
|---|---|
| Commit de référence | `a606dca6f72477b9898d1b2f48b639017298070f` |
| Branche | **`main`** unique |
| Tests réussis | **4 738** |
| Skipped | **1** (historique) |
| Échecs | **0** |
| Tests É1-C | **161 / 161** |
| Tests F-2 | **42 / 42** |
| `flutter analyze lib` | aucun problème |
| SQLite | **v4**, intégrité `ok`, aucune violation de clé étrangère |
| Tables | **18**, aucune `c56_*` |
| Fichiers d'étude | **46** |
| Fichiers suivis (dernière sauvegarde) | **1 314** |

### §28.2 — Décisions et exigences du chantier 56 — **à conserver intégralement**

Études mathématiques validées · formules retenues · **18 coefficients externes
non démontrés** · **β = 1** · **λ = 0** provisoirement au Niveau 1 · conditions
du futur **Niveau 2** · paramètres IA **figés à t₀** · **verrouillage à T−10** ·
mesures **M1, M2, M3** · règles des **auras jaunes et orange** · **fenêtres
explicatives** · **historiques** · règles de **conservation** · **intégration
transversale** dans toute l'application · protections contre les **recalculs
rétroactifs**.

> **`[DÉCLARÉ]` Notre IA actuelle reste la seule IA hippique qui apprend.**
> Le pronostic **IA + PMU réutilise ses mécanismes de calcul mais ne participe
> jamais à son apprentissage.** Aucune modification de ces décisions sans
> validation explicite.

### §28.3 — Activation de la purge — condition complète

`kPurgeE1CActivee = false` — **inchangé**. La validation technique d'É1-C **ne
constitue pas** une autorisation de suppression réelle.

Avant activation, **tout** ce qui suit est requis :

1. vérification représentative **sur l'appareil Android** ;
2. simulation **sur les données réelles** ;
3. **mesure des volumes réels** (limite R-1, toujours ouverte) ;
4. vérification des **performances** ;
5. vérification des **motifs de conservation et de suppression** ;
6. **validation explicite écrite**.

Politique inchangée : conservation **illimitée** avec résultat officiel ;
suppression à **90 jours** seulement si l'absence de résultat est établie de
manière **fiable** ; **conservation en cas d'incertitude**.

**Limites résiduelles maintenues** : `L-F2-a′` (disparition simultanée),
`L-F2-b′` (saut d'horloge avant), `L-F2-c` (registre corrompu), `L-F2-d`
(multi-processus), `R-1`, `R-4`, `R-5 / Z1`. Toutes restent documentées.

### §28.4 — Chantiers futurs conservés

Blocs d'audit **1 / 2 / 3** (§24.4) · tests sur **10 jours** · comparaisons du
**laboratoire IA** avec **1.40 / 1.30 / 0.0** · **agent IA indépendant** (mémoire,
raisonnement, apprentissage propres, **local sans API externe ni abonnement**,
détection des opportunités de paris, analyse des deux pronostics et des
références PMU, reprise des fonctionnalités utiles de **Conseil IA**,
conversationnel **textuel et vocal**, contrôle qualité) · **affichage adaptatif**
· **zoom tactile global** · compatibilité **smartphones et tablettes Samsung** ·
**une seule APK** · **compte utilisateur** · **synchronisation multi-appareils**.

**Ordre maintenu : le compte utilisateur et la synchronisation multi-appareils
restent LE DERNIER chantier.**

Réflexion **sauvegardes JSON** : §24.11 — *à étudier, aucune modification
autorisée, décision conditionnée à une plus-value mesurée*.

### §28.5 — Point de reprise et point d'arrêt

**Prochain chantier : É4 — Migration SQLite additive v4 vers v5.** Non engagé.

**Interdits maintenus** : activer la purge réelle · migrer le schéma · créer une
table `c56_*` · modifier un mécanisme IA · modifier un mécanisme financier ·
démarrer É4 sans validation de la sauvegarde et du ZIP · branche secondaire ·
force-push · réécriture d'historique · rouvrir un chantier validé sans défaut
démontré.

**Méthode rappelée** : une correction à la fois · aucune décision métier
automatique sans validation · stabiliser avant d'ajouter · vérifier les
véritables chaînes de production · ne pas masquer un défaut derrière une limite
documentaire · une seule branche `main` · push uniquement aux jalons validés.

**Fin §28.**

---

## §29 — MÉTHODE EN QUATRE LOTS ET ENGAGEMENT DU LOT 1 (révision R13, 5 décembre 2026)

### §29.1 — Ce qui change dans la méthode de travail

`[DÉCIDÉ]` Afin d'accélérer la réalisation du chantier 56 **sans diminuer la
qualité, la sécurité, la traçabilité ni la fiabilité**, les treize étapes sont
regroupées en **quatre grands lots**.

| Lot | Contenu | Statut au 5 décembre 2026 |
|---|---|---|
| **LOT 1** | **É4 complète** — sécurisation SQLite : É4-B2, B3, B4, C, D | **EN COURS** |
| **LOT 2** | É2 + É3 + É5 + É6 — pronostic IA + PMU et mesures comparatives | **NON ENGAGÉ** |
| **LOT 3** | É7 + É8 + É9 — historisation, conservation, affichage, intégration | **NON ENGAGÉ** |
| **LOT 4** | É10 + É11 + É12 — validation finale, performances, stockage | **NON ENGAGÉ** |

**Ce qui ne change pas.** Aucune décision fonctionnelle ou technique
précédemment validée. Les étapes existantes deviennent des **points de contrôle
internes** ; elles ne sont ni supprimées, ni fusionnées, ni requalifiées.

### §29.2 — Règles de la méthode

`[DÉCIDÉ]`

1. **Un rapport complet à la fin de chaque grand lot**, et non une succession
   de rapports intermédiaires redondants.
2. **Aucune validation systématique demandée** entre les étapes d'un même lot,
   dès lors que les solutions respectent les contrats existants.
3. **Commits locaux distincts** conservés à l'intérieur d'un lot, avec
   contrôles intermédiaires, pour permettre d'identifier précisément l'origine
   d'une éventuelle régression.
4. **Aucun nouveau sous-chantier administratif.**
5. **Arrêt obligatoire à la clôture complète d'É4**, avant tout engagement du
   LOT 2.

### §29.3 — Conditions imposant un arrêt immédiat

`[DÉCIDÉ]` L'interruption du lot et la sollicitation de l'utilisateur sont
**obligatoires** dans six situations seulement :

- régression **non résolue** ;
- **contradiction** entre deux décisions métier validées ;
- nécessité de modifier un **mécanisme protégé** au-delà du périmètre
  explicitement autorisé ;
- **modification structurelle non couverte** par les arbitrages existants ;
- **risque de perte de données non maîtrisé** ;
- **impossibilité de démontrer** une protection indispensable.

`[DÉCIDÉ]` Il est **interdit** de prendre seul une nouvelle décision métier, et
**inutile** d'interrompre le lot pour faire valider un choix technique déjà
couvert par les contrats.

### §29.4 — Ce que cette révision n'autorise pas

`[DÉCIDÉ]` La cadence **n'autorise aucune dérogation** :

- les **protections absolues** de l'IA, de l'ELO, des règles financières et du
  reset restent **intégralement en vigueur** ;
- `kPurgeE1CActivee` reste **`false`** ;
- **aucun développement de l'agent IA** ;
- **aucun engagement du LOT 2** ;
- **une seule branche `main`**, **aucun force-push**, **aucune réécriture
  d'historique** ;
- **aucun test supprimé, affaibli ou désactivé**, **aucun seuil ni délai
  modifié** pour rendre un résultat conforme.

### §29.5 — Registre des arbitrages

`[DÉCIDÉ]` Les décisions du chantier 56 sont désormais consignées dans un
document de référence unique : **`docs/REGISTRE_ARBITRAGES_CHANTIER56.md`**
(révision R13). Il porte les arbitrages **ARB-17 à ARB-23**, les décisions
**S1/S2/S3**, les politiques de conservation, les protections absolues, les
contrats de restauration et les décisions de migration.

**Statuts employés** : `[DÉCIDÉ]` · `[PROPOSÉ]` · `[À ÉTUDIER]` · `[RÉFUTÉ]` ·
`[SUSPENDU]`. **Aucun élément `[PROPOSÉ]` ou `[À ÉTUDIER]` ne peut être cité
comme décidé.**

**Anomalie documentaire A-1** `[CLOSE PAR ARBITRAGE R14]` : les identifiants
`ARB-1` à `ARB-16` et `R-A1` à `R-A4` **n'apparaissent dans aucun document**
(recherche exhaustive : zéro occurrence dans `docs/`, `lib/`, `test/`, `tool/`
et l'historique Git). Ils sont **déclarés manquants sous leur forme originale**
et **non reconstitués** — une reconstitution de mémoire serait une invention
documentaire. `[DÉCIDÉ]` L'obligation de les retrouver est **levée**, il est
**interdit** de les faire correspondre artificiellement à `Q1`-`Q5`, `S1`-`S4`
ou `§2`-`§12`, et cette lacune **n'est plus un motif d'arrêt**. Les décisions
vérifiables restent celles du plan technique, du plan fonctionnel, de la
présente feuille de route, du contexte de reprise, des documents d'étude, du
registre des arbitrages, des arbitrages **ARB-17 à ARB-23** et des consignes
du **LOT 1** — toutes **applicables**.

### §29.6 — Point d'arrêt de cette révision

`[DÉCLARÉ]` **LOT 1 engagé. É4-B1 validé** (commit `864244c`, 4 755 tests, 0
échec, 1 skip). Étapes restantes du LOT 1 : **É4-B2, É4-B3, É4-B4, É4-C,
É4-D**.

**Aucun push GitHub avant validation finale du LOT 1.**

**Fin §29.**

---

## §30 — CHANTIER 56 / LOT 3 — CLÔTURE ET RÉSERVES ARBITRÉES (révision R14, 10 décembre 2026)

> **Règle §14.3-4 respectée** : aucune ligne antérieure n'est effacée. Les
> sections §22 à §29 restent vraies **à leur date**. La présente section en
> donne l'**état actualisé** et **ajoute** sans retirer.

### §30.1 — Statut actualisé du chantier 56

| Élément | Statut au 10 décembre 2026 |
|---|---|
| Chantier 56 — recherche mathématique | **TERMINÉE** (inchangé) |
| Chantier 56 — confrontation ChatGPT / Genspark | **TERMINÉE** (inchangé) |
| Chantier 56 — formule mathématique commune | **VALIDÉE DANS SA STRUCTURE** (inchangé) |
| Chantier 56 — plan technique | **VALIDÉ** (inchangé) |
| Chantier 56 — **É0** | **TERMINÉ ET VALIDÉ** (inchangé) |
| Chantier 56 — **É1-A** | **TERMINÉE** (inchangé) |
| Chantier 56 — **É1-B** | **TERMINÉE** (inchangé) |
| Chantier 56 — **É1-C** | **TERMINÉE TECHNICALEMENT** — **activation différée**, `kPurgeE1CActivee = false` |
| Chantier 56 — **É4** (LOT 1) | **TERMINÉE ET VALIDÉE** |
| Chantier 56 — **É2 + É3 + É5 + É6** (LOT 2) | **TERMINÉES** — clôture à **5746 tests** |
| Chantier 56 — **É7** | **TERMINÉE** — clôture à **5756 tests** (`+10`) |
| Chantier 56 — **É8** | **TERMINÉE** — clôture à **5822 tests** (`+66`) |
| Chantier 56 — **É9** | **TERMINÉE** — **5910 tests** avant les présentes corrections (`+88`) |
| Chantier 56 — **LOT 3 complet** | **+164 tests** depuis la clôture du LOT 2 (`5746 → 5910`) |
| Chantier 56 — **É10 + É11 + É12** (LOT 4) | **NON ENGAGÉES** — **interdites** sans autorisation écrite |

**Formulation corrigée, à substituer à toute mention antérieure** : l'écart de
tests du LOT 3 par rapport au LOT 2 est de **+164** (et non +154 : la valeur
antérieure omettait l'apport d'É7, +10).

### §30.2 — Deux exigences contractuelles réalisées au LOT 3 (autorisation explicite)

`[DÉCIDÉ]` Deux modifications structurelles ont été **explicitement autorisées**
par l'utilisateur le 10 décembre 2026, conformément au §29.3 (« modification
structurelle non couverte par les arbitrages existants » exige une autorisation) :

| # | Exigence | Source contractuelle | Nature |
|---|---|---|---|
| 1 | **Catégorisation des ajustements** — bénéfique / défavorable / sans effet / non évaluable | `PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` **§5.5** (l. 806-809) | qualification **par indicateur**, sans seuil, sans score global |
| 2 | **Séparation des clôtures temporelles** — normale / retardée / manquée / indéterminée | consigne LOT 3 §4 ; `VerdictVerrouillage` | qualification **seule**, aucun déclencheur modifié |

`[DÉCIDÉ]` **Périmètre strict de l'autorisation** : ces deux points, et **rien
d'autre**. Ni l'apprentissage, ni les 19 critères, ni les formules, ni les poids,
ni le gradient, ni les seuils, ni le TOP3, ni ELO, ni la calibration, ni la
normalisation, ni les coefficients externes ne sont concernés. **Aucune migration
SQLite** : les deux qualifications sont **dérivées** de données déjà conservées.

### §30.3 — Nouveau chantier obligatoire du BLOC 3 : réparation du widget Android natif

`[DÉCIDÉ]` Le widget Android natif d'écran d'accueil est **reporté
définitivement**, pour le périmètre du chantier 56, au **BLOC 3 — vérification et
finalisation générale de l'application**.

| Champ | Contenu |
|---|---|
| **Identifiant** | **chantier 64** |
| **Intitulé** | **Réparation complète et intégration des deux pronostics dans le widget Android natif** |
| **Dépend de** | #58 (audit total), #57 (affichage adaptatif + zoom) |
| **Validation Android** | **Oui, obligatoire — sur appareils réels** |

**Défaut historique constaté** `[MESURÉ — constat utilisateur sur appareil]` :

- « **Impossible d'ajouter le widget.** » (message affiché par le lanceur) ;
- **aucune donnée** n'est affichée ;
- **aucune action** ne se produit au clic.

Ce défaut est **antérieur au chantier 56** et **n'est pas** une régression d'É9.

**Travaux futurs obligatoires** — liste **intégrale**, à ne pas réduire :

1. Diagnostic de la **cause réelle** de l'échec d'ajout du widget.
2. Réparation de l'**initialisation** (enregistrement du `AppWidgetProvider`).
3. Réparation de l'**affichage** (`RemoteViews` / layout effectivement rendu).
4. Réparation des **interactions** et de l'**ouverture de l'application**.
5. **Actualisation automatique** (période, déclencheurs, arrière-plan).
6. **Communications Flutter / Android** (`MethodChannel`, intégrité du transfert).
7. **Persistance et intégrité** des données transmises.
8. **Gestion des redémarrages** de l'appareil et de l'application.
9. **Intégration des deux pronostics** (IA initiale **et** IA + PMU).
10. **Intégration des auras** jaunes et rouges.
11. **Respect du verrouillage T−10.**
12. **Réutilisation de la source commune des projections** (`projection_pronostics_pmu.dart`) — **aucune seconde projection**.
13. **Adaptation aux dimensions disponibles** et **redimensionnement**.
14. **Compatibilité smartphones et tablettes Android, toutes marques confondues.**
15. **Vérifications sur appareils réels.**

**Contraintes de ce futur chantier** — `[DÉCIDÉ]` :

- **Une seule APK** pour tous les appareils compatibles ;
- **aucun nouveau moteur de pronostic** ;
- **aucune incidence sur l'apprentissage historique** ;
- la **source commune des projections** est réutilisée, jamais dupliquée.

### §30.4 — Ce que cette révision n'autorise pas

`[DÉCIDÉ]` Cette révision **ne constitue pas** une autorisation de développement
du chantier 64. Elle **inscrit** le chantier et son contenu obligatoire.

Restent **interdits** sans décision écrite : engager le **LOT 4** (É10/É11/É12) ;
migrer le schéma SQLite ; activer `kPurgeE1CActivee` ; implémenter un second
système d'archivage ou un second moteur IA ; ouvrir un nouvel audit général ;
créer une branche secondaire ; pousser sur GitHub ; modifier un mécanisme IA
protégé (§3) ; supprimer une sauvegarde ; toucher au widget Android dans le
périmètre du chantier 56.

### §30.5 — Ordre des chantiers futurs — INCHANGÉ, et chantier 64 inséré

`[DÉCIDÉ]` L'ordre validé au §24.3 est **conservé**. Le chantier 64 **ne
supprime aucun chantier** et se place dans le BLOC 3 :

```
chantier 56  (LOT 1 ✅ · LOT 2 ✅ · LOT 3 ✅ · LOT 4 non engagé)
  → autres chantiers prévus
  → audit total de l'application                    (#58)
  → les trois blocs de vérification (Bloc 1 / Bloc 2 / Bloc 3)
       dont #64 — réparation et intégration des deux pronostics
                  dans le widget Android natif        ← NOUVEAU, OBLIGATOIRE
  → tests sur 10 jours                              (#59)
  → comparaisons avec le laboratoire IA
  → adaptations des outils
  → futur agent IA indépendant                      (#60)
  → affichage adaptatif et zoom tactile global      (#57)
  → compatibilité smartphones et tablettes
  → compte utilisateur et synchronisation multi-appareils  (#61)  ← DERNIER
```

**Aucun chantier futur n'est supprimé.** L'affichage adaptatif et le zoom tactile
global (#57), l'audit total (#58), les tests sur 10 jours (#59), le futur agent IA
indépendant (#60) et la synchronisation multi-appareils (#61, **impérativement le
dernier**) sont **maintenus** dans leur ordre.

### §30.6 — Protections vérifiées à cette clôture

| Contrôle | Valeur |
|---|---|
| Σ poids bruts | **1,26** — inchangé |
| β | **1** — définitif |
| λ | **0** — provisoire (`kLambdaT0 = 0.0`) |
| Coefficients externes non activés | **18** |
| R (fenêtre) | **30 minutes** |
| `_maxPronostics` | **600** |
| `_maxPronosticsAge` | **90** |
| `kPurgeE1CActivee` | **false** |
| Migration SQLite | **aucune** |
| Branche | **`main`** seule |
| Push GitHub | **aucun** |

### §30.7 — Point d'arrêt de cette révision

`[DÉCLARÉ]` **LOT 3 clos. LOT 4 non engagé.** Le chantier 64 est **inscrit** et
**non démarré**. Aucun push GitHub. Une **sauvegarde générale** est attendue sur
autorisation explicite.

**Fin §30.**

---

## §31 — CHANTIER 56 / LOT 3 — RÉVISION R15 : LEVÉE DE LA RÉSERVE §10.5

`[MESURÉ]` Révision établie le 10 décembre 2026, à partir du commit
`d9994743eb60bbe4441030b317a7251eddf36dd0`, sans reprise des travaux déjà
validés.

### §31.1 — Objet unique de la révision

La seule réserve subsistante du LOT 3 était le §10.5 de
`CHECKLIST_LOT3_CHANTIER56.md` : **`poseNormale` n'avait aucune
contre-épreuve de construction réelle**.

Cause exacte `[DÉRIVÉ]` : `ClotureTemporellePronostic.appliquer` ne pose un
verrou que si `instant >= depart − kFenetreVerrouillageT10`
(`raccordement_t10.dart:561`). Le retard mesuré `instant − cible` est donc
arithmétiquement `>= 0`, et `VerdictVerrouillage.poseNormale` — défini par
`!pose.isAfter(cible)` — n'est atteignable **qu'à l'égalité exacte T−10**.
La brique 6 ne produisait qu'une pose retardée (CL-2) et une absence de verrou
(CL-1) : `poseNormale` restait non éprouvée.

### §31.2 — Contre-épreuve ajoutée

`test/services/l3_e9_brique7_verrouillage_normal_test.dart` — **1 test**
(`CN-1`). Il déclenche le service de production à `instant == depart − 10 min`
exactement et vérifie six propriétés : pose effective, persistance SQLite réelle,
concordance cible / heure effective **relues en base**, qualification
`poseNormale`, stabilité du pronostic figé, absence de recalcul rétroactif.

`[MESURÉ]` Trace de production observée :

```
verrou T−10 POSÉ à « 2026-12-10T12:20:00.000Z » (cible « 2026-12-10T12:20:00.000Z »)
```

Égalité exacte à la milliseconde : `instant_verrouillage == cible_t10`.

### §31.3 — Ce que la révision N'AUTORISE PAS, et n'a pas fait

- `[MESURÉ]` **Aucun code de production modifié** : le diff de la révision ne
  touche que `test/` et `docs/`. Aucun défaut réel n'ayant été démontré, le
  §3 de la consigne interdisait de modifier `lib/`.
- Aucun verrou inséré à la main : l'unique écriture provient de
  `RaccordementT10.appliquerVerrou` via le déclencheur.
- `kFenetreVerrouillageT10` non modifié et **importé**, jamais recopié.
- Aucune tolérance temporelle : l'égalité est celle du contrat PMU-7, pas un
  epsilon.
- Aucune heure de départ inventée ; le test vérifie que `heureDateTime` n'est
  pas la sentinelle année 2000.
- Aucune migration SQLite, aucune purge, aucun second moteur, aucune branche
  secondaire, aucun push.

### §31.4 — Protections confirmées inchangées

| Protection | Valeur |
|---|---|
| Σ poids bruts | **1,26** |
| β | **1** |
| λ (`kLambdaT0`) | **0** |
| Coefficients externes activés | **0** sur 18 |
| R | **30 min** |
| `_maxPronostics` | **600** |
| `_maxPronosticsAge` | **90** |
| `kPurgeE1CActivee` | **false** |
| Migration SQLite | **aucune** |
| Branche | **`main`** seule |
| Push GitHub | **aucun** |

### §31.5 — Décompte consolidé

`[MESURÉ]` `5746 (LOT 2) + 10 (É7) + 66 (É8) + 88 (É9 base) + 20 (brique 5)
+ 6 (brique 6) + 1 (brique 7) = 5937` tests réussis, **0 échec**,
**1 skip historique** (`A26-COEX-2.1`).

### §31.6 — Chantier 64 — INCHANGÉ

`[DÉCLARÉ]` Le §30.3 reste **intégralement en vigueur** : la réparation du
widget Android natif est **reportée au BLOC 3**, chantier 64, sans aucun
démarrage. Cette révision **n'y touche pas** et ne modifie aucun des quatre
fichiers concernés (`widget_service.dart`, `RacePredictorWidget.kt`,
`race_predictor_widget.xml`, `AndroidManifest.xml`).

### §31.7 — Point d'arrêt de la révision R15

`[DÉCLARÉ]` **LOT 3 clos, réserve §10.5 levée. LOT 4 non engagé.** Aucune
sauvegarde générale, aucune sauvegarde Genspark, aucun push GitHub. Une
consigne distincte est attendue pour la sauvegarde et la vérification du ZIP.

**Fin §31.**

---

## §32 — LOT 4 / É10 RENFORCÉE — DÉCISION UTILISATEUR DU 10 DÉCEMBRE 2026 (révision R16)

> **Règle §14.3-4 respectée** : aucune ligne antérieure n'est effacée. Le §29,
> le §30 et le §31 restent **intégralement en vigueur**. Cette révision **ajoute**
> une décision et **n'en retire aucune**.

### §32.1 — Origine de la décision

`[DÉCIDÉ]` Après l'analyse indépendante du **ZIP GitHub du LOT 3**, l'utilisateur
a décidé de **renforcer obligatoirement** l'étape **É10** du **LOT 4**.

`[MESURÉ]` Motif : quatre défauts applicatifs (**D1** à **D4**) et un défaut de
**rapprochement des identités de course** avaient survécu à une clôture
pourtant déclarée « validée par la suite complète ». Ils n'ont été établis
qu'**après** cette clôture, par relecture externe.

`[DÉRIVÉ]` La leçon retenue n'est pas que les tests étaient faux, mais qu'ils
**mesuraient les services sans mesurer leur consommation réelle par l'écran**.

Cette décision est consignée au registre sous la référence **`ARB-56`**
(`docs/REGISTRE_ARBITRAGES_CHANTIER56.md`, section `ARB-56`).

### §32.2 — Ce que porte désormais É10

`[DÉCIDÉ]` L'étape **É10** est renforcée et porte explicitement :

> « **Vérification approfondie de bout en bout des LOTS 1, 2 et 3 du
> chantier 56.** »

| # | Condition | Statut |
|---|---|---|
| 1 | Réalisée **dès le démarrage du LOT 4** | **EXIGÉ** |
| 2 | Après correction définitive du LOT 3, validation complète, sauvegarde générale, synchronisation GitHub, vérification indépendante du nouveau ZIP | **EXIGÉ** |
| 3 | Terminée **avant** tout engagement d'**É11** | **EXIGÉ** |
| 4 | **Ne constitue pas un nouveau chantier parallèle** — partie **intégrante** d'É10 | **EXIGÉ** |
| 5 | **Aucune étape ajoutée** à `É0 → É1 → É4 → É2 → É3 → É5 → É6 → É7 → É8 → É9 → É10 → É11 → É12` | **EXIGÉ** |

**Tableau §29.1 — mise à jour du contenu du LOT 4, sans changement de statut :**

| Lot | Contenu | Statut |
|---|---|---|
| **LOT 4** | **É10 RENFORCÉE** (vérification approfondie de bout en bout des LOTS 1, 2 et 3) + É11 + É12 | **ENGAGÉ — É10 en cours** (1 anomalie corrigée sur 7 points inscrits ; É11 et É12 non engagés) |

### §32.3 — Périmètre obligatoire — LOT 1

`[DÉCIDÉ]` Vérifier notamment : socle SQLite · migrations additives · intégrité
des données · identités de course · relations entre les tables · conservation ·
protections de purge · sauvegardes · restaurations · réinitialisations ·
reprises · protection des connaissances historiques · **raccordements réels aux
mécanismes de production**.

### §32.4 — Périmètre obligatoire — LOT 2

`[DÉCIDÉ]` Vérifier notamment : capture authentique à **T₀** · conservation des
paramètres figés · exploitation des données externes · analyse de contrôle ·
actualisation **IA + PMU** · gestion des identités · **verrouillage T−10** ·
replanification · reprise après interruption · reset · restauration · mesures
**M1, M2 et M3** · absence de recalcul rétroactif · protection de
l'apprentissage historique.

### §32.5 — Périmètre obligatoire — LOT 3

`[DÉCIDÉ]` Vérifier notamment : historisation · archivage · conservation
nominative · intégrité des identités · source commune des projections ·
actualisation des écrans · double pronostic · auras jaunes et rouges · fenêtres
explicatives · consultation sans aura · statistiques comparatives · quatre
références temporelles · cohortes appariées · résultats officiels · rapports
PMU · simulations comparatives · ROI · M1, M2 et M3 · dénominateurs
statistiques · catégorisation des ajustements · qualification des clôtures
temporelles · **fonctionnement réel des corrections D1 à D4**.

### §32.6 — Nouvelle méthode de validation obligatoire

`[DÉCIDÉ]` **La réussite des tests unitaires ne suffit plus** à déclarer une
fonctionnalité conforme. Pour chaque exigence, la **chaîne réelle** est vérifiée :

```
Acquisition → identification → persistance → lecture → calcul
            → transmission → agrégation → affichage ou action finale
```

- Un **service interne** est validé jusqu'à son **véritable consommateur de
  production**.
- Un **affichage utilisateur** est validé jusqu'aux **valeurs réellement
  présentées**.

Recherche systématique de : services présents mais jamais utilisés ;
fonctionnalités déclarées terminées mais non raccordées ; incompatibilités
d'identifiants ; données perdues entre deux services ; paramètres ignorés ;
valeurs calculées mais non exploitées ; valeurs affichées incorrectes ;
dénominateurs incorrects ; **données indisponibles présentées comme des
résultats nuls** ; références temporelles incohérentes ; harnais ne reproduisant
pas le comportement réel ; **tests verts ne démontrant pas leur exigence**.

### §32.7 — Pertinence des contre-épreuves et limites

`[DÉCIDÉ]` Réutilisation des preuves existantes lorsqu'elles couvrent l'exigence.
En cas de pertinence non démontrée : **mutation temporaire ciblée**, puis
**restauration immédiate**, **aucune mutation conservée**, **aucun mécanisme
protégé modifié** pour les besoins de la mutation.

`[DÉCIDÉ]` Interdiction de prétendre avoir testé l'intégralité des comportements
possibles. Les limites des validations **Dart**, **SQLite**, **Flutter**,
**widgets** et **Android réel** sont **distinguées** et déclarées.

### §32.8 — Séquence d'engagement

`[DÉCIDÉ]`

```
É10 RENFORCÉE  →  validation  →  É11  →  validation  →  É12
```

- É10 se termine **avant** tout engagement d'É11.
- É11 se termine **avant** tout engagement d'É12.
- Les défauts **réellement démontrés** pendant É10 sont corrigés **avant** de
  poursuivre, **une correction à la fois**, avec tests ciblés, contre-épreuves
  pertinentes, suite complète, analyse statique, actualisation documentaire et
  stabilisation.
- Les LOTS 1, 2 et 3 ne sont **pas recommencés** arbitrairement ; aucun
  mécanisme correct n'est modifié **sans défaut démontré**.

### §32.9 — Ce que cette vérification ne remplace pas

`[DÉCIDÉ]` Elle reste **limitée au chantier 56**. Elle **ne remplace pas** :

- l'**audit global** des 100 % de l'application (**BLOC 3**) ;
- la **campagne de tests sur 10 jours** ;
- les **validations Android réelles** ;
- le **contrôle qualité indépendant** du futur agent IA.

### §32.10 — Chantiers préservés — INTÉGRALEMENT

`[DÉCIDÉ]` Cette révision **ne supprime, ni ne déplace, ni ne requalifie** aucun
chantier. Sont conservés à l'identique, dans leur ordre :

| # | Chantier | Statut |
|---|---|---|
| 1 | **LOT 4 — É11** — performances et stockage | `NON ENGAGÉ` |
| 2 | **LOT 4 — É12** — porte du Niveau 2 | `NON ENGAGÉ` |
| 3 | **BLOC 2** — analyse, statistiques et outils de contrôle | `NON ENGAGÉ` |
| 4 | **BLOC 3** — vérification et finalisation générale | `NON ENGAGÉ` |
| 5 | **Chantier 64** — réparation complète du widget Android natif | `REPORTÉ` (§30.3, inchangé) |
| 6 | Affichage adaptatif | `NON ENGAGÉ` |
| 7 | Zoom tactile global | `NON ENGAGÉ` |
| 8 | Compatibilité universelle Android | `NON ENGAGÉ` |
| 9 | Audit intégral de l'application | `NON ENGAGÉ` |
| 10 | Campagne de tests sur 10 jours | `NON ENGAGÉ` |
| 11 | Futur agent IA indépendant et autonome | `NON ENGAGÉ` |
| 12 | Contrôle qualité indépendant de cet agent | `NON ENGAGÉ` |
| 13 | Synchronisation multi-appareils et compte utilisateur | `DERNIER CHANTIER` |

`[DÉCIDÉ]` **Une seule APK** pour tous les smartphones et toutes les tablettes
Android compatibles — invariant conservé, sans `abiFilters` ni `splits`.

### §32.11 — Protections absolues — reconduites sans exception

`[MESURÉ]` Aucune modification apportée par cette révision :

| Élément | Valeur |
|---|---|
| Σ des poids bruts | **1,26** |
| β | **1** (définitif) |
| λ | **0** (provisoire) |
| Coefficients externes activés | **0** sur 18 |
| R | **30 min** |
| `_maxPronostics` | **600** |
| `_maxPronosticsAge` | **90** |
| `kPurgeE1CActivee` | **false** |
| Migration SQLite | **aucune** |
| Branche | **`main`** seule |
| Push GitHub | **aucun** (en attente de validation utilisateur) |

### §32.12 — Portée de cette révision

`[DÉCLARÉ]` Partie **exclusivement documentaire**. **Aucune ligne de code de
production n'est modifiée.** Le **LOT 4 n'est pas engagé**, **É10 n'est pas
commencé**, **É11** et **É12** non plus, **BLOC 2** et **BLOC 3** non plus, le
**widget Android natif** n'est pas touché.

**Point d'arrêt de la révision R16** : LOT 3 en cours de finalisation
(suite complète, checklist, commit définitif, sauvegarde et restauration
vérifiée). **Aucun push GitHub** avant validation utilisateur.

**Fin §32.**

---

## §33 — LOT 4 / É10 RENFORCÉE — ENGAGEMENT OFFICIEL ET PREMIÈRE INVESTIGATION

`[DÉCLARÉ]` Section ouverte le **11 décembre 2026**. Elle consigne l'**engagement
officiel du LOT 4** et le résultat de sa **première investigation corrective**.
La référence §32 demeure l'acte de décision ; §33 est le compte rendu d'exécution.

**Le LOT 3 R16 reste clôturé.** Il n'est pas rouvert. Toute vérification ou
correction des mécanismes des LOTS 1, 2 et 3 relève désormais d'É10 renforcée.

### §33.1 — État initial mesuré

| Élément | Valeur | Étiquette |
|---|---|---|
| Branche | `main` (unique) | `[MESURÉ]` |
| HEAD | `29fd35e281827781d7668dae8edde7bda9ba9ec1` | `[MESURÉ]` |
| TREE | `b981a9f14171789f14f2a08fc8793e8b076a9631` | `[MESURÉ]` |
| Commits | 622 | `[MESURÉ]` |
| Fichiers suivis | 1472 | `[MESURÉ]` |
| `origin/main` | `29fd35e…` — identique à HEAD | `[MESURÉ]` |
| Ahead / Behind | 0 / 0 | `[MESURÉ]` |
| Arbre de travail | 1 fichier non suivi (contre-épreuve en cours de rédaction) | `[MESURÉ]` |
| Disque | `/` 4,9 Go libres (87 %) ; `/tmp` 850 Mo libres (79 %) | `[MESURÉ]` |
| Mémoire | 2,1 Go disponibles | `[MESURÉ]` |
| Sauvegarde de référence | `LOT3_R16_DEFINITIF_20261210_195047.tar.gz`, 148 492 104 o | `[MESURÉ]` |

**Concordance avec la référence R16 : établie sur les six premiers points.**

### §33.2 — Tableau de suivi évolutif d'É10

`[DÉCLARÉ]` Le suivi d'É10 renforcée est porté par un **document technique
dédié**, explicitement référencé ici :

> **`docs/SUIVI_E10_RENFORCEE_CHANTIER56.md`**

Ce document **n'est pas une feuille de route** et ne crée aucune priorité. Il
porte les **19 champs obligatoires**, les **huit statuts** définis par la
consigne, le **registre des sept points** et l'**inventaire exhaustif du
périmètre** (§A LOT 1 — 22 exigences, §B LOT 2 — 22, §C LOT 3 — 28, §D
non-régression — 15, **soit 87 lignes**). Il est **évolutif** : chaque
investigation y ajoute ou y actualise ses lignes.

**Décompte mesuré de l'inventaire** `[MESURÉ]` (comptage programmatique des 87
lignes, somme des statuts = 87) :

| Statut | Nombre |
|---|---|
| `À VÉRIFIER` | **68** |
| `CONFORME PAR LECTURE DU CODE UNIQUEMENT` | **6** |
| `CONFORME ET DÉMONTRÉ` | **11** |
| `CORRECTION VALIDÉE` | **1** |
| `ANOMALIE DÉMONTRÉE` (corrigée) | **1** |
| **Total** | **87** |

**Aucune exigence n'y est déclarée conforme sur la seule base d'un rapport
antérieur.** Le statut par défaut de toute exigence non instruite est
`À VÉRIFIER`.

### §33.3 — Les sept points inscrits

| Référence | Objet | Statut au 11/12/2026 |
|---|---|---|
| **E10-01** | Validation numérique de `identiteDepuisContenu()` | **`CORRECTION VALIDÉE`** |
| E10-02 | Réserve 2 — portée réelle de CP-18 | `À VÉRIFIER` |
| E10-03 | Réserve 3 — repli `0.0` du décodeur | `À VÉRIFIER` |
| E10-04 | Réserve 4 — PMU seul sans état S | `À VÉRIFIER` |
| E10-05 | Réserve 5 — dernier état S vs verrou T−10 | `À VÉRIFIER` |
| E10-06 | Réserve 6 — contradictions L0 / L1 | `À VÉRIFIER` |
| E10-07 | Réserve 7 — profondeurs non mesurables | `À VÉRIFIER` |

**Six réserves sur sept restent à instruire.** Elles ne sont **ni corrigées, ni
closes** dans cette intervention.

### §33.4 — Première investigation : `identiteDepuisContenu()`

**Cause exacte** `[MESURÉ]` — R16 (`chaine_financiere_officielle.dart:797-798`)
convertissait `reunion` et `course` par `(brut as num).toInt()`. Deux défauts
distincts en résultaient :

1. **Troncature silencieuse.** `7.5` devenait `7`, `14.5` devenait `14`. Le
   contenu d'une réunion **inexistante** produisait exactement l'identité de la
   **vraie** course `R7C14` : même `courseKey` (`R7C14_10122026`), même
   `cleCourseIdentite` (`ci_a2be01ff2eb2d0b5`).
2. **Exception levée.** `jsonDecode('{"reunion":1e400}')` rend `Infinity`
   (débordement, JSON **valide**), et `(1e400).toInt()` **lève**
   `UnsupportedError`. Un contenu simplement conservé **interrompait** le
   parcours appelant au lieu de rendre `null`.

**Conséquence de production, reproduite** `[MESURÉ]`
(`journaux/E10_INV1_BOUT_EN_BOUT_AVANT.log`) : avec **une seule** ligne dans la
table réelle `pronostics` portant `reunion: 7.5`, et **aucune** ligne décrivant
la réunion 7, `construireIndexIdentites` produisait **une course candidate**
`ci_a2be01ff2eb2d0b5` — la clé de la vraie R7C14 — et
`arriveeOfficiellePourIdentite` lui rendait **l'arrivée officielle de la vraie
course**. Une ligne qui ne désigne **aucune course réelle** était donc
indiscernable d'une vraie course pour les statistiques et les simulations.

**Protection `ambigu` inopérante** `[DÉRIVÉ]` : les deux identités étant
**égales**, le `Set` de `ResolutionIdentitePmu` les fusionnait **sans signaler
ni ambiguïté ni contradiction**.

**Correction appliquée** `[MESURÉ]` : contrôle `isFinite` **puis** intégralité
(`v != v.truncateToDouble()`), sans troncature ni arrondi. `7.0` reste accepté
(entier exact). Aucune règle métier ajoutée : les plages restent celles de
`estValide`. **Aucune migration SQLite.** Un seul fichier modifié, une seule
fonction.

**Contre-épreuves** `[MESURÉ]` :

| Étape | Résultat |
|---|---|
| 23 contre-épreuves de contrat (ID-1 à ID-23) + 4 de bout en bout (ID-24 à ID-27) **avant** correction | **`+15 −12`** (`+14 −9` et `+1 −3`), `EXIT=1` — *rectifié le 11/12/2026 : la cellule portait `+14 −12`, erreur d'addition ; journaux inchangés* |
| Les mêmes **après** correction | **`+27 −0`**, `EXIT=0` |
| 13 fichiers consommateurs (identification, conservation, purge, chaîne financière, CP-1 à CP-18) | **`+276 −0`**, `EXIT=0`, 39 s |
| Suite complète | **`18:18 +5982 ~1: All tests passed!`**, `EXIT=0`, **1 107 s** |
| Décompte | **5 955 → 5 982 = +27** (23 contrat + 4 bout en bout). Aucun test supprimé, aucune assertion affaiblie, **aucun nouveau skip** |
| `flutter analyze lib/` | **`No issues found!`** |
| `flutter analyze` global | **100 diagnostics** — référence R16, **0 nouveau** |
| Journal de la suite | 13 002 959 o, SHA-256 `377281366012bfcf295ee4aa7a57cfe0a005cc63f8f6adc3382b8871fea0342f` |

**Suite complète de non-régression** `[MESURÉ]` :

| | R16 (référence) | Après É10-01 | Écart |
|---|---|---|---|
| Réussis | 5 955 | **5 982** | **+27** |
| Skip | 1 (`A26-COEX-2.1`) | 1 (`A26-COEX-2.1`) | 0 |
| Échecs | 0 | **0** | 0 |

`18:18 +5982 ~1: All tests passed!`, `EXIT=0`, durée **1 107 s**, journal
`journaux/SUITE_E10_INV1_20261211_173346.log` (13 002 959 o, SHA-256
`37728136…0342f`).

**Justification exacte du décompte** : `+27` = **23** contre-épreuves de contrat
+ **4** de bout en bout. Aucun test supprimé, aucune assertion affaiblie,
**aucun nouveau skip**. Le total déclaré passe de 5 956 à 5 983.

**Analyses** `[MESURÉ]` : `flutter analyze lib/` = **`No issues found!`** ;
`flutter analyze` global = **100 diagnostics**, identiques à la référence R16 —
**0 nouveau diagnostic**.

**Limites résiduelles déclarées** `[DÉCLARÉ]` :

- Les deux producteurs **déclarés** (`DepotPronosticsExternes`,
  `DepotSqlite`) passent des `int` : le chemin fractionnaire **n'était pas
  atteint** par eux. La faille était une **lacune de robustesse à la frontière
  de désérialisation** — contenu corrompu, base éditée, futur producteur.
  **Aucun contenu fractionnaire réel n'a été observé en production.**
- `numReunion` **n'est pas borné** : une réunion 10 000 reste « valide » au sens
  de `estValide`. Borner serait une **nouvelle règle métier**, non autorisée.
  Documenté, non corrigé.

### §33.5 — Ce que cette intervention ne fait pas

`[DÉCLARÉ]` — **Point d'arrêt impératif respecté** :

- Les **six autres réserves** ne sont **pas** engagées ;
- **É11** n'est **pas** engagé ;
- **É12** n'est **pas** engagé ;
- **BLOC 2** et **BLOC 3** ne sont **pas** engagés ;
- Le **LOT 3** n'est **pas** rouvert ;
- **Aucun push GitHub** ;
- **Aucune branche secondaire**, aucun force-push, aucune réécriture
  d'historique ;
- **Aucune sauvegarde ni journal supprimé.**

**É10 renforcée n'est pas terminée.** Son périmètre obligatoire (§32.3 à §32.5)
n'est pas couvert. Le tableau `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md` reste le
lieu où ce périmètre sera instruit, **une investigation à la fois**.

### §33.6 — E10-01-b : saturation numérique (commit `ffa3a5b`)

`[MESURÉ]` La correction de §33.4 (`isFinite` + intégralité) **ne suffisait
pas**. En Dart, `(1e20).toInt()` ne lève pas : il **sature** à
`9223372036854775807`. Huit contenus distincts (`1e19`, `1.5e19`, `2e19`,
`1e20`, `1e30`, `1e308`, `9223372036854775808`, `12345678901234567890`)
produisaient la même `courseKey` `R9223372036854775807C14_10122026` et la même
clé canonique `ci_7d2510698071a5ec`.

**Correction** : borne de capacité `-2^63 ≤ v < 2^63` ajoutée aux deux champs,
dans `identiteDepuisContenu()` uniquement. Aucune limite métier : une réunion
10 000 reste acceptée, `7.0` reste accepté.

| Étape | Résultat |
|---|---|
| Contre-épreuves de capacité **avant** | `+5 −4`, `EXIT=1` |
| Les mêmes **après** | `+9 −0`, `EXIT=0` |
| 27 contre-épreuves de §33.4 | `+27 −0` |
| Mutation (ancien contrôle rétabli) | 7 tests échouent ; restauration à l'identique |
| Total des contre-épreuves E10-01 / E10-01-b | **39** (23 + 6 + 10) — le rapport écrivait « 40 », erreur |
| Suite complète | `18:11 +5993 ~1: All tests passed!`, `EXIT=0`, 1 100 s, SHA-256 `eba75f05a1253f92b1ba42c878ccbb4591285c31355629e25008fe5946e66ed3` |
| Analyses | `lib/` : aucune anomalie ; global : 100 diagnostics |

ID-39, ajouté après le lancement de cette suite, **n'y figurait pas** ; il est
entré dans la suite de §33.7.

**Réserve ouverte — précision du décodage JSON** `[MESURÉ]` :
`jsonDecode('7.0000000000000001')` rend `7.0`. La perte précède l'exécution de
la fonction, qui ne peut rien y faire. Désérialisation **non modifiée**. À
réexaminer aux frontières d'acquisition, d'importation et de restauration.
Inscrite au suivi sous **E10-R1**.

### §33.7 — E10-02 : identités valides contradictoires et portée de CP-18

`[MESURÉ]` **Aucun fichier de `lib/` n'a été modifié.**

**CP-18 ne traite pas le cas annoncé.** Ses quatre assertions portent sur une
date inexistante, un contenu sans composantes et une clé cherchée dans un index
vide. Il éprouve « identité invalide ou absente », pas « deux identités
valides désignant deux courses ».

**Index, résolution, raccordement, purge, conservation : conformes.** La clé
d'index est calculée depuis l'identité qu'elle range : deux identités valides
distinctes ne peuvent la partager que par collision du condensé. Le refus
`ambigu` n'est atteint par aucun chemin de production ; la protection est
structurelle. Six contre-épreuves permanentes ajoutées (IC-1 à IC-5, CE2.e),
sept mutations de contrôle restaurées. Trois de ces mutations laissaient la
suite existante verte.

**Anomalie démontrée, non corrigée — E10-08.** `ResultatOfficielRepository`
sert une entrée par sa **clé de stockage** sans vérifier l'identité qu'elle
porte. Une entrée rangée sous `R1C1` et portant `R7C14` fait attribuer à R1C1
l'arrivée de R7C14, **jusqu'à l'écriture de `pronostics.resultat_officiel`**.
Condition : sauvegarde ou stockage altéré — l'écrivain de production ne produit
pas cet état. **La correction exige de décider quelle source fait foi : elle
est soumise à l'utilisateur.**

**Cinq autres anomalies inscrites, non corrigées** : E10-09 (troncature dans
`EntreeResultatOfficiel.fromJson`), E10-10 (entrée dans le shard d'un autre
mois), E10-11 (`pourCourse` filtre par `.toInt()`), E10-12 (purge : colonne et
contenu désaccordés — purge désactivée), E10-13 (un shard mensuel illisible est
écrasé par l'écriture suivante : un résultat officiel sain disparaît du
stockage).

| Validation | Résultat |
|---|---|
| IC-1 à IC-5 | `+5 −0` |
| Consommateurs + CP-1 à CP-18 | `+232 −0` |
| 39 contre-épreuves E10-01 | `+39 −0` |
| Contre-épreuves des anomalies (hors suite) | `+0 −10`, `EXIT=1` (dix tests, neuf faits distincts ; *rectifié : `+0 −9` écrit à tort dans le commit `723e95d`*) |
| Suite complète | **`18:43 +6000 ~1: All tests passed!`**, `EXIT=0`, 1 133 s, SHA-256 `f5888276fc67fd2fc6777a26ad60af5c797f3eae7545db12cf8e74d7ecc6772f` |
| Décompte | 5 993 + 1 (ID-39) + 5 + 1 = 6 000 ; 1 skip `A26-COEX-2.1` |
| Analyses | `lib/` : aucune anomalie ; global : 100 diagnostics, 0 nouveau |

**Bilan du suivi (87 lignes)** : 64 à vérifier · 6 par lecture · 13 démontrées ·
**4 avec anomalie démontrée**. 87 n'est pas un plafond.

**Non engagés** : E10-03 à E10-07, correction de E10-08 à E10-13, É11, É12,
BLOC 2, BLOC 3. Aucun push.

**Rectification postérieure au commit `723e95d`.** Deux affirmations de ce
commit étaient inexactes et sont corrigées sans réécriture d'historique :
(1) les contre-épreuves d'anomalies commitées comptent **dix** tests et non
neuf (`+0 −10`) — le dixième répète AN-6 et ne démontre aucun fait nouveau ;
(2) des deux passages de suite interrompus, seul le premier est sans code de
sortie ; le second porte un `EXIT=0` **non significatif** (arrêt à `+1355`,
pas de `All tests passed`). Aucun statut ni le bilan ne changent. Détail,
preuves et limite de contrôle : `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md`,
section « RECTIFICATIONS POSTÉRIEURES AU COMMIT 723e95d ».

**Portée de « 100 diagnostics, identiques à la référence R16 » (§33.4,
§33.6, §33.7).** `[MESURÉ]` le **nombre** est égal (100) ; `[DÉRIVÉ]` « 0
nouveau » vient de ce qu'aucun des 23 fichiers porteurs d'un diagnostic n'a
été modifié depuis R16. Ce n'est pas une comparaison ligne à ligne : aucun
relevé R16 n'est conservé. Composition mesurée : 90 `info`, 10 `warning`,
0 dans `lib/`.

**Fin §33.**

---

## §34 — BLOC 3 / LOT 1 — ÉTAT RÉEL ET EXHAUSTIF DES OBLIGATIONS (révision R17, 26 décembre 2026)

`[DÉCLARÉ]` **Le BLOC 3 est officiellement ouvert.** Ce paragraphe est un **AJOUT SEUL** :
aucun contenu historique des §0 à §33 n'est supprimé ni raccourci.

**Référence Git de départ :** `3d4f685d973cee7dea2df7e382048d5fafa379c7`
(TREE `f80517e42d4583efc56d723d748dd40d94004f78`), branche `main`, 8 975 tests réussis,
3 skips historiques, 0 échec, 0 erreur, 0 warning.

**Livrable unique du LOT 1 :**
`docs/BLOC3_LOT1_ETAT_REEL_OBLIGATIONS_20261226.md` — inventaire exhaustif, qualification
réelle justifiée, preuves, travaux restants, répartition dans les 10 LOTS, dépendances,
validations physiques, décisions utilisateur, compteurs exacts.

### §34.1 — Règle de non-subdivision

`[DÉCIDÉ]` Le BLOC 3 comporte **10 LOTS**, énoncés par le mandat. **Il est strictement interdit de
les subdiviser en sous-lots, phases intermédiaires, tranches ou nouveaux chantiers autonomes.**
Chaque LOT s'exécute intégralement, du début à sa clôture. **Aucun LOT supplémentaire n'est créé.**

| LOT | Intitulé | Obligations |
|---|---|---|
| 1 | État réel et exhaustif des obligations du BLOC 3 | 1 |
| 2 | Identités, dates et acquisition des données | 17 |
| 3 | Profil, écrans et navigation | 20 |
| 4 | Notifications et Android natif | 10 |
| 5 | Sauvegardes, persistance et stabilité | 16 |
| 6 | Performances, sécurité et nettoyage technique | 4 |
| 7 | Affichage adaptatif global | 1 |
| 8 | Zoom tactile global | 1 |
| 9 | Widget Android et compatibilité universelle | 16 |
| 10 | Validation globale et clôture du BLOC 3 | 4 |
| | **TOTAL** | **90** |

### §34.2 — Compteurs exacts (mesurés au 26/12/2026)

| Statut | Nombre |
|---|---|
| **TERMINÉ ET VALIDÉ** | **7** |
| **VALIDATION PHYSIQUE RESTANTE** | **7** |
| **PARTIELLEMENT RÉALISÉ** | **15** |
| **À RÉALISER** | **57** |
| **EN ATTENTE D'UNE DÉCISION UTILISATEUR** | **3** |
| **NON APPLICABLE** (justification : BT-9, blocage **externe** + contournement **interdit par D9**) | **1** |
| **TOTAL** | **90** |

Par provenance : 49 anomalies BL3 distinctes (A20 fusionné dans A19) · 11 points hors blocs ·
9 blocs techniques du §8 · 15 obligations du chantier 64 · chantier 57 (2) · §24.11 (1) ·
chantier 58 (1) · clôture (1) · LOT 1 (1) = **90**.

### §34.3 — Rectifications d'état apportées par la vérification du code courant

`[MESURÉ]` Conformément à **R0.10**, aucun statut n'a été repris du seul registre d'audit :

1. **BL3-A42** : le registre `RAPPORT_BLOC3.md` le donne « À RÉALISER » — **faux**.
   Le code courant contient la correction (`backup_service.dart` l.1330-1356 : `if (ecrite)
   nbRestaurees++ else refus?.add(key)`, + seconde boucle l.1358-1412) et un test dédié
   (`test/mandat2312_tg68_refus_restauration_json_test.dart`). ⇒ **TERMINÉ ET VALIDÉ**.
2. **BL3-A30** : « `PmuProvider` charge un 2ᵉ programme » — **0** occurrence de
   `chargerProgramme` / `ZoneTurfService.` dans `lib/providers/pmu_provider.dart`.
   ⇒ statut **À RÉALISER après re-mesure par exécution** avant toute action (LOT 2).
3. **BL3-A49** : les 3 `.bak` existent toujours (`build.gradle.kts.bak`,
   `AndroidManifest.xml.bak`, `RacePredictorWidget.kt.bak`) ⇒ confirmé **À RÉALISER** (LOT 6).
4. **BL3-A11, A26, A32, A34** : « TERMINÉ TECHNIQUEMENT » ⇒ traduit dans la nomenclature du
   BLOC 3 en **VALIDATION PHYSIQUE RESTANTE** (aucun appareil disponible, limite L-05).
5. **BL3-A22, A27, A42, H-03, H-07, H-11** : **TERMINÉ ET VALIDÉ** — ne **pas** rouvrir.
6. **A07→A18** : A11 seul est traité ; **11** paramètres Profil restent sans effet (LOT 3).

### §34.4 — Chantier 57 et chantier 64 : état mesuré

`[MESURÉ]` **Chantier 57 NON commencé** : `OrientationBuilder` **0** occurrence dans `lib/`,
`InteractiveViewer` **0** occurrence, `SystemChrome`/`setPreferredOrientations` **0** occurrence,
`Matrix4` seulement `photo_crop_screen.dart:120`, `Transform.scale` isolé
`home_screen.dart:3236`. Sept occurrences de `LayoutBuilder`/`textScaler` existent déjà
(`ia_calendrier_tab.dart:731,1149`, `ia_speech_widget.dart:64`, `main.dart:1603`).
`AndroidManifest.xml:43` déclare déjà `configChanges` orientation / `screenSize` /
`smallestScreenSize` / `fontScale` / `screenLayout` / `density` / `uiMode`.
⇒ **LOT 7 (affichage adaptatif)** et **LOT 8 (zoom tactile)** demeurent **À RÉALISER**.

`[MESURÉ]` **Chantier 64** : infrastructure présente (provider `.RacePredictorWidget` exporté,
`race_predictor_widget_info.xml` minWidth 180dp / minHeight 110dp / minResize 140-90dp / 2×2 /
`updatePeriodMillis` 1800000 / resizeMode horizontal|vertical, `race_predictor_widget.xml`,
`strings.xml:4`, `RacePredictorWidget.kt` 162 l., canal `com.racepredictor.predict/widget`).
**Mais** : `widget_service.dart` n'utilise **pas** `projection_pronostics_pmu.dart`, ne porte
**ni** les auras jaunes/rouges **ni** le verrouillage T−10, contient le stub
`updateFromOpportunities` (l.255-265 = BL3-A28), et `DateTime.fromMillisecondsSinceEpoch(ms)`
l.397 **sans `.toLocal()`** (= BL3-A46). Les **15 obligations** du §30.3 sont réparties
**C64-01 → C64-15** au **LOT 9** (11 À RÉALISER, 3 PARTIELLEMENT RÉALISÉ, 1 VALIDATION PHYSIQUE).

### §34.5 — Dépendances signalées (périmètre inchangé)

```
LOT 2 (A05/A29) ─► A35, A45 · LOT 2 (A30 re-mesuré) ─► A05/A29
LOT 4 (BT-0 décision 28 canaux) ─► A33, BLOC 4, LOT 9 (C64-11 T−10)
LOT 5 : BT-5 ─► BT-6 (SQLite V5) ─► H-06 ; BT-5 ─► BT-7 ; A40/A41 ─► A43
LOT 7 ─► LOT 9 (C64-13/14 dimensions) ; LOT 8 ─► LOT 9 (zoom)
LOT 2..9 ─► LOT 10 (C58 audit TOTAL ─► L10-01 clôture)
```

### §34.6 — Validations physiques et décisions

`[NON MESURABLE]` **7 obligations exigent un appareil Android réel** : A11 (Mode Sommeil),
A26 (recommandation affichée = enregistrée), A32 (préfixe `flutter.`), A34 (file native),
C64-15 (widget), BT-2 (D18), BT-8 (BLOC 8 : manifeste fusionné, Worker, WorkManager, canal,
SQLite WAL / `busy_timeout`). Aucun appareil n'est disponible dans le sandbox (limite L-05).

**3 décisions utilisateur bloquantes** : **D-A** 28 canaux Android (BLOC 0, bloque A33 et le
BLOC 4) · **D-B** `take(200)` garder les plus récents ? (`alert_service.dart:1126`) ·
**D-C** exécuter la purge 90 jours (`ia_memory_service.dart:183`).
**Décisions de cadrage** : D-D (L-08 premier témoin conservé) · D-E (L-04 artefact
`problems-report.html` versionné) · D-F (chantier 55 / M7-a) · D-G (P5 surface ≠ état).

### §34.7 — Protections et clôture du LOT 1

| Contrôle | Valeur |
|---|---|
| `git diff 3d4f685 -- lib/ test/ android/ pubspec.yaml pubspec.lock` | **vide** |
| Fichiers supprimés | **0** |
| APK compilée | **non** |
| Push GitHub | **aucun** |
| Acquis BLOCS 1 et 2, formules IA, poids, seuils, TOP3, ELO | **intacts** |

`[DÉCLARÉ]` **LOT 1 clos.** Aucune correction de production. Aucun sous-lot.
**Le LOT 2 peut commencer directement** — 17 obligations, priorités absolues **A05/A29** (P0) et
**A21** (P0). **Ne pas commencer le LOT 2 avant validation utilisateur.**

**Fin §34.**


---

## §35 — AJOUT DOCUMENTAIRE DU 26/12/2026 (BLOC 3 / LOT 2) — ordre des LOTS et moteurs de sauvegarde

**§35.1 — Ordre définitif d'exécution des LOTS (décision utilisateur).**

`LOT 1 → LOT 2 → LOT 3 → LOT 4 → LOT 6 → LOT 7 → LOT 8 → LOT 9 → LOT 5 → LOT 10`

- Aucune renumérotation des LOTS existants.
- Aucun sous-lot, aucune phase autonome.
- Le **LOT 5** (« Sauvegardes, restauration, persistance et stabilité ») est traité **après toutes
  les fonctionnalités du BLOC 3**, immédiatement avant la validation finale (LOT 10).
- Le LOT 2 (17 obligations) reste la priorité ; le LOT 3 ne commence pas avant la validation
  utilisateur.

**§35.2 — Décision : deux moteurs de sauvegarde indépendants (à prévoir, non développé).**

Quatre éléments sont retenus pour la conception future :

1. **Moteur de sauvegarde/restauration propre à l'application hippique** (périmètre courses,
   paris, pronostics, mémoire IA, préférences) ;
2. **Moteur indépendant pour le futur agent IA**, développé **après la finalisation** de celui-ci ;
3. **Interface commune** permettant des sauvegardes/restaurations **indépendantes ou générales** ;
4. **Sauvegarde générale** regroupant les deux périmètres, avec contrôle
   d'**intégrité**, de **version** et de **compatibilité**.

**Aucun développement** relatif aux sauvegardes ou à l'agent IA n'est engagé à ce stade.
La politique de conservation et de purge existante (`_maxPronostics = 600`,
`_maxPronosticsAge = 90`, compatibilité des sauvegardes, archives T0) reste **inchangée**.

**Fin §35.**

---

## §36 — AJOUT DOCUMENTAIRE DU 27/12/2026 (BLOC 3 / LOT 2) — CLÔTURE DÉFINITIVE

**SHA de clôture :** `9a5c426b6e1aa6ebc08c09a381d4be46017449ac`
**TREE :** `0d31630c3762b80a5134be2321672cd2fc2f0340`
**Branche :** `main` — **aucun push**, **aucun APK**, **aucune sauvegarde intermédiaire**,
**aucun nouvel audit**, **aucune nouvelle modification fonctionnelle**, **LOT 3 non engagé**.

### §36.1 — État final des 17 obligations du LOT 2

| ID | Obligation | État final | Preuve |
|---|---|---|---|
| **A05** | Identité temporelle démontrée avant toute écriture (5 sites F1) | **CLOS** | `profile_profil_tab.dart:1808+`, `mes_paris_screen.dart:1878+`/`1485+`, `alert_service.dart:3928+`/`3989+` ; `IdentiteCourse.memeQue` |
| **A21** | Une panne n'est jamais présentée comme une absence (3 écrans) | **CLOS** | `races_screen.dart` + `programme_screen.dart` (3ᵉ passe) + `home_screen.dart` ; 9 témoins |
| **A22** | *(TV)* corrigé `643af65` | **TV — préservé** | non retouché |
| **A23** | Piste réelle depuis le JSON PMU | **CLOS** | `_pisteDepuisJsonPmu` ; corpus réel 44/44, 0 littéral « Pelouse » |
| **A24** | Catégorie réelle + branches du consommateur | **CLOS** | 44/44 ; branches atteintes handicap 8 · réclamer 1 · condition-groupe 19 |
| **A29** | Garde d'identité sur les 3 accesseurs du provider | **CLOS** | `pmu_provider.dart:2696+` ; date fournie inexploitable ⇒ liste VIDE |
| **A30** | Mutualisation HTTP du programme (transport seul) | **CLOS** | `programme_brut_pmu.dart` (`_enVol`, retrait par identité) ; 7 témoins |
| **A35** | Deep-link daté | **CLOS** | `main.dart:1338+` (`identiteDepuisCourseKey` + `identitesCompatibles`) |
| **A37** | Purge + `dispose()` du cache Equidia + révocation de génération | **CLOS** | `pmu_provider.dart` (`_generationEquidia`, `viderCacheEquidia`) |
| **A39** | Sentinelles de diagnostic retirées ; dates de migration préservées | **CLOS** | `ia_memory_service.dart:1265` ; `quasi_gros_paris_service.dart:468/521/573` intactes |
| **A45** | Conversion de date centralisée | **CLOS** | `lib/utils/date_utils.dart` (0 import, pur) |
| **A46** | *(non-défaut démontré)* | **CLOS (non-défaut)** | `widget_service.dart:397` — date déjà locale |
| **A47** | Jour connu vs heure de départ établie | **CLOS** | `zt_models.dart:1861+` ; sentinelle 2000 écartée, purge inchangée |
| **H-02** | Aucun lecteur natif du cache de cotes | **CLOS (confirmation)** | `MainActivity.kt:64`, `NettoyageCotesObsoletes.kt:19` |
| **H-04** | Demande différée rattachée à une génération | **CLOS** | `data_refresh_service.dart:260/270/285` ; 7 témoins |
| **BT-4bis** | Statut réel de réunion lu | **CLOS** | `pmu_models.dart:55+` (`statutReunion`, `estAnnulee`, `estTerminee`) |
| **BT-9** | *(NA)* restriction serveur HTTP 420 | **NON APPLICABLE** | contournement interdit par D9 |

Décompte : **TV 1 · NA 1 · 15 obligations traitées**. Aucune requalification.

### §36.2 — Corrections résiduelles de la clôture

1. **A21 (3ᵉ passe, `3755efb`)** — `programme_screen.dart` : la panne du service
   n'atteignait jamais l'écran après la fin du premier chargement
   (`[MESURÉ avant] titrePanne=false absenceAffichee=true`). Corrigée par une
   branche `else if (!svc.loading && _reunions.isEmpty && _error != svc.lastError)`
   — prédicat de CHANGEMENT RÉEL (aucune boucle), gardée par `_reunions.isEmpty`
   (aucune donnée chargée n'est effacée). `[MESURÉ après] titrePanne=true
   absenceAffichee=false` ; A21-PS : `frameArmee=false`.
2. **H-04 / M7-a (`87828bf`)** — la suite globale avait révélé 1 échec
   (`programme=0` au lieu de `2`). Corrigé par la distinction
   coalescence (avant `_chargementTermine`) / rejeu (après) ; 13/13 PASS,
   `[MESURE M5-a] programme=1 total=3`, `[MESURE M7-a] programme=2 misesAJourCotes=1`.

### §36.3 — Les quatre échecs de non-régression de la 1re clôture, résolus

Exécution `86fce7c` : 9 093 `testDone`, **1 failure + 3 errors**, `EXIT=1`.
Tous quatre corrigés, cause démontrée dans chaque cas :

| Échec | Cause démontrée | Correction | Mesure après |
|---|---|---|---|
| **U-1** | `programme_brut_pmu.dart` (créé par A30) recopiait le domaine PMU dans un commentaire → 2 porteurs d'URL | Commentaire reformulé ; **garde U-1 intacte** | `[MESURE U-1] porteurs = [acquisition_pmu.dart]` — 14/14 PASS |
| **R1-T7** | Fixture `dateStr: '20/11/2026'` (format à barres, rejeté) vs clé `R1C10_<jour de dep>` : contradiction de fixture | Fixture datée du **jour réel de la course** (ISO, format écrit par l'app) ; assertions inchangées | `isGagne=true, isCorrect=true, gainRealise=340.0` — 7/7 PASS |
| **B2C-T6** | `PmuProvider()` construit dans `setUp`, **hors** zone `runWithClient` → requête réelle en vol partagée par la mutualisation d'URL | Provider construit **dans la zone** (`_creerPmuDansLaZone`) ; `tearDown` : `nbRequetesEnVol == 0` ; **A30 non modifié** | 7/7 PASS |
| **B2C-T7** | idem | idem | 7/7 PASS |

Non-régression associée : `acquisition_pmu_test` + `r1_persistance_isgagne_test` +
`b2_c_tracked_gagnant_place_test` + `b2_a_ventilation_gagnant_place_test` → **36/36 PASS**.

### §36.4 — Validation définitive

| Contrôle | Résultat |
|---|---|
| `flutter analyze --no-fatal-infos` (global) | **0 error, 0 warning**, 87 `info` toutes préexistantes (aucune dans les fichiers du diff) |
| Suite machine complète (SHA `9a5c426`, `--machine --concurrency=2`) | **9 093 `testDone` · 8 227 visibles · 221 internes · 642 chargements · 3 ignorés · 0 échec · 0 erreur** |
| `done.success` / ligne `EXIT` | **true** / **EXIT=0** |
| Suites | **642** annoncées = **642** vues = **642** fichiers `*_test.dart` |
| Écart avec la référence `87828bf` (9 027) | **+66 = +10 suites (+56 visibles, +10 chargements)** ; **0 suite retirée**, **0 suite commune modifiée** |
| Protection §9 sur `60e59eb..HEAD` | 0 `skip:` ajouté · 0 test supprimé · 1 jeu d'assertions DURCI · constantes de purge intactes · `analyseJourneeComplete()` intacte · aucune formule/poids/seuil/gradient/ELO/TOP3 touché · `identitePari` dans un seul fichier · fichiers read-only intacts |

**Preuves archivées** — `/home/user/PREUVES_LOT2_CLOTURE_DEFINITIVE_20261227/` :
- `suite_lot2_cloture_definitive_9a5c426.log` — SHA-256 `8b6cad9e87c82f4b1a15f4fb24b7283b48b8519c559fa78c3a934d96cbcdae1a`
- `suite_lot2_cloture_definitive_86fce7c.log` — SHA-256 `213b2c1ba1e9e9f27798c1ce6806b40a37c0eba115516f0b8570d9b9d4e673c9`
- `compter_suite_machine_cloture.py` — SHA-256 `efb158c92c4ef4185ebee1c825fd65315b12be099749f93233900fcf17f40349`
- `MANIFESTE_SHA256.txt` — `sha256sum -c` : **3/3 OK**

Dans le dépôt : `docs/preuves_cloture_definitive_lot2_20261227/`
(`INVENTAIRE_FICHIERS_TEST.txt` — 642 lignes, `RECONCILIATION_COMPTEURS.txt`),
`tool/compter_suite_machine_cloture.py`, et le détail complet en
`docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§8**.

**Fin §36. — LOT 2 CLOS. LOT 3 NON ENGAGÉ. Validation utilisateur attendue
avant tout engagement du LOT 3.**

---

## §37 — MANDAT CORRECTIF A05 / A29 / A47 (reprise) — CLÔTURE

Suite de §36. Le mandat correctif est exécuté et clos.

**Corrigé** : (1) `instantDepartEtabli` (A47/PC-02) priorise `departEpochMs` ;
(2) A47-D3 réécrit sur le contrat PC-02 (programme 27/12/2026, départ officiel
28/12/2026 00h15) — l'ancien montage validait une reconstruction fausse de 24 h ;
(3) `jourProgramme` propagé et câblé à tous les producteurs ;
(4) aucun repli ne présente plus une date incertaine comme une identité
démontrée — `dateDepuisCourseKey(key)` est écarté car la clé historique était
bâtie sur `heureDepart` (`git show 32d6737`), et `getAllPredictionsForCourse`
n'est plus appelé sans jour démontré ; `_chargerRapportsPmu` corrigé sur le jour
du programme ;
(5) 15 témoins permanents (`bloc3_lot2_a47_pc02_jour_programme_temoins_test.dart`)
avec réponses HTTP discriminantes par date (404 hors journée autorisée) ;
(6) 7 fichiers de fixtures complétés (`jourProgramme`), aucun attendu modifié.

**Mesuré** : `flutter analyze` 0 erreur / 0 warning ; 15/15 témoins ;
89/89 non-régressions ciblées ; suite machine complète **643 suites, 9 109
testDone, 0 échec, 0 erreur, `done.success=true`, `EXIT=0`** ; différentiel
depuis `32d6737` : 17 fichiers, +1521 / −59.

Preuves et manifeste SHA-256 hors dépôt : `/home/user/PREUVES_LOT2_MANDAT_A47/`.
Détail en `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§9**.

**Fin §37. — MANDAT CORRECTIF CLOS. LOT 3 NON ENGAGÉ.**

---

## §38 — MANDAT CORRECTIF A05/A29/A47, 3ᵉ PASSE : CLÔTURE DÉFINITIVE

**Commit** : `3ed029fead4b610b87bb609b5def7da5a9b45ed2` · **TREE**
`d149afc756498c5ea926252e4a6c64c52de1da1b` · **Base** `bb8120e` · **Référence
de différentiel** `32d6737`.

### Ce qui a été ajouté dans cette dernière passe

1. **Témoin comportemental des 12 étapes** —
   `test/bloc3_lot2_a47_chaine_12_etapes_test.dart` (nouveau, **4/4 PASS**) :
   T12-1 (acquisition PMU → identité → ticket → suivi → mémoire IA →
   relecture), T12-1b (écran réel : rapports sur le jour du **programme**,
   verdict **et gain** persistés sur le bon ticket, rien sur le jour civil du
   départ), T12-2 (fuseau horaire), T12-3 (contre-épreuve 404 → aucune
   écriture). Client HTTP **discriminant** : 404 pour toute journée autre que
   celle du programme.
2. **Fuseau horaire** — l'epoch officiel et l'identité sont **invariants**
   sous `UTC` / `Pacific/Auckland` / `America/Los_Angeles` / `Europe/Paris` ;
   le **jour civil** de l'instant, lui, change (27 sous Los Angeles) — d'où
   son **interdiction** comme identité. Mesuré, consigné.
3. **Diagnostic `info` supplémentaire** — `unnecessary_import` puis 2
   `unused_shown_name` : corrigés. `flutter analyze` → **87 issues, 0 erreur,
   0 warning**, soit le niveau exact d'avant le mandat.
4. **Validation globale définitive** sur SHA gelé `3ed029f` :
   **644 suites / 9 114 testDone / 8 246 visibles / 221 internes /
   644 chargements / 3 skipped / 0 échec / 0 erreur / `done.success=true` /
   EXIT=0**. Delta vs `39aa9133` : +1 suite, +5 testDone, +4 visibles — **la
   seule suite ajoutée**. Inventaire : 644 fichiers `*_test.dart`.
5. **Preuves archivées** hors dépôt (`/home/user/PREUVES_LOT2_MANDAT_A47/final3/`)
   avec `RECONCILIATION_COMPTEURS.txt` et `MANIFESTE_SHA256.txt`.

### Différentiel depuis `32d6737`

`20 files changed, 2370 insertions(+), 59 deletions(-)` — aucun fichier de
production touché dans cette passe (tests + documentation seulement). Verrou
28 clés / 26 clés intact, aucun test supprimé, aucun `skip` ajouté, aucune
assertion affaiblie, aucune donnée historique réécrite.

**Aucune APK, aucun push, aucun sous-lot, aucun nouvel audit, LOT 3 NON
ENGAGÉ.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§10**.

**Fin §38. — MANDAT CORRECTIF A05/A29/A47 DÉFINITIVEMENT CLOS.**

---

## §39 — AJOUT DOCUMENTAIRE DU 27/12/2026 (BLOC 3 / LOT 2) — 4ᵉ PASSE : ORDONNANCEMENT ET CLÔTURE DÉFINITIVE (2)

Ajout seul. Aucun texte antérieur n'est modifié, déplacé ni supprimé.

### §39.1 — Objet

Poursuite du mandat correctif A05/A29/A47 (PC-02 / NA-02, datation et
identité) sans rouvrir aucune correction acquise. Deuxième clôture, après
`§38`.

Rappel de la règle, inchangée : **jour officiel du programme** pour
l'identité de course, la clé mémoire, l'acquisition PMU et la correspondance
ticket/résultat ; **instant réel du départ** pour l'heure de départ, T0,
T−10, compte à rebours et toute comparaison d'instants.

### §39.2 — Correctif d'ordonnancement (arrivée officielle / rapports)

**[DÉMONTRÉ]** `lib/screens/mes_paris_screen.dart`, commit `2add5aa` :
`_rapportsRecus` conserve les rapports ; `_tenterVerdictOfficiel()` est le
**point d'entrée unique** appelé par les DEUX arrivées ; `_evaluationVerdictEnVol`
interdit tout calcul concurrent ; `_verdictEncoreApplicable()` conserve les
gardes d'idempotence existantes ; `_ticketActuel` lit l'état vivant du service
au lieu de l'instantané `widget.course`. **Aucun délai arbitraire, aucune
nouvelle formule financière, aucun mécanisme de calcul concurrent.**

Témoins T-DJ-2b (rapports d'abord) et T-DJ-2c (arrivée d'abord) : l'ordre est
imposé par `Completer`, `arriveeGroupes` n'est jamais pré-rempli,
`ecrituresAvecVerdict = 1` dans les DEUX ordres, `totalRetour = 360,0 €`.

### §39.3 — Réactions de la suite globale (tests uniquement)

**[MESURÉ]** Première suite globale sur `2add5aa` : `EXIT=1`, 6 échecs +
1 erreur, tous causés par la correction acquise, **aucune régression de
production**. Deux causes, corrigées dans 4 fichiers de TEST (0 ligne de `lib/`) :

1. fixtures sans `jourProgramme` (`a6_fiabilite_arrivees_pmu_test::_suivi`,
   `a0_05_p2_profil_restauration_fonctionnel_test::_suiviGagne`/`suiviPerdu`) ;
2. ancres structurelles déplacées, intention conservée (`a0_03 :: T3b`,
   `b1_t12_lot2c :: H4`) — l'appel est `await _majGainReelDansProfil(_rapportsRecus);`
   via `_tenterVerdictOfficiel()`. Aucune assertion supprimée ni affaiblie.

### §39.4 — Validation globale définitive (SHA figé `736c57f`)

| Compteur | Valeur |
|---|---|
| fichiers `*_test.dart` | **645** |
| suites annoncées / vues / distinctes | **645 / 645 / 645** |
| testDone bruts | **9 122** |
| réussites visibles | **8 253** |
| internes hors chargement | **221** |
| événements de chargement | **645** |
| skipped | **3** |
| **échecs** | **0** |
| **erreurs** | **0** |
| distribution | `{'success': 9122}` |
| `done.success` | **true** |
| ligne EXIT | **EXIT=0** |
| somme des 4 catégories == testDone | **OUI** |

Delta vs `3ed029f` : +1 suite, +8 testDone, +7 visibles, +1 chargement,
0 interne, 0 skipped, 0 échec — **exactement la seule suite nouvelle**
(`bloc3_lot2_a47_temoin_deux_journees_test.dart`, 7 tests visibles + 1
chargement). Aucune suite disparue. Multiensemble des noms de test
`2add5aa` vs `736c57f` : 9 122 == 9 122, aucun nom apparu ni disparu.

`flutter analyze --no-fatal-infos` → **87 issues, 0 erreur, 0 warning**.

### §39.5 — Preuves archivées

`/home/user/PREUVES_CLOTURE_DEFINITIVE_736c57f/` : `suite_machine.jsonl`
`03d061f90ffd18be8a15e05741db85b96e9c5a5e64c422af62e410c4db14ec5d`,
`suite_machine.err` `e3b0c442…b855` (vide), `suite.globale.log`
`b4c70bf3a32b1b9c6de976642bc1b877b84a10e328fdcea1fbf06575c79f2823`,
`RECONCILIATION_COMPTEURS.txt`
`c877a48ee79bbbdca7456faf4eda604e875f9e1bfda86af287d487454243ecb3`,
`INVENTAIRE_FICHIERS_TEST.txt`
`168ef1e00e8b77b71cec5518a77704667867d04248d52bc62caf749cb60da1ec`,
`INVENTAIRE_SUITES_ANNONCEES.txt`
`1b43c2d20a63b1bb1c289dc9f63097f1337f67aebea398c29cc9bef3de897525`,
`MANIFESTE_SHA256.txt` (10 lignes, `sha256sum -c` → 10/10 OK) ; la suite en
échec sur `2add5aa` y est conservée à titre de mesure
(`suite_SHA-2add5aa_ECHEC.jsonl`
`4fc32265e0584afabfc0e1e43806cf7dd734deec16e625fca834396aeba59b7c`).

### §39.6 — Chaîne des commits

`79885bb` (propagation `dateStrProgramme`, 14 fichiers) → `2add5aa`
(ordonnancement + 2 témoins d'ordre) → `736c57f` (4 fichiers de TEST).

**Aucune correction acquise rouverte. Aucun nouvel audit, aucun sous-lot,
aucune APK, aucun push.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§11**.

**Fin §39. — MANDAT CORRECTIF A05/A29/A47 DÉFINITIVEMENT CLOS (clôture 2).**


---

## §40 — MANDAT CORRECTIF A48 (28/12/2026) : AUTORITÉ DE CONCORDANCE DE L'IDENTITÉ MÉMOIRE IA

Correction résiduelle de l'identité mémoire IA (LOT 2, A48).

**Défaut mesuré** : `iaMemKey` servait de preuve d'identité sans contrôle
avant toute lecture (4 sites) et avant l'écriture du résultat officiel
(`alert_service.dart` l. 5456) ; `bet_bottom_sheet.dart` inventait
`(99, numCourse + 1000)` et `'${overrideKey}_ia'` quand `overrideKey`
était fourni.

**Correction** (`04bcc9e`) : autorité centralisée `verifierCleMemoireIa`
(`lib/utils/date_utils.dart`) dont l'autorité est le triptyque
« jour officiel du programme + numéro de réunion + numéro de course » ;
5 sites raccordés ; replis `?? course.key` / `?? tc.key` supprimés ;
producteur `bet_bottom_sheet` sécurisé ; `overrideKey` demeure une pure
clé de stockage. Aucune migration, aucune suppression, aucune réécriture
rétroactive, aucune donnée historique touchée.

**Preuves** : 26 témoins verts (`8 + 15 + 3`), `EXIT=0`
(`apres_correction.log`, SHA-256
`9fd1f1fe3a46219056cbf48bcc054933544256dfaca1193d3f9f5fb1bd7c092b`) ;
défaut reproduit avant correction
(`avant_correction.log`, SHA-256
`c6c50eca92737c8f87e1cd35f41809c973a2219b9a713e2be9319ec5c95139a2`) ;
272 tests de compatibilité historique `EXIT=0`
(`impact_fixtures.log`) ; `flutter analyze --no-fatal-infos` →
87 issues, 0 erreur, 0 warning.

**Suite globale** : première passe `04bcc9e` → 8 277 testDone, 2 échecs
uniques `TG83-a`/`TG83-b`, **reproduits sur la base `8a74e69`** ⇒ fixture
daté antérieur à A48 ; fixture rendu relatif (`33c14c6`, aucune assertion
modifiée), TG83 2/2 verts. **La suite globale complète avec `EXIT=0` reste
à exécuter** (passe 2 interrompue à 6 650 tests / 22 min).

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12**.
LOT 3 non engagé.

---

## §41 — MANDAT CORRECTIF A48 : VALIDATION GLOBALE ATTEINTE (28/12/2026)

Le blocage résiduel de la validation A48 (déjà décrit au **§40**) est levé.
Il ne venait **pas** de la correction A48 mais d'un **harnais de test** :
`test/e10_simple_place_voie_alertes_test.dart`, instable de façon
intermittente (2 échecs sur 3 en isolation) et **reproduit à l'identique sur
le commit de base `8a74e69`** (worktree isolé, 3 échecs sur 4).

**Cause mesurée** : ce fichier n'utilise que `test()` (aucun `testWidgets`),
n'appelle jamais `TestWidgetsFlutterBinding.ensureInitialized()`, et le canal
natif `file_notifs` n'a aucun propriétaire dans l'environnement de test. La
chaîne de la file de notifications échouait donc à chaque écriture
(`AlertService[§6] écriture de file refusée (echec)`) et, sur les scénarios à
verdict négatif (AS-06, AS-07), le worker de test mourait pendant l'attente :
`AS-06 … did not complete [E]`, puis AS-07, AS-08 et `tearDownAll` en
cascade.

**Correctif — harnais seulement, commit `529b03c`** :
`test/e10_simple_place_voie_alertes_test.dart`, +41 lignes / −0,
**aucune ligne de `lib/`**, aucune assertion retirée ni affaiblie, aucun
délai augmenté :
* `TestWidgetsFlutterBinding.ensureInitialized();` en tête de `main()` ;
* `installerDoubleCanalFileNotifs(null);` +
  `AlertService.instance.reinitialiserChaineFilePourTest();` dans `_reset`
  — le remède déjà éprouvé du dépôt pour cette cause exacte
  (`test/l0_correctifs_test.dart:129-130`).

**Stabilité démontrée** : 3 exécutions consécutives en isolation →
`All tests passed!`, `EXIT=0` ; co-exécution avec les suites `AlertService`
(`a0_06_p3_alert_service_fonctionnel`, `mandat2312_tg74_alert_refus`,
`v24_b5c_reset_alertes`, `l0_correctifs`) + les 3 suites A48 → **81 tests
verts, `EXIT=0`**.

**Suite globale sur SHA figé `529b03c`** — journal
`/home/user/audit_a48/a48_harness/suite_machine.jsonl`, `suite_machine.err`
vide :

```
suites 648 | testDone 9151 | visibles 8279 | internes 221
chargements 648 | skipped 3 | ÉCHECS 0 | ERREURS 0
done.success = True | EXIT=0
```

**Réconciliation** avec la référence (645 suites / 9 122 `testDone`) :
+3 suites (les 3 fichiers A48), +29 `testDone` = +26 tests visibles
(15 autorité + 8 comportementaux + 3 producteur) + 3 chargements ;
internes 221 = 221 ; skipped 3 = 3.

**Analyse statique** : `flutter analyze --no-fatal-infos` → **87 issues,
0 erreur, 0 warning**.

**Chaîne des commits A48** : `04bcc9e` (correction) → `33c14c6` (fixture de
date TG83) → `9bf5374` (documentation §12/§40) → `529b03c` (harnais).

**Conclusion §41 : mandat A48 validé et clos — suite globale complète sur
SHA figé, 0 échec, 0 erreur, 0 timeout, `done.success=True`, `EXIT=0`.
Aucun test obligatoire hors du dépôt ; aucune donnée historique supprimée ni
migrée ; aucune formule, aucun poids, aucun seuil, aucun critère, aucun
TOP3, aucun ELO, aucune règle financière ou de conservation modifié.
LOT 3 non engagé.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12bis**.

---

## §42 — A48-R : SUPPRESSION DE L'EXCEPTION NON AUTORISÉE

**Mandat** : « A48 — SUPPRESSION DE L'EXCEPTION NON AUTORISÉE », reprise depuis
`5b48c16`. Correction : `1c23666`.

### §42.1 — Ce qui était fautif

1. `lib/utils/date_utils.dart` : `jourNonDemonstreEnLecture`
   (`!ecriture && jourOfficiel == null && numerosConcordent`) — **exception
   métier introduite de ma propre initiative**, alors que la règle d'identité
   était imposée : jour officiel du programme + réunion + course.
2. `lib/screens/mes_paris_screen.dart` : `_retrouverCourseZt()` (et le site
   jumeau `_buildPronosticPMU()`) rapprochaient une course du programme par
   **réunion + course seules**, sans le jour du programme.

### §42.2 — Ce qui est corrigé

- **Exception supprimée** ; condition de rétention réduite à
  `numerosConcordent && jourConcorde` — **trois critères, lecture ET écriture**,
  `ecriture` n'atténue plus rien. Doc réécrite.
- **Règle unique et pure** `identiteCourseDemontree(...)` (module d'identité,
  sans import) : réunion + course + **jour du programme démontré des deux
  côtés** (date validée calendairement ; une date inexistante ⇒ refus).
- `_retrouverCourseZt()` **et** `_buildPronosticPMU()` l'appellent.
  **Aucun repli** ne contourne la vérification.
- Jour non démontré ⇒ `cle == null`, `statut == indeterminee` ; **aucune
  migration, aucune suppression, aucune réécriture rétroactive**. La clé
  écartée est Rendue dans `cleHistoriqueEcartee` : elle reste sur disque.

### §42.3 — Témoins

- Le témoin qui validait l'exception est **inversé** (pas supprimé) :
  « en LECTURE, jour inconnu ⇒ état indéterminé ».
- Ajouts : **+5** cas « quatre cas du mandat » (deux courses mêmes numéros deux
  journées ; date inconnue ; date contradictoire ; identité concordante) ;
  **+5** cas de rapprochement ; **anti-récidive** : 10 combinaisons où lecture
  et écriture doivent rendre une décision strictement identique.
- Nouveau fichier `test/bloc3_lot2_a48r_ecran_rapprochement_test.dart` :
  **3** témoins sur le véritable écran `MesPariScreen`.
- Régression de fixture corrigée sans toucher aucune assertion :
  `test/e10_g41_paris_detail_capture_persistee_test.dart` (le ticket porte
  désormais le jour du programme de sa course).

### §42.4 — Règle anti-récidive

**Aucune règle d'identité ne peut être assouplie, fût-ce « seulement en
lecture », sans mandat écrit explicite.** Toute asymétrie lecture/écriture est
un défaut par défaut, jamais une optimisation. La règle vit à un seul endroit,
est pure, et est **testée par symétrie** : un assouplissement unilatéral fait
échouer un témoin.

### §42.5 — Validation globale sur SHA figé `1c23666`

suites **649** (+1) · testDone **9 166** (+15) · réussites visibles **8 292** ·
internes **222** · chargements **649** · skipped **3** · **échecs 0** ·
**erreurs 0** · **0 timeout réel** · `done.success=True` · **`EXIT=0`**.
Contrôle JSONL indépendant : non-success **0**, 0 événement d'erreur.
Analyse statique : **87 issues, 0 erreur, 0 warning**.

Détail fermé des +15 : 1 témoin rectifié (renommé) + 5 + 5 + 3 + 1 chargement
+ 1 `tearDownAll` = 16 événements dont 1 en remplacement ⇒ +15.
**Aucun test supprimé.**

**Conclusion §42 : mandat A48-R validé et clos. Aucune formule, aucun poids,
aucun seuil, aucun critère, aucun TOP3, aucun ELO, aucune règle financière ou de
conservation modifié ; aucune donnée historique supprimée ni migrée.
LOT 3 non engagé.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12ter**.

---

## §43 — LOT 2 / MANDAT IDENTITE : CLÔTURE DÉFINITIVE

**SHA validé : `c433648321b61bb45fa1dc37de98b8a2130471b4`**
**TREE : `8d3e57e8320c0fb12837e1815be6f7efdf6f1b80`**
Référence de départ du lot : `a19be80`.

### §43.1 — Ce qui est acquis

L'identité d'une course est désormais le **jour officiel du programme**, jamais
l'instant de départ. Une course du programme du 27/12 partie le 28/12 à 00h15
reste identifiée par `…_27122026` : elle retrouve son programme, son arrivée
officielle, son pronostic et son ticket.

Correctifs additifs : `ZtCourse.formaterDistanceAffichage`,
`ZoneTurfService.chargerStatutsPartants(dateStrProgramme:)`,
`decisionsEnAttenteDeCourse(jourProgramme:)`,
`DataRefreshService.reAnalyserCourse(codeReunionSource:)` + retour `bool`,
`AlertService.resoudreCibleDeepLink` / `CibleDeepLink`,
`AlertService.disqPourCourseIdentite`, filtre `estMise` par identité,
`AppAlert.jourProgramme`, recherche de course par `identiteCourseDemontree`.

### §43.2 — Métrique canonique

suites **662** (+13) · testDone **9 263** (+97) · **visibles 8 368** (+76) ·
internes **230** (+8) · chargements **662** (+13) · ignorés **3** (+0) ·
**échecs 0** · **erreurs 0** · **0 timeout réel** · `done.success=True` ·
**`EXIT=0`** · analyse statique **87 issues / 0 erreur / 0 warning**.

> 8 368 vs 8 371 : le compteur brut de « réussites visibles » **inclut** les 3
> `skipped` (`result: success, skipped: true`). Le compteur canonique hors
> ignorés est **8 368**. 8 371 − 3 = 8 368.

Origine mesurée du **+76** : **74 visibles** dans les 13 nouveaux fichiers de
test (+ 8 internes + 13 chargements) **+ 2 visibles** dans le fichier
préexistant `test/bloc3_lot2_a48r_ecran_rapprochement_test.dart` (3 → 5).

### §43.3 — Contre-épreuves

**Anomalies comportementales reproduites** (échec sur `a19be80`, succès sur
`c433648` à assertion identique) : CE distances CE-1…CE-7, A50, A48-W, A48-X,
A48-Y, A48-Z, **A48-U** (`Expected ['28122026'] / Actual ['29122026']`),
**A48-V** (`['jour28']` au lieu de `['jour27']`), **A49-B**
(`[IaMem] Nouveau pronostic créé (post-DQ): R1C1`).

**Protection nouvelle** (aucune anomalie reproduite) : A48-T — la garde
d'identité de `reAnalyserCourse` rend le refus explicite sans qu'une
réinjection fût observée sur les trois routes essayées.

**Extensions d'API** (la fonction n'existait pas sur la base) : A48-S
(`resoudreCibleDeepLink`), A49-A (`AppAlert.jourProgramme`). Le comportement
antérieur — rapprochement par ressemblance — est couvert par A48-W/X/Y et A48-V.

**Durcissement défensif** : CE-5. **Témoins positifs de conservation** : CE-7,
A50-1a, et les 13 fichiers de témoins permanents verts sur `c433648`.

Un échec de **compilation** n'est jamais compté comme contre-épreuve.

### §43.4 — Contrôle différentiel et protections

41 fichiers, +7 723 / −341, 26 commits. 16 fichiers `lib/` modifiés, **aucun
fichier protégé**. Différentiel **nul** sur `ia_pronostic_engine.dart`,
`date_utils.dart` (module pur, 0 import), `gains_tardifs_en_attente.dart`,
`elo_service.dart`, `pmu_models.dart`, `ia_memory_service.dart`,
`ia_performance_screen.dart`, `lib/data/**`. **Aucun** changement de
`pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `android/`, `web/`.
**Aucun test supprimé**, **aucun nouveau skip**, **aucune assertion affaiblie**.

Aucun littéral de poids/seuil apparu dans le diff `lib/` ; aucune comparaison
temporelle ajoutée (T0 / T−10 intacts) ; `kPurgeE1CActivee`,
`_maxPronostics`, `_maxPronosticsAge` intacts ; `_reservations` jamais vidée.

**Conclusion §43 : mandat IDENTITE clos et livré. LOT 3 non engagé.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12quater**.

## §44 — LOT 2 / R1 + R2 (provenance des notifications, annonce honnête du
##       recalcul IA) : clôture sur SHA `77cdcf5` (20261229)

**SHA validé : `77cdcf55515dcb7e511eaaeeaa996072f4ca1945`**
**TREE : `c9cf69cc4552b57fad82e97c6a8ddd6d0c8b9eb1`**
Départ : `9f30e09cf69a397e3e483ded772f2499fe3199c1`.

### §44.1 — Ce qui a été corrigé

- **R1 — provenance.** Le payload natif du canal
  `com.racepredictor.predict/deep_link` est un **identifiant d'alerte**, pas une
  identité de course. `AlertService.resoudreCibleDeepLink(payload,
  depuisNotification:)` le confronte aux **données réelles** des suivis
  (identifiant durable exact, sinon identité officielle démontrée
  jour + réunion + course). Avec `depuisNotification: true`, plus de repli
  « clé canonique ». Les trois défauts (`identitesCompatibles` permissif,
  repli `contains`, scroll vers la première carte) sont **supprimés**.
- **R2 — annonce.** Ordre **détecter → recalculer → annoncer**.
  « 🔄 Pronostic IA mis à jour » n'est émis qu'après un recalcul réel confirmé ;
  en cas de refus, « Recalcul IA non confirmé ».

### §44.2 — Périmètre différentiel

5 fichiers `lib/` modifiés (les seuls autorisés) : `alert_service.dart`,
`data_refresh_service.dart`, `main.dart`, `widgets/paris/alert_widgets.dart`,
`widgets/paris/resultat_dialog.dart`. 2 fichiers de témoins **nouveaux**.
**Aucun** changement de `pubspec.*`, `analysis_options.yaml`, `android/`,
`web/` ; **aucune** formule, aucun poids, aucun seuil, aucun critère, aucun
TOP3, aucun ELO ; **aucun** test supprimé, **aucun** skip ajouté, **aucune**
assertion affaiblie.

Contrôle statique du handler `openCourse` (`lib/main.dart` l.1330-1373) :
lecture seule, **aucun harnais Android nouveau**.

### §44.3 — Validation

| Mesure | Résultat |
|---|---|
| Témoins permanents | 15 (A51 ×9, A52 ×6) — tous VERT |
| Contre-épreuves sur `9f30e09` | A52-1 ROUGE, A52-2 ROUGE, A52-4 ROUGE ; A52-3, A52-5a, A52-5b VERTS avant et après |
| Validations ciblées | 22 fichiers, 170 tests, 0 échec |
| `flutter analyze` global | **87** diagnostics, réconciliation **individuelle identique** à `9f30e09` |
| Suite globale machine | **664 suites / 9 282 testDone** / 8 386 visibles / 896 internes / 3 ignorés / **0 échec / 0 erreur** / `done.success=True` / `EXIT=0` |

Réconciliation du différentiel **+19** : `+11`
(`bloc3_lot2_a51_provenance_notifications_test.dart`) et `+8`
(`bloc3_lot2_a52_annonce_recalcul_reel_test.dart`) = 15 témoins visibles
+ 2 `loading` + 2 `tearDownAll`. **Toutes les 662 autres suites : Δ = 0.**

### §44.4 — Fait mesuré laissé à l'arbitrage

Un cheval officiellement `DISQUALIFIE` **participe encore** au recalcul IA
`[DÉMONTRÉ]` : `statutPmu` n'est jamais assigné dans `lib/` (le parseur saute
les `NON_PARTANT` et ne pose pas le statut), `estHorsCourse` reste `false`,
`reAnalyserCourse` ne filtre que sur `estHorsCourse` et n'utilise `disqualifies`
que pour le libellé de log, et `analyserCourseAvecCriteres` ne filtre aucun
statut. **Comportement préexistant**, hors périmètre du mandat : **non
corrigé**, aucun nouvel audit, aucun arbitrage. La portée du témoin A52-5b est
« aucun partant actif ⇒ pas de recalcul », **pas** « un disqualifié est exclu ».

**Conclusion §44 : mandat LOT 2 / R1 + R2 clos et livré sur `77cdcf5`.
LOT 3 non engagé. Aucun APK.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12quinquies**.

## §45 — LOT 2 / A53 (exclusion du cheval hors course dans le calcul IA) :
##       clôture sur SHA `5a78d34` (20261229)

**SHA validé : `5a78d34a9fc3c09aa7e7fdf28faaaf0237b04b1c`**
**TREE : `f28b5eaa5013cf8e56835d0d25f01e66e4c33667`**
Départ : `e9a10f3cf69a397e3e483ded772f2499fe3199c1`.

### §45.1 — Ce qui a été corrigé

- **Palier 1 `185aa4b`** — `_calculerPronosticsBatch` (isolate) transmet une
  course **filtrée** (`!p.estHorsCourse`) au moteur, à la décision de pari et à
  la sérialisation. Aucun partant actif ⇒ aucun pronostic.
- **Palier 2 `6eda696`** — `_signaturedReunions` porte le **statut officiel**
  des partants (`!numero:statutPmu`) pour les courses non terminées : un
  passage `PARTANT → DISQUALIFIE` à effectif constant déclenche la cascade
  **existante** (détection → `reAnalyserCourse` → `invaliderEtRecalculer`).
  Anti-doublon **conservé**.
- **Palier 3 `a154bc1`** — repli synchrone et recréation filtrés de même ;
  `ZtCourse.copyWith` **conserve** `nombreDeclaresPartants`.
- **Complément `5a78d34`** — `ZtCourse.toJson()` / `fromJson()` transportent
  `nombreDeclaresPartants` (clé `nombre_declares_partants`).

### §45.2 — Périmètre différentiel

**3 fichiers `lib/`** modifiés sur l'ensemble du chantier A53 :
`lib/services/data_refresh_service.dart`, `lib/services/ia_memory_service.dart`,
`lib/models/zt_models.dart` — **3 fichiers de production au total**, tous
strictement limités au **périmètre des partants transmis** et au **transport**
de l'effectif réglementaire.
**Aucun** changement de `pubspec.*`, `analysis_options.yaml`, `android/`,
`web/`. **Aucune** formule, aucun poids, aucun seuil, aucun critère, aucun
TOP3, aucun ELO, aucun apprentissage. **Aucun** test supprimé, **aucun** skip
ajouté, **aucune** assertion affaiblie. **Aucun APK. LOT 3 non engagé.**

### §45.3 — Validation

| Mesure | Résultat |
|---|---|
| Témoins permanents | **9** (A53-1 … A53-9) — tous VERT |
| Contre-épreuves `e9a10f3` | CE-A53-1, CE-A53-2, CE-A53-6 ROUGES (échecs d'**assertion**, pas de compilation) |
| Contre-épreuves `bb00918` | idem : les trois ROUGES |
| Contre-épreuve du transport (`59c9411`) | A53-1, A53-8, A53-9 ROUGES : `Actual: <null>` |
| ARB-57 + G67 | 91 tests, 0 échec |
| Protections directes (A51, A52, a48t, mecanismes, chaîne 12 étapes) | 37 tests, 0 échec |
| `flutter analyze` global | **87** diagnostics, réconciliation **individuelle identique** à `9f30e09` |
| Suite globale machine | **665 suites / 9 293 testDone** / 898 internes / 3 ignorés / **0 échec / 0 erreur** / `done.success=True` / `EXIT=0` |

Réconciliation du différentiel **+11** vs `77cdcf5` (664 / 9 282) : la seule
suite ajoutée est `test/bloc3_lot2_a53_exclusion_disqualifie_test.dart`
(9 témoins + 2 lignes `hidden`). **Toutes les 664 autres suites : Δ = 0.**

### §45.4 — Incident de mesure consigné (aucune correction)

Un premier run global a rendu `EXIT=1` sur **un seul** échec :
`test/services/l2_e5_arb55_restauration_test.dart`, témoin S12
(`cloturesDeLaGeneration(generationApres)` = 2 au lieu de 1). Ce témoin repose
sur une **minuterie réelle** et n'atteint ni `toJson` ni `fromJson` de
`ZtCourse`. Mesuré : le fichier seul est vert 12/12 quatre fois de suite, vert
dans les suites `77cdcf5` et `59c9411`, et le run global suivant est
entièrement vert. **Aucune assertion affaiblie, aucun skip, aucun test
modifié.** Les deux runs sont conservés (`suite_5a78d34.jsonl` retenu,
`suite_5a78d34_RUN1_INSTABLE.jsonl` archivé).

**Conclusion §45 : chantier A53 clos et livré sur `5a78d34`.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12sexies**.

---

## §46 — A53 (ARBITRAGE) : le classement IA actif — clôture du raccordement

**Base : `48ccdb4`. Livré sur `c0ce9e9a0b201881850d4c605390b9c0133de9ac`.**

### §46.1 — Ce qui a été corrigé

Le contrôle indépendant du 29/12 a établi que le filtrage A53 ne couvrait que
les chemins **persistés** (mémoire IA) et non ceux qui **produisent le pronostic
affiché**. Un cheval `DISQUALIFIE` recevait donc un rang IA et entrait dans la
normalisation min/max des autres chevaux (`_normaliserScores`).

**Arbitrage** : filtrage en amont sur une copie de travail, moteur GELÉ.
**Deux listes** : `partants` (officielle, complète) et `partantsActifsIA`
(classement actif). Aucune suppression de donnée officielle ; aucun rang IA
pour un cheval exclu (il n'est pas relégué en dernière position).

### §46.2 — Périmètre différentiel

**7 fichiers `lib/`** modifiés, 144 insertions / 18 suppressions :

`lib/models/zt_models.dart`, `lib/services/zone_turf_service.dart`,
`lib/services/recommandation_pari_service.dart`,
`lib/services/recherche/score_brut_v6.dart`,
`lib/screens/course_detail_screen.dart`, `lib/screens/paris_detail_screen.dart`,
`lib/widgets/bet_bottom_sheet.dart`.

**`lib/services/ia_pronostic_engine.dart` : STRICTEMENT INCHANGÉ**
(`git diff 48ccdb4..c0ce9e9 -- …` → vide). **Aucune** formule, aucun poids,
aucun seuil, aucun des 19 critères, aucun apprentissage, aucune règle
financière. **Aucun** test supprimé, **aucun** skip, **aucune** assertion
affaiblie. **Aucun APK. LOT 3 non engagé.**

### §46.3 — Validation

| Mesure | Résultat |
|---|---|
| Témoins A53 (affichage) | **11** — tous VERT |
| Témoins A53 (mémoire, historiques) | **9** — tous VERT |
| Total A53 | **20 témoins verts** |
| Contre-épreuve portable `48ccdb4` | CE-A53-AFF-1 et CE-A53-AFF-2 **ROUGES** (échecs d'assertion) |
| Contre-épreuve portable `c0ce9e9` | les deux **VERTS** |
| `flutter analyze` global | **87** diagnostics, 0 erreur, 0 avertissement, réconciliation **87/87 identique** |
| Protections de la cascade (a26, raccordement_d4) | 43 tests verts |
| Suite globale machine | voir §46.4 |

### §46.4 — Suite globale machine

Référence `5a78d34` : 665 suites / 9 293 `testDone` / 898 hidden / 3 ignorés.

Mesure sur `c0ce9e9` (`suite/suite_c0ce9e9.jsonl`, 12 615 058 octets,
SHA-256 `df6183b04da289e41420a0e9bf8a8e790b36a4f002af28103b8fa0fd383abd92`) :

| Indicateur | Référence | Mesure | Delta |
|---|---|---|---|
| suites (`allSuites.count`) | 665 | **666** | +1 |
| `testDone` | 9 293 | **9 305** | +12 |
| dont hidden | 898 | **899** | +1 |
| tests ignorés | 3 | **3** | 0 |
| échecs | 0 | **0** | 0 |
| erreurs | 0 | **0** | 0 |

`EXIT=0` · `done.success=true` · `done.time=958 057 ms`.
Réconciliation différentielle : **une seule** suite voit son compte changer —
`test/bloc3_lot2_a53_raccordement_affichage_test.dart` (0 → 12 `testDone`, dont
1 hidden ; ses 11 témoins A53-A1 … A53-A11 sont tous `success`). Aucune suite
disparue, Δ = 0 sur les 665 autres. Témoin S12
(`l2_e5_arb55_restauration_test.dart`) : **VERT** sur ce run.
Compteurs mesurés, jamais imposés : `suite/RECONCILIATION_c0ce9e9_A53_AFFICHAGE.txt`.

**Conclusion §46 : raccordement A53 complet — les deux listes sont en place,
le moteur est gelé, la contre-épreuve est rouge avant et verte après.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12septies**.

---

## §47 — LOT 2 · la publication du recalcul (30 décembre 2026)

**Base** `c689a3eba4315bc93a74e214a8519755c0ac18a7` ·
**SHA fonctionnel** `8d1f133a4197be38f5ee48b9100ecbbb8ab67c6c`
(arbre `651dc83d0f7b308461579096d5b19ac882ef4e70`) ·
**Mandat** `Consigne_unique_BLOC3_LOTS_2_3_4_6.md` §2.

### §47.1 — Le défaut restant après §46

`reAnalyserCourse` écrivait `newCourses[idx] = courseFiltre` : la **copie
d'entrée** du moteur, qui porte les anciens `scoreIA` / `rang` et ne contient
plus le disqualifié. Le produit du calcul (`partantsClasses`) n'était publié
nulle part. Trois effets : scores périmés à l'écran, DQ disparu des officiels,
classement en circulation à zéro actif. Le moteur n'était pas en cause.

### §47.2 — Périmètre différentiel

11 fichiers, 1 116 insertions / 207 suppressions. 8 fichiers `lib/` :
`data_refresh_service.dart` (publication fusionnée, `statutsOfficiels`,
`_ecrireProtegeCache`, nouvelle référence `_reunions`),
`alert_service.dart` (motif PMU exact transmis), `ia_memory_service.dart`
(`captureProbabilites` immuable), `zone_turf_service.dart`
(`remplacerProgrammeSiCourant`), `programme_screen.dart` et `races_screen.dart`
(`!identical` au lieu de la longueur), `course_detail_screen.dart`
(`_suivrePublication`), `paris_detail_screen.dart` (fiche ouverte + favoris
PMU sur champ actif + `_signalementHorsCourse` en `SliverToBoxAdapter`).
3 fichiers `test/` : `bloc3_lot2_a53_publication_recalcul_test.dart` (créé,
15 témoins), `a48t_reanalyse_verite` et `a49b_r04g_identite_refusee`
(réalignés sur 6 officiels / 5 actifs, sans suppression d'assertion).

### §47.3 — Validation

| Mesure | Base | Copie corrigée |
|---|---|---|
| témoin publication (15 cas) | **+2 −13** | **+15** |
| contrôles positifs R4 / R11 | verts | verts |
| groupe ciblé (27 fichiers) | — | **207 tests, 0 échec** |
| `flutter analyze` | 87 informations | **87 informations, 0 erreur, 0 avertissement** (87/87 identique) |
| suite globale machine | 666 / 9 305 / 899 hidden / 3 ignorés | **667 / 9 322 / 901 hidden / 3 ignorés / 0 échec / 0 erreur / `EXIT=0` / `done.success=true`** |

`+1 suite, +17 testDone, +2 hidden, ignorés inchangés, 0 suite disparue` ;
une seule suite change de compteur. Journal 12 664 405 o,
SHA-256 `babdb66bf798c1061841e6330c09b6300cb3f26c9d07a22540fc96c140f235f8`.

`ia_pronostic_engine.dart` : **strictement inchangé** (vérifié avant commit).

**Conclusion §47 : la publication du recalcul est raccordée — le produit du
calcul est publié dans la réunion exacte, le DQ reste officiel, la confiance
vient du classement recalculé, les écrans déjà ouverts sont notifiés. Le
LOT 2 est clos sur `8d1f133`. Le LOT 3 n'est pas démarré.**

Détail complet : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12octies**.


---

## §48 — BLOC 3 · LOT 3 : clôture (30 décembre 2026)

**Base** `8d1f133a4197be38f5ee48b9100ecbbb8ab67c6c` (clôture LOT 2) ·
**SHA fonctionnel** `c046f6721a1b0189fd9eed74e52ff12832b1f461` ·
**Mandat** : consigne unique BLOC 3 / LOT 3 — les 20 obligations.

### §48.1 — Périmètre différentiel

25 fichiers `lib/` (2 créés), 1 fichier `android/` (`MainActivity.kt`), 0
`pubspec`, 32 fichiers `test/` (24 créés, 8 modifiés, **0 supprimé**),
**0 suite disparue**. `lib/services/ia_pronostic_engine.dart` : **0 diff**
— moteur gelé, vérifié avant chaque commit.

### §48.2 — Validation

| Mesure | Résultat |
|---|---|
| `flutter analyze --no-fatal-infos` | **87 issues found — 0 erreur, 0 avertissement** |
| Suite globale machine (`c046f67`) | **691 suites / 9 502 testDone / 8 569 visibles / 242 hidden / 3 ignorés / 0 échec / 0 erreur / `EXIT=0` / `done.success=true`** |
| Réconciliation vs `8d1f133` | +24 suites, +180 testDone, **3 skips identiques 3/3**, 0 suite disparue |
| Un échec mesuré et traité | premier passage sur `8ee9fe1` : 2 échecs (`V23-3`, `E7`) → cause unique démontrée (duck-typing nu sur `storageKey`/`key`), correctif + témoin `A16-T7`, journal conservé |

Journal : 12 950 447 octets, SHA-256
`d0aa2cdf1faf5532d546183ebbbcd4b4bbc4d57470d877ebbb63ce9eccaec6ad`.

### §48.3 — Bilan des 20 obligations

**17 obligations closes** (correction validée ou contrôle de conservation
vérifié), **3 obligations à validation physique due : A10, A11, A26** — les
tests Flutter, verts, **ne remplacent pas** la validation sur appareil.
Détail nominatif : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md` **§12nonies.5**.

### §48.4 — Encaissement

Aucun APK. LOT 4 non engagé. Aucun nouvel audit général. Le LOT 3 est
techniquement clos sur `c046f67` ; la présente livraison attend validation.

**Conclusion §48 : le LOT 3 est clos sur `c046f67` — analyse 87/0/0, suite
globale unique 691/9 502/242/3/0 échec, moteur gelé, protections non
régressées, validations physiques A10/A11/A26 documentées comme dues.**


---

## §49 — LOT 3 · A14 R2 : lecteurs tolérants (30 décembre 2026)

**Base** `206fb80` · **SHA fonctionnel** `2860643`.

3 lecteurs de préférences (`best_bet_screen.dart`, `profile_screen.dart`,
`profile_progression_tab.dart`) levaient `_TypeError` sur une valeur de type
incompatible. Correctif de **lecture seule** : `prefs.get(...)` + test de type,
défaut d'écran existant, **disque intact**, **0 écriture ajoutée**, **0 clé
modifiée**, moteur **0 diff**.

Contre-épreuve : témoins seuls sur la base → **+5 −6** (six `_TypeError`).
Après : **12 testDone / 11 visibles / 0 échec**. Gardes : **25 tests verts**.
Analyse : **87 / 0 / 0**. Suite globale unique
`2860643` : **691 / 9 508 / 8 575 vis. / 242 hidden / 3 ignorés / 0 échec /
`EXIT=0` / `done.success=true`** — delta **+6**, une seule suite.

Journal : 12 964 336 o, SHA-256 `d9132aa9…5624789a`.

**A10, A11, A26 restent dues en validation physique. Aucun APK. LOT 4 non
engagé.** Détail : `docs/BLOC3_LOT2_ETAT_AVANCEMENT_20261226.md`
**§12nonies.bis**.


---

## §50 — LOT 6 · A38 (démarrage réel par isolats), A48 `proguard-rules`, A27/A49 archivés (31 décembre 2026)

**Base** `5ccc28c` · **SHA fonctionnel** `ce6bc955776fa2bd2bdf36e952a4dde77dd6ea11`
(TREE `43ed1a2161a33764bfc50b6bdc6c80fa90f67fc3`).

A38 : les 4 migrations de démarrage rendent `ResultatMigrationDemarrage` (état, écritures
confirmées, relecture) ; le succès n'est armé que si les 4 aboutissent. Harnais découpé en
**isolats neufs** (R.1/R.2, R.3, R.4/R.5, R.5b, R.6) + support mutualisé — 4 causes mesurées :
variables de module partagées entre `testWidgets` d'un même fichier, `Completer` hors zone
`runAsync`, condition d'attente d'un 2ᵉ `main()` déjà vraie, compteur global trop large.
**25 tests visibles** (20 F1–F6 + 5 comportementaux).

E10 : cause mesurée du `'!timersPending'` = **chien de garde de verrou sqflite** armé pendant
la lecture SQLite de `LigneDoubleCompacte`. Attente bornée sur la terminaison effective
(`SourceProjections.lecturesTerminees` / `aDesLecturesEnVol`) + drainage du temps simulé
placé **après** la preuve. Q.1–Q.8 inchangées.

A48 : `android/app/proguard-rules.pro` (107 l., 18 `-keep` nommées, **aucune règle globale**,
**aucun `abiFilters`/`splits`**). A27/A49 archivés (`.bak` hors index, `.gitignore`).

**Suite globale unique** `ce6bc95` : **707 suites / 9 694 `testDone` / 8 727 visibles /
257 hidden / 707 chargements / 3 ignorés / 0 échec / 0 erreur / `EXIT=0` /
`done.success=true`**, 951 s, journal 13 423 146 o, SHA-256
`3a95a064f8c840ddc0e0df28a895280064d9caa4deb40e0bb6adb273c0876766`.
Écart vs LOT 4 (`2df177b`, 701/9 653) : **+6 suites / +41 `testDone`**, intégralement
expliqué par les **6 nouveaux fichiers de test A38** (21+4+4+4+4+4 = 41) ; aucune suite
perdue, aucun ignoré nouveau (3 → 3). Analyse : **87 / 0 / 0**. Fichiers gelés : **0 diff**.

**A48 comporte DEUX réserves distinctes, toutes deux `[NON MESURABLE ICI]` :**
**A48-1** configuration Gradle **résolue** non mesurée (3 tentatives consignées : `--offline`
⇒ plugin `kotlin-dsl 5.1.2` irrésoluble ; en ligne ⇒ disque à 960 M libres / 98 %) ;
**A48-2** **validation physique de l'APK** encore **DUE**. Aucun APK produit.

**A10, A11, A26, A32, A34, A36 (7 scénarios), BT-0 restent dues en validation physique.
Registre des réserves des LOTS 3 et 4 inchangé. Aucun LOT 7/8/9 engagé.**
Détail : `docs/BLOC3_LOT6_CLOTURE_LOGICIELLE_REGISTRE_20261231.md`.

---

## §51 — BLOC 3 · LOTS 7, 8 et 9 : clôture logicielle, delta de tests et erratum LOT 6 (1ᵉʳ janvier 2027)

**Base** `d7a55396e58e9c7bc15e2a7e91dd0612325401df` (arbre
`1fc17090c49d6cfd2a6101d216c2150fba6ad639`).
**Commit fonctionnel** `0893f65d6344719b6f68cce9fedda534f2b64c41`, **arbre**
`b8a715eea45893b30b47a7285a863e8afa31fc98`, parent
`39eb6cf81f4ca8700bc6b0751f72ef531afee715`.

### Erratum documentaire du LOT 6 `[MESURÉ]`

Les chiffres publiés au §50 pour `ce6bc95` (« 707 suites / 9 694 `testDone` /
8 727 visibles ») décrivaient le journal de la veille du correctif A38 R3.
Le journal machine définitif, celui de `ebdd6cea9d650f280d98e3b5050d29a064b4122a`
(arbre `1301f1d2b69898c67bcc673e7d71d40eef47890a`), donne :

**707 suites / 9 725 `testDone` / 8 758 réussites visibles / 3 ignorés /
257 internes / 707 chargements / 0 échec / 0 erreur / `EXIT=0` /
`done.success=true`.**

Le §50 est **conservé tel quel** : sa valeur est rectifiée ici, sans effacement
d'aucun résultat antérieur. De même, l'affirmation du §50 reprenant « les 6
classes du manifeste » est rectifiée par le **§8.1 du registre LOT 6** :
composants applicatifs réellement déclarés au manifeste =
**MainActivity, RacePredictorWidget, BootReceiver**. La présence de règles
`-keep` n'est pas une certification R8.

### Les trois lots `[MESURÉ]`

| Étape | Commit | Arbre | Fichiers | Témoins |
|---|---|---|---|---|
| LOT 7 — affichage adaptatif (C57-01) | `3f1352d7b147e4ab7516cf43b81afdb8c30ec3a8` | `cb36d81d14bb1517c0c68c5a93c763aa8a12ed94` | 2 273 | +23 verts, rouge préalable `+1 -8` |
| LOT 8 — zoom tactile global (C57-02) | `8e0601f132ed9451ff00980452d7655eafb77565` | `561f3b9458ce52c7710da5e833992f1f0e0048cb` | 2 277 | +59 verts, rouge préalable `+0 -2` |
| LOT 9 — widget Android (C64-01→C64-15, A28) | `39eb6cf81f4ca8700bc6b0751f72ef531afee715` | `1554ae642fca3a348354e0f77e051096fe6f4eab` | 2 280 | +43 verts, rouge préalable `+0 -6` + écart XML `['View']` |

**Delta de clôture du 1ᵉʳ janvier 2027** (option 1 retenue par Yax) : correctif
**limité à quatre tests historiques**, aucune correction métier de production.
`git diff --exit-code 39eb6cf 0893f65 -- lib android pubspec.yaml pubspec.lock`
⇒ EXIT=0. Les quatre suites passent de `+40 -10` à **`+50: All tests passed!`**.
Périmètre total depuis la base : **44 chemins** (40 issus des patchs + 4 tests).

### Suite globale machine unique `[MESURÉ]` sur `0893f65`

**EXIT=0 — 713 suites / 9 757 `testDone` / 8 782 réussites visibles /
259 internes / 713 chargements / 3 ignorés / 0 échec / 0 erreur /
`done.success=true`.** Journal 13 616 455 o, SHA-256
`3679ab826afe9c6db3cbf5826348ba28b346e064b4f1d9a0933953bbc018a745`.

Réconciliation contre `ebdd6ce` : **+24 nouveaux, 0 disparu**, 8 758 + 24 = 8 782.
Les 24 ajouts sont les six fichiers de témoins des lots 7, 8 et 9 (9 + 1 + 2 + 3
+ 6 + 3). Les trois ignorés gardent leurs intitulés exacts (`A26-COEX-2.1`,
`TG85-n59/60`, `TG85-n63/64`) : **aucun skip ajouté ni retiré**.

L'analyse reste à **87 `info`, 0 erreur, 0 avertissement**, aux mêmes
emplacements et multiplicités. `controle_android.py` : **8/8 OK**, avec un écart
XML vide. Le décodeur Kotlin, rejoué contre le corpus du nouveau SHA
(`14230c7faa40ff866f95f16d94f4033693eb4f93b1e890f82374a77275480f5c`), rend
`JVM_EXIT=0` et refuse les 16 charges invalides. Fichiers gelés : **0 diff**,
24/24 protections exactes.

`[DÉCLARÉ]` Le résultat des **84 suites ciblées** (EXIT=0, 726 visibles) est un
résultat **ciblé** et n'est pas le résultat global. Le rouge de la première
clôture (`EXIT=1`, 10 échecs) est **archivé et conservé**, jamais additionné au
vert.

### Réserves `[NON MESURABLE ICI]` et ordre

Restent **dues et distinctes** : A10, A11, A26, A32, A34, A36 (7 scénarios),
BT-0, **A48-1** (configuration Gradle effectivement résolue — `./gradlew --offline
:app:tasks` échoue sur le plugin `kotlin-dsl 5.1.2`), **A48-2** (distribution et
validation physique de l'APK) et **C64-15** (procès-verbal par matériel et
lanceur), avec les parcours `PARCOURS.tsv` / `SUIVI_18.tsv`. Deux débordements
**préexistants** de l'écran `Mes paris` sur données Ahem restent classés et
inscrits en réception : ils ne sont ni élargis ni déclarés absents.

**Aucun APK, aucun build web, aucun LOT 5, aucun LOT 10.** Services 5060, 5061
et 5062 intacts. L'ordre demeure **7 → 8 → 9 → 5 → 10**. Le jalon n'est pas
déclaré clos avant la validation de Yax.
Détail : `docs/BLOC3_LOTS_7_8_9_CLOTURE_LOGICIELLE_REGISTRE_20270101.md`.
