# PRÉPARATION DU FUTUR AGENT IA INDÉPENDANT — CHANTIER DÉDIÉ (NON OUVERT)

**Statut : DOCUMENT DE PRÉPARATION.** Aucun chantier n'est ouvert.
Aucune ligne de code n'est autorisée par ce document.

**Date :** 3 décembre 2026.
**Branche :** `main` uniquement.
**Rang dans l'ordre figé :** **après** l'audit total et après les chantiers d'affichage
adaptatif. Voir `docs/FEUILLE_DE_ROUTE_GENERALE.md` §24.3 pour la position exacte.
**Ne devance aucun engagement antérieur.**

---

## §0 — AVERTISSEMENT DE MÉTHODE

Ce document décrit **ce qui devra être vérifié**, pas **ce qui sera construit**.

Il ne définit **aucune** architecture, **aucun** algorithme, **aucun** modèle. Il recense :

1. ce que l'agent devra **pouvoir faire** (capacités),
2. ce qu'il devra **pouvoir lire** (sources de données),
3. ce qu'il ne devra **jamais faire** (interdictions),
4. ce qui **n'existe pas encore** et qui bloque (verrous mesurés).

Toute mention d'une capacité est `[HYPOTHÈSE]` tant qu'elle n'a pas été validée.

---

## §1 — CE QUI EST DÉJÀ DÉCIDÉ, ET QUI S'IMPOSE À L'AGENT

`[DÉCLARÉ]` Décisions utilisateur antérieures, non modifiables par ce document :

| # | Décision | Conséquence pour l'agent |
|---|---|---|
| D1 | L'agent est **local** | Aucun appel à une API externe, aucun abonnement, aucun service tiers |
| D2 | L'agent **ne doit jamais perturber** l'apprentissage de l'IA actuelle | Lecture seule sur toute la mémoire IA |
| D3 | **Pas de second apprentissage sur IA + PMU** | Le pronostic IA + PMU reste **évalué**, jamais entraîné |
| D4 | **Pas de troisième moteur de pronostic** sans décision explicite | L'agent **n'émet pas** de pronostic propre |
| D5 | L'agent **n'agit pas seul** sur les paramètres | Aucune modification automatique d'un poids, d'un seuil, d'une formule |
| D6 | Les formules validées sont **figées** | β = 1 définitif, λ = 0 provisoire, 18 coefficients non démontrés |
| D7 | Compte utilisateur et synchronisation multi-appareils = **dernier chantier** | L'agent ne présuppose **aucun** stockage distant |

`[DÉRIVÉ]` Un agent qui respecte D1 à D7 est un **lecteur**. Sa valeur est de **lire mieux**
ce que l'application produit déjà, pas de produire davantage.

---

## §2 — CE QUI EXISTE DÉJÀ ET QUE L'AGENT DEVRA RÉUTILISER

`[MESURÉ]` Inventaire par lecture des fichiers du dépôt. Aucune de ces ressources n'est à
recréer.

### §2.1 — Outils d'analyse existants

| Fichier | Lignes | Rôle |
|---|---|---|
| `lib/screens/ia_performance_screen.dart` | 5 079 | Performance de l'IA, historiques |
| `lib/screens/simulation_screen.dart` | 1 755 | Simulation de scénarios (de fait : le « laboratoire IA ») |
| `lib/screens/roi_value_screen.dart` | 1 022 | Valeur et ROI |
| `lib/screens/audit_screen.dart` | 177 | Audit interne |
| `lib/screens/ia_journal_screen.dart` | — | Journal d'apprentissage |
| `lib/services/simulation_service.dart` | 288 | Moteur de simulation |
| `lib/services/simulation_candidate_service.dart` | 85 | Génération de candidats |
| `lib/services/roi_value_service.dart` | 391 | Calcul de ROI |
| `lib/services/ia_audit_cache_service.dart` | — | Cache d'audit |

`[MESURÉ]` Le terme « laboratoire IA » n'apparaît comme **écran** nulle part ; il n'existe
pas de `laboratoire_ia_screen.dart`. Le laboratoire **de fait** est la combinaison
`simulation_screen` + `roi_value_screen` + `ia_performance_screen` + `audit_screen`.

### §2.2 — Données PMU disponibles

Voir `docs/INVENTAIRE_DONNEES_PMU_CHANTIER56.md` (146 lignes, 7 sections). Catégories :

