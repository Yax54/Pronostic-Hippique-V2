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

---

## §11 — COMPATIBILITÉ MATÉRIELLE DE L'AGENT (R10) — EXIGENCES INSCRITES

> **Consigne exclusivement documentaire.** Aucun développement. Aucune
> architecture décidée. Aucune configuration minimale fixée.

### §11.1 — Statut du Samsung Galaxy S24 Ultra

`[DÉCLARÉ]` Le **Samsung Galaxy S24 Ultra** (12 Go RAM, 1 To) est **uniquement
l'appareil de référence** pour le développement et les tests.

Il **n'est ni la cible, ni la configuration minimale obligatoire**, et l'agent
**ne doit pas** être réservé à cet appareil ni aux appareils Samsung.

### §11.2 — Périmètre de compatibilité visé

`[DÉCLARÉ]` L'agent doit être opérationnel sur :

- smartphones Android ;
- tablettes Android ;
- **toutes marques** compatibles ;
- différentes **tailles d'écran** ;
- différentes capacités de **RAM** ;
- différentes capacités de **stockage** ;
- différentes puissances de **processeur** ;
- différentes **architectures matérielles** prises en charge.

**Une seule APK** pour l'ensemble des appareils compatibles, dans la mesure du
possible (§12.5 pour ce que cela implique réellement).

### §11.3 — Adaptation automatique aux ressources — ce que l'agent devra identifier

**Ce qui est techniquement disponible** `[DÉMONTRÉ]` — API Android documentées,
indépendantes de toute mesure dans ce projet :

| Grandeur | Source Android | Disponibilité |
|---|---|---|
| RAM totale et disponible | `ActivityManager.MemoryInfo` (`totalMem`, `availMem`, `lowMemory`, `threshold`) | toutes versions |
| Appareil « low RAM » | `ActivityManager.isLowRamDevice()` | API 19+ |
| **Classe de performance** | `Build.VERSION.MEDIA_PERFORMANCE_CLASS` | **API 31+** (`30` = classe R, `31` = S, `33` = T) |
| Stockage disponible | `StatFs` / `StorageManager.getAllocatableBytes` | toutes versions |
| Batterie | `BatteryManager` | toutes versions |
| Température / état thermique | `PowerManager.getCurrentThermalStatus()` | **API 29+** |
| Restrictions d'arrière-plan | Doze, App Standby buckets, restrictions de démarrage de service au premier plan | **API 31+** |
| Accélération | GPU via Vulkan/OpenCL ; NPU **propriétaire** (Hexagon, Mali, etc.) ; NNAPI **déprécié** | variable, non standardisé |

⚠️ **Point critique `[DÉRIVÉ]`** : **il n'existe aucune API Android standard
pour connaître la puissance de calcul réelle, ni la présence d'un NPU
exploitable.** Les classes de performance sont des indices grossiers ; le NPU est
exposé par des SDK **constructeur par constructeur**. Toute adaptation
« automatique » fondée sur ces grandeurs repose donc sur des **approximations**,
qu'il faudra mesurer plutôt que supposer.

**Ce qui pourrait être adapté** `[HYPOTHÈSE — à instruire]` : taille du modèle
local, quantification, profondeur des analyses, nombre de tâches simultanées,
fréquence des recherches autonomes, vitesse de traitement, utilisation mémoire,
ressources allouées aux expérimentations.

Aucune de ces adaptations n'est décidée. Chacune devra être **mesurée** avant
d'être retenue.

### §11.4 — Préservation des fonctionnalités — règle de non-régression

`[DÉCLARÉ]` **Aucune suppression arbitraire de fonctionnalité essentielle.** Un
appareil moins puissant pourra être **plus lent** ; il ne doit pas être **amputé**
sans justification.

- Toute limitation matérielle **réellement constatée** doit être **expliquée
  clairement à l'utilisateur** — pas silencieuse, pas masquée.
- **L'agent ne doit jamais perturber le fonctionnement de l'IA hippique
  actuelle, ni rendre l'application inutilisable.**

> **Traduction opérationnelle `[DÉRIVÉ]`** : sur un appareil insuffisant,
> l'application hippique doit rester **entièrement fonctionnelle** et l'agent doit
> se **désactiver proprement**, pas dégrader le reste. C'est une exigence de
> repli, pas une option.

### §11.5 — Portabilité des acquis — la distinction décisive

`[DÉCLARÉ]` Doivent pouvoir être transférés entre appareils : mémoire,
connaissances, apprentissages, propositions, expérimentations, historiques,
paramètres, conversations. **Un changement d'appareil ne doit pas obliger l'agent
à repartir de zéro.**

