# PLAN FONCTIONNEL CONSOLIDÉ — PRONOSTIC IA ET PRONOSTIC IA + PMU
## Document de référence du chantier 56

**Version** : définitive, validée conjointement (ChatGPT / Genspark / utilisateur)
**Date** : 3 décembre 2026
**Statut** : **décisions fonctionnelles ARRÊTÉES** — aucun développement engagé
**Chantier** : 56 (distinct du chantier 63, qui est **clos**)

> ⚠️ **Ce document n'autorise aucun développement.** Il enregistre des décisions fonctionnelles
> validées. Les études mathématiques (point 6) ne sont **pas** commencées. Aucun code n'a été
> modifié pour le préparer.

---

## 0. Organisation des chantiers

- **Chantiers 63 et 56 maintenus DISTINCTS.** Le 63 est clos (voir
  `CLOTURE_CHANTIER_63_20261203.md`). Le 56 est le présent document.
- **Document de référence commun** : ce fichier.
- **Dépendances de la feuille de route respectées.**
- **Ne pas rouvrir les corrections validées** sans anomalie démontrée.
- Le développement du Pronostic IA + PMU relève du **chantier 56**.
- La réserve **R-M1** reste rattachée au **chantier 56**.
- Les **études mathématiques indépendantes** sont rattachées au chantier 56.
- Une seule branche GitHub : **`main`**. Aucun push systématique après chaque correction.
- **Chantiers 42 et 56 ne sont pas ouverts** au moment de la rédaction.

**Argument retenu pour la non-fusion 63/56** : le 63 vient d'être clos par un arbitrage explicite,
appuyé sur une preuve de réfutation. Le fusionner avec un chantier neuf rouvrirait une décision close
en la noyant dans du développement non encore spécifié ; en cas de problème pendant le 56, on ne
saurait plus s'il vient du plan, du code neuf, ou d'une réouverture implicite du 63. Le besoin
légitime d'éviter deux feuilles de route divergentes est satisfait autrement : **un seul document de
référence partagé, deux chantiers distincts**.

---

---

# POINT 1 — PRONOSTIC IA INITIAL

**Validé.**

Le pronostic IA initial :

- est calculé le matin, à l'ouverture de l'application, une fois les courses connues ;
- est conservé **sans modification dès son premier enregistrement**, conformément aux mécanismes de
  conservation existants ;
- reste affiché **sans modification** durant toute la journée ;
- reste **indépendant** des pronostics externes du PMU ;
- constitue la **référence** de notre IA ;
- sert aux statistiques et à l'apprentissage existants ;
- ne fait **jamais** l'objet d'un recalcul rétroactif.

Les données factuelles et les critères déjà exploités restent utilisés conformément au
fonctionnement existant.

**La divergence entre le pronostic IA initial et une analyse dynamique ultérieure est LÉGITIME et
VOULUE.** Elle ne doit pas être qualifiée de défaut.

### 1.1 — Les trois mécanismes qui ne doivent jamais être réintroduits

| Mécanisme | Fichier |
|---|---|
| `IaPronostic.copyWithDynamique` | `lib/services/ia_memory_models.dart` |
| `IaMemoryService.realignerSurAnalysePubliee` | `lib/services/ia_memory_service.dart` |
| `DataRefreshService._realignerFichesDynamiques` | `lib/services/data_refresh_service.dart` |

**Aucune analyse dynamique ultérieure ne doit réécrire la fiche de référence initiale.**

*Preuve de leur nocivité, mesurée sur la fiche de référence (détail :
`CLOTURE_CHANTIER_63_20261203.md` §3) : `scoresIA` n°1 `67.91686068393656 → 68.83956144207617`,
n°2 `55.17495001017787 → 46.737118716646684`, `varianceScores` `234.71452259550284 → null`
— variance **effacée**.*

### 1.2 — Persistance du pronostic initial

Préserver les mécanismes de persistance et de conservation existants, **sans modifier** :

- la limite de **600 fiches** (`_maxPronostics = 600`, `ia_memory_service.dart:181`) ;
- la purge à **90 jours** (`_maxPronosticsAge = 90`, `:183`) ;
- les règles d'archivage déjà validées.

**Trois gardes anti-doublon** protègent la fiche de référence — toutes vérifiées présentes :

| Garde | Position |
|---|---|
| `enregistrerPronostic` → `if (_pronostics.any((p) => p.courseKey == courseKey)) return;` | `:3454` |
| `enregistrerPronosticsBatch` → `... continue;` | `:3603` |
| Reconstruction de journée → `... continue;` | `:6905` |

**Le premier enregistrement gagne, il n'est jamais remplacé.**

**Précision de vocabulaire** : « conservé sans modification » vaut **dans les limites du conteneur**
(plafond 600, purge 90 j). Ce n'est pas une contradiction : c'est le fonctionnement existant, que le
point 1 ne demande pas de changer. « Intégralement » ne doit pas être lu comme « définitivement ».

---

---

# POINT 2 — PRONOSTIC IA + PMU

**Fonctionnement validé. Méthode mathématique à définir au point 6.**

## 2.1 — Principe

Créer une **seconde ligne** intitulée **« Pronostic IA + PMU »**, affichée **directement sous** le
pronostic IA initial.

Le pronostic IA initial est le **point de départ** du second. Le second exploite les informations
pertinentes recueillies auprès du PMU afin de déterminer si celles-ci permettent d'améliorer le
classement initial.

**Le pronostic IA initial demeure totalement inchangé.**

## 2.2 — Informations exploitées

Réutiliser l'inventaire des données PMU déjà réalisé (voir `INVENTAIRE_DONNEES_PMU_CHANTIER56.md`).

| Catégorie | Informations |
|---|---|
| Données factuelles | Partants, non-partants, performances, terrain, distance, conditions de course… |
| Données du marché | Cotes, mouvements de cotes… |
| **Données du marché NON COLLECTÉES** | Enjeux, masses d'enjeux, données de marché relatives aux combinaisons… |
| Pronostics externes | Classement **DATAHIPPIQUE** publié par le PMU |
| Résultats officiels | Arrivées officielles et rapports définitifs, **exclusivement après la course, pour l'évaluation** |

### Quadruple distinction OBLIGATOIRE

1. Données **proposées par le PMU**.
2. Données **effectivement collectées** par notre application.
3. Données **enregistrées**.
4. Données **réellement exploitables** par les calculs.

### Enjeux, masses d'enjeux, marché des combinaisons : NON COLLECTÉS

**Fait mesuré** : `grep -rni "enjeu" lib/` ne retourne **rien**. `combinaisonPmu` n'existe que comme
**combinaison gagnante**.

La formulation correcte n'est donc pas « indisponibles », mais : **disponibles auprès du PMU, non
collectés par l'application**.

Conséquences fermes :

- leur disponibilité exacte auprès du PMU doit être confirmée à partir de l'inventaire existant ;
- si leur exploitation est retenue, leur **collecte** fera l'objet d'une **étape préalable, distincte
  et validée** ;
- **ne jamais les intégrer fictivement dans les calculs** ;
- **le point 6 ne peut pas les mobiliser** sans ce chantier de collecte préalable.

### Réutilisation du dépôt de pronostics externes

Dépôt existant : `lib/data/connaissances/_services/depot_pronostics_externes.dart`
Propositions existantes : `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`

**PRÉCISION VALIDÉE — le dépôt externe est EXCLUSIVEMENT une source d'ENTRÉE.** Il conserve son
contrat actuel :

- aucun calcul de confrontation ;
- aucun ajustement des scores IA ;
- aucune modification des poids ;
- aucune fusion entre fournisseurs ;
- **aucun stockage du Pronostic IA + PMU en tant que résultat de confrontation**.

**La sortie du nouveau mécanisme disposera de son propre chemin de stockage**, en réutilisant
l'infrastructure SQLite existante lorsque cela est pertinent.

*Le dépôt documente lui-même ce contrat : « aucun calcul de confrontation, aucune formule, aucun
poids ; aucune écriture dans les 19 poids ni dans un score de critère ; aucun ajustement du pronostic
de l'IA ; aucune fusion entre fournisseurs. »*

## 2.3 — Fréquence d'actualisation

Réutiliser les mécanismes existants :

- **Suivi des cotes toutes les 3 minutes, DANS LES 35 MINUTES PRÉCÉDANT LE DÉPART.**
- Actualisation du Pronostic IA + PMU **toutes les 15 minutes** lorsque les entrées pertinentes évoluent.
- **Dernière actualisation 10 minutes avant le départ.**
- **Verrouillage définitif à T−10.**

**En dehors de la fenêtre de suivi de 35 minutes**, les informations disponibles proviennent
notamment de la **passe existante de 15 minutes**.

**NE PAS CONFONDRE :**