- **Exploitées** : cotes (directe + référence), musique, gains, record, statistiques.
- **Récupérées mais non exploitées** : `nombreIndicateurTendance` (**0 lecture dans
  `lib/`** — `[MESURÉ]`).
- **Disponibles, interprétation incertaine** : `commentaireApresCourse` (source
  `DATAHIPPIQUE`), `avisEntraineur`, `incident`, `deferre`, `oeilleres`.
- **Dérivées par l'application** : ELO, poids adaptatifs, auras, calibrations.
- **Absentes** : toute correction de biais favori-outsider ; toute cote d'autres opérateurs.

### §2.3 — Mémoire IA et historiques

`[MESURÉ]` `lib/services/ia_memory_service.dart` (protégé) : 19 critères, poids adaptatifs,
`PalierCalendrier`, `_purgerVieuxPronostics`, `_maxPronostics = 600`,
`_maxPronosticsAge = 90`.

---

## §3 — CAPACITÉS ATTENDUES `[HYPOTHÈSE]`

Liste des capacités exprimées par les exigences validées. Chacune est une **hypothèse de
travail**, pas une spécification.

| # | Capacité | Source de l'exigence | Prérequis manquant |
|---|---|---|---|
| A1 | Comparer les deux pronostics | §2 et §3 (mandat) | **le pronostic IA initial figé n'existe pas** |
| A2 | Exploiter les statistiques de chaque pronostic | §3 Mode 1 / Mode 2 | idem A1 |
| A3 | Étudier leur complémentarité | §3 Mode 3 | idem A1 |
| A4 | Exploiter une référence PMU seule | §4 / §5 | **référence non arbitrée** (§5 de `ETUDE_REFERENCE_PMU_SEULE`) |
| A5 | Analyser les résultats historiques | §10 | — disponible |
| A6 | Identifier forces et faiblesses de chaque mécanisme | §10 | A1 |
| A7 | Détecter les dérives | §10 | A1, historique suffisant |
| A8 | Évaluer les occasions de pari | §10 | règles financières existantes |
| A9 | Justifier ses conseils | §10 | traçabilité |
| A10 | Proposer des améliorations **argumentées** | §10 | **aucune application automatique** |

`[DÉRIVÉ]` **Quatre capacités sur dix (A1, A2, A3, A6) sont bloquées par une seule
absence** : le pronostic IA initial figé n'est pas enregistré en base.
`insererPronostic` n'a **qu'un seul appelant** — `depot_pronostics_externes.dart:385` —
et c'est le pronostic **externe**.

`[DÉRIVÉ]` **Préparer l'agent avant de lever ce verrou serait préparer un lecteur pour un
document qui n'existe pas.** C'est le point le plus important de ce document.

---

## §4 — INTERDICTIONS ABSOLUES DE L'AGENT

| # | Interdiction | Motif |
|---|---|---|
| I1 | Modifier un des 19 critères, une formule, un poids | protection absolue |
| I2 | Modifier β, λ, les seuils IA, la descente de gradient | formules validées |
| I3 | Écrire dans la mémoire IA ou ses historiques | D2 |
| I4 | Créer un apprentissage sur IA + PMU | D3 |
| I5 | Émettre un troisième pronostic | D4 |
| I6 | Appeler une API externe ou un service payant | D1 |
| I7 | Supprimer un pronostic | interdiction en vigueur |
| I8 | Modifier `estExploitable`, les règles PMU, les règles financières | protection absolue |
| I9 | Toucher `ia_memory_service.dart`, `arrivee_officielle_service.dart`, `PontElo` | protection absolue |
| I10 | Migrer le schéma (reste v4), créer une table, créer un index | hors périmètre |
| I11 | Se présenter comme une autorité de décision | l'agent **propose**, l'utilisateur **décide** |

`[DÉRIVÉ]` **I11 est une exigence de conception, pas de politesse.** Un agent qui
affirmerait « il faut parier sur X » franchirait D4 par la bande.

---

## §5 — VERROUS MESURÉS QUI BLOQUENT LA PRÉPARATION

