# CHANTIER 56 — REGISTRE DES ARBITRAGES

**Créé le 5 décembre 2026 — révision R13.**

> **Statut de ce document.** Il est le **registre de référence unique** des
> décisions du chantier 56. Chaque entrée porte **son statut**
> `[DÉCIDÉ]` · `[PROPOSÉ]` · `[À ÉTUDIER]` · `[RÉFUTÉ]` · `[SUSPENDU]`.
> **Aucune entrée `[PROPOSÉ]` ou `[À ÉTUDIER]` ne peut être citée comme
> décidée.** Ce registre ne crée aucune décision : il **transcrit** celles
> déjà prises, et **nomme** celles qui ne le sont pas.

---

## §0 — Comment lire ce registre

### §0.1 — Les cinq statuts, et ce qu'ils interdisent

| Statut | Signification | Ce qu'il interdit |
|---|---|---|
| `[DÉCIDÉ]` | Arbitré explicitement par l'utilisateur. Applicable. | — |
| `[PROPOSÉ]` | Rédigé par un agent, **non arbitrÉ**. | D'être implémenté, cité comme acquis, ou compté comme décision |
| `[À ÉTUDIER]` | Identifié, aucune solution retenue. | D'être présenté comme une orientation |
| `[RÉFUTÉ]` | Examiné puis écarté, avec sa cause. | D'être réintroduit sans nouvelle décision |
| `[SUSPENDU]` | Validé mais non activable avant condition. | D'être activé |

### §0.2 — Traçabilité des sources

Ce registre **ne remplace pas** les documents d'origine ; il les **indexe**.
En cas de divergence entre ce registre et un document source, **le document
source prévaut** et la divergence doit être signalée comme une anomalie
documentaire — jamais résolue silencieusement en faveur du registre.

### §0.3 — Ce que ce registre ne contient pas

Aucune valeur numérique nouvelle, aucune décision métier non arbitrÉe, aucune
orientation de conception présentée comme acquise. Les poids, seuils, formules,
plafonds et règles PMU cités le sont **par référence** à leurs documents, jamais
réévalués ici.

---

## §1 — ARB-1 à ARB-16 : décisions antérieures au registre

> **Constat `[MESURÉ]` du 5 décembre 2026.** Les identifiants `ARB-1` à `ARB-16`
> n'apparaissent **dans aucun fichier** de `docs/*.md` (recherche
> `grep -rn "ARB-[1-9]\b" docs/*.md` : **zéro occurrence**). Ils ont été
> employés dans les échanges de travail, **pas dans les documents**.
>
> **Conséquence assumée :** ce registre **ne reconstitue pas** leur libellé. Une
> reconstitution de mémoire serait une invention documentaire. Ce qui est
> transcrit ci-dessous est **ce que les documents établissent positivement**,
> avec renvoi à la source. Les décisions antérieures qui ne figurent dans aucun
> document restent **hors de portée** de ce registre, et sont déclarées comme
> telles.

### §1.1 — Décisions S1, S2, S3 (arbitrages de schéma, É0)