| Mécanisme | Valeur |
|---|---|
| Fenêtre de scrutation des cotes | **35 minutes** (`diffMin < 0 \|\| diffMin > 35`, `cote_tracker_service.dart:486-488`) |
| Fenêtre d'activation du critère R | **30 minutes** (`diff >= 0 && diff <= 30`, `:353-356`) |

**Abandon définitif du cycle d'actualisation horaire supplémentaire.**

### Deux mécanismes de 15 minutes DISTINCTS

1. Le **`Timer.periodic` de 15 minutes** dans `DataRefreshService`
   (`_refreshInterval = Duration(minutes: 15)`, `data_refresh_service.dart:232` ; `Timer.periodic` `:416`).
   **C'est un vrai déclencheur, pas seulement un TTL.**
2. Le **cache de 15 minutes** dans `ZoneTurfService` (TTL).

**Le déclenchement d'une actualisation ne garantit pas, à lui seul, la fraîcheur des informations
reçues.** Le cache mémorise des `ZtReunion` **contenant des scores déjà calculés** (enrichies par
`_appliquerScoresIA`) : une actualisation servie depuis ce cache serait une **relecture**, pas une
analyse.

Il faudra **garantir que l'actualisation à T−10 utilise effectivement les informations pertinentes
les plus récentes**, et non une ancienne analyse déjà scorée issue du cache.
**Le chemin technique de cette actualisation finale devra être étudié avant implémentation.**

**Ne pas créer de cycles de récupération redondants.**

### Calendrier de déclenchement ≠ fraîcheur du cache

**Deux problèmes distincts, à ne pas mélanger :**

- **Calendrier** : obtenir un déclenchement à T−10 exact.
- **Fraîcheur** : obtenir des données récentes au moment de ce déclenchement.

**Le `Timer.periodic` de 15 minutes ne peut pas garantir lui seul une actualisation exactement à
T−10.** Arithmétique, non hypothèse : avec une granularité de 15 minutes, la passe la plus proche de
T−10 tombe **entre T−17,5 et T−2,5** selon la phase du minuteur. Et **chaque course a sa propre heure
de départ**.

**Il faudra donc étudier un déclenchement adapté à l'heure officielle de chaque course**, intégré
autant que possible aux mécanismes existants.

*Précision de vocabulaire* : un minuteur applicatif calé sur l'heure de départ officielle **n'est pas**
un « système d'exécution en arrière-plan ». La distinction évitera un blocage ultérieur.

## 2.4 — Verrouillage et persistance

Le pronostic final IA + PMU doit être **enregistré de manière persistante à T−10**, **lorsque
l'actualisation a effectivement pu être réalisée**.

Le verrouillage doit résister :

- au rafraîchissement de l'application ;
- à sa fermeture ;
- à son redémarrage ;
- à la réception ultérieure d'informations PMU ;
- à la publication des résultats officiels.

**Aucun résultat officiel ne doit modifier rétroactivement le classement prévisionnel enregistré.**

**Ne jamais présenter une actualisation non effectuée comme réalisée.**

## 2.5 — Situations particulières : décisions DÉFINITIVES

**Principe** : conserver les **deux lignes**, et adapter **le commentaire de la seconde** à la
situation réelle.

| Situation | Comportement retenu |
|---|---|
| Aucune donnée PMU exploitable reçue | Ligne 2 **strictement identique** à la ligne 1, mention **« En attente des données PMU »** |
| Données PMU reçues **sans** modification du classement | Ligne 2 identique à la ligne 1, mention **« Aucun changement »** |
| Application fermée au moment de T−10 | Conservation du **dernier pronostic effectivement disponible**, avec son **heure réelle** d'actualisation |
| Course annulée | Mention **« Course annulée »** et adaptation du commentaire |
| Course reportée | Adaptation à la **nouvelle heure de départ officielle** |
| Non-partant tardif | Mention du non-partant dans le commentaire, **sans réécriture rétroactive** d'un pronostic déjà verrouillé |
| Score modifié **sans** changement de position | **Aucune aura** |

### Application fermée à T−10

Si l'application n'était **pas ouverte** au moment de la dernière actualisation prévue :

- conserver le **dernier pronostic IA + PMU effectivement disponible** ;
- afficher son **heure réelle** d'actualisation ;
- **indiquer que l'actualisation finale n'a pas été effectuée** ;
- **ne jamais inventer** un pronostic à T−10 ;
- **ne jamais** effectuer de recalcul rétroactif à partir d'informations obtenues **après** la limite autorisée.

Si **aucun** pronostic ajusté n'était disponible, la seconde ligne **reprend le pronostic initial**
avec un commentaire adapté indiquant l'absence d'actualisation PMU.

**Il n'est pas demandé de créer un nouveau système d'exécution en arrière-plan pour résoudre ce cas.**

### Absence de données PMU — affichage

```text
Pronostic IA
[5] [8] [3] [12] [7]

Pronostic IA + PMU
[5] [8] [3] [12] [7]

En attente des données PMU
```

### Données reçues sans changement — affichage

```text
Pronostic IA
[5] [8] [3] [12] [7]

Pronostic IA + PMU
[5] [8] [3] [12] [7]

Aucun changement
Dernière actualisation : 14 h 15
```

**Distinguer l'absence de données d'une analyse effectivement réalisée n'ayant produit aucun
changement.** Ne pas comptabiliser une absence d'analyse comme une confrontation PMU réellement
effectuée.

### Course annulée, reportée, non-partant tardif

Réutiliser les informations officielles et les mécanismes existants. **Adapter le commentaire à
l'état réel de la course.**

- **Course reportée** : tenir compte de la **nouvelle heure officielle** dans les mécanismes
  d'actualisation et de verrouillage. Le traitement technique d'un report **après un premier
  verrouillage** devra **préserver la traçabilité des versions et des heures réelles**.
- **Non-partant tardif** : ne pas réécrire rétroactivement un pronostic déjà verrouillé.
- **Ne pas effacer** l'historique déjà enregistré. **Ne pas modifier rétroactivement** un pronostic historique.
- **Ne pas complexifier inutilement l'affichage.**

Une seule exception à la règle de non-réécriture : **le commentaire**, qui constitue une couche
d'information distincte (voir point 3.5).

### 2.6 — Première ouverture après T−10 : conséquence ASSUMÉE

Si l'utilisateur ouvre l'application pour la **première fois après** la limite de T−10 et qu'**aucun**
Pronostic IA + PMU n'a été enregistré auparavant :

- afficher le pronostic IA initial conformément au fonctionnement existant ;
- **reproduire** ce pronostic sur la seconde ligne ;
- afficher un commentaire indiquant que **l'actualisation PMU n'a pas été effectuée dans le délai prévu**.

Si un pronostic ajusté antérieur existe, afficher le **dernier pronostic réellement disponible** et son
**heure d'actualisation**.

**Ne jamais reconstruire artificiellement un pronostic à partir de données postérieures à la limite
autorisée. L'intégrité du pronostic est prioritaire.**

**Conséquence assumée explicitement** : un utilisateur qui ouvre l'application pour la première fois
**dans les 10 dernières minutes** ne verra **jamais** de ligne 2 ajustée. C'est défendable —
l'intégrité avant le confort — et probablement fréquent, beaucoup ouvrant l'application peu avant le
départ. **Ce n'est pas un défaut** : c'est une conséquence voulue, à assumer pour qu'elle ne soit pas
découverte après mise en production.

---

---

# POINT 3 — JUSTIFICATION DES ÉVOLUTIONS

**Validé fonctionnellement. Méthode d'attribution à définir au point 6.**

## 3.1 — Surbrillance des chevaux

- **Aura jaune** : progression **directement attribuable** à un ajustement **propre** au cheval.
- **Aura orange** : recul **directement attribuable** à un ajustement **propre** au cheval.
- **Aucune aura** pour un déplacement **uniquement provoqué** par les ajustements d'autres chevaux.
- **Aucune aura** pour un changement de score **sans** changement de position.

**Les auras sont exclusivement réservées aux changements DIRECTS de position.**

Exemple :

```text
Pronostic IA initial : 5 - 8 - 3 - 12 - 7
Pronostic IA + PMU   : 8 - 5 - 3 - 12 - 7
```

Si **seul** le cheval n°8 bénéficie d'un ajustement direct, **seul celui-ci** reçoit une aura jaune.
Le cheval n°5 **ne reçoit pas** d'aura orange s'il est **uniquement déplacé** par la progression du n°8.

**Il ne suffit donc pas de comparer les positions avant et après.**

**Point restant à arbitrer au point 6 (cas rare mais réel)** : lorsque l'ajustement **propre** à un
cheval et son **déplacement relatif** divergent de sens — par exemple ajustement propre **positif**
mais rang qui **descend** parce que d'autres ont été ajustés plus fortement — la règle actuelle ne
tranche pas. Deux issues, sans urgence : couleur selon le **sens de l'ajustement propre** (le rang
étant expliqué dans la fenêtre), ou couleur selon le **rang** avec mention explicite du désaccord dans
la fenêtre. Le cas **symétrique** (ajustement propre négatif, rang qui monte) doit être traité par
symétrie.