> ⚠️ **DISTINCTION TECHNIQUE MAJEURE `[DÉRIVÉ]` — à ne pas confondre.**
>
> | Élément | Portable entre appareils ? | Pourquoi |
> |---|---|---|
> | Connaissances structurées, propositions, historiques, paramètres, conversations | **OUI** | Données textuelles et structurées, indépendantes du modèle |
> | Embeddings / index vectoriels | **OUI, si le modèle d'embedding est fixé** | Sinon il faut réindexer |
> | **Poids du modèle de base** | **NON** | Ce sont des fichiers binaires liés à **une architecture et une quantification** |
> | **Apprentissage par ajustement de poids** (fine-tuning) | **NON, en général** | Un ajustement sur un modèle A ne se transpose pas sur un modèle B |
>
> **Conséquence** : si l'agent apprend en ajustant ses poids, un appareil plus
> faible, doté d'un modèle plus petit, **ne pourra pas hériter** de cet
> apprentissage. La portabilité exige donc que **l'essentiel des acquis soit
> stocké hors des poids** — connaissances, règles, mémoire, historiques — et que
> le modèle ne soit qu'un **moteur de raisonnement remplaçable**.
>
> **Ce choix d'architecture n'est pas décidé.** Il conditionne pourtant toute la
> portabilité promise au §4 de la consigne : il devra être tranché **avant**
> l'implémentation, pas après.

Cette exigence s'impose également au futur chantier de **synchronisation
multi-appareils**, qui reste **le dernier chantier prévu**.

### §11.6 — Ce que ce §11 ne prouve pas

- Il **ne prouve pas** la faisabilité sur un appareil donné : **aucune mesure
  n'a été effectuée**, ni ici (bac à sable sans appareil Android), ni ailleurs.
- Il **ne fixe aucune configuration minimale** (§12 en définit la méthode, pas
  le résultat).
- Il **n'autorise aucun code**.

---

## §12 — ÉTUDE DES TROIS NIVEAUX DE CONFIGURATION (R10) — MÉTHODE, PAS RÉSULTAT

> **Statut : ÉTUDE À RÉALISER. Aucun niveau n'est fixé aujourd'hui.**
> Fixer une configuration minimale sans mesure serait exactement le défaut que la
> consigne interdit.

### §12.1 — Les trois niveaux à déterminer

| Niveau | Définition exigée |
|---|---|
| **Minimale** | Agent **pleinement opérationnel**, performances **acceptables**. Pas seulement « capable de démarrer » : capable d'**utiliser réellement les fonctionnalités essentielles** |
| **Recommandée** | Fonctionnement **fluide**, **autonomie satisfaisante** |
| **Optimale** | **Exploitation maximale** des capacités de l'agent |

### §12.2 — Les quinze grandeurs à relever, pour chaque niveau

Version minimale d'Android · RAM totale **et réellement disponible** · espace de
stockage nécessaire · type et puissance du processeur · architecture du
processeur · besoin d'accélération **GPU/NPU** · taille du modèle local · vitesse
de raisonnement · temps de réponse · capacités d'apprentissage autonome ·
capacités d'expérimentation · performances des **échanges vocaux** · consommation
de batterie · **chauffe** · capacités de fonctionnement **en arrière-plan**.

### §12.3 — Protocole de mesure exigé

`[DÉCLARÉ]` Tests **représentatifs** sur différentes configurations de
smartphones et tablettes Android, **toutes marques confondues**. Pour chaque
appareil :

1. relever les grandeurs du §12.2 **avant** exécution ;
2. exécuter un **scénario de référence identique** (même question, même tâche,
   même corpus) ;
3. mesurer **temps de réponse**, **RAM consommée**, **batterie consommée**,
   **élévation de température** ;
4. **répéter** au moins trois fois — les mesures uniques ne sont pas fiables
   (leçon des mesures de performance É1-C) ;
5. consigner l'appareil, la version d'Android et la **classe de performance**.

> ⚠️ **Aucune valeur ne sera publiée sans son intervalle et son appareil de
> mesure.** Les durées dépendent de la charge : c'est déjà démontré dans ce
> dépôt (É1-C, écarts du simple au double entre deux exécutions sur la même
> machine).

### §12.4 — Comportement sur appareil insuffisant — à étudier explicitement

`[DÉCLARÉ]` Étudier le comportement de l'application **sur les appareils qui
n'ont pas les ressources nécessaires**.

Exigence : **l'application hippique actuelle doit rester entièrement
opérationnelle.** L'agent doit se refuser proprement, avec une explication
lisible, jamais par un plantage ni par une dégradation silencieuse du reste.

### §12.5 — Une seule APK — ce que cela implique vraiment

`[DÉRIVÉ]` Une APK unique est **techniquement atteignable** avec Flutter
(APK universelle contenant toutes les ABI). Deux conséquences à mesurer :

- **taille** : embarquer `arm64-v8a`, `armeabi-v7a` et `x86_64` alourdit l'APK ;
- **taille du modèle** : c'est le facteur dominant. Un modèle local embarqué dans
  l'APK rend celle-ci lourde pour **tous** les appareils, y compris ceux qui ne
  pourront pas l'exécuter.