| # | Verrou | Mesure | Conséquence |
|---|---|---|---|
| V1 | **Le pronostic IA initial figé n'existe pas** | `insererPronostic`, 1 seul appelant (`depot_pronostics_externes.dart:385`), et c'est l'externe | M1, M2, M3 non calculables ; A1/A2/A3/A6 bloquées |
| V2 | **La cote directe est post-départ** | 249 / 249 mesures après le départ | toute comparaison temporelle fausse sans figer l'instant |
| V3 | **La référence PMU seule n'est pas arbitrée** | aucune décision écrite | A4 bloquée |
| V4 | **`nombreIndicateurTendance` n'est pas documenté** | présent sur 362 / 450 références (80,4 %), 0 lecture dans `lib/` | sémantique inconnue, usage impossible |
| V5 | **Un tiers du champ est écrasé sur le critère cote** | 156 / 451 cotes ≥ 20,82 → score identique 10,0 | l'IA perd de l'information que le marché détient |
| V6 | **La chaîne du critère R est partiellement défaillante** | 4 défauts documentés (`cote_tracker_service.dart:369-395`) | toute référence bâtie sur l'évolution des cotes hériterait du défaut |
| V7 | **L'échantillon disponible est petit** | 44 courses, 22 appariables, 249 participants | aucune conclusion modérée ne peut être déclarée significative |

`[DÉRIVÉ]` **V1 est un verrou dur ; les autres sont des conditions.** Tant que V1 n'est pas
levé, l'agent ne peut rien comparer. C'est pourquoi ce document **ne décrit aucun
algorithme** : il n'aurait aucune donnée à consommer.

---

## §6 — CE QUE L'AGENT NE DEVRA PAS DEVENIR

Trois dérives, chacune correspondant à un interdit déjà posé :

1. **Un deuxième moteur de pronostic déguisé.** Si l'agent produit un classement propre,
   il devient un troisième moteur (D4). Sa sortie doit être **une comparaison**, pas un
   classement.
2. **Un optimiseur automatique.** S'il ajuste des poids pour améliorer un score, il fait de
   l'apprentissage (D3, I3) et il touche aux formules (I1, I2).
3. **Un juge de l'IA.** Il n'a pas à décider laquelle des deux approches est « la bonne ».
   Il doit **décrire** les situations où chacune est plus pertinente.

`[HYPOTHÈSE]` Ces trois dérives sont les plus probables pour un agent de ce type. Elles
sont nommées ici pour être **détectées**, pas pour être évitées par hasard.

---

## §7 — CE QUE CE DOCUMENT NE PROUVE PAS

- Il **ne prouve pas** que l'agent sera réalisable. Il recense des verrous.
- Il **ne prouve pas** que les outils existants suffiront. Ils devront être **adaptés** aux
  deux pronostics (décision validée), et cette adaptation n'est **pas faite**.
- Il **ne prouve pas** qu'un échantillon de 44 courses suffira à entraîner quoi que ce soit.
  **Il dit le contraire** : à cette taille, aucune inférence robuste n'est possible.
- Il **ne préemptait aucune décision** sur la référence PMU seule.
  > ⚠️ **Actualisé par §9.** Cette décision a été **rendue le 4 décembre 2026**
  > (B1, B3) : la référence PMU seule est **retenue** comme instrument
  > d'évaluation interne, avec quatre bornes. Le §7 est conservé pour mémoire.

---

## §8 — POINT D'ARRÊT

**Aucun chantier ouvert. Aucun code. Aucune architecture décidée.**

Ce document existe pour que la préparation ne soit **pas** improvisée, et pour que les
verrous soient **connus avant** que le chantier ne s'ouvre.

**Une seule branche : `main`. Aucun push sans autorisation.**

---

## §9 — MISE À JOUR DU 4 DÉCEMBRE 2026 (B7) — CE QUE L'AGENT DEVRA RÉUTILISER

> ⚠️ Cette section **actualise** §7 : l'agent devra réutiliser des chaînes qui
> **existent déjà** et qui n'avaient pas été recensées ici. Les inventaires
> ci-dessous sont `[MESURÉ]` (lecture directe du code, numéros de ligne cités).

### §9.1 — La chaîne de notification existe et fonctionne déjà

Contrairement à ce que j'avais écrit, l'application **émet déjà** des alertes
calculées par l'IA, et l'utilisateur **les reçoit**. La chaîne complète, dans
l'ordre, est :