**Ne pas créer de nouvelle couleur ni de nouvel indicateur visuel.**

## 3.2 — Normalisation et attribution des changements

**La normalisation actuelle repose sur les valeurs minimale et maximale de la course.** Fait mesuré :
`_normaliserScores` calcule `(brut − minS) / range × 100`, avec
`ratioNorme = n<=6 ? 0.40 : n<=12 ? 0.60 : 0.75` (`ia_pronostic_engine.dart:226-244`).

**Les scores des chevaux sont donc INTERDÉPENDANTS.** Une hausse du score brut d'un cheval peut faire
**baisser mécaniquement** le score normalisé des autres. Les scores ne sont **pas comparables d'un
instant à l'autre** : ils sont **relatifs à la course**.

**Méthode retenue quant au principe** : étudier l'attribution des ajustements à partir des **scores
bruts**, disponibles via `_calculerScoreBrutEtCriteres` (`ia_pronostic_engine.dart:249`). Cette méthode
devra être **confirmée lors de l'étude mathématique**.

Les **scores normalisés** pourront être présentés dans la fenêtre explicative, **avec le contexte
nécessaire à leur interprétation**.

Distinguer :

- les **ajustements directs** ;
- les **déplacements indirects** ;
- les **effets de normalisation** ;
- les **changements réellement attribuables** aux nouvelles informations.

**Ne jamais présenter une simple corrélation comme une cause démontrée.**

**Ne modifier aucun mécanisme de normalisation du moteur IA existant.**

## 3.3 — Fenêtre contextuelle

Un **clic sur le numéro** d'un cheval en surbrillance ouvre une fenêtre contextuelle contenant :

- le numéro et le nom du cheval ;
- l'**historique résumé de ses évolutions dans la course concernée uniquement** ;
- les dates et heures des ajustements ;
- les anciennes et nouvelles informations pertinentes ;
- les anciens et nouveaux scores, **avec leur contexte** lorsque nécessaire ;
- les anciens et nouveaux rangs ;
- le nombre de positions gagnées ou perdues ;
- les **raisons démontrées** des ajustements.

**Ne pas afficher l'historique des autres courses.**

L'affichage doit rester **synthétique, clair et facilement compréhensible**.

La fenêtre dispose :

- d'une **petite croix rouge en haut à droite** pour la fermer ;
- d'un **défilement vertical tactile** lorsque le contenu dépasse sa hauteur.

**Aucun nouvel indicateur visuel** n'est nécessaire pour un simple changement de score **sans**
déplacement dans le classement.

## 3.4 — Échelles de score dans la fenêtre

**Décision : afficher les scores NORMALISÉS**, pour que l'utilisateur retrouve une présentation
cohérente avec les scores habituellement affichés dans l'application, accompagnés des variations de
rang et d'explications compréhensibles.

**Les scores BRUTS servent à établir mathématiquement l'origine des ajustements.**

**Ne jamais confondre les deux échelles**, ni présenter une variation du score normalisé comme la
**preuve** d'un ajustement direct. La méthode exacte d'attribution et les informations nécessaires à
sa justification seront définies au point 6.

## 3.5 — Le commentaire est une couche DISTINCTE du pronostic verrouillé

**Confirmé explicitement** : le commentaire constitue une **couche d'information distincte** du
classement prévisionnel verrouillé.

Le commentaire **peut évoluer** pour signaler :

- une course annulée ;
- une course reportée ;
- un non-partant tardif ;
- une information PMU indisponible ;
- une actualisation finale non effectuée ;
- toute autre situation officielle pertinente.

**Cette évolution ne doit jamais provoquer une réécriture rétroactive du classement prévisionnel ni
des scores verrouillés.**

*Note d'implémentation* : le commentaire ne peut pas être **entièrement** stocké au verrouillage,
puisque « actualisation finale non effectuée » n'est connaissable qu'en **comparant l'état présent au
verrou**. Il devra donc être au moins **partiellement dérivé à l'affichage**. À dire explicitement
pour que deux implémenteurs ne fassent pas deux choix différents.

## 3.6 — Schéma d'affichage

```text
┌─────────────────────────────────────┐
│ R1C4 — Départ 15 h 00               │
│                                     │
│ Pronostic IA                        │
│   [5] [8] [3] [12] [7]             │
│                                     │
│ Pronostic IA + PMU                  │
│   [8] [5] [3] [12] [7]             │
│    ↑                                │
│ Aura jaune sur le cheval 8          │
│                                     │
│ Dernière actualisation : 14 h 15    │
└─────────────────────────────────────┘
                  │
           Clic sur le n°8
                  ↓
┌─────────────────────────────────────┐
│ Cheval n°8                      [X] │
│─────────────────────────────────────│
│ 14 h 15                             │
│ Score : 79 → 89                     │
│ Classement : 2e → 1er               │
│ Progression : +1 position           │
│ Cote : 8,5 → 4,2                    │
│ Classement PMU : 4e → 1er          │
│                                     │
│ Motif de l'ajustement :             │
│ Explication des causes démontrées   │
│                                     │
│ 13 h 45                             │
│ Historique résumé précédent        │
│                                     │
│         Défilement vertical ↕       │
└─────────────────────────────────────┘
```

**Les valeurs sont fictives et servent uniquement à illustrer l'interface.**

---

---

# POINT 4 — APPRENTISSAGE IA

**Validé. PROTECTION ABSOLUE.**

**Seul le pronostic IA initial participe à l'apprentissage.** Le Pronostic IA + PMU ne doit **jamais**
participer, directement ou indirectement, à cet apprentissage.

Les arrivées officielles permettent d'**évaluer les deux** pronostics, mais **seuls** les résultats
associés au pronostic IA initial peuvent alimenter les mécanismes d'apprentissage existants.

## 4.1 — Séparation structurelle

Le Pronostic IA + PMU :

- ne doit **jamais** intégrer `_pronostics` sous la forme d'un `IaPronostic` utilisé par l'apprentissage ;
- ne doit **jamais** être lu par `_apprendreParGradient` ;
- ne doit **jamais** réduire la capacité existante de **600 fiches** ;
- ne doit **jamais** écraser une fiche de référence ;
- ne doit **jamais** provoquer un **double apprentissage**.

### Deux conteneurs DISTINCTS — ne jamais les confondre

| Conteneur | Nature | Plafond | Purge | Alimente |
|---|---|---|---|---|
| `IaMemoryService._pronostics` | collection **mémoire** | `_maxPronostics = 600` (`:181`) | `_maxPronosticsAge = 90` jours (`:183`) | **l'apprentissage** |
| Table SQLite `pronostics` | stockage **persistant** (`schema_sqlite.dart:363`) | permanent | `kTablesAPurgeExplicite` | **rien** — stocke aussi des pronostics **externes** |

**Ces deux homonymes sont sans rapport.** La table SQLite contient déjà des pronostics **externes**,
ce qui démontre **par construction** qu'elle n'alimente pas l'apprentissage de l'IA.

*Fait vérifié* : `_apprendreParGradient` lit `_pronostics` et `pronosticsAvecResultat` (`:1192`), jamais
la table SQLite. **L'isolation est donc structurelle** — mais elle devra être **démontrée par des
tests** (§4.3), une garantie déclarative ne valant pas preuve.

### Distinction EXPLICITE à garantir entre QUATRE types

1. Pronostic **IA initial**.
2. Pronostic **externe DATAHIPPIQUE**.
3. Pronostic **IA + PMU**.
4. **Analyse expérimentale de contrôle**.

**Fait mesuré** : la table `pronostics` déclare `id, cle_course, date_course, contenu, empreinte,
resultat_officiel, archive, cree_le, maj_le` avec `UNIQUE(empreinte)` — **aucune colonne de type**.
La séparation des quatre types, si elle doit être lisible en base, **impose une migration additive**.

**Le principe d'une migration additive est ACCEPTÉ** pour permettre cette distinction.
**Le schéma exact devra être présenté et validé avant implémentation.**

### Collision d'empreinte — risque CONCRET à traiter

`UNIQUE(empreinte)` + §2.5 (« ligne 2 identique à la ligne 1 quand les données PMU ne changent rien »)
⇒ deux enregistrements de **contenu identique** produisent la **même empreinte**, le second étant
**rejeté** par la contrainte. Or le cas « aucun changement » est déclaré **fréquent**.

La migration devra donc faire entrer **le type de pronostic dans l'empreinte**, ou rendre l'unicité
**composite** (type + empreinte). **Sans cela, la ligne 2 disparaît silencieusement dans le cas le plus
courant.** À porter au dossier de la migration.

*Note favorable* : `UNIQUE(empreinte)` protège mécaniquement contre la réécriture d'une fiche au
contenu identique.