**Piste à instruire `[HYPOTHÈSE]`** : téléchargement du modèle **après
installation**, adapté à l'appareil, plutôt qu'embarqué dans l'APK. Cela
préserverait l'APK unique **et** éviterait d'imposer un modèle inutilisable.
**Aucune décision prise** ; à confronter aux contraintes de stockage et de
politique de distribution.

### §12.6 — Avis technique indépendant — ce que je peux affirmer et ce que je ne peux pas

**Ce que je peux affirmer `[DÉRIVÉ]`, sur la base de mécanismes documentés :**

1. Un agent local sur une **grande diversité** d'appareils Android est
   **réalisable en principe** — les API de détection des ressources existent
   (§11.3).
2. L'**adaptation automatique** est réalisable pour ce qui est **mesurable**
   (RAM, stockage, thermique, batterie). Elle est **approximative** pour ce qui
   ne l'est pas (puissance réelle, NPU).
3. La **portabilité des acquis** est atteignable **si et seulement si** les
   acquis sont stockés **hors des poids** du modèle (§11.5). C'est une
   **condition d'architecture**, pas un réglage.
4. Une **APK unique** est atteignable ; c'est la **taille du modèle** qui décide
   de sa praticité.

**Ce que je ne peux pas affirmer, et que je n'affirmerai pas :**

- **Aucune configuration minimale chiffrée.** Je n'ai **mesuré aucun appareil**
  Android dans cet environnement. Donner « 6 Go suffisent » serait une
  invention. La consigne l'interdit, à juste titre.
- **Aucune performance prévisible chiffrée** (temps de réponse, tokens/s,
  autonomie). Ces valeurs dépendent du modèle retenu, qui n'est pas choisi, et du
  matériel, qui n'est pas mesuré.
- **Aucune garantie** que les fonctionnalités vocales soient tenables sur les
  appareils d'entrée de gamme : la reconnaissance et la synthèse vocales locales
  sont, à ma connaissance, parmi les postes les plus coûteux. `[HYPOTHÈSE à
  vérifier]`
- **Aucune garantie** de fonctionnement en arrière-plan durable : les
  restrictions Android (Doze, App Standby, API 31+) sont **conçues** pour
  limiter exactement ce type d'usage. `[DÉRIVÉ]`

**Limites techniques que je considère comme certainement structurantes :**

| Limite | Nature |
|---|---|
| Poids non portables entre architectures | **structurelle** |
| Absence d'API standard pour la puissance de calcul | **structurelle** |
| NPU non standardisé, SDK par constructeur | **structurelle** |
| Restrictions d'arrière-plan Android croissantes | **structurelle** |
| Échauffement sous charge IA continue | **physique** — non supprimable, seulement bornable |
| Mémoire : un modèle local occupe une part fixe de la RAM | **structurelle** |

### §12.7 — Point d'arrêt de §11 et §12

`[DÉCLARÉ]` **Aucun développement. Aucune configuration minimale fixée. Aucune
architecture arrêtée. Aucun code.**

Le **chantier 56 reste prioritaire**. L'agent IA indépendant vient **après** les
11 étapes restantes du chantier 56, les blocs d'audit, et selon l'ordre général
déjà validé.

**Fin §12.**

---

## §13 — ARCHITECTURE À ÉTUDIER : SÉPARATION MODÈLE / ACQUIS (R11)

> **STATUT : PISTE À ÉTUDIER — PAS UNE DÉCISION.** Aucune architecture arrêtée.

### §13.1 — Les sept couches à séparer

`[DÉCLARÉ]` L'architecture viserait à distinguer :

| # | Couche | Nature | Portabilité attendue |
|---|---|---|---|
| C1 | **Modèle local de raisonnement** | binaire, lié à une architecture/quantification | **non portable** |
| C2 | **Mémoire persistante** | données structurées | **portable** |
| C3 | **Connaissances acquises** | faits, mesures, observations | **portable** |
| C4 | **Compétences acquises** | procédures, méthodes éprouvées | **portable** (texte/exécutable) |
| C5 | **Méthodes d'analyse développées** | code ou procédures générées | **portable** |
| C6 | **Mécanismes d'apprentissage autonome** | boucle d'évaluation/correction | **portable** (logique) |
| C7 | **Outils de calcul, d'expérimentation, de vérification** | déterministes, hors modèle | **portable** |

**Intérêt de la séparation `[DÉRIVÉ]`** : **C1 devient remplaçable.** Un appareil
faible prend un modèle plus petit ; C2–C7 restent identiques. C'est la seule
manière connue de tenir la promesse de portabilité (§11.5) sans promettre
l'impossible.

⚠️ **Ce que la séparation NE résout PAS `[DÉRIVÉ]`** : un petit modèle peut
**moins bien raisonner** avec les mêmes acquis. La séparation préserve les
acquis, **pas la qualité du raisonnement**. Il faudra **mesurer** cet écart
(§15), et non le supposer nul.

### §13.2 — Ce qui reste à étudier avant toute décision