| Maillon | Emplacement `[MESURÉ]` | Rôle |
|---|---|---|
| **Producteur** | `alert_service.dart:2957` `recalculerCoursesConseilIA` | décide quelles courses méritent un conseil |
| **Filtrage** | `alert_service.dart:2928` `_filtrerCoursesSelonCriteresConseils` | applique les critères utilisateur |
| **Anti-doublon** | `alert_service.dart:2870` `verifierNouvellesCoursesConseilIA` | évite de notifier deux fois la même course |
| **Déclencheur** | `data_refresh_service.dart:950-959` | appelle le vérificateur à chaque rafraîchissement (périodique, 15 min) |
| **Émission** | `alert_service.dart:1579` `_addAlert` | construit l'alerte |
| **Canal** | `_sendNativeNotification` | notification système |
| **Type** | `AlertType.conseilIA` (`:90`) | libellé `'🎯 Conseil IA'` (`:105`), couleur `0xFF4CAF7D` (`:120`), icône `Icons.stars` (`:135`) |
| **Persistance** | clés `conseil_ia_notifies_v1` (`:2789`), `conseil_ia_resume_date` (`:2791`) | anti-doublon durable, remise à zéro quotidienne |

**Conséquence pour l'agent `[DÉRIVÉ]`** : il n'a **pas** à créer de canal de
notification. Il devra **lire** ce qui a été notifié, et **ne pas** doubler la
chaîne existante. Toute duplication créerait deux sources de vérité pour un même
conseil.

### §9.2 — La référence PMU seule est un instrument interne, jamais un avis affiché

**Décision `[DÉCLARÉ]` (B1, B3)** — L'agent pourra s'appuyer sur un classement
par **cotes croissantes** comme point d'ancrage externe. Quatre bornes :

1. Ce n'est **pas un troisième moteur** : il ne produit aucun `scoreIA`.
2. **Aucun apprentissage** : lecture seule sur les cotes.
3. **Invisible** dans les écrans normaux et dans les notifications.
4. **Aucune fusion** avec l'IA : pas de pondération, pas de moyenne.

`[RECTIFICATION]` Ma thèse antérieure de « redondance à 65 % » entre ce
classement et l'IA est **retirée** : la saturation du critère `cote` (34,6 % des
partants sur la valeur plancher, mesure du §3.2 de l'étude) rend les deux
classements **non superposables** sur cette zone. Le partage de la **source**
(les cotes PMU) reste un fait, mais il n'implique pas un partage de
**classement**.

### §9.3 — Les quatre repères temporels que l'agent devra nommer

**Décision `[DÉCLARÉ]` (B2)** — Toute comparaison produite par l'agent devra
déclarer son repère :

| Repère | Existe en base ? `[MESURÉ]` | Valeur prédictive |
|---|---|---|
| **T1** — t₀ (première cote) | **NON** | oui, mais **indisponible** |
| **T2** — T−10 | **NON** | oui, mais **indisponible** |
| **T3** — cote directe (dernier relevé) | **OUI** | **aucune** : post-départ (§4.2 de l'étude) |
| **T4** — post-départ | **OUI** | **aucune** |

`[DÉRIVÉ]` Un rapport d'agent qui compare l'IA au marché à T3 mesure une
information déjà connue au départ. Il **ne démontre rien** sur la compétence
prédictive. C'est la limite la plus dure transmise à l'agent.

### §9.4 — Le contrôle temporel n'est pas un diagnostic

**Décision `[DÉCLARÉ]` (B4, B5)** — Sur les cotes post-départ, l'agent devra :

- **vérifier** que l'instant du relevé est conforme à celui déclaré ;
- **ne pas conclure** à un dysfonctionnement du moteur sur cette seule base.

Un relevé post-départ est une **propriété du flux PMU**, pas une faute de
conception prouvée. Confondre les deux ferait produire à l'agent des
« corrections » non justifiées sur des éléments protégés.

### §9.5 — Ce que le §9 ne prouve pas

- Il **ne prouve pas** que la chaîne « Conseil IA » est exempte de défauts.
  Aucun audit de cette chaîne n'a été conduit dans le chantier 56.
- Il **ne prouve pas** que l'agent pourra conclure quoi que ce soit : le corpus
  appariable reste de **22 courses / 249 participants** (§IX.6 du plan
  technique), taille à laquelle **aucun écart modéré n'est significatif**.
- Il **n'autorise aucun code**. Il recense ce qui existe, pour éviter une
  réécriture inutile.

---

## §10 — POINT D'ARRÊT ACTUALISÉ

**Aucun chantier ouvert. Aucun code. Aucune architecture décidée.**

Ce qui est **acquis** : les recensements de §9 (chaîne de notification, bornes
de la référence PMU, quatre repères temporels, statut du contrôle temporel).

Ce qui **reste ouvert** : l'ouverture du chantier de l'agent, ses capacités, ses
outils, et toute décision d'implémentation.

**Une seule branche : `main`. Aucun push sans autorisation.**

**Fin du document.**