### Dépôt externe : ENTRÉE uniquement

Réutilisation de l'infrastructure SQLite existante privilégiée. **Le dépôt de pronostics externes
reste exclusivement une source d'entrée.**

## 4.2 — Éléments protégés — INTERDICTION ABSOLUE de modifier

- Les **19 critères** du moteur IA existant.
- Les **poids initiaux**.
- Les **poids appris**.
- Les **seuils IA**.
- La **descente de gradient**.
- Le **TOP3 learning**.
- L'**ELO**.
- La **calibration**.
- Les **historiques d'apprentissage**.
- Les **mécanismes existants d'apprentissage**.
- Les **mécanismes de normalisation** existants.
- La **fiche de référence** du pronostic IA initial.
- Le **fonctionnement du critère R**.

*Contrôle mesuré des 19 critères* : `ScoresCriteres.toJson` sérialise
`f g r c k v d ds j rp hp en el tr dv pr pg mc pd` — **19 clés**, décompte vérifié.

## 4.3 — Tests obligatoires d'isolation

**L'isolation structurelle doit être DÉMONTRÉE par des tests.**

Vérifier que l'enregistrement, l'actualisation, la lecture, l'archivage et l'évaluation du
Pronostic IA + PMU ne modifient pas :

- les **poids** ;
- l'**ELO** ;
- les **seuils** ;
- le **TOP3 learning** ;
- les **historiques d'apprentissage** ;
- le **contenu des fiches de référence** IA initiales ;
- la **capacité de conservation** de `_pronostics`.

**Vérifier également l'absence d'apprentissage supplémentaire provoqué par la réception d'un résultat
officiel concernant le second pronostic.**

**Une garantie déclarative ne constitue pas une preuve suffisante.**

## 4.4 — L'évaluation de la ligne 2 ne passe JAMAIS par `enregistrerResultat`

**Confirmé.** L'évaluation du Pronostic IA + PMU **ne doit jamais** utiliser
`IaMemoryService.enregistrerResultat` comme chemin d'enregistrement de son résultat.

La seconde ligne dispose d'un **mécanisme d'évaluation indépendant**. Elle utilise les arrivées
officielles pour **comparer** les performances, mais **ne déclenche aucun apprentissage**.

**Préserver intégralement le fonctionnement actuel de `enregistrerResultat` pour le pronostic IA
initial.**

### Pourquoi cette interdiction est nécessaire

C'est le **piège naturel** : `enregistrerResultat` prend une `courseKey` et une arrivée, et écrit sur
`_pronostics`. Son garde-fou `if (p.resultatsReels) return false;` protège du **double appel sur la
même fiche**, mais **ne protège pas d'un appel destiné à la ligne 2** : cet appel enregistrerait le
résultat sur la **fiche de référence** et déclencherait ce que cette fonction déclenche — c'est-à-dire
précisément le **double apprentissage** que §4.1 interdit.

**Principe** : l'évaluation de la ligne 2 est une **comparaison en lecture** dans le stockage
persistant, **jamais** un passage par `enregistrerResultat`.