1. **Format** de C4/C5 : texte évalué par le modèle, code exécuté, ou les deux ?
   Un acquis sous forme de **code** est déterministe mais rigide ; sous forme de
   **texte**, il est souple mais dépend du modèle.
2. **Coût d'exécution** des outils C7 : ils échappent au modèle, donc à ses
   limites matérielles — c'est un avantage **et** un risque (un outil mal
   spécifié produit une réponse fausse avec assurance).
3. **Vérification** : comment C6 sait qu'une méthode « a fait ses preuves » sans
   se tromper lui-même ?

---

## §14 — VÉRITABLE APPRENTISSAGE AUTONOME (R11)

> **STATUT : EXIGENCE VALIDÉE.** Aucune architecture décidée.

### §14.1 — L'exigence, dans les termes du mandat

`[DÉCLARÉ]` **Une accumulation de connaissances ne constitue pas, à elle seule,
une démonstration d'apprentissage.**

L'agent devra développer de **nouvelles compétences** et **améliorer ses
méthodes**. Il devra pouvoir :

| # | Capacité exigée |
|---|---|
| P1 | **construire ses propres méthodes d'analyse** |
| P2 | apprendre de ses **expérimentations** |
| P3 | **réutiliser** les méthodes ayant démontré leur efficacité |
| P4 | **identifier les limites** de ses connaissances |
| P5 | **corriger ses erreurs** |
| P6 | **abandonner** les méthodes inefficaces |
| P7 | améliorer ses capacités de **raisonnement appliquées au domaine hippique** |
| P8 | **mesurer objectivement sa progression** |

`[DÉRIVÉ]` **P4 et P8 sont les deux capacités qui distinguent l'apprentissage de
l'accumulation.** Sans P4, l'agent ne sait pas qu'il ne sait pas ; sans P8, il ne
peut pas prouver qu'il a progressé. Ce sont aussi les deux plus difficiles.

### §14.2 — Mécanismes envisageables — **ne pas en écarter prématurément**

`[HYPOTHÈSE — à instruire]` Quatre familles, **aucune n'est écartée** :