`[DÉCIDÉ]` Source : `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §3.2.2.

| Id | Décision | Cause |
|---|---|---|
| **S1** | L'unicité du contenu porte sur `c56_contenu_parametres` (l'objet unique), **pas** sur `c56_parametre_fige` | La portée précédente bloquait deux courses distinctes aux paramètres identiques |
| **S2** | **Aucune clé étrangère** de `c56_*` vers `pronostics`. `empreinte_origine` est une **trace d'audit** | Une FK vers une table purgable soit casse, soit bloque la purge par `ON DELETE RESTRICT` |
| **S3** | `etat_ordre_arrivee` éclaté en `arrivee_groupes` + `arrivee_definitive` + `statut_course` | Cinq états distincts étaient confondus en une colonne |

### §1.2 — Décisions Q1 à Q6

`[DÉCIDÉ]` Source : `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`, colonne
« arbitrage » de §3.2.2.

- **Q5** `[DÉCIDÉ]` : `nombre_partants` est le **champ réellement analysé**, et
  `numeros_analyses` / `numeros_actualises` portent l'**identité réelle** des
  chevaux analysés. Le champ peut **évoluer** (`c56_actualisation.champ_evolue`).
- **Q1 à Q4, Q6** `[NON RECONSTITUÉS]` : ces identifiants sont cités par les
  documents sans que leur libellé complet y figure. **Non transcrits ici**, pour
  ne pas fabriquer un arbitrage.

### §1.3 — Politiques de conservation

`[DÉCIDÉ]` Source : `PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` §5.1.

| Donnée | Durée | Statut |
|---|---|---|
| Pronostic final **avec** résultat officiel | **Illimitée** | `[DÉCIDÉ]` |
| Pronostic final **sans** résultat officiel | **90 jours**, seulement si l'absence de résultat est **fiable** | `[DÉCIDÉ]` |
| Conservation en cas d'**incertitude** | **Conservation** | `[DÉCIDÉ]` |
| Versions **intermédiaires complètes** | **Journée de la course** | `[DÉCIDÉ]` |
| Historique **résumé des transitions** | **90 jours** | `[DÉCIDÉ]` |
| Statistiques comparatives | **Recalculées à la demande**, non stockées | `[DÉCIDÉ]` |

`[DÉCIDÉ]` §5.2 : la **journée de référence est la date officielle de la
course**, pas la date système ; l'événement déclencheur est le **résultat
officiel** ou le **changement de journée** ; dans les deux cas, vérifier
**avant** que le dernier pronostic pertinent et les transitions utiles sont
conservés.

### §1.4 — Protections absolues de l'IA

`[DÉCIDÉ]` Source : consignes successives, récapitulées en
`FEUILLE_DE_ROUTE_GENERALE.md` §28.5 et `CONTEXTE_REPRISE` §20.5.

Ne jamais modifier : les **19 critères IA**, les **formules**, les **poids**
(Σ = 1.26), les **seuils**, la **descente de gradient**, l'**apprentissage**,
le **TOP3 learning**, l'**ELO**, la **calibration**, la **normalisation**, le
**plafond actif de 600 pronostics**, les **règles PMU**, les **calculs de
gains**, les **règles B1-T12**, **Conseil IA**, `estExploitable`.

`[DÉCIDÉ]` `kPurgeE1CActivee = false` — **aucune activation de purge réelle**.

### §1.5 — R-A1 à R-A4 : rectifications

> **Constat `[MESURÉ]`.** `grep -rn "R-A[1-4]" docs/*.md` ne renvoie **aucune
> occurrence** dans les documents de décision. Les seules occurrences trouvées
> sont des **identifiants de tests** (`C-RA-1`, `NR-A1-1`, `NR-A3-2`), sans
> rapport avec les rectifications R-A.

`[NON RECONSTITUÉS]` Les rectifications `R-A1` à `R-A4` sont mentionnées dans
les échanges de travail mais **ne figurent dans aucun document**. Elles sont
donc **déclarées manquantes**, et non reconstituées.

**Anomalie documentaire A-1** `[OUVERTE]` : `ARB-1..ARB-16` et `R-A1..R-A4` ne
sont documentés nulle part. Leur contenu exact ne peut être cité sans risque
d'invention. **Décision demandée à l'utilisateur** si ces libellés doivent être
restitués.

---

## §2 — ARB-17 à ARB-23 : arbitrages à inscrire (R13)

Ces sept arbitrages ont été **explicitement arbitrÉs** lors des échanges qui
ont suivi É1-C. Ils étaient **absents des documents** — c'est l'objet de cette
section. Chacun est transcrit ici **avec son périmètre exact** et son statut
d'**application**.

### ARB-17 — `acquis_le` dans l'unicité de `c56_reference_externe`

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** (relève d'É4-C).

**Décision.** La contrainte d'unicité de `c56_reference_externe` est
`UNIQUE (id_pronostic_initial, auteur, classement)` — **sans** `acquis_le`.

**Cause.** `acquis_le` est une **preuve temporelle**, pas une **identité**. Une
même référence externe, réacquise à un autre instant, n'est pas une seconde
référence : c'est **la même**, dont la preuve temporelle a été rafraîchie.
Inclure `acquis_le` dans l'unicité autoriserait un nombre illimité de doublons
d'une même référence, ce qui **détruirait la valeur d'audit** de la table.

**Conséquence vérifiable.** Deux insertions successives de la même référence à
des instants différents doivent **échouer** sur la seconde (violation
d'unicité), et non créer une seconde ligne.

**Ce que cette décision n'autorise pas.** Elle n'autorise **aucun** `UPDATE`
silencieux de `acquis_le` : la politique d'ajout seul (§3.1 du plan technique)
reste applicable. La résolution d'un conflit de réacquisition est
`[À ÉTUDIER]` — elle n'est **pas** tranchée par ARB-17.

### ARB-18 — Réinitialisation ciblée des curseurs de purge

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** (relève d'É4-B3).

**Décision.** Lors d'une restauration qui **remplace** les données de
`pronostics`, les deux curseurs `e1c_purge_curseur` et
`e1b_rapprochement_curseur` sont **remis à leur état initial**.

**Cause.** Ces curseurs désignent une **position de reprise dans un balayage de
la table `pronostics`**. Après remplacement intégral du contenu, cette position
ne désigne **plus rien de valide**. La conserver ferait reprendre le balayage
au milieu d'un ensemble qui n'existe plus — le curseur **survivrait à ce qu'il
décrit**, ce qui est exactement le défaut à éviter.

**Portée limitée.** Sont réinitialisés **uniquement** ces deux curseurs. Le
**registre cumulé des suppressions** (`e1c_purge_supprimes_fenetre`) et le
**marqueur de dernière suppression** (`e1c_purge_derniere_suppression`) ne
sont **pas** remis à zéro : ils sont des **preuves**, non des positions.

**Ce que cette décision interdit.** Elle interdit de **restituer
artificiellement un quota de suppressions**. Un registre remis à zéro
rendrait au purgeur un quota déjà consommé — ce serait une **falsification de
la comptabilité** des suppressions.

### ARB-19 — Réordonnancement ciblé de `main.dart`

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** (relève d'É4-B4).

**Décision.** Une modification **strictement ciblée** de l'ordre
d'initialisation dans `main.dart` est **autorisée** si — et seulement si — elle
est nécessaire pour corriger un défaut **démontré**.

**Conditions cumulatives, toutes obligatoires.**

1. Ne modifier **aucune autre fonctionnalité** du démarrage.
2. Respecter les **dépendances d'initialisation** existantes.
3. Ne modifier **aucun mécanisme d'apprentissage**.
4. **Démontrer la non-régression** de l'ensemble du démarrage.
5. **Maintenir les protections de purge** (`kPurgeE1CActivee = false`).

**Ce que cette décision n'autorise pas.** Elle **ne s'étend pas** aux
mécanismes internes de l'IA, de l'ELO ou des services financiers. Si une
modification interne y devient indispensable, **arrêt et présentation du
périmètre** avant réalisation.

### ARB-20 — Réintégration des règles de conservation §5.1/§5.2/§5.3

`[DÉCIDÉ]` (règles) · `[PARTIELLEMENT APPLIQUÉ]`

**Décision.** Les règles de conservation du §1.3 ci-dessus (illimitée avec
résultat, 90 jours sans résultat, journée de la course pour les versions
intermédiaires, 90 jours pour l'historique résumé) sont **opposables** et
doivent être **reprises dans le plan fonctionnel** aux §5.1, §5.2 et §5.3.

`[MESURÉ]` Ces trois sections **existent** dans
`PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` (lignes 663-740) et portent
bien ces règles. **La réintégration est donc faite pour le fond.** Ce qui reste
dû : la mention explicite qu'elles sont **opposables** et non de simples
orientations — voir `[À FAIRE]` en fin de registre.

### ARB-21 — Aucune table `ere_reset`

`[DÉCIDÉ]` · **État d'application : `[RESPECTÉ]`**

**Décision.** Il n'existe **aucune** table `ere_reset`, et il ne doit pas en
être créé.

**Cause.** Une table dédiée au marquage d'une réinitialisation serait un
**mécanisme de réinitialisation destructrice** utilisé comme **verrou
d'écriture**. C'est explicitement interdit : les protections doivent être
**non destructives**.

**Conséquence vérifiable.** `grep -rn "ere_reset" lib/` doit renvoyer 0.

### ARB-22 — `version_contenu` : versionnement explicite des contenus

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** (relève d'É4-C).

**Décision.** Tout contenu sérialisé stocké en `c56_*` porte un **numéro de
version explicite**. Un lecteur confronté à une version qu'il ne connaît pas
**refuse** la ligne au lieu de l'interpréter.

**Cause.** Le principe 5 du §3.1 du plan technique pose le versionnement
explicite. Sans version, un contenu d'un format futur serait lu avec les
règles d'un format antérieur — panne silencieuse et **non détectable**.

**Point d'application précis.** La colonne `c56_pronostic_initial.version_schema`
existe déjà et porte la version du **schéma**. ARB-22 porte sur la version du
**contenu sérialisé**, qui est une notion **distincte**.

**Ce que cette décision n'autorise pas.** Elle n'autorise **aucune**
transformation rétroactive des contenus historiques : un contenu ancien reste
**écrit tel qu'il a été produit**, et c'est le **lecteur** qui s'adapte.

### ARB-23 — `empreinte_origine` : trace, jamais jointure

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** (relève d'É4-C).

**Décision.** `c56_reference_externe.empreinte_origine` est une **trace
d'audit**. Elle **n'est jamais** utilisée dans une jointure, jamais déclarée en
clé étrangère, jamais utilisée comme critère d'intégrité référentielle.

**Cause.** C'est la conséquence directe de **S2**. `empreinte_origine` désigne
une ligne de `pronostics`, table **purgable**. Une jointure rendrait la purge
impossible ou casserait la référence ; les deux sont exclus.

**Preuve exigée à É4-C.** L'absence de FK **ne suffit pas** : il faut montrer
qu'**aucune** requête ne joint sur cette colonne. La vérification est une
recherche exhaustive dans le code, pas une relecture d'intention.

**Ce que cette décision n'autorise pas.** Elle n'autorise pas à **supprimer**
la colonne : la trace reste écrite. Elle interdit seulement de la traiter comme
une relation.

---

## §3 — Décisions relatives à la restauration (É4)

### §3.1 — Contrat tout-ou-rien

`[DÉCIDÉ]` `[APPLIQUÉ]` — É4-B1, commit `8e56d91`.

Soit l'état de l'instantané est **intégralement rétabli**, soit la base reste
**exactement** dans son état antérieur. `PRAGMA foreign_key_check` s'exécute
**à l'intérieur** de la transaction (correction validée, commit
`864244c`). Un refus pour cycle, dépendance incompatible ou violation doit
laisser **zéro écriture**.

### §3.2 — Ordre d'insertion et de suppression

`[DÉCIDÉ]` — É4-B2 (§4 de la consigne du LOT 1).

- **Insertion** : parents avant enfants.
- **Suppression** : enfants avant parents.
- **Source de vérité unique** : le graphe réel des dépendances SQLite
  (`PRAGMA foreign_key_list`), pour **les deux** ordres.
- **Déterminisme** exigé ; **détection des cycles** ; **détection des
  dépendances incompatibles**.

`[DÉCIDÉ]` Une table conservée doit rester **réellement intacte**. Un
`foreign_key_check` vide **ne suffit pas** à le démontrer (mesuré : `CASCADE`
détruit et `SET NULL` altère en laissant le contrôle vide).

`[DÉCIDÉ]` **En l'absence de stratégie sûre de restauration partielle, refuser
l'opération incompatible avant toute modification.** Pas de moteur de fusion
général ; pas de désactivation des contraintes SQLite.

### §3.3 — Métadonnées et restauration entre versions

`[DÉCIDÉ]` — É4-B3 (§5 de la consigne du LOT 1).

- Ne **pas exclure aveuglément** toute la table `meta`.
- **Préserver** : registre cumulé des suppressions, marqueur de dernière
  suppression, protections temporelles É1-C, protections contre la corruption,
  marqueurs de reprise d'une restauration interrompue.
- **Réinitialiser de manière ciblée** les curseurs rendus obsolètes (ARB-18).
- **Ne jamais restituer artificiellement un quota de suppressions.**
- Restauration entre versions : vérifier le **schéma réel** et
  `PRAGMA user_version` ; **refuser les versions trop récentes avant toute
  écriture** ; migrer **uniquement une copie temporaire** de l'instantané
  ancien ; **ne jamais modifier la sauvegarde originale**.
- **Ne fabriquer aucun** pronostic initial ni paramètre figé rétroactif ; **ne
  mélanger aucun état historique incompatible**.
- **Refuser par défaut** une restauration ancienne qui entraînerait la perte de
  données `c56_*` locales.

### §3.4 — Sauvegarde préalable : ce qui ne suffit pas

`[DÉCIDÉ]` Toute restauration **intégrale volontaire** remplaçant des données
existantes exige :

1. une **confirmation explicite** de l'utilisateur ;
2. une **sauvegarde préalable intégrale, cohérente, vérifiée et durablement
   récupérable**.

`[DÉCIDÉ]` **Un instantané temporaire supprimé après usage ne constitue pas
cette protection.** C'est un point de définition, pas une préférence.

### §3.5 — Multi-supports

`[DÉCIDÉ]` — É4-B4 (§6 de la consigne du LOT 1).

- La restauration est protégée contre les **écritures concurrentes
  incompatibles**.
- Deux restaurations simultanées **ne peuvent pas** modifier indépendamment le
  même état global.
- **Le contrôle par instance ne constitue pas une garantie globale**
  (`_chaineTransactions` est un champ d'instance — mesuré).
- Empêcher le fonctionnement normal de l'application sur un **état
  partiellement restauré**.
- La **reprise** d'une restauration interrompue intervient **avant** l'usage
  normal des données restaurées par les services consommateurs.
- **Ne jamais utiliser une méthode de réinitialisation destructrice comme
  verrou d'écriture.**
- **Ne pas prétendre** obtenir une transaction instantanée entre supports
  indépendants : la cohérence globale s'obtient par **protection des
  opérations, sauvegarde préalable, rollback et reprise fiable**.
- `[DÉCIDÉ]` **Ne pas prétendre qu'un nouveau callback protège rétroactivement
  les anciennes APK déjà distribuées.**

### §3.6 — Refus non destructif au downgrade

`[DÉCIDÉ]` Une ouverture incompatible (base plus récente que le code) doit être
**refusée sans destruction**. `[À ÉTUDIER]` Le **mécanisme** exact de ce refus
n'est pas tranché.

---

## §4 — Décisions relatives à la migration additive v4 → v5 (É4-C)

`[DÉCIDÉ]` Les **huit tables** : `c56_pronostic_initial`, `c56_score_brut`,
`c56_score_normalise`, `c56_contenu_parametres`, `c56_parametre_fige`,
`c56_actualisation`, `c56_verrou`, `c56_reference_externe`.

`[DÉCIDÉ]`
- `cle_identite TEXT NOT NULL UNIQUE`.
- Suppression de l'index redondant.
- Unicité des paramètres figés **par transitivité**.
- **Mutualisation** des contenus réellement identiques.
- **Versionnement explicite** des contenus sérialisés (ARB-22).
- Conservation des **preuves temporelles** utiles.
- **Absence de remplacement** du pronostic initial.
- **Absence de FK** vers les anciennes tables (S2, ARB-23).
- Conservation des **18 anciennes tables**.
- **Aucune transformation rétroactive** des données historiques.

`[DÉCIDÉ]` **Ne pas déclarer permanentes des tables dont la conservation est
conditionnelle.**

`[DÉCIDÉ]` **Aucun développement des futurs producteurs ni des mécanismes de
purge `c56_*` pendant ce lot.**

---

## §5 — Nouvelle méthode de travail en quatre lots (R13)

`[DÉCIDÉ]` — consigne du LOT 1, §1.

| Lot | Contenu | Statut |
|---|---|---|
| **LOT 1** | **É4 complète** — sécurisation SQLite : B2, B3, B4, C, D | `[EN COURS]` |
| **LOT 2** | É2 + É3 + É5 + É6 — pronostic IA + PMU, mesures comparatives | `[NON ENGAGÉ]` |
| **LOT 3** | É7 + É8 + É9 — historisation, conservation, affichage, intégration | `[NON ENGAGÉ]` |
| **LOT 4** | É10 + É11 + É12 — validation finale, performances, stockage | `[NON ENGAGÉ]` |

**Règles de la méthode.** Les étapes existantes deviennent des **points de
contrôle internes**. Un **rapport complet à la fin de chaque grand lot**, et
non une succession de rapports intermédiaires. **Commits locaux distincts**
conservés à l'intérieur d'un lot, pour identifier l'origine d'une régression.
**Aucun nouveau sous-chantier administratif.** Arrêt obligatoire à la clôture
complète d'É4, avant tout engagement du LOT 2.

**Ce que cette méthode ne modifie pas.** Aucune décision fonctionnelle ou
technique antérieure. Toutes les protections absolues (§1.4) restent en
vigueur, sans exception et sans dérogation liée à la cadence.

---

## §6 — Points encore ouverts — à ne pas lire comme décidés

| Id | Objet | Statut |
|---|---|---|
| **A-1** | `ARB-1..ARB-16` et `R-A1..R-A4` absents de tout document | `[ANOMALIE OUVERTE]` |
| **A-2** | Contradiction 84 vs 85 index | `[À MESURER]` — mesure brute exigée à É4-C |
| **A-3** | Résolution de conflit de réacquisition de `acquis_le` | `[À ÉTUDIER]` |
| **A-4** | Mécanisme exact du refus non destructif au downgrade | `[À ÉTUDIER]` |
| **A-5** | Stratégie de préservation des tables conservées sous `CASCADE`/`SET NULL` | `[EN COURS — É4-B2]` |
| **A-6** | Coût de `PRAGMA foreign_key_list` par table conservée | `[NON MESURÉ]` |
| **A-7** | Sauvegarde récupérable avant restauration intégrale (É4-B3) | `[EN COURS]` |
| **A-8** | Détection multi-instances du dépôt (É4-B4) | `[EN COURS]` |

---

## §7 — Ce que ce registre ne démontre pas

`[DÉCLARÉ]` Ce document est une **transcription**. Il ne prouve **pas** que les
décisions qu'il rapporte ont été correctement implémentées : cette preuve
appartient aux tests et aux rapports de lot. Il ne prouve pas non plus
l'exhaustivité : les décisions antérieures absentes des documents (§1.5,
anomalie **A-1**) ne peuvent pas être vérifiées par un agent.

**Fin du registre — révision R13.**