*Note* : le **résultat officiel** est une **entrée partagée**, consommée **deux fois** — une fois par
`enregistrerResultat` sur la ligne 1 (qui déclenche l'apprentissage), une fois par le mécanisme de la
ligne 2 en **lecture seule**. À écrire ainsi, sinon la seconde consommation finira par emprunter le
même chemin que la première.

---

---

# POINT 5 — STATISTIQUES, HISTORIQUE ET ARCHIVAGE

**Validé.**

Le Pronostic IA + PMU ne participe pas à l'apprentissage, mais son historique présente une **utilité
réelle** pour :

- comparer les performances des deux pronostics ;
- évaluer la pertinence des ajustements ;
- vérifier les explications affichées ;
- détecter les améliorations et dégradations ;
- permettre des analyses et diagnostics ultérieurs.

**Il n'est pas nécessaire de conserver intégralement toutes les analyses intermédiaires.**

> **★ ARB-20 — CES RÈGLES SONT OPPOSABLES, PAS DES ORIENTATIONS.**
> `[DÉCIDÉ]` Les règles des §5.1, §5.2 et §5.3 ci-dessous ont été arbitrées et
> sont **opposables** : elles ne décrivent pas une intention, elles décrivent un
> **comportement attendu**, opposable à toute implémentation.
>
> **Conséquence opérationnelle** : une implémentation qui ne les respecterait pas
> est **en défaut**, et ce défaut doit être **nommé** — pas absorbé sous prétexte
> que la formulation laissait une latitude.
>
> **Cette mention ferme l'`[À FAIRE]` annoncé à ARB-20 du registre**
> (`docs/REGISTRE_ARBITRAGES_CHANTIER56.md`). Elle ne crée aucune règle
> nouvelle : elle qualifie des règles **déjà écrites** ci-dessous.

## 5.1 — Règles de conservation

| Données | Durée | Justification |
|---|---|---|
| Versions **intermédiaires complètes** | **Journée de la course uniquement** | Utilité temporaire |
| Historique **résumé des changements et explications** | **90 jours** | Consultation, vérification et diagnostic |
| **Pronostic final AVEC** résultat officiel | **Illimitée** | Comparaison des performances à long terme |
| **Pronostic final SANS** résultat officiel | **90 jours** | Cohérence avec les règles de purge existantes |
| **Statistiques comparatives** | **Dérivées et recalculées à la demande** | Éviter doublons et divergences |

**La conservation illimitée concerne le stockage persistant SQLite dédié aux pronostics finaux, et
NON la collection mémoire `_pronostics`.** Les deux ne doivent pas être confondus.

**La durée de 90 jours effectivement appliquée par le purgeur SQLite existant devra être VÉRIFIÉE
dans le code** — elle n'est pas affirmée ici.

**Ne modifier aucune règle de conservation déjà validée pour le pronostic IA initial.**

### Pourquoi 90 jours n'est pas une règle nouvelle

Le schéma déclare déjà `kTablesAPurgeExplicite = ['pronostics']`, avec exemption des fiches pourvues
d'un résultat officiel. La ligne « 90 jours » ne fait que reprendre une intention **déjà inscrite dans
le code**.

### Pourquoi les statistiques ne sont pas stockées

Les agrégats existants sont **recalculés** : `precisionParHippodrome` (`ia_memory_service.dart:1246`)
et `precisionHippodromeXDiscipline` (`:1267`) lisent `pronosticsAvecResultat` (`:1192`). **Si les
pronostics finaux avec résultat sont permanents, les statistiques le sont mécaniquement, à coût de
stockage nul.** Les stocker serait stocker deux fois la même information, avec le risque classique que
les deux divergent.

## 5.2 — Suppression des versions intermédiaires complètes

**La journée de référence est la DATE OFFICIELLE DE LA COURSE**, selon le fuseau horaire de référence
déjà validé dans l'application.

Les versions intermédiaires complètes doivent être supprimées :

- **dès l'enregistrement du résultat officiel** ;
- **ou au changement de journée** si le résultat officiel n'est pas encore disponible.

Dans **les deux cas**, vérifier préalablement que le **dernier pronostic pertinent** et les
**transitions utiles** sont correctement conservés.

**Ne jamais supprimer une information indispensable** à la conservation du pronostic final ou à la
justification des changements. **Ne pas créer d'historique complet permanent.**

**Réutiliser autant que possible les mécanismes de purge existants.**
**Le périmètre de `kTablesAPurgeExplicite` devra être vérifié et adapté** si une nouvelle table est
nécessaire.

### Trois définitions à figer avant clôture

1. **Journée de qui ?** Date **officielle de la course** — et non date système. Ce n'est pas la même
   chose pour une course courue à 20 h 15 et analysée le lendemain. **Tranché.**
2. **Quel événement déclenche la suppression ?** Résultat officiel, **ou** changement de journée.
   **Tranché.**
3. **Qui purge ?** Le mécanisme `kTablesAPurgeExplicite` existe, mais son périmètre actuel est la table
   `pronostics`. Si les versions intermédiaires vont dans une table **distincte**, il faut l'y ajouter —
   et c'est une **migration additive** de `schema_sqlite.dart`. **À décider explicitement, pas à
   glisser dans une correction.**

## 5.3 — Historique résumé des transitions

Conserver pendant **90 jours** uniquement les informations nécessaires à la compréhension des
changements :

- identité **unique de la course** ;
- identité du **cheval** ;
- **date et heure** ;
- **ancien et nouveau classement** ;
- **variation de position** ;
- **ancien et nouveau score** lorsque pertinent ;
- **informations à l'origine** de l'ajustement ;
- **justification démontrée** ;
- **contexte nécessaire** à la vérification de cette justification.

**L'historique résumé et les transitions constituent UN SEUL ET MÊME OBJET.**
**Ne pas créer deux systèmes d'historique redondants.**

### Pourquoi les transitions et non les états complets

Une transition est environ **10 fois plus légère** qu'un état complet (19 scores par cheval). Elle
porte tout ce qui est nécessaire à la **compréhension** et à la **vérification**, sans porter la
restitution intégrale d'un état passé.

## 5.4 — Stockage et migration SQLite

Réutilisation de l'infrastructure SQLite existante privilégiée.

**Le principe d'une migration additive est ACCEPTÉ** pour :

- identifier et séparer les **différents types** de pronostics ;
- enregistrer les **transitions** si une structure dédiée est nécessaire ;
- appliquer les **durées de conservation** spécifiques.

La solution devra être :

- **additive** ;
- **idempotente** ;
- **compatible avec les bases existantes** ;
- **sans perte de données** ;
- **sans modification des données historiques** ;
- **sans contamination de l'apprentissage** ;
- **compatible avec les sauvegardes et restaurations**.

**Les détails de la migration et du schéma devront être présentés et contrôlés AVANT exécution.**

**Aucune modification de `schema_sqlite.dart` n'est autorisée à ce stade.**

*Élément à réutiliser* : la table `pronostics` possède une colonne **`archive`** avec un index dédié.
C'est le premier candidat à examiner. **Réserve** : qui renseigne cette colonne, quand, et avec quelle
règle de rétention — **non vérifié**.

## 5.5 — Statistiques comparatives

Les statistiques doivent être **dérivées** des pronostics conservés et des résultats officiels.
**Ne pas stocker inutilement des statistiques agrégées pouvant être recalculées.**

**Garantir la disponibilité durable des références nécessaires à la comparaison**, sans modifier la
capacité ni les mécanismes d'apprentissage de `_pronostics`.

Étudier notamment :

- taux de réussite du **favori gagnant** ;
- **rang moyen** du favori à l'arrivée ;
- performances **TOP3** ;
- performances **TOP5** ;
- taux de réussite **par type de pari** ;
- nombre d'**ajustements bénéfiques** ;
- nombre d'**ajustements défavorables** ;
- nombre d'**ajustements sans effet** ;
- **amplitude** des améliorations et dégradations.

Les comparaisons par type de pari devront **respecter les règles métier PMU existantes** et utiliser
des **définitions strictement identiques** pour les deux pronostics.

**Les statistiques comparatives devront rester INDÉPENDANTES des statistiques servant à
l'apprentissage.**

### Distinction obligatoire dans les statistiques

- une **analyse PMU effectivement réalisée** ;
- une **analyse réalisée sans changement** de classement ;
- une **absence de données PMU** ;
- une **actualisation finale non réalisée** ;
- une **course annulée**.

**Ne pas mélanger ces situations dans les statistiques de performance comme si elles étaient
équivalentes.**

## 5.6 — ARCHIVAGE DE LA RÉFÉRENCE LIGNE 1 (exigence de cohérence)

**Problème** : la ligne 1 est persistée dans `_pronostics` — conteneur plafonné à **600 fiches** et
purgé à **90 jours** — tandis que §5.1 promet une conservation **illimitée** pour le pronostic final
**avec** résultat officiel. Au-delà de quelques semaines, les fiches de référence de la ligne 1
auront été **évincées**, alors que celles de la ligne 2 seront encore là. **Les statistiques
comparatives deviendraient incomparables** — non par erreur de calcul, mais parce que l'un des deux
termes de la comparaison aura **disparu**.

**Solution retenue** :

- **archiver une copie FIDÈLE** du pronostic IA initial dans le stockage persistant dédié à la
  comparaison ;
- effectuer cette opération **en LECTURE SEULE depuis `_pronostics`** ;
- **garantir cette conservation AVANT toute éviction** de la fiche initiale ;
- associer les deux pronostics à la **même identité de course** et au **même résultat officiel** ;
- conserver **sans limite** les références comparatives **disposant d'un résultat officiel** ;
- appliquer la règle des **90 jours** aux pronostics **sans** résultat officiel ;
- **ne jamais réinjecter les copies archivées dans les mécanismes d'apprentissage**.

**Cette copie est EXCLUSIVEMENT destinée aux statistiques comparatives.**

**Vérifier préalablement si un mécanisme d'archivage existant** permet déjà de satisfaire cette
exigence, afin de ne pas créer de stockage redondant.

**Aucune modification de la limite de 600 fiches, du fonctionnement de `_pronostics` ou de
l'apprentissage n'est autorisée.**

*Note d'ordonnancement* : l'éviction se produit à l'ajout de nouvelles fiches
(`_evincerAuDelaDeLaLimite`), **pas** au moment de l'évaluation. La copie faite **au moment du
verrouillage T−10** — instant où la ligne 2 est de toute façon persistée — supprime intégralement le
problème d'ordonnancement, pour un **coût nul** : on écrit déjà. La copie faite « au moment de
l'évaluation » laisserait une fenêtre où la référence peut avoir disparu avant d'être copiée.

## 5.7 — Protocole de comparaison

**Comparer les deux pronostics sur les MÊMES courses et avec les MÊMES arrivées officielles.**

**La comparaison doit être APPARIÉE.**

**Un premier échantillon de 100 courses constitue un PLANCHER D'OBSERVATION, et NON un seuil
garantissant la fiabilité statistique des conclusions.**

La taille d'échantillon nécessaire dépendra :

- de l'**écart de performance** observé ;
- de la **variabilité** ;
- du **nombre de courses exploitables** ;
- des **indicateurs** retenus ;
- du **niveau d'incertitude** statistique.

**Ne pas conclure prématurément à la supériorité d'un pronostic.**

*Ordre de grandeur, donné comme calcul et non comme mesure* : sur un taux de victoire du favori voisin
de 33 % et n = 100, l'erreur-type vaut ≈ 4,7 points, soit un intervalle à 95 % d'environ **±9 points**.
À 100 courses, on ne distingue de façon fiable que des écarts **très larges**.

*Point de méthode qui compte plus que le volume* : la comparaison des deux pronostics est
**APPARIÉE** (même course, deux lectures), ce qui est bien plus sensible qu'une comparaison de deux
échantillons indépendants. **C'est le protocole qui rendra 100 courses exploitables, pas le nombre
seul.**

## 5.8 — Consommation des ressources

**Estimations, NON mesures réelles** :

- ≈ **430 Ko/jour** pour les transitions ;
- ≈ **123 Ko/jour** pour les pronostics finaux ;
- ≈ **40 Mo** de stockage stabilisé pour 90 jours de transitions ;
- ≈ **45 Mo supplémentaires par an** pour les pronostics finaux.

*Hypothèses de ce calcul* : 64 courses/jour (8×8), 16 partants, 7 rafraîchissements, ≈60 octets par
transition ; RAM quasi nulle si écriture SQLite sans rétention en mémoire.

**Ces chiffres devront être VÉRIFIÉS après implémentation.** Contrôler notamment :

- taille réelle de la base SQLite ;
- consommation **RAM** ;
- consommation **CPU** ;
- **temps de calcul supplémentaire par course et par journée** ;
- **risques de contention** avec les mécanismes de rafraîchissement existants ;
- nombre d'écritures ;
- temps de consultation des historiques ;
- temps de calcul des statistiques ;
- **taille des sauvegardes** ;
- **durée des sauvegardes et restaurations**.

**Vérifier si la base SQLite est actuellement incluse dans les sauvegardes et restaurations.** Si oui,
les 40 Mo estimés deviennent un **temps de sauvegarde**, pas seulement un espace disque. Mesure
requise, non hypothèse.

**Éviter de charger inutilement l'intégralité des historiques en mémoire.**

---

---

# POINT 6 — ÉTUDES MATHÉMATIQUES INDÉPENDANTES

**Organisation et principes validés. Étude mathématique NON COMMENCÉE.**

> Ce point est essentiel et doit rester explicitement inscrit dans le plan. ChatGPT et Genspark
> réaliseront **chacun leur propre étude mathématique**, **indépendamment** l'un de l'autre, avant
> toute confrontation des propositions. Il ne s'agit **pas** simplement d'étudier une formule
> proposée par l'autre IA, mais de produire **deux véritables études indépendantes**.

## 6.1 — Traitement préalable du biais du critère R

**Mesure séparée des variantes retenue**, plutôt que la neutralisation du critère R dans le
fonctionnement normal de notre IA.

**Caractéristiques actuelles du critère R** (fait mesuré) :

| Élément | Valeur | Source |
|---|---|---|
| Poids | **0,06** (`mouvCote`) | `ia_memory_models.dart:611` |
| Fenêtre d'activation | **30 minutes** avant le départ | `cote_tracker_service.dart:353-356` |
| Valeur **neutre hors fenêtre** | **50,0** | `cote_tracker_service.dart:361` |

**Conséquence mesurée** : le pronostic du matin peut comporter un critère R **neutre**, alors que
celui de T−10 bénéficie d'un critère R **actif**. Une comparaison directe mesurerait **à la fois**
l'évolution naturelle des critères IA **et** l'apport des informations PMU. **Ces effets doivent être
distingués.**

### Protocole à TROIS références — CONSERVÉ

1. **Pronostic IA initial**, enregistré et inchangé.
2. **Analyse IA de contrôle**, à instant comparable, mesurant l'évolution naturelle des critères
   existants — notamment R.
3. **Pronostic IA + PMU** ajusté.

Si nécessaire, des **variantes expérimentales** isoleront spécifiquement la contribution du critère R.

**Ces analyses de contrôle sont EXCLUSIVEMENT destinées à l'évaluation.** Elles **ne constituent pas**
une troisième ligne de pronostic destinée à l'utilisateur.

**Elles ne doivent JAMAIS :**

- modifier le pronostic IA initial ;
- alimenter l'apprentissage ;
- modifier le poids du critère R ;
- modifier sa fenêtre d'activation ;
- modifier les paramètres du moteur IA existant.

**La méthode expérimentale exacte reste à définir durant l'étude mathématique.**

**Ce choix est BLOQUANT et doit être tranché AVANT d'ouvrir le point 6**, pas pendant.

## 6.2 — Analyse de contrôle SANS ÉCRITURE

**L'analyse IA de contrôle doit être un CALCUL SANS ÉCRITURE** dans les fiches de référence ou les
mécanismes d'apprentissage.

**Avant toute réutilisation, vérifier le comportement exact de `invaliderEtRecalculer`
(`ia_memory_service.dart:3733`). NE PAS considérer ce chemin comme sûr sans démonstration.**

Il faudra garantir que cette analyse ne modifie jamais :

- le pronostic IA initial ;
- les poids ;
- les seuils ;
- l'ELO ;
- les historiques d'apprentissage ;
- le poids du critère R ;
- sa fenêtre d'activation ;
- les paramètres du moteur IA existant.

Les résultats expérimentaux nécessaires à la comparaison pourront être conservés **séparément**, selon
un mécanisme à définir lors de l'étude.

**La capacité de RECALCUL doit être conservée ; la capacité d'ÉCRASEMENT ne doit pas l'être.** C'est
précisément ce que faisait de travers le mécanisme retiré au chantier 63 : il recalculait, puis
écrivait dans la référence.

## 6.3 — Base de travail COMMUNE aux deux études

Les deux IA devront disposer :

- du **même inventaire complet et vérifié** des informations disponibles auprès du PMU ;
- de la **distinction** entre informations disponibles et informations effectivement collectées ;
- de la **description complète des 19 critères** du moteur IA existant ;
- des **formules de calcul actuelles** ;
- des **mécanismes de normalisation** ;
- des **poids et seuils existants**, **uniquement à titre d'étude** ;
- du **fonctionnement du critère R** ;
- des **mécanismes de confiance** existants ;
- des **mêmes contraintes fonctionnelles** ;
- des **mêmes données de référence** permettant une comparaison objective.

**L'accès à ces informations ne constitue en aucun cas une autorisation de modifier le moteur IA.**

### Limite d'indépendance à déclarer honnêtement

**Ce qui a déjà été exprimé et ne peut plus être « indépendant »** : des orientations de **méthode** —
attribution sur les scores bruts, protocole à trois références, comparaison appariée, plancher de
100 courses, ordre de grandeur d'intervalle de confiance. Ces éléments figurent dans le présent
document et dans l'historique des échanges. Les considérer comme indépendants serait **faux**.

**Ce qui reste RÉELLEMENT indépendant** : **aucune formule, aucun coefficient, aucune pondération,
aucune variable, aucune normalisation n'a été proposée.** Le champ mathématique est **entièrement
vierge**.

**Conséquence** : il serait malhonnête de prétendre partir d'une page blanche sur la méthode. On part
d'une page blanche sur les **formules**. C'est cela qu'il faut écrire, pour que la confrontation finale
soit **interprétable**.

## 6.4 — Étude de l'importance de CHAQUE information PMU

Chaque IA devra déterminer **indépendamment** :

- l'**intérêt réel** de chaque information PMU ;
- sa **pertinence** par rapport au pronostic IA initial ;
- son **importance individuelle** ;
- son **importance relative** par rapport aux autres informations PMU ;
- son éventuelle **redondance** avec les 19 critères existants ;
- sa **fiabilité** ;
- sa **fraîcheur** ;
- son **influence potentielle** sur le classement ;
- les **conditions** dans lesquelles cette information doit être exploitée ;
- les **conditions** dans lesquelles elle doit être ignorée.

### Inventaire à étudier

| Information | Objet de l'étude |
|---|---|
| **Classement DATAHIPPIQUE** | Valeur prédictive supplémentaire par rapport à notre IA |
| **Cotes** | Pertinence des informations du marché |
| **Mouvements de cotes** | Importance des évolutions avant le départ |
| **Enjeux et masses d'enjeux** | Intérêt prédictif — **sous réserve de collecte effective** |
| **Données de marché relatives aux combinaisons** | Pertinence et **disponibilité** |
| **Terrain et conditions de course** | Influence des changements depuis le pronostic initial |
| **Partants et non-partants** | Conséquences sur le classement prévisionnel |
| **Autres informations PMU pertinentes** | Apport éventuel à identifier |

**Ne pas attribuer arbitrairement un coefficient à une information.**

**Chaque coefficient, pondération ou règle d'influence proposée devra être accompagné d'une
JUSTIFICATION MATHÉMATIQUE et, lorsque les données disponibles le permettent, d'une VALIDATION
EMPIRIQUE.**

**Distinguer les hypothèses théoriques des résultats réellement mesurés.**

## 6.5 — Importance GLOBALE du PMU par rapport au pronostic IA initial

Question fondamentale à laquelle **chaque IA** devra répondre indépendamment :

> **Quelle importance globale faut-il accorder aux informations PMU par rapport au pronostic de notre
> propre IA ?**

Il faudra notamment déterminer :

- dans quelle mesure les informations PMU peuvent **modifier le classement initial** ;
- si cette importance doit être **fixe ou variable** ;
- si elle doit dépendre de la **qualité et de la quantité** des informations reçues ;
- si elle doit dépendre du **niveau de confiance** du pronostic IA initial ;
- si elle doit **varier selon les caractéristiques** de la course ;
- comment **limiter les ajustements excessifs** ;
- comment gérer des informations PMU **contradictoires** ;
- comment **éviter de reproduire simplement le classement des favoris** du PMU ;
- dans quelles conditions il est **préférable de ne pas modifier** le pronostic initial.

**Aucune pondération arbitraire ne doit être décidée à l'avance. Chaque IA doit proposer et justifier
sa propre méthode.**

## 6.6 — Deux formules mathématiques INDÉPENDANTES

**ChatGPT devra produire sa propre formule. Genspark devra produire sa propre formule.**

Chaque proposition devra comprendre :

- la **formule complète** ;
- la **définition de chaque variable** ;
- les **coefficients proposés** ;
- la **justification de chaque coefficient** ;
- les **méthodes de normalisation** nécessaires ;
- les **conditions d'application** ;
- le **traitement des données manquantes** ;
- le **traitement des données contradictoires** ;
- le **traitement des valeurs extrêmes** ;
- la **méthode d'attribution des changements directs et indirects** ;
- les **limites** de la formule ;
- les **risques de biais** ;
- des **exemples chiffrés** ;
- un **protocole de validation**.

**Les formules concernent EXCLUSIVEMENT la seconde ligne « Pronostic IA + PMU ».**

**Aucun coefficient d'ajustement ne doit modifier les poids de notre moteur IA existant.**

## 6.7 — Contrôle des biais — OBLIGATOIRE

Les deux études devront **obligatoirement** traiter :

- la **double comptabilisation** des informations déjà exploitées par notre IA ;
- le **biais lié au critère R** ;
- la **normalisation relative** des scores ;
- les **effets indirects** sur les autres chevaux ;
- la **divergence des formules de confiance** existantes — réserve **R-M1** ;
- le **risque de surajustement** ;
- le **risque de privilégier excessivement les favoris** ;
- le **risque de dégrader un pronostic initial pertinent** ;
- le **risque d'utiliser des informations obtenues après la limite autorisée**.

**Protocole à trois références conservé** (voir §6.1). L'analyse IA de contrôle reste
**exclusivement expérimentale** et **sans écriture** dans les mécanismes d'apprentissage.

## 6.8 — Objectifs des études

- déterminer la **pertinence réelle** de chaque donnée disponible ;
- identifier les **données manquantes** nécessaires ;
- déterminer l'**importance respective** des informations PMU ;
- définir les **formules d'ajustement** du pronostic initial ;
- éviter la **double comptabilisation** d'une même information ;
- éviter de **reproduire simplement** le classement des favoris du PMU ;
- traiter le **biais du critère R** ;
- distinguer l'**évolution naturelle** de l'analyse IA de l'**apport supplémentaire** du PMU ;
- étudier la **divergence des deux formules de confiance** existantes — **R-M1** ;
- tenir compte de la **normalisation relative** des scores ;
- étudier l'**attribution des changements** à partir des **scores bruts** ;
- distinguer les changements **directs** et **indirects** ;
- permettre une **justification mesurable** des ajustements ;
- définir un **protocole d'évaluation reproductible** ;
- préserver intégralement l'**indépendance du moteur IA initial**.

**Aucune formule ne doit être inventée à partir de données inexistantes ou non collectées.**

## 6.9 — Confrontation des études

Après réalisation des **deux études indépendantes** :

1. **Confrontation** des propositions.
2. **Comparaison** des formules.
3. **Comparaison** des raisonnements.
4. **Vérification** des hypothèses.
5. Identification des **avantages et inconvénients**.
6. Recherche des **risques de biais**.
7. Élaboration de la **solution commune** la plus pertinente.
8. **Validation définitive par l'utilisateur.**

**Aucune intégration dans le code avant validation.**

### Indépendance obligatoire AVANT la confrontation

- ChatGPT ne doit **pas** connaître la proposition mathématique de Genspark.
- Genspark ne doit **pas** connaître la proposition mathématique de ChatGPT.
- **Aucun échange** de coefficients ou de formules entre les deux IA.
- **Aucun choix mathématique imposé** à l'une par l'autre.

Les deux études devront être **terminées et présentées séparément** avant leur confrontation.

Une formule pourra ensuite être retenue, ou des éléments combinés, ou une nouvelle formule commune
élaborée si cela se révèle préférable. **La décision finale appartient exclusivement à l'utilisateur.**

## 6.10 — Schéma des deux études indépendantes

```text
          INVENTAIRE PMU VÉRIFIÉ
                    +
          MOTEUR IA EXISTANT
                    +
          CONTRAINTES COMMUNES
                    │
          ┌─────────┴─────────┐
          │                   │
          ▼                   ▼
       CHATGPT             GENSPARK
          │                   │
          ▼                   ▼
   Étude indépendante   Étude indépendante
          │                   │
   Importance de        Importance de
   chaque donnée PMU    chaque donnée PMU
          │                   │
   Importance globale   Importance globale
   PMU par rapport      PMU par rapport
   à notre IA           à notre IA
          │                   │
          ▼                   ▼
      FORMULE A           FORMULE B
          │                   │
          └─────────┬─────────┘
                    ▼
          CONFRONTATION DES ÉTUDES
                    │
          Comparaison des coefficients
          Comparaison des formules
          Comparaison des justifications
          Comparaison des risques
          Comparaison des résultats
                    │
                    ▼
           SOLUTION MATHÉMATIQUE
                  COMMUNE
                    │
                    ▼
          VALIDATION PAR L'UTILISATEUR
                    │
                    ▼
          AUTORISATION DE DÉVELOPPEMENT
```

## 6.11 — Faisabilité empirique : condition SUSPENSIVE à vérifier

§6.4 exige qu'un coefficient soit accompagné, **« lorsque les données disponibles le permettent »**,
d'une validation empirique. **Cette condition est suspensive, et elle dépend d'un corpus dont
l'existence n'est PAS établie.**

Pour valider empiriquement, il faut un historique comportant : les cotes à plusieurs instants, les
pronostics DATAHIPPIQUE tels que publiés, et les arrivées officielles.

**Trois questions à trancher AVANT d'ouvrir le point 6 :**

1. Le dépôt `depot_pronostics_externes.dart` a-t-il été **effectivement alimenté** ? — **non vérifié**.
2. L'historique des mouvements de cotes est-il conservé **au-delà de la journée**, ou seulement en
   mémoire pendant la fenêtre de 35 minutes ? — **non vérifié**.
3. Les arrivées officielles sont-elles conservées pour les courses passées ? — **partiellement**, via
   les fiches avec résultat.

**Si l'une de ces trois réponses est négative, les deux études seront ENTIÈREMENT THÉORIQUES**, et il
faudra le dire dans les deux rapports plutôt que de présenter des coefficients comme validés. **Ce
n'est pas une objection au plan : c'est la condition de son sérieux.**

---

---


---

---

# EXIGENCE TRANSVERSE — INTÉGRATION DANS L'ENSEMBLE DE L'APPLICATION

**Statut : exigence OBLIGATOIRE, ajoutée au document de référence le 3 décembre 2026
sur instruction explicite de l'utilisateur. Elle ne rouvre aucune décision : elle en étend
le PÉRIMÈTRE D'APPLICATION à toute l'application.**

## T.1 — Principe

L'intégralité du fonctionnement du **Pronostic IA + PMU** défini dans les points 1 à 5
s'applique **partout où un pronostic IA est présenté**, sans exception.

La liste des emplacements n'est **jamais limitative**. Les emplacements nommés par
l'utilisateur sont un **plancher**, pas un plafond :

| Emplacement cité | Fichier mesuré dans le code |
|---|---|
| Accueil | `lib/screens/home_screen.dart` (12 accès à `partantsParRangIA`) |
| Réunions / Courses | `lib/screens/races_screen.dart` (4) |
| Détails des courses | `lib/screens/course_detail_screen.dart` (11) |
| Meilleurs paris du jour | `lib/screens/best_bet_screen.dart` (5) |
| Best Bet / Best Paris | `lib/screens/best_bet_screen.dart` |
| Conseils de paris | `lib/screens/conseils_screen.dart` (16) |
| Programme | `lib/screens/programme_screen.dart` (5) |
| Paris (fiche de pari) | `lib/widgets/bet_bottom_sheet.dart` (10) |
| Notifications / alertes | `lib/services/alert_service.dart` (7) |
| Recommandation de pari | `lib/services/recommandation_pari_service.dart` (6) |
| Widget d'écran d'accueil | `lib/services/widget_service.dart` (2) |
| Premium | `lib/utils/premium_utils.dart` (1) |

**Mesure de référence** : `grep -rc "partantsParRangIA" lib/` → **87 occurrences dans
13 fichiers**. Toute implementation doit couvrir ces 13 fichiers, et tout fichier
supplémentaire qui viendrait à présenter un pronostic IA.

## T.2 — Ce qui doit être reproduit à l'identique, partout

Aucune partie de ce bloc n'est optionnelle sur un écran donné :

- affichage du **Pronostic IA initial** sur la **première ligne** ;
- affichage du **Pronostic IA + PMU** sur la **seconde ligne** ;
- exploitation des **remontées PMU** ;
- **actualisation** des informations ;
- **ajustement mathématique** du second pronostic ;
- **auras jaune et orange** (aucune nouvelle couleur, aucun nouvel indicateur) ;
- **fenêtre contextuelle explicative** ;
- **petite croix rouge** de fermeture ;
- **défilement vertical tactile** ;
- **historique résumé des changements** ;
- **commentaires adaptés** aux informations reçues ;
- **gestion des situations particulières** (§2.5) ;
- **verrouillage à T−10** ;
- **conservation et évaluation** des pronostics ;
- **protection intégrale de l'apprentissage IA**.

## T.3 — Identité stricte entre tous les emplacements

> **Pour une même course, les mêmes pronostics, classements, scores, commentaires et
> explications doivent être retrouvés dans toutes les parties de l'application.**

Conséquences opposables :

1. **Une seule source commune.** Aucun écran ne recalcule, ne réordonne et ne
   renormalise de sa propre initiative.
2. **Interdiction des divergences.** Deux écrans montrant deux classements différents
   pour la même course au même instant constituent un **défaut**, pas une nuance.
3. **Interdiction des doublons de calcul.** Une même course ne doit pas produire deux
   pronostics IA + PMU concurrents.
4. **Interdiction des recalculs indépendants par écran.** Un écran consomme ; il ne
   produit pas.
5. **Propagation obligatoire.** Une actualisation du Pronostic IA + PMU doit être
   répercutée dans **l'ensemble** des parties concernées. Une actualisation qui
   n'atteint qu'un écran est un défaut de propagation.

## T.4 — État mesuré de l'architecture actuelle (fait, non hypothèse)

**Ce qui existe déjà et doit être ÉTENDU, non reconstruit :**

`partantsParRangIA` (`lib/models/zt_models.dart:1376`) est un **accesseur de lecture**
sur `ZtCourse.partants`, trié par `rang`. Les 87 accès recensés lisent tous cette même
source. **Il existe donc déjà un point de passage unique de fait**, et la ligne 1
(pronostic IA initial) est déjà servie de façon homogène.

**Ce qui n'existe PAS et devra être construit :**

| Constat mesuré | Preuve |
|---|---|
| **Quatre points d'entrée de calcul distincts** du pronostic | `analyserCourse` (`zone_turf_service.dart:1704`, `:2159`), `analyserCourseAvecCriteres` (`data_refresh_service.dart:147`, `:1222`, `:1499`, `ia_memory_service.dart:6927`), `genererPronostic` (`course_detail_screen.dart:61`, `paris_detail_screen.dart:134`), `extraireScoresCriteres` (`bet_bottom_sheet.dart:3163`) |
| **Deux écrans recalculent leur propre pronostic** au lieu de consommer | `course_detail_screen.dart:61` et `paris_detail_screen.dart:134` appellent `genererPronostic`, qui rappelle `analyserCourse` |
| **Le pronostic PMU n'est pas une donnée conservée** : il est **recalculé à la volée** depuis les cotes | `ZtCourse.pronosticPMU` (`zt_models.dart:1384`) = tri des partants par `coteDecimale`, `take(5)` |
| **Aucun conteneur de seconde ligne n'existe** | Aucune occurrence de `pronosticIA_PMU` ou équivalent dans `lib/` |

**Conclusion mesurée, et elle est structurante** : la ligne 1 est déjà mutualisée par un
accesseur ; la ligne 2 n'existe pas encore. L'exigence transverse ne consiste donc pas à
réécrire les écrans, mais à **créer un conteneur unique de seconde ligne, alimenté par un
producteur unique, et consommé en lecture par les 87 sites existants** — sur le modèle
exact de `partantsParRangIA`.

## T.5 — Vérifications exhaustives exigées lors de l'implémentation

Ces vérifications sont **obligatoires** et doivent être **mesurées**, pas déclarées :

1. **Inventaire complet** de tous les sites affichant un pronostic IA (grep reproductible,
   résultat chiffré et daté).
2. **Test d'identité inter-écrans** : pour une course donnée, extraire le classement de
   la ligne 2 depuis chaque écran et vérifier l'**égalité stricte**.
3. **Test de propagation** : déclencher une actualisation et vérifier que **tous** les
   consommateurs observent la même nouvelle valeur au même instant.
4. **Test d'absence de recalcul** : instrumenter le producteur (compteur d'appels) et
   vérifier qu'un affichage d'écran ne déclenche aucun nouveau calcul.