| Mécanisme | Modifie les poids ? | Ce qu'il apporte | Limite principale |
|---|---|---|---|
| **M-A — Mémoire augmentée** (RAG, base de cas, règles) | **non** | connaissances réutilisables, portable, sans réentraînement | **n'est pas de l'apprentissage** au sens du §14.1 — insuffisant **seul** |
| **M-B — Ajustement de poids** (fine-tuning, LoRA) | **oui** | compétence réellement intégrée au modèle | **non portable** entre architectures ; coûteux ; risque d'oubli catastrophique |
| **M-C — Acquisition de méthodes par génération + sélection** | **non** | l'agent écrit des procédures, les teste, garde les meilleures | nécessite un **banc d'évaluation fiable** (C6) |
| **M-D — Auto-critique et révision** (l'agent évalue et corrige sa propre production) | **non** | améliore le raisonnement **à modèle constant** | risque de **confirmation de ses propres erreurs** — doit être couplé à une évaluation externe |

**Point technique `[DÉRIVÉ]`** : **M-C est le mécanisme qui répond le mieux aux
huit exigences P1–P8 *sans* modifier les poids**, donc le seul compatible avec la
portabilité (§13). **M-B est le seul qui produise une compétence réellement
intégrée**, mais il est **intrinsèquement non portable**.

> **Recommandation d'étude, pas une décision** : instruire **M-C comme mécanisme
> principal** et **M-B comme mécanisme optionnel lié à un appareil** (acquis
> local, non transférable, à déclarer comme tel). **Ni l'un ni l'autre n'est
> décidé.**

### §14.3 — Le piège à éviter, nommé explicitement

`[DÉRIVÉ]` Un agent qui **génère ses propres méthodes** et **s'évalue lui-même**
peut améliorer ses scores **sans améliorer son intelligence** — en apprenant les
particularités du banc d'évaluation. C'est le risque central de M-C et M-D.

**Parade exigée** : jeux de test **non utilisés pendant l'apprentissage** (§15.2).
Sans cette séparation, toute progression mesurée est **suspecte**.

### §14.4 — Interdiction rappelée

`[DÉCLARÉ]` **Aucune modification de l'IA hippique actuelle n'est autorisée.**
L'agent apprend **pour lui-même**, sur ses propres couches C2–C7. La mémoire IA
hippique (I3) et l'apprentissage sur IA + PMU (I4) restent **interdits**.

---

## §15 — MESURE INDÉPENDANTE DE L'ÉVOLUTION DE L'INTELLIGENCE (R11)

> **STATUT : EXIGENCE VALIDÉE.** Protocole à construire, non construit.

### §15.1 — Les sept états à comparer

| # | État | Ce qu'il isole |
|---|---|---|
| E1 | agent **à l'installation** | référence nue |
| E2 | agent **après acquisition de connaissances** | effet des connaissances seules |
| E3 | agent **après plusieurs expérimentations** | effet des expérimentations |
| E4 | agent **après utilisation prolongée** | effet cumulé et dérive éventuelle |
| E5 | agent **après restauration de ses acquis** | **la restauration restitue-t-elle les capacités ?** |
| E6 | agent **après changement de modèle local** | **la séparation §13 tient-elle ?** |
| E7 | agent **après changement d'appareil** | **la portabilité est-elle réelle ?** |

`[DÉRIVÉ]` **E5, E6 et E7 sont les trois états qui valident ou invalident toute
l'architecture du §13.** E1–E4 mesurent la progression ; E5–E7 mesurent la
**portabilité**. Un dossier qui ne mesurerait que E1–E4 ne démontrerait rien de ce
qui est promis.

### §15.2 — Le point non négociable : situations **nouvelles**

`[DÉCLARÉ]` Les tests doivent porter sur des **situations nouvelles, non
utilisées pendant l'apprentissage.**

**Sans cela, la mesure est invalide** : elle démontrerait la mémoire, pas
l'intelligence — exactement ce que la consigne interdit de confondre.

**Conséquences opérationnelles `[DÉRIVÉ]`** :

1. **Trois jeux disjoints** au minimum : apprentissage / validation /
   **test aveugle** (jamais vu, ouvert une seule fois par état mesuré).
2. Le **test aveugle** doit être **gelé avant** l'apprentissage, avec son
   empreinte enregistrée — sinon il fuite.
3. Les situations doivent être **hippiques et réelles**, pas des puzzles abstraits.

### §15.3 — Ce qui doit être mesuré, et comment l'interpréter

`[DÉCLARÉ]` L'objectif est de démontrer que les acquis **améliorent réellement
les capacités**, pas seulement que la mémoire augmente.

| Grandeur | Ce qu'elle prouve | Piège |
|---|---|---|
| Taux de réponses justes sur test aveugle | **capacité réelle** | échantillon trop petit ⇒ non significatif |
| Nombre de capacités **nouvelles** réussies | apprentissage de compétence | — |
| **Taille de la mémoire** | **rien** sur l'intelligence | à ne **pas** présenter comme un progrès |
| Temps de réponse | coût de la progression | à ne pas confondre avec la qualité |
| Taux d'erreurs **auto-détectées** | effet de P4 | — |

⚠️ **Limite de significativité déjà mesurée dans ce dépôt** : le corpus
appariable du chantier 56 est de **22 courses / 249 participants** ; à cette
taille, **aucun écart modéré n'est significatif** (§IX.6 du plan technique).
**Une progression observée sur un tel corpus ne pourra pas être déclarée
démontrée** sans élargissement du corpus. C'est une contrainte réelle, pas une
précaution de style.

### §15.4 — Ce que §15 ne garantit pas

Aucune métrique n'est choisie. Aucun corpus de test n'est constitué. Aucune
mesure n'a été effectuée. **Aucune amélioration n'est affirmée.**

---

## §16 — PORTABILITÉ DES ACQUIS — INVENTAIRE ET LIMITES (R11)

> **STATUT : EXIGENCE VALIDÉE + LIMITE DÉCLARÉE.**

### §16.1 — Inventaire à transférer

Connaissances · expériences · compétences · méthodes d'analyse · stratégies ·
règles acquises · résultats expérimentaux · états d'apprentissage · paramètres
propres à l'agent · **éventuels ajustements de modèle compatibles**.

### §16.2 — Ce qui est transférable, ce qui ne l'est pas

| Élément | Transfert | Condition |
|---|---|---|
| Connaissances, expériences, résultats | **OUI** | format documenté |
| Méthodes, stratégies, règles | **OUI** | si exprimées en **texte ou code**, pas en poids |
| États d'apprentissage, paramètres | **OUI** | schéma versionné |
| Ajustements **LoRA / fine-tuning** | **NON entre architectures différentes**<br>**OUI entre appareils de même architecture** | dépend du modèle **exact** |
| Embeddings | **OUI si** le modèle d'embedding est **identique** | sinon réindexation obligatoire |

### §16.3 — Ce qui n'est pas garanti, et que je ne garantirai pas

`[DÉCLARÉ]` **Pas de portabilité intégrale sans démonstration.** Les éléments
non transférables devront être **identifiés précisément**, appareil par appareil
et modèle par modèle, puis documentés comme **limites déclarées** — jamais
présentés comme des acquis conservés.

**Piste à étudier** : conserver, pour chaque appareil, une **fiche d'identité de
son agent** (modèle, quantification, architecture, acquis présents, acquis
manquants). Un changement d'appareil produirait alors un **rapport de perte
explicite**, plutôt qu'une régression silencieuse.

---

## §17 — MODÈLE ADAPTÉ À L'APPAREIL : ÉTUDE COMPARATIVE (R11)

> **STATUT : PISTE À ÉTUDIER.** Aucune décision. Poursuite de §12.5.

### §17.1 — Les deux options

| Option | Avantages | Inconvénients |
|---|---|---|
| **O-A — Modèle embarqué dans l'APK** | fonctionne **hors ligne dès l'installation** ; aucun téléchargement ; version connue et testée ; pas de dépendance réseau | **APK lourde pour tous**, y compris les appareils incapables de l'exécuter ; **un seul modèle** ⇒ soit trop gros pour les faibles, soit trop petit pour les puissants ; mise à jour du modèle = **APK entière** |
| **O-B — Modèle téléchargé après installation**, adapté à l'appareil | APK **légère** ; modèle **choisi selon l'appareil** ; mise à jour du modèle **indépendante** ; possibilité de plusieurs tailles | nécessite un **réseau** au premier usage ; **hébergement** à assurer ; **versionnage** et compatibilité à gérer ; **reprise** de téléchargement ; stockage à surveiller |

### §17.2 — Ce que je considère comme décisif

`[DÉRIVÉ]` Avec **O-A**, la contrainte « une seule APK » et la contrainte
« fonctionner sur les appareils faibles » **entrent en conflit direct** : la
taille du modèle est imposée à tous.

Avec **O-B**, les deux contraintes deviennent **indépendantes** — mais le
fonctionnement hors ligne **immédiat** est perdu.

**Piste intermédiaire à instruire `[HYPOTHÈSE]`** : **O-A + O-B combinés** — APK
légère sans modèle, avec un **petit modèle embarqué de secours** pour un premier
usage hors ligne, et téléchargement d'un modèle supérieur si l'appareil et le
réseau le permettent. **Ni arbitré, ni décidé.**

### §17.3 — À mesurer si cette piste est poursuivie

Taille d'APK pour chaque option · temps de premier démarrage · volume téléchargé ·
comportement sans réseau · coût d'hébergement · complexité de versionnage ·
**impact sur la reprise complète du projet** (une APK doit rester restaurable).

### §17.4 — Exigence maintenue

`[DÉCLARÉ]` **L'application hippique doit rester pleinement opérationnelle sur
les appareils ne pouvant pas exécuter l'agent.** C'est une exigence de repli, pas
une option.

---

## §18 — NOUVELLE RUBRIQUE PRINCIPALE « AGENT IA » — ORGANISATION (R11)

> **STATUT : EXIGENCE VALIDÉE sur le principe. Organisation proposée = avis
> technique, non décidé.** Aucun développement.

### §18.1 — Position dans la navigation

`[DÉCLARÉ]` Rubrique principale **« Agent IA »**, placée **immédiatement après
« Accueil »**.

`[DÉRIVÉ]` Conséquence à étudier : cette position fait de l'agent la **deuxième
entrée** de l'application. Il devra donc **s'ouvrir vite** et **ne rien coûter**
sur un appareil incapable de l'exécuter (état de repli explicite, §17.4), sinon il
pénalise l'usage principal.

### §18.2 — Organisation proposée — **avis, à arbitrer**

| Sous-rubrique | Contenu | Pourquoi là |
|---|---|---|
| **1. Conversation** | échanges **textuels et vocaux**, questions, réponses | c'est l'entrée naturelle : on parle à un agent avant de lire ses rapports |
| **2. Propositions** | propositions **argumentées**, statut (en attente / acceptée / refusée), motif du refus | sépare ce que l'agent **demande** de ce qu'il **constate** |
| **3. Expérimentations** | suivis d'expérimentation, protocole, résultats, méthodes retirées | rend visible **P6** (abandon) — sans cela, l'abandon est invisible donc invérifiable |
| **4. Mémoire et connaissances** | connaissances acquises, compétences, méthodes, **limites identifiées** (P4) | P4 doit être **affiché**, pas seulement calculé |
| **5. Journal d'activité** | initiatives spontanées, actions, dates, **ce qui a été refusé** | traçabilité : un agent autonome doit être **relisible** |
| **6. Progression** | états E1–E7 (§15.1), résultats de test aveugle, comparaisons | c'est la preuve exigée au §3 du mandat |
| **7. Validations** | file d'attente de ce qui attend une **décision utilisateur** | I11 : l'agent propose, l'utilisateur décide |
| **8. Paramètres et permissions** | autonomie, fréquence des initiatives, périmètre d'expérimentation, **permissions**, **désactivation totale** | indispensable : l'agent doit pouvoir être **borné** et **arrêté** |

### §18.3 — Trois recommandations que je formule explicitement

1. **La désactivation totale doit être en évidence**, pas enfouie : un agent
   autonome qui tourne en arrière-plan sans bouton d'arrêt visible est un défaut
   de conception, pas un détail d'ergonomie.
2. **« Limites identifiées » (P4) doit être une rubrique visible**, pas une note
   de bas de page. C'est ce qui distingue un agent qui sait qu'il ne sait pas.
3. **« Progression » doit afficher les échecs autant que les réussites.** Un
   écran qui ne montrerait que les gains serait un instrument de persuasion, pas
   de mesure.

### §18.4 — Ce que §18 ne décide pas

Nombre d'onglets réel · ordre définitif · ergonomie · composants · **aucun code**.
L'organisation ci-dessus est un **avis**, à confronter à celui de ChatGPT.

---

## §19 — SYNTHÈSE DES STATUTS (R11) — ne pas confondre les cinq catégories

> **Cette table existe pour qu'aucune ligne ne soit lue au-delà de son statut.**

| Catégorie | Éléments |
|---|---|
| **EXIGENCES VALIDÉES** | apprentissage réel P1–P8 (§14.1) · mesure E1–E7 + test aveugle (§15.1, §15.2) · **gel ET renouvellement des corpus d'évaluation entre campagnes** (§20.2) · portabilité des acquis (§16) · compatibilité toutes marques et APK unique (§11.2) · **fonctionnement local sans API externe ni abonnement** (§20.4) · application hippique pleinement opérationnelle sur appareil insuffisant (§11.4, §17.4) · **rubrique « Agent IA » immédiatement après « Accueil »** (§18.1, §20.3) · aucune modification de l'IA hippique (§14.4) |
| **ARCHITECTURES ENVISAGÉES** | séparation C1–C7 (§13.1) · **aucune n'est arrêtée** |
| **HYPOTHÈSES À INSTRUIRE** | mécanismes M-A à M-D (§14.2) — **les quatre retenus pour étude, M-C piste principale partagée, aucun adopté** (§20.1) · O-A / O-B / combinaison (§17.1, §17.2) · téléchargement du modèle adapté (§17) · **organisation fusionnée en 11 espaces** (§20.3) — proposition, pas 11 onglets imposés |
| **POINTS RESTANT À ÉTUDIER** | format de C4/C5 (§13.2) · banc d'évaluation de C6 · métriques de §15.3 · **cadence de renouvellement du banc de test** (§20.2) · constitution du corpus de test aveugle · fiche d'identité d'agent par appareil (§16.3) · configurations minimale/recommandée/optimale (§12, **aucune valeur fixée**) · regroupements, ergonomie et navigation de la rubrique (§20.3) |
| **DÉCISIONS NON PRISES** | modèle retenu · **mécanisme d'apprentissage principal** · option de distribution · architecture définitive · nombre d'onglets · **toute implémentation** |

> **Cette table est la version de référence après la synthèse R12 (§20).** Elle
> prime sur toute lecture antérieure. Un élément listé ici **ne peut pas** être
> cité comme décidé.

**Fin §19.**

---

## §20 — SYNTHÈSE CONFRONTÉE CHATGPT / GENSPARK ET CLÔTURE PROVISOIRE (R12)

> **STATUT : SYNTHÈSE D'AVIS. Rien n'est arbitré définitivement.**
> Ce paragraphe **enregistre** un accord de lecture entre les deux avis, il ne
> transforme aucune piste en décision. La préparation documentaire est
> **provisoirement close** ; elle sera reprise lors de l'ouverture réelle du
> chantier de l'agent.

### §20.1 — Mécanismes d'apprentissage : quatre retenus **pour étude**

`[DÉCLARÉ]` Les quatre mécanismes sont **retenus pour étude**. **Aucun n'est
sélectionné, aucun n'est exclu.**

| Mécanisme | Statut après synthèse |
|---|---|
| **M-A** — mémoire augmentée | **retenu pour étude** |
| **M-B** — ajustement des poids du modèle **propre à l'agent** | **retenu pour étude** |
| **M-C** — génération et sélection autonome de méthodes | **retenu pour étude — piste principale partagée** |
| **M-D** — auto-critique et révision | **retenu pour étude** |

**Point d'accord explicite `[DÉCLARÉ]`** : l'intérêt porté à **M-C** comme piste
principale est **partagé par les deux avis**, principalement pour la
**portabilité des compétences acquises** (§16).

⚠️ **Ce que cet accord ne signifie pas** : M-C n'est **pas** adopté. Les trois
autres restent pleinement candidats. L'objectif demeure un **apprentissage
autonome avec amélioration démontrable des compétences** — **une accumulation de
connaissances ne suffit pas** (§14.1).

### §20.2 — Validation indépendante : complément exigé

`[DÉCLARÉ]` Sont **approuvés** : tests aveugles · **gel préalable** des corpus
d'évaluation · séparation apprentissage / validation · mesure des **réussites et
des échecs** · prévention du **surapprentissage** · **vérification indépendante
des méthodes générées** · contrôles après **restauration**, après **changement
d'appareil** et après **changement de modèle**.

**EXIGENCE NOUVELLE INSCRITE — renouvellement des évaluations**
`[DÉCLARÉ]` : prévoir des **évaluations renouvelées sur de nouvelles données**,
afin d'éviter que l'agent ne s'adapte progressivement à un **banc de test devenu
prévisible**.

> `[DÉRIVÉ]` **Conséquence technique directe, à ne pas perdre** : un test aveugle
> **gelé une fois pour toutes** devient lui-même prévisible dès qu'il est
> réutilisé pour mesurer E1–E7 et les états suivants. Le gel protège **une
> mesure**, pas une série de mesures. Il faut donc un **double mécanisme** :
> **gel** du banc pour une campagne donnée, **et renouvellement** du banc entre
> campagnes. Un dispositif qui ne ferait que l'un des deux serait contournable.

**Limite maintenue** : **ne pas prétendre avoir démontré une amélioration lorsque
le volume de données est insuffisant** (§15.3 — corpus appariable **22 courses /
249 participants**, écart modéré non significatif).

### §20.3 — Organisation de la rubrique « Agent IA » : proposition **fusionnée**

`[DÉCLARÉ]` Organisation prévisionnelle retenue comme **proposition**, issue de
la réunion des deux visions. **Ce ne sont pas onze onglets imposés.**

| # | Espace | Origine |
|---|---|---|
| 1 | **Tableau de bord** | apport ChatGPT |
| 2 | **Conversation** | commune (texte **et voix**) |
| 3 | **Propositions** | commune |
| 4 | **Expérimentations** | commune |
| 5 | **Analyses hippiques** | apport ChatGPT |
| 6 | **Contrôle et diagnostic** | apport ChatGPT |
| 7 | **Mémoire et connaissances** | commune |
| 8 | **Progression** | commune |
| 9 | **Journal d'activité** | commune |
| 10 | **Validations** | commune |
| 11 | **Paramètres et permissions** | commune |

**Mes cinq recommandations — conservées et confirmées** :

1. **Arrêt total facilement accessible** — en évidence, jamais enfoui.
2. **Limites identifiées visibles** — P4 affiché, pas seulement calculé.
3. **Présentation des échecs autant que des réussites** — sinon instrument de
   persuasion, pas de mesure.
4. **Ouverture rapide de la rubrique**.
5. **Absence d'impact sur l'application actuelle** lorsque l'agent est
   **désactivé** ou **matériellement incompatible**.

**Ce qui reste à étudier, et n'est pas décidé** : regroupements pertinents ·
ergonomie · navigation · nombre réel d'onglets · composants.

> ⚠️ **Un seul point est impératif `[DÉCLARÉ]`** : la rubrique principale
> **« Agent IA » doit être située immédiatement après « Accueil »**. Cela ne se
> discute pas dans cette synthèse.
>
> `[DÉRIVÉ]` **Conséquence à instruire** : la position 1 « Tableau de bord » ne
> doit pas devenir un **écran de chargement** à l'ouverture de l'application. La
> rubrique étant la deuxième entrée, elle doit s'ouvrir **sans rien calculer au
> démarrage** (§18.1, exigence 4 et 5 ci-dessus).

### §20.4 — Compatibilité matérielle : exigences maintenues

`[DÉCLARÉ]` Maintenues **sans modification** : smartphones et tablettes Android ·
**toutes marques** compatibles · **une seule APK** · **fonctionnement local sans
API IA externe ni abonnement** · adaptation aux capacités matérielles ·
configurations **minimale, recommandée et optimale à déterminer par des tests**
(§12 — **aucune valeur fixée**) · **Samsung Galaxy S24 Ultra = appareil de
référence uniquement** · **portabilité des acquis à démontrer** (§16) ·
**préservation du fonctionnement de l'application hippique** sur les appareils
incompatibles avec l'agent.

**Reste à étudier** : **modalités de distribution des modèles** — O-A / O-B /
combinaison (§17). **Non arbitrées.**

### §20.5 — Ce que cette clôture provisoire signifie exactement

`[DÉCLARÉ]` **La préparation documentaire de l'agent IA est jugée suffisamment
avancée pour le moment.** Elle est **close provisoirement**, pas terminée.

| Conséquence | Portée |
|---|---|
| Aucun développement de l'agent | **maintenu** |
| Aucune modification fonctionnelle | **maintenue** |
| Aucune modification de `lib/` ni `test/` | **maintenue** |
| Aucune architecture définitive imposée | **maintenue** |
| Aucune modification de l'IA hippique actuelle | **maintenue** |
| Reprise de la réflexion | **lors de l'ouverture réelle du chantier de l'agent** |

**Priorité rendue au chantier 56 — étape É4**, qui **ne démarre pas sans consigne
spécifique**.

### §20.6 — Les deux avis conservés, distinctement

| Avis | Apports propres, conservés |
|---|---|
| **ChatGPT** | espaces « Tableau de bord », « Analyses hippiques », « Contrôle et diagnostic » · apport à la fusion des organisations |
| **Genspark** | architecture en 7 couches (§13) · analyse M-A à M-D (§14.2) · les 3 états de portabilité E5–E7 (§15.1) · contrainte de significativité (§15.3) · comparaison O-A/O-B (§17) · les cinq recommandations de rubrique (§18.3, reprises en §20.3) · le double mécanisme gel/renouvellement (§20.2) |

**Aucune des deux positions n'est effacée.** Les divergences éventuelles restent
**non arbitrées** et seront tranchées lors du chantier réel.

**Fin §20.**