5. **Test de non-régression de la ligne 1** : la ligne 1 doit rester **strictement
   inchangée** par l'introduction de la ligne 2.
6. **Test de protection de l'apprentissage** : l'affichage de la ligne 2 sur un écran
   supplémentaire ne doit produire **aucune** écriture dans les mécanismes
   d'apprentissage (§4.3, §4.4).

**Un écran oublié est un défaut bloquant**, pas une amélioration ultérieure.

# SCHÉMA GÉNÉRAL DE FONCTIONNEMENT

```text
          DONNÉES INITIALES DES COURSES
                       │
                       ▼
              MOTEUR IA EXISTANT
                       │
                       ▼
              PRONOSTIC IA INITIAL
                       │
                       ▼
             PERSISTANCE EXISTANTE
                  _pronostics
                       │
             ┌─────────┴─────────────┐
             │                       │
             │                       ▼
             │              INFORMATIONS PMU
             │              ├─ Données factuelles
             │              ├─ Données du marché
             │              └─ Pronostics externes
             │                       │
             │                       ▼
             │              AJUSTEMENT MATHÉMATIQUE
             │                   À définir
             │                       │
             │                       ▼
             │               PRONOSTIC IA + PMU
             │               Actualisation 15 min
             │               Suivi cotes 3 min
             │               Fenêtre de 35 min
             │                       │
             ▼                       ▼
      AFFICHAGE LIGNE 1       AFFICHAGE LIGNE 2
      Pronostic initial       Pronostic IA + PMU
      Toujours inchangé       + Commentaire adapté
                              + Auras jaune/orange
                              + Fenêtre explicative
             │                       │
             │                       ▼
             │               VERROUILLAGE T−10
             │                       │
             │                       ▼
             │               STOCKAGE SQLITE
             │               Séparé de _pronostics
             │                       │
             │            ┌──────────┴──────────┐
             │            │                     │
             │       Transitions          Pronostic final
             │         90 jours              conservé
             │                                  │
             ▼                                  ▼
                   ARRIVÉE OFFICIELLE PMU
             │                                  │
             ▼                                  ▼
      ÉVALUATION IA                    ÉVALUATION IA + PMU
             │                                  │
             ├─────────────┐      ┌─────────────┤
             │             ▼      ▼             │
             │           STATISTIQUES           │
             │           COMPARATIVES           │
             │            Recalculées           │
             │            à la demande          │
             │                                  │
             ▼                                  X
       APPRENTISSAGE                    AUCUN APPRENTISSAGE
             IA
```

## Schéma complémentaire — Contrôle du biais R

```text
             PRONOSTIC IA INITIAL
                Référence figée
                       │
         ┌─────────────┼──────────────┐
         │             │              │
         ▼             ▼              ▼
   Pronostic IA    Analyse IA    Pronostic IA
      initial      de contrôle       + PMU
                   à T−10
                  Sans écriture
         │             │              │
         └─────────────┼──────────────┘
                       ▼
              COMPARAISON APPARIÉE
               Arrivée officielle
                       │
                       ▼
              DISTINCTION DES EFFETS

          Évolution naturelle de notre IA
                         +
          Apport supplémentaire du PMU

               Évaluation uniquement
            Aucun apprentissage supplémentaire
```

---

---

# PROTECTION ABSOLUE DE NOTRE IA

**Rappel des éléments INTANGIBLES** — interdiction de modifier :

- les **19 critères** existants ;
- les **poids initiaux** et **appris** ;
- les **seuils IA** ;
- la **descente de gradient** ;
- le **TOP3 learning** ;
- l'**ELO** ;
- la **calibration** ;
- les **historiques d'apprentissage** ;
- les **mécanismes de normalisation** existants ;
- la **fiche de référence** du pronostic IA initial ;
- le **fonctionnement du critère R**.

**Le Pronostic IA + PMU constitue un mécanisme d'ajustement INDÉPENDANT.**
**Il ne doit JAMAIS devenir un mécanisme de modification ou d'apprentissage de notre IA initiale.**

*Les deux derniers ajouts — la normalisation et R — sont importants : ce sont les deux seuls endroits
où une formule d'ajustement pouvait mordre sur le moteur sans qu'on le voie.*

---

# ÉTAT DU PLAN

| Point | État |
|---|---|
| 1 — Pronostic IA initial | **Validé** |
| 2 — Pronostic IA + PMU | **Validé fonctionnellement**, situations particulières **arbitrées** |
| 3 — Justification des évolutions | **Validé fonctionnellement** |
| 4 — Apprentissage IA | **Validé** |
| 5 — Statistiques, historique et archivage | **Validé** |
| 6 — Étude mathématique | **Organisation et principes validés**, étude **à réaliser** |

---

# DÉCISIONS FONCTIONNELLES : ARRÊTÉES

Les décisions fonctionnelles sont **arrêtées**. Les détails techniques restant à spécifier seront
traités **dans les chantiers correspondants**, **sans rouvrir les décisions déjà validées**.

## Ce qui reste à spécifier — inventaire des points techniques ouverts

Ces points ne rouvrent **aucune** décision ; ils concernent le passage du plan au code.

| # | Point à spécifier | Où |
|---|---|---|
| 1 | Déclencheur T−10 par heure de départ (**calendrier**, distinct de la fraîcheur du cache) | §2.3 |
| 2 | Définition opérationnelle d'« évolution des entrées » | §2.3 |
| 3 | Migration additive : colonne de **type** dans `pronostics` | §4.1 |
| 4 | **Collision d'empreinte** dans le cas « aucun changement » (type dans l'empreinte) | §4.1 |
| 5 | Périmètre de `kTablesAPurgeExplicite` si nouvelle table | §5.2 |
| 6 | Vérification de la durée **réelle** du purgeur SQLite | §5.1 |
| 7 | Vérification du mode de renseignement de la colonne `archive` | §5.4 |
| 8 | Inclusion ou non de la base SQLite dans les **sauvegardes** | §5.8 |
| 9 | Commentaire **partiellement dérivé à l'affichage** | §3.5 |
| 10 | Résultat officiel = **entrée partagée**, deux consommations distinctes | §4.4 |
| 11 | Contrôle de `invaliderEtRecalculer` avant toute réutilisation | §6.2 |
| 12 | Cas d'aura où **ajustement propre** et **déplacement relatif** divergent de sens | §3.1 |
| 13 | Vérification du **corpus** disponible (3 questions de §6.11) | §6.11 |
| 14 | Coût **CPU** et risque de **contention** avec la passe existante | §5.8 |

---

**Fin du document de référence du chantier 56.**

Aucun code n'a été modifié pour produire ce document. Aucune étude mathématique n'est engagée.
Les chantiers **42** et **56** ne sont **pas** ouverts.
