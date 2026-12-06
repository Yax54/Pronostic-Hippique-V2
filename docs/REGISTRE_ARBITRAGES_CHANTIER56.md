# CHANTIER 56 — REGISTRE DES ARBITRAGES

**Créé le 5 décembre 2026 — révision R15.**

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

> **Constat `[MESURÉ]` du 5 décembre 2026, confirmé en R14.** Les identifiants
> `ARB-1` à `ARB-16` n'apparaissent **dans aucun fichier** de `docs/*.md`
> (recherche `grep -rn "ARB-[1-9]\b" docs/*.md` : **zéro occurrence**). Ils ont
> été employés dans les échanges de travail, **pas dans les documents**. La
> recherche a été étendue à `lib/`, `test/`, `tool/` et à **tout l'historique
> Git** (`git log --all -S"ARB-1" -- docs/`) : seule occurrence, le commit
> `76e11f3` qui a créé ce présent registre.
>
> **Arbitrage de l'utilisateur `[DÉCIDÉ]` — révision R14.** L'obligation de
> retrouver ces libellés est **levée**. Leur contenu **ne doit pas être
> inventé**, et il est **interdit** de les faire correspondre artificiellement
> aux décisions vérifiables (`Q1`-`Q5`, `S1`-`S4`, `§2`-`§12`), qui sont
> **transcrites séparément** et gardent leur identité propre.
>
> **Conséquence assumée :** ce registre **ne reconstitue pas** leur libellé. Ce
> qui est transcrit ci-dessous est **ce que les documents établissent
> positivement**, avec renvoi à la source. **Cette absence documentaire n'est
> pas l'absence des décisions** : celles-ci existent dans le plan technique, le
> plan fonctionnel, la feuille de route, le contexte de reprise, les documents
> d'étude et les consignes du LOT 1 — et **restent applicables**.

### §1.1 — Décisions S1, S2, S3, S4 (arbitrages de schéma, É0)

`[DÉCIDÉ]` Source : `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §3.2.2
(S1, S2, S3) et §3.5 (S4).

| Id | Décision | Cause |
|---|---|---|
| **S1** | L'unicité du contenu porte sur `c56_contenu_parametres` (l'objet unique), **pas** sur `c56_parametre_fige` | La portée précédente bloquait deux courses distinctes aux paramètres identiques |
| **S2** | **Aucune clé étrangère** de `c56_*` vers `pronostics`. `empreinte_origine` est une **trace d'audit** | Une FK vers une table purgable soit casse, soit bloque la purge par `ON DELETE RESTRICT` |
| **S3** | `etat_ordre_arrivee` éclaté en `arrivee_groupes` + `arrivee_definitive` + `statut_course` | Cinq états distincts étaient confondus en une colonne |
| **S4** | **Migration groupée 4 → 5** — une **seule** montée de version, exécutée **avant É2** (ordre V-A), et non une migration par étape | `[RETENU]` Éviter une succession de migrations partielles dont l'état intermédiaire n'est pas testable ; le schéma est **présenté avant** migration (Q3) |

### §1.2 — Décisions Q1 à Q5 (arbitrages du chantier)

> **RECTIFICATION `[MESURÉ]` — révision R14.** Une version antérieure de ce
> registre affirmait « **Q1 à Q4** `[NON RECONSTITUÉS]` ». **Cette affirmation
> était fausse.** Les décisions `Q1` à `Q5` sont intégralement rédigées dans la
> `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md`, **PARTIE I** (« Les cinq
> arbitrages, intégrés », lignes 112 à 296), et résumées dans le tableau §0.2
> du même document (lignes 91 à 106). Elles sont donc transcrites ci-dessous.
>
> `Q6` en revanche **n'existe pas** : `grep -rn "Q6" docs/*.md` renvoie
> **zéro occurrence**. Son existence ne doit plus être présumée.

| Id | Décision, en substance | Source |
|---|---|---|
| **Q1** | **Méthode sœur** en 8 conditions obligatoires, **réutilisant fidèlement les calculs existants**. `[MESURÉ]` `_calculerScoreBrutEtCriteres` (`ia_pronostic_engine.dart:249-251`) accepte déjà `poids` / `poidsEffectifs`, et les 3 producteurs passent déjà `poids: poidsGlobaux`. `[DÉRIVÉ]` **Il n'y a donc pas deux moteurs** : un seul moteur, appelé deux fois avec deux jeux de paramètres — « aucune duplication de formule », « aucun second moteur susceptible de diverger ». | `PLAN_TECHNIQUE` §1.1, l. 114-154 |
| **Q2** | **Instantanés en SQLite**, `ia_poids_v3` **intact**. `[DÉCIDÉ]` On **ne versionne pas** `ia_poids_v3` : les paramètres de référence sont **archivés à côté**, dans les tables `c56_*`. L'archive ne modifie ni ne remplace la source de poids existante. | `PLAN_TECHNIQUE` §1.2, l. 155-194 |
| **Q3** | **Persistance dédiée** : le schéma est **présenté avant toute migration**. 11 objets exigés, tous couverts (§3.4). Point 6 : `c56_reference_externe` ne **recopie pas** la donnée — il porte **clé + course + décisions**. Point 9 : **9-A préféré** à 9-B, mais **9-A dépend d'É1** — c'est une question ouverte, pas un choix arbitraire. | `PLAN_TECHNIQUE` §1.3, l. 195-237 |
| **Q4** | **Purge** : on applique la **règle existante**, on **n'en propose pas d'autre**. `[MESURÉ]` `politiques_conservation.dart:178-186` (permanent) et `:165-176` (90 jours) ; `kTablesAPurgeExplicite = ['pronostics']` (`schema_sqlite.dart:450`). `[DÉRIVÉ]` **« La règle est donc déjà correcte. Ce qui est défaillant, c'est son alimentation. »** | `PLAN_TECHNIQUE` §1.4, l. 238-262 |
| **Q5** | **Liste réelle des chevaux analysés** : `nombre_partants` est le champ réellement analysé ; `numeros_analyses` / `numeros_actualises` portent l'**identité réelle**. Le champ peut **évoluer** (`c56_actualisation.champ_evolue`). `[MESURÉ]` La source réelle est `ZtCourse.partants`, **pas** `participations` (table vide, §2.10). | `PLAN_TECHNIQUE` §1.5, l. 263-296 |

### §1.2 bis — Décisions §2 à §12 du tableau de prise en compte

`[DÉCIDÉ]` Source : `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §0.2, l. 91-106.
Ces lignes **portent des décisions de l'utilisateur** au même titre que Q1-Q5 ;
elles sont transcrites ici pour qu'aucune ne soit perdue.

| Id | Décision | Intégration |
|---|---|---|
| **§2** | Correction `heureDepart − acquisLe` | §0.1 + §2.3 |
| **§3** | Correction M1 / M2 / M3, **retrait du terme d'interaction** | §0.1 + §2.4 |
| **§4** | « Transverse » = **toute l'application**, pas cinq écrans | §2.5 + É9 |
| **§5** | **Distinguer** « identique » de « apporté » | §4 |
| **§6** | DATAHIPPIQUE : **chemin complet à vérifier** | §2.6 + É3 |
| **§7** | Auras : **tests de comportement réel** | É8 |
| **§8** | É5 couvre **tous** les états adaptatifs | §2.7 + É5 |
| **§9** | É11 : **mesures réelles**, **téléphone cible** | É11 |
| **§10** | Niveau 2 en **4 étapes distinctes** | É12 |
| **§11** | Plan mis à jour, **13 étapes conservées** | Partie V |
| **§12** | **Point d'arrêt** | Partie VI |

> **Réserve portée par la source elle-même `[MESURÉ]`.** Le §6 est libellé
> « chemin complet **à vérifier** » : la décision porte sur l'exigence de
> vérification, **pas** sur un chemin déjà validé. De même, le constat
> `M1 = M3 = 0` de la version 1 du plan a été **reconnu faux** par le §3 :
> l'affirmation ne doit pas être reprise.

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

`[HORS DE PORTÉE DOCUMENTAIRE]` Les rectifications `R-A1` à `R-A4` ont été
employées dans les échanges de travail mais **ne figurent dans aucun document**
du dépôt ni dans son historique Git. Leur contenu **n'est pas reconstitué ici** :
une reconstitution de mémoire serait une invention documentaire.

**Cette absence est une lacune de traçabilité, pas une absence de décision.**
Les décisions fonctionnelles et techniques correspondantes existent dans les
autres sources (plan technique, plan fonctionnel, feuille de route, contexte de
reprise, documents d'étude) et **restent pleinement applicables**.

**Ce qu'il faudrait pour les inscrire**, si leur restitution est souhaitée plus
tard — trois éléments suffisent, aucun n'est déductible du dépôt :

1. **Le libellé** de chaque rectification `R-A1` à `R-A4`.
2. **L'énoncé d'origine visé** par chacune (quelle formulation antérieure elle
   corrige).
3. **Son statut** au moment de l'échange (appliquée, en attente, abandonnée).

**Anomalie documentaire A-1** `[CLOSE PAR ARBITRAGE — révision R14]` :
`ARB-1..ARB-16` et `R-A1..R-A4` ne sont documentés nulle part.
`[DÉCIDÉ]` L'obligation de les retrouver est **explicitement levée** ; il est
**interdit** de les inventorier de mémoire et **interdit** de les faire
correspondre artificiellement aux décisions `Q1`-`Q5`, `S1`-`S4` ou `§2`-`§12`,
qui gardent leur identité propre. Les arbitrages **ARB-17 à ARB-23** (§2) et
**toutes les exigences de la consigne du LOT 1** restent applicables. Cette
lacune **n'est plus un motif d'arrêt** du LOT 1.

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
| **A-1** | `ARB-1..ARB-16` et `R-A1..R-A4` absents de tout document | `[CLOSE PAR ARBITRAGE R14]` — obligation de recherche levée, contenu non inventé, non assimilé à `Q1`-`Q5`/`S1`-`S4`/`§2`-`§12` |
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
anomalie **A-1**, **close par arbitrage en R14**) ne peuvent pas être vérifiées
par un agent. **Cette lacune de traçabilité ne remet pas en cause l'existence
des décisions** consignées dans les autres sources, qui restent applicables.

## §8 — ARB-24 à ARB-27 et clarification du contrat ELO (R15)

Cette section transcrit les arbitrages **explicitement rendus** par
l'utilisateur après É4-B3. Elle est **postérieure** à R14 et **ne réécrit
aucune** entrée antérieure.

### §8.0 — Clarification du contrat ELO : `elo_bascule_v1` est une ENTRÉE DE DÉCISION

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** (É4-B3, commit `53d04b2`).

**Ce que le marqueur est — mesuré, non supposé.** `elo_bascule_v1` n'est **pas**
une simple trace documentaire. Il est lu par `BasculeElo.lireMarqueur`
(`_migration/bascule_elo.dart` l.167-178) puis consommé par
`BasculeElo.determinerEtat()` (l.205-256), qui **choisit la source ELO** :

| Condition (ordre réel d'évaluation) | État retourné | Migration déclenchée |
|---|---|---|
| marqueur lisible **et** `etat == 'restauration'` | `restauration` | **non** (l.343-352, `identiques: true`) |
| marqueur lisible **et** `etat == 'migration_necessaire'` | `nbPrefs > 0` → `repliqueEnRetard`, sinon `migrationDejaFaite` | seulement `repliqueEnRetard` |
| marqueur lisible, tout autre `etat` | `nbSqlite == 0` → `baseLegitimementVide`, sinon `migrationDejaFaite` | non |
| **aucun** marqueur | `nbPrefs == 0` → `premiereInstallation`, sinon `migrationNecessaire` | **oui** |

`[MESURÉ]` Le marqueur participe donc bien à la **sélection de la source ELO**
et aux **décisions de migration** ; il n'est pas décoratif. Le producteur
principal est `EloService` (`services/elo_service.dart` l.2457), qui le pose
**durablement** pour éviter qu'un démarrage ultérieur ne rejoue une migration
déjà faite (rationale l.2450-2454), et le repose avec
`'motif': 'replique_en_retard'` lorsqu'une réplication tardive est détectée
(l.2983-2992, l.3030-3033).

`[MESURÉ]` `lireMarqueur` traite un marqueur **présent mais illisible** comme
**absent** (`return null` sur échec de décodage JSON, l.167-178). Cette règle
est **native** : elle n'est ni une incohérence, ni une erreur à réparer.

`[MESURÉ]` `nb_lignes`, inscrit dans le marqueur, est une **trace historique**
— `determinerEtat()` ne le lit **jamais**. Il ne peut donc pas fonder une
obligation d'égalité permanente.

#### §8.0.1 — Invariants RÉFUTÉS — interdiction de les réintroduire

`[RÉFUTÉ]` **« ratings présents + marqueur absent = incohérence ».** Faux :
`upsertElo` écrit des ratings **sans** passer par `BasculeElo`. L'état
« ratings présents sans marqueur » est un **état natif légitime**. Cette règle
inventée avait **bloqué un retour arrière technique** ; elle est retirée.

`[RÉFUTÉ]` **« ratings absents + marqueur présent = incohérence ».** Faux : la
base **légitimement vide** est un état explicitement prévu
(`EtatBasculeElo.baseLegitimementVide`).

`[RÉFUTÉ]` **« `nb_lignes` enregistré = contrainte d'égalité permanente »**.
Faux : le contenu peut évoluer après la pose du marqueur ; `nb_lignes` est une
**trace**, pas un compteur vivant. Un écart est **signalé**, jamais traité
comme un refus.

`[DÉCIDÉ]` **Aucun nouvel invariant ne peut être déduit d'une observation
partielle.** La cohérence se juge sur le **contrat réel** : état SQLite, état
SharedPreferences, marqueur réel, source de référence, contexte de l'opération,
comportement réel au démarrage suivant, réplication tardive éventuelle.

### §8.1 — ARB-24 — Cohérence du marqueur ELO à la restauration

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** (É4-B3, commit `53d04b2`).

**Décision.** La cohérence ELO d'une restauration se juge **sur l'instantané
restauré**, jamais sur la base locale d'avant remplacement. La politique est
`_politiqueElo(source)` (`_adapters/depot_sqlite.dart`), qui mesure
`marqueur`, `ratings` et l'éventuelle **illisibilité** du marqueur **sur la
source**, avant toute écriture.

| Cas | Situation mesurée | Décision |
|---|---|---|
| **A** | cohérence **démontrée** (marqueur absent = état natif ; marqueur présent et cohérent) | **autoriser**, valeur restituée **telle quelle** |
| **B** | cohérence **rétablissable avec certitude** | traitement ciblé des métadonnées |
| **C** | cohérence **indémontrable** | refus **non destructif** — arbitrage explicite de l'utilisateur |

`[DÉCIDÉ]` **Interdits absolus**, sans exception : inventer une valeur de
marqueur ; déclencher une conversion sans preuve ; **répéter** une conversion
déjà faite ; **omettre** une conversion nécessaire ; modifier arbitrairement
les gains ELO ; autoriser un fonctionnement normal sur des données dont la
cohérence n'est pas démontrable.

`[MESURÉ]` **Le Cas C est structurellement impossible dans l'implémentation** :
`_politiqueElo` ne retourne jamais `'C'`, et un `assert(classeElo == 'A')`
interdit toute régression. Toute absence de marqueur est classée **A** (état
natif), avec **signalement** explicite dans `metaReevaluees` lorsqu'un écart
`nb_lignes`/ratings est constaté.

### §8.2 — ARB-25 — Autorisation de la montée de version de schéma v4 → v5

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** — relève d'É4-C, dont
l'engagement est **suspendu** jusqu'à démonstration de stabilité du contrat de
restauration et du retour arrière.

**Décision.** La modification de `const int kVersionSchema = 4;` en `= 5;`
(`_adapters/schema_sqlite.dart` l.32) est **explicitement autorisée dans le
cadre d'É4-C**, et **seulement** dans ce cadre.

**Conditions cumulatives.**
- Migration **additive** et **transactionnelle**.
- **8 tables** `c56_*` créées ; les **18 anciennes tables conservées**.
- **Aucune perte de données** ; **aucune fabrication rétroactive**.
- DDL **validé** avant écriture ; ARB-17, ARB-22, ARB-23 respectés.
- **Versionnement du contenu** ; contraintes d'**unicité** ; contrôles
  d'**intégrité** ; **clés étrangères actives**.
- **Refus non destructif** du downgrade.
- Une création **v5 neuve** doit être **équivalente** à une migration v4→v5.
- Tests exécutés sur le **schéma v4 réel** ; restauration **inter-versions**
  couverte ; données `c56_*` existantes **protégées** ; sauvegardes originales
  préservées **octet pour octet**.

`[DÉCIDÉ]` **Ne pas activer** les producteurs, consommateurs ni purges `c56_*`
— ils appartiennent aux lots suivants.

### §8.3 — ARB-26 — Diagnostic des incohérences : origine tri-partite

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — corrigé au commit
`cc8e108`. Le diagnostic est publié sur **tous** les chemins (bloc `finally`),
un résultat **vide mais mesuré** n'est plus confondu avec une **non-mesure**
(`kDiagnosticNonMesure`, `diagnosticNonMesure(motif)`, trois drapeaux
`mesureLocaleAvantEffectuee` / `mesureInstantaneEffectuee` /
`controleApresRemplacementExecute`, et `diagnosticClasse`), et les garanties
sont éprouvées par `test/data/connaissances/e4_b4_s65_compatibilite_structurelle_test.dart`
(groupe D1 : les **deux mesures FK ont eu lieu**, les **deux catégories de
classification ne sont pas mesurées**) ainsi que par
`e4_b4_arb39_chemin_legacy_test.dart` (E1/E2). ⚠️ Le statut antérieur
`[PARTIELLEMENT APPLIQUÉ]` était **obsolète** : il est corrigé ici, sans
modifier la décision elle-même.

**Décision.** Le diagnostic d'incohérence doit couvrir **tous** les chemins
d'exécution et distinguer quatre origines :
**locale préexistante** · **présente dans l'instantané** · **introduite pendant
l'opération** · **origine indéterminée**.

**Interdits.**
- `[DÉCIDÉ]` **Ne pas déduire l'origine de l'égalité des tuples** retournés par
  `PRAGMA foreign_key_check` : un `rowid` peut être **réutilisé** après
  remplacement.
- **Aucune réparation automatique.**
- **Aucune désactivation des clés étrangères.**
- **Aucune complexité disproportionnée** pour attribuer artificiellement une
  origine certaine.

`[DÉCIDÉ]` **La sécurité de la restauration prime sur la précision du
diagnostic.**

`[DÉCIDÉ]` Mesures **avant** toute écriture destructive : intégrité de
l'instantané contrôlée **avant** ; contrôle final **à l'intérieur** de la
transaction ; refus ou annulation **selon le stade** d'exécution.

### §8.4 — ARB-27 — Restauration volontaire ≠ retour arrière technique

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** — la distinction n'est
aujourd'hui qu'une **étiquette de diagnostic** (`nature_operation`,
`rollbackTechnique`), **pas** deux politiques. C'est un **écart déclaré**, non
un acquis.

**Décision.** Les deux chemins partagent le **même mécanisme SQLite**
(`DepotSqlite.restaurerDepuisInstantane`) mais **pas la même politique
métier**. Ils ne peuvent donc pas être traités par une règle unique.

#### A — Restauration **volontaire** (`_sauvegarde/restaurateur.dart` l.840)

Contrôler : **compatibilité**, **intégrité**, **périmètre**, **cohérence de
l'état réellement utilisé après restauration**. Refuser **non
destructivement** en cas d'incompatibilité **démontrée** ou de risque réel
non maîtrisé.

`[DÉCIDÉ]` **La seule absence d'un marqueur ne justifie AUCUN refus.** Le
contrat réel de `BasculeElo` s'applique (§8.0).

#### B — Retour arrière **technique** (`_sauvegarde/transaction_globale.dart` l.461)

Restituer **fidèlement** l'état authentique **antérieur** à l'opération
annulée.

- **Ne doit pas** être bloqué par une règle métier nouvelle conçue pour la
  seule restauration volontaire.
- **Doit pouvoir** restituer un état valide **contenant des ratings sans
  marqueur** si cet état a réellement existé.
- Restitue les données **et** les métadonnées de l'état antérieur, **y compris
  l'absence authentique du marqueur**.
- **Ne lance aucune** nouvelle migration ELO pour conformer l'instantané à une
  règle nouvellement inventée.
- **Conserve** les contrôles d'intégrité et d'authenticité, les protections de
  purge et les marqueurs de reprise, **selon leur politique propre**.
- La restitution fidèle **n'autorise pas** à remettre à zéro des protections de
  sécurité, ni à supprimer prématurément les preuves d'une restauration
  interrompue.
- Si le retour arrière **ne peut réellement pas** s'exécuter : **conserver les
  données de récupération**, **bloquer le fonctionnement normal** sur un état
  partiellement restauré, **ne jamais masquer un échec de retour arrière**.

### §8.5 — `motifRestauration` : code mort en production — NE PAS ACTIVER

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** — décision de **ne pas**
activer.

`[MESURÉ]` `BasculeElo.executer(..., bool motifRestauration = false)`
(`_migration/bascule_elo.dart` l.269-272) comporte un bloc conditionnel
(l.292-303) qui pose un marqueur
`_poserMarqueur(d, etat: 'restauration', nbLignes: nbSqlite, source: 'sauvegarde')`.
**Aucun appel de production ne passe `true`** : `grep` sur `lib/` et `test/` ne
retourne que la documentation (l.267), la valeur par défaut (l.272), le `if`
(l.292) et deux occurrences de test (`test/data/connaissances/bascule_elo_test.dart`
l.294, l.301).

`[DÉCIDÉ]` Ce mécanisme **reste inactif**. Il n'est **ni supprimé, ni activé,
ni doublé** par un second mécanisme concurrent. Motif : un marqueur
`'restauration'` posé au moment d'une sauvegarde **neutraliserait** une
migration pourtant **nécessaire** lors de la restauration d'une sauvegarde
**antérieure** à la bascule. L'activer sans démonstration préalable créerait
exactement le défaut que la protection cherche à éviter.

### §8.6 — Conséquences sur les points ouverts (§6)

`[DÉCIDÉ]` **A-4** (mécanisme exact du refus non destructif au downgrade) est
**partiellement tranché** par l'implémentation É4-B3 : trois refus
**non destructifs** avant la première écriture (version future, version
indéterminée, version antérieure soumise à autorisation explicite via
`accepterMigrationAscendante` sur **copie temporaire**). Le point reste
`[EN COURS]` tant qu'É4-D n'a pas validé l'ensemble des chemins.

`[DÉCIDÉ]` **A-7** et **A-8** restent `[EN COURS]` : la protection existe dans
le code, elle n'est **pas** encore branchée sur les chemins réels de démarrage
(É4-B4).

---

## §9 — Ce que les sections §8 ne démontrent pas

`[DÉCLARÉ]` La §8 transcrit des **arbitrages**. Elle ne démontre **pas** leur
application complète. À la date de R15, **ARB-27 n'était pas appliqué** et
**ARB-26 n'était que partiellement appliqué**. Depuis, ARB-26 est passé
`[APPLIQUÉ]` (commit `cc8e108`, voir §8.3) et ARB-39 est inscrit ci-dessous.
Les écarts restants sont **déclarés ici**, non dissimulés.

`[DÉCLARÉ]` **Aucun résultat de test n'est cité dans cette section comme
preuve d'un comportement** : les preuves appartiennent au rapport de LOT 1.
Les seuls éléments `[MESURÉ]` de la §8 sont des **lectures de code** avec
références de lignes, reproductibles par `grep`.

**Fin du registre — révision R15.**

---

## §10 — ARB-39 — Sécurisation du chemin de restauration historique (legacy)

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** · commit `32f3553`.

### Décision

Le chemin de restauration **historique** (sauvegarde sans manifeste) et le
chemin **structuré** doivent offrir des **garanties de préservation des données
équivalentes**. L'âge d'une sauvegarde ne justifie aucune protection moindre.

### Ce qui est décidé, point par point

1. **Un seul moteur de retour arrière.** Le chemin historique réutilise
   `TransactionGlobale` (`capturer` / `declarerIntention` / `annuler`). Aucun
   second moteur, aucun second protocole de récupération n'est créé.
   `[MESURÉ]` La méthode `rollback(depot, InstantaneRollback, dossierTemp)` a
   été **supprimée** : son seul appelant était un test, et le bloc ELO qu'elle
   consommait n'est plus écrit par ce chemin.
2. **Instantané complet de ce qui est réellement modifié.** `[MESURÉ]` Le
   chemin historique n'écrit **que** dans SQLite (`_appliquerElo`,
   `insererRapport`, `ajouterCopieRapport`, `insererBilan`,
   `ajouterReferenceBilan`, `enregistrerConflit`, `journaliser`). Son instantané
   est donc `TransactionGlobale.capturer(supports: {'sqlite_complet'})`, une
   copie `VACUUM INTO` de la **base entière** — ratings, rapports, bilans,
   références, métadonnées. `prefs_complet` et `fichiers_permanents` **ne sont
   pas** capturés : les capturer donnerait au retour arrière le droit d'écraser
   des supports qui n'ont pas bougé.
3. **Refus avant toute modification** si l'instantané ne peut pas être établi
   (écriture impossible, contenu non vérifiable). `[MESURÉ]` Le refus est
   prononcé **avant** la première écriture de données.
4. **Marqueur durable publié avant la première écriture** :
   `kMetaRestaurationEnCours` porte le chemin de l'instantané. Il est effacé
   après validation, après échec d'application, et après un retour arrière
   **réussi**. Il est **conservé** si le retour arrière **échoue**.
5. **Contrôles post-application séparés en bloquants et informatifs.**
   Une référence de bilan orpheline **déjà présente avant** l'opération est
   `[INFORMATIVE]` (elle est **dite**) ; une orpheline **introduite** par
   l'opération est `[BLOQUANTE]` et déclenche l'annulation. La provenance est
   établie **par identité** (`Set<String>` d'empreintes, `intersection` /
   `difference`), **jamais par cardinalité**. Une mesure d'entrée **impossible**
   rend le cas **bloquant** : une provenance inconnue n'autorise ni le succès
   ni la tolérance.
6. **Aucun faux succès.** `[MESURÉ]` Un instantané **sans manifeste** et un
   instantané **sans support connu** sont refusés par `annuler()`, qui rend
   `reussie: false` avec un motif explicite. Ce défaut avait été **introduit
   puis trouvé** par la mesure : un instantané corrompu ne rétablissait rien
   tout en rendant `reussie: true`.
7. **Un retour arrière échoué ne s'annonce pas comme réussi.** `[MESURÉ]`
   Avant correction, `reprendre()` effaçait le marqueur **même en échec** et
   rendait `actionAnnulee` — dont le libellé est « retour arrière rejoué ».
   Conséquences : `AmorcageRestauration` ne bloquait plus
   (`suspendu_persistant` repose sur ce marqueur) et le message utilisateur
   (`profile_profil_tab.dart:1408`) annonçait « vos données antérieures ont été
   rétablies » sur un état **mixte**. Désormais l'action est
   `actionIncoherence`, le marqueur **survit**, et le message distingue les deux
   situations.
8. **Rien de ce qui est protégé n'est touché.** Ni les 19 critères IA, ni les
   formules, ni les poids (Σ = 1.26), ni les seuils, ni la descente de gradient,
   ni l'apprentissage TOP3, ni l'ELO, ni la calibration, ni la normalisation, ni
   la mémoire IA, ni `_maxPronostics = 600`, ni `_maxPronosticsAge = 90`, ni la
   purge SharedPreferences, ni `kPurgeE1CActivee = false`, ni les règles PMU,
   ni les calculs de gain, ni les notifications, ni les règles B1–T12, ni le
   Conseil IA, ni `estExploitable`, ni les règles financières, ni
   `_purgerVieuxPronostics()`, ni la rétention 90 jours, ni les mécanismes
   transactionnels R21 (`_ZoneTxn`, `_chaineTransactions`).
9. **Aucune politique de revalorisation inventée.** La limite documentée sur les
   clés `reevaluee` reste **inscrite** ailleurs (checklist §9.3-sexies, C2-bis)
   et n'est **pas** dissoute par cette décision.

### Preuves

`test/data/connaissances/e4_b4_arb39_chemin_legacy_test.dart` — **20 tests,
20 réussis** ; non-régression élargie **679/679**.

| Groupe | Ce qu'il démontre |
|---|---|
| A | L'instantané legacy est `sqlite_complet` — ni `elo_ratings`, ni `prefs_complet` ; cycle de vie du marqueur |
| B | Refus **avant** application : `dossierTemp` incréable, sauvegarde illisible ; base intacte, aucun instantané, aucun marqueur |
| C | Restauration legacy saine **et** restauration structurée saine (3 supports) |
| D | Retour arrière rétablit l'état **exact** (rating **et** rapports) ; **contre-épreuve** sans retour arrière |
| E | Orphelins **hérités** = informatifs et **dits** ; instantané sans manifeste = **pas** un succès |
| F | Reprise après interruption ; instantané disparu = `actionIrrecuperable` |
| G | Périmètre des supports ; `kPurgeE1CActivee` reste `false` |
| H | **Échec réel du retour arrière** : marqueur conservé, instantané conservé, aucune donnée détruite, aucun faux succès ; **blocage effectif** ; **contre-épreuve** (un succès lève le marqueur) |
| I | **Resynchronisation RAM** chez l'appelant : la RAM porte l'état restauré (1900.0), puis l'état rétabli (1000.0) ; **contre-épreuve** sans coordinateur (800.0 en RAM / 1800.0 sur disque) |

### Écarts déclarés, non corrigés

`[DÉCLARÉ]` `DepotSqlite.exigerEtatSain()` n'a **aucun appelant de
production** (`grep` sur `lib/` : définie à `depot_sqlite.dart:224`, citée
seulement dans deux commentaires). Le blocage effectif du fonctionnement normal
repose donc sur `main.dart`, via le verdict d'amorçage
(`retour_arriere_echoue`). Cette garde est **démontrée pour ce qu'elle fait**
(H2) **sans être présentée comme branchée**.

`[DÉCLARÉ]` Le test ne mesure **pas** un appareil Android réel : chemins,
permissions et disque saturé restent `[NON MESURABLE]` en sandbox.

**Fin de l'inscription ARB-39.**

---

## §11 — ARB-40 — La protection qui survit à l'échec (suspension durable)

**Statut : `[DÉCIDÉ]`.** Inscrit au tour du `962b0ec`, à la demande explicite
de l'utilisateur (« Actualiser le registre ARB-40 »). Les corrections
correspondantes sont **déjà commitées** ; ce paragraphe ne décide rien de
nouveau, il **transcrit** ce qui a été fait et **nomme** ce qui reste ouvert.

### §11.1 — Le problème, tel qu'il a été mesuré

`[MESURÉ]` Trois défauts distincts, chacun reproduit par un test avant
correction :

1. **`suspendre()` n'avait aucun appelant de production.** `_suspendu` valait
   donc toujours `false` : la période critique n'existait que dans les tests.
   La coordination était correcte et **jamais branchée**.
2. **Une resynchronisation RAM échouée était présentée comme un succès.**
   `BackupService` calculait `memoireEnEchec` et l'exposait, mais le seul
   consommateur d'interface ne lisait ni `memoireResynchronisee`, ni
   `avertissementMemoire` : il affichait « ✅ Vos données sont disponibles
   immédiatement » sur une mémoire en retard. L'utilisateur pouvait retenter,
   donc produire un second apprentissage sur un état incohérent.
3. **Un refus silencieux produisait un faux succès avec perte de données
   (T13).** Une restauration interne refusée laissait le stockage vide ; la
   resynchronisation relisait ce stockage vide ; disque et mémoire
   **concordaient** ; la restauration était déclarée réussie sans qu'aucun
   contrôle ne signale d'incohérence.

`[MESURÉ]` Requalification honnête de T13 : le test **passe** à `1e9343c`
(immédiatement avant ARB-40) et **échoue** à `d958533`, en conditions
identiques (fichier complet). Ce n'est donc **pas** un échec préexistant mais
une **régression d'ARB-40**. Une qualification antérieure fondée sur
`git stash` est retirée : elle ne prouvait que l'antériorité à `d958533`, et
la comparaison avait été faite sur un sous-ensemble isolé contre un fichier
complet — comparaison invalide, refaite.

### §11.2 — La décision

`[DÉCIDÉ]` **Deux états, jamais confondus**, remplacent le booléen unique :

| État | Nature | Durée | Levée |
|---|---|---|---|
| *période critique* (`_suspendu`) | ressource technique | bornée à l'opération | `reparer()` dans un `finally` |
| *suspension durable* (`_suspenduDurablement`) | **verdict d'intégrité** | jusqu'à validation | **uniquement** le responsable autorisé, après récupération + relecture de la persistance + mémoire confirmée + acquittement |

`[DÉCIDÉ]` `reparer()` **ne touche jamais** la suspension durable. Refermer la
période libère une ressource ; cela n'autorise aucune reprise du
fonctionnement normal, quel que soit l'endroit d'où l'appel vient — `finally`
compris.

`[DÉCIDÉ]` Les **quatre issues** d'intégrité (`IssueIntegrite`) portent des
conséquences **opposées** et ne sont jamais déduites de `succes` :

| Issue | `integriteSaine` | Conséquence |
|---|---|---|
| `refusAvantEcriture` | `true` | rien à maintenir — un fichier invalide ne condamne **jamais** l'application |
| `defait` | `memoireResynchronisee` | retour arrière réussi : protection levée si la mémoire a suivi |
| `applique` | `memoireResynchronisee` | restauration saine : levée si la mémoire a suivi |
| `integriteIndeterminee` | `false` | **suspension durable posée** |
| `retourArriereEchoue` | `false` | **suspension durable posée**, cause **caractérisée** |

### §11.3 — Portée et expiration du jeton (ajouté au `962b0ec`)

`[DÉCIDÉ]` Le jeton de suspension porte une **génération de période**.
`estActif` n'est vrai que si la période **qui l'a délivré** est celle qui est
ouverte. Un jeton **périmé** ne redevient donc pas actif parce qu'un tiers a
ouvert une période.

`[MESURÉ]` Ce point est une **correction d'un défaut de la première
implémentation** : `estActif` valait `_coordination._suspendu`, donc un jeton
mort se croyait vivant dès qu'**une** période était ouverte, n'importe
laquelle. Et `reparer()` fermait la période **sans regarder le jeton reçu** :
un jeton périmé pouvait refermer la période d'autrui, au milieu de l'opération
en cours.

`[DÉCIDÉ]` `reparer()` ignore désormais un jeton dont la génération n'est pas
courante, **sans exception** : un `finally` tardif est un cas normal, pas un
incident. `ouvrirPerimetreDeRestauration` refuse de recouvrir un périmètre déjà
ouvert par un **autre** jeton actif (`StateError`). La réentrance **du même**
jeton reste autorisée.

`[DÉCIDÉ]` **La porte n'est pas élargie.** La condition
`jeton != null && jeton.estActif && _suspendu` est inchangée ; seule son
alimentation a changé (le jeton est désormais hérité de la zone de l'opération
propriétaire). Un producteur ordinaire n'obtient aucun jeton.

### §11.4 — Consommation des résultats, et refus du faux succès par exception absorbée

`[MESURÉ]` `QGP.importerDepuisBackup` et `Repo.restaurerDepuisBackup`
rendaient `Future<void>` **et** avalaient leurs erreurs. Un refus de la porte
était donc **indiscernable** d'un succès, et `_restaurerDepuisJson` annonçait
`succes: true` sans jamais consulter ces résultats.

`[DÉCIDÉ]` Elles rendent un `ResultatOperationInterne` portant une issue
(`appliquee` / `refusee` / `echouee`), un écart éventuel et un drapeau
`absorbee`.

`[DÉCIDÉ]` **Le contrôle d'application est obligatoire et structurel.** Il ne
compte pas les éléments : il compare les **identités** attendues à celles
réellement détenues en RAM (`id` dans l'ordre pour QGP ;
`courseKey|typePari|source` dans l'ordre pour le dépôt). Un total identique
peut recouvrir des données différentes.

`[DÉCIDÉ]` Conséquence directe : **une exception absorbée par un `try/catch`
historique ne produit jamais `appliquee`.** Une action qui ne lève pas mais
dont le contrat n'est pas rempli rend `appliquee = false` avec
`absorbee = true`. « Aucune exception remontée » n'est pas « application
réussie ».

`[DÉCIDÉ]` Une opération **nécessaire** (clé présente dans la sauvegarde,
donnée **non recalculable**) refusée ou non appliquée **interdit le succès
global** : `succes: false`, écart nommé dans `erreur`, et issue
`integriteIndeterminee` — qui déclenche la suspension durable et la
récupération par le mécanisme **existant** (`_appliquerVerdictIntegrite`).
Une clé **absente** reste un cas légitime de rétrocompatibilité et n'est
**jamais** comptée comme un échec.

### §11.5 — Le marqueur `restauration_a_valider`

`[MESURÉ]` Deux défauts de production : (1) le marqueur était **restitué** par
un retour arrière technique — l'instantané ayant été capturé avant sa pose —
ce qui **effaçait le verdict** ; (2) une **sauvegarde ordinaire** pouvait
l'importer, produisant un **faux blocage permanent**.

`[DÉCIDÉ]` Une **seule** addition de protocole les corrige : le marqueur est
ajouté à `kMetaExcluesDeLaRestitutionFidele` (3 → 4 clés) et déclaré
`MetaPolitique.conservee` dans `kPolitiqueMeta`. Aucun second mécanisme.

`[MESURÉ]` Il est posé à la clôture **avant** l'effacement du marqueur de
travail (ordre mesuré sur le source, recherche bornée depuis la ligne de pose),
et acquitté par `Restaurateur.validerPersistance` qui exige **les deux**
constats (persistance constatée **et** mémoire confirmée). Une restauration
`.ptg` **réussie** l'acquitte : aucun faux blocage après restauration saine.

### §11.6 — Écart déclaré, non corrigé

`[DÉCLARÉ]` `IaBadgesService._sauvegarder()` et
`IaUserPrefsService._sauvegarder()` ne consultent pas la coordination. Les y
brancher exigerait de modifier ces services, ce qu'ARB-29 §5 interdit sans
demande ciblée préalable (ARB-28 §7). **C'est un écart dit, pas une garantie
silencieusement absente.** La protection réelle contre l'écrasement de données
restaurées reste assurée **en aval**, par la resynchronisation.

`[DÉCLARÉ]` `DepotSqlite.exigerEtatSain()` n'a **aucun appelant de
production**. Le blocage effectif du fonctionnement normal repose sur
`main.dart` via le verdict d'amorçage. Cette garde est **démontrée pour ce
qu'elle fait**, sans être présentée comme branchée.

### §11.7 — Ce que §11 ne démontre pas

`[DÉCLARÉ]` **Aucune conclusion ne porte sur un appareil Android réel** :
chemins, permissions, disque saturé et vrai `sqflite` natif restent
`[NON MESURABLE]` en sandbox. Toutes les mesures ci-dessus sont faites sous
`sqflite_common_ffi`. Les vérifications sur appareil restent **obligatoires à
l'étape de validation prévue** et ne sont **pas** revendiquées ici.

`[DÉCLARÉ]` La **suite intégrale** du projet (exigence 9.2) n'a **pas** été
relancée dans son état final ; le comptage des `skip` (9.4) n'a **pas** été
fait. Les deux restent **ouverts**.

### §11.8 — Preuves exécutables

| Fichier | Tests | Commit |
|---|---|---|
| `test/data/connaissances/e4_b4_arb40_suspension_effective_test.dart` (K/L/M) | 11 | `51ccea0` |
| `test/data/connaissances/e4_b4_arb40_marqueur_validation_test.dart` (N1–N11) | 11 | `345decf` |
| `test/data/connaissances/e4_b4_arb40_interface_continuite_test.dart` (P1–P5) | 5 | `c6fd537` |
| `test/services/e4_b4_arb40_jeton_portee_test.dart` (A1–A5, B1–B5, C1–C2, D1–D3, E1–E5) | 20 | `962b0ec` |
| `test/v5_backup_restore_test.dart` — dont **T13** | `+17` | `66e6996` |

`[MESURÉ]` `flutter analyze lib/` → `No issues found!` · jeton_portee
`00:05 +20` EXIT=0 · non-régression élargie (v5 + marqueur + interface +
suspension + arb29 + arb30 + arb34) `00:24 +73` EXIT=0.

**Fin de l'inscription ARB-40.**

---

## §12 — ARB-41 — Le raccordement des sources ELO : l'incohérence mesurée, corrigée à la source

**Date :** tour de clôture du LOT 1 (chantier 56).

**Autorisation (verbatim de l'utilisateur) :** « Nous autorisons explicitement les
modifications strictement nécessaires dans BasculeElo et, si indispensable, dans
le raccordement de chargement d'EloService afin de corriger l'incohérence entre
`elo_service`, `elo_ratings_v1`, `elo_ratings_v2`, SQLite. » Périmètre :
identification des sources persistantes, détection de données existantes, choix
de la source de référence conformément aux contrats historiques, chargement des
ratings acquis, migration et restauration non destructives, prévention des
fausses premières installations. « Elle ne constitue pas une autorisation de
modifier les mécanismes d'intelligence ELO. »

### §12.1 — Le défaut, énoncé exactement

`BasculeElo.clePrefsElo` valait `'elo_service'`. **Aucun code de production
n'écrit jamais cette clé dans SharedPreferences.** Mesures :

* `grep -rn "setString(" lib/` filtré sur ELO : les seuls sites d'écriture sont
  `elo_service.dart:1794` et `:4118`/`:4220` (`elo_registre_v3`) et `:2993`
  (`_prefsKey` = `elo_ratings_v2`). Aucun ne vise `elo_service` ;
* `git log -S"setString('elo_service'"` sur tout l'historique : **aucun commit
  d'écriture** ;
* `git grep "'elo_service'" <premier commit>` : présent **uniquement** dans
  `backup_service.dart`, comme **nom de bloc JSON** — jamais comme clé de
  préférences. `restaurateur.dart:781` et `transaction_globale.dart:228` le
  traitent de la même façon (nom de bloc / clé critique d'inventaire) ;
* `git grep "elo_ratings_v2" <premier commit>` : `elo_service.dart:24` porte
  **déjà** `_prefsKey = 'elo_ratings_v2'`, **avant** la création de `BasculeElo`.

`[MESURÉ]` L'hypothèse d'une clé ancienne que `BasculeElo` aurait eu raison de
lire est donc **réfutée** par la mesure : `elo_service` n'a jamais été une clé
de préférences. `BasculeElo` comptait donc **toujours 0** sur un appareil réel.

### §12.2 — Les trois conséquences mesurées (sonde jetable, supprimée après usage)

| Cas | Avant correction | Après correction |
|---|---|---|
| marqueur `migration_necessaire` + `elo_ratings_v2` peuplé | `migrationDejaFaite`, **0 ligne en base** | `repliqueEnRetard`, **1 ligne migrée** |
| `elo_ratings_v2` seul | `premiereInstallation`, **RAM vide** | `migrationNecessaire`, **RAM 1** |
| `elo_ratings_v1` seul | `premiereInstallation`, **RAM vide** | `migrationNecessaire`, **RAM 1**, clé `NOM\|` |

`[MESURÉ]` Le premier cas est le plus grave : la **perte silencieuse** que le
correctif de réplique en retard (`bascule_elo_replique_test.dart`) avait fermée
**revenait par cette porte**. Le deuxième vidait la mémoire de session sans
jamais lire la clé du service. Le troisième rendait inatteignable la branche de
migration v1 → v2 du service, qui vit sous `if (!luDepuisSqlite)`.

### §12.3 — La correction, et pourquoi elle n'invente aucune priorité

Les trois sources et leur ordre **ne sont pas un arbitrage nouveau** : c'est
l'ordre déjà appliqué par `EloService._charger()` et **déjà documenté en
production** (`backup_service.dart:498-501`) :

1. `elo_ratings_v2` — format courant `NOM|DISCIPLINE`, écrit par le service
   (`:2993`) et lu en premier (`:2609`) ;
2. `elo_ratings_v1` — format ancien sans discipline, lu **seulement si v2 est
   absente ou vide** (`:2611`) ;
3. `elo_service` — clé historique de la bascule, **conservée en dernier
   recours** : la retirer changerait le périmètre d'une classe protégée sans
   nécessité démontrée (§3 de l'autorisation).

Règles appliquées :

* **une seule** source retenue — celle de plus haute priorité portant **au moins
  un** rating exploitable ; une source vide ne masque pas une source inférieure
  qui, elle, porte des données ;
* **aucune fusion** (§3) : des sources divergentes ne sont pas réconciliées ;
* **aucune suppression** : les sources non retenues restent sur disque et sont
  **NOMMÉES** dans le bilan — les taire serait le défaut corrigé ;
* une clé `v1` est mise en forme `NOM|` selon la règle **déjà appliquée par la
  production** (`elo_service.dart:2619-2624`) : sans cela la ligne serait en base
  mais **jamais retrouvée**, le moteur interrogeant `NOM|` ;
* le marqueur nomme désormais la source **réellement** migrée
  (`shared_preferences:<clé>`) au lieu du texte figé `shared_preferences`.

**Aucune formule, aucun coefficient, aucun seuil, aucune calibration, aucun
apprentissage, aucun rating recalculé. Aucune clé historique supprimée. Aucune
source SQLite authentique écrasée par une ancienne source prefs.**
`kPurgeE1CActivee` reste `false`.

### §12.4 — Preuves exécutables

`test/data/connaissances/e4_b5_bascule_decisions_effectives_test.dart` —
**15 tests**, `00:07 +15: All tests passed!` EXIT=0.

Mesuré au niveau du **consommateur** (`EloService._charger()`), pas du booléen,
avec des valeurs **distinctes** entre SQLite (`1999.25 / 77 / -33.5`) et prefs
(`1234.5 / 11 / 4.75`) : la valeur présente en RAM **NOMME** la source lue.

Les douze cas du §5 de l'autorisation :

| Cas demandé | Test |
|---|---|
| première installation réelle | ELO-4.5-b-bis |
| `elo_ratings_v2` présent sans `elo_service` | ELO-4.5-b |
| ancien format légitime | ELO-4.5-f |
| SQLite déjà référence | ELO-4.5-a |
| SQLite légitimement vide | ELO-4.5-j |
| sources divergentes | ELO-4.5-c |
| réplication en retard | ELO-4.5-d |
| restauration et rollback | ELO-4.5-e, ELO-4.5-e-bis |
| redémarrage après migration | ELO-4.5-g |
| absence de migration / apprentissage en double | ELO-4.5-g |
| préservation exacte des valeurs et identités | ELO-4.5-h |
| absence d'écrasement ultérieur par une mémoire vide | ELO-4.5-i |

Deux tests supplémentaires : **ELO-4.5-c-bis** (`elo_service` seul, dernier
recours — prouve que la clé historique n'a pas été retirée du périmètre) et
**ELO-4.5-k**, qui confronte les **TEXTES** des deux déclarations de clé
(`BasculeElo.kClePrefsEloV2/V1` vs `EloService._prefsKey/_prefsKeyOld`) : la
duplication de littéral, imposée par la `privatisation` de ces constantes,
devient **observable** et échoue si l'une dérive.

**Non-régression mesurée** — `bascule_elo_test` + `bascule_elo_replique_test` +
`e4_b3_audit_elo_test` : `00:10 +23` EXIT=0 · `e4_b4_arb29_coordinateur_test` +
`e4_b4_arb33_date_installation_test` : `00:07 +17` EXIT=0 · `v5_backup_restore`
+ `raccordement_backup` + `restaurateur` : `01:12 +51` EXIT=0.
`flutter analyze lib/data/connaissances/_migration/bascule_elo.dart` →
`No issues found!`

### §12.5 — Ce que cette correction ne prouve pas

* le comportement sur **appareil Android réel** (toutes les mesures sont prises
  sous `sqflite_common_ffi` : même moteur SQLite, hôte différent) ;
* que `elo_service` soit la clé d'une **autre** application ou d'une version
  antérieure à ce dépôt — la mesure porte **uniquement** sur cet historique git,
  et cette question n'est pas tranchée ;
* l'origine historique de la valeur `'elo_service'` dans `BasculeElo` : elle est
  **constatée**, pas expliquée. Le commit `f7a5afe` introduit la classe avec
  cette valeur ; aucun raisonnement retrouvé ne la justifie.

**Fin de l'inscription ARB-41.**

---

# §13 — ARB-42 : COUVERTURE DES CONTRÔLES DE COHÉRENCE

**Date d'inscription :** après le commit `054f44c`.
**Périmètre autorisé :** ARB-42 §1 — extension de `_verifierCoherence`, ajout
des vérificateurs identifiés, correction de `typeFavori`, comparaison des
valeurs des huit services, accesseurs en lecture seule **strictement
nécessaires**. « L'ajout des accesseurs en lecture seule strictement
nécessaires dans les services protégés » — sans autorisation individuelle.

**Ce que cet arbitrage NE permet PAS :** aucune modification des règles
métier, des 19 critères, des formules, des poids, des seuils, de la descente
de gradient, du TOP3, des calculs ELO, de la calibration, de l'apprentissage,
des règles financières ni du reset.

---

## 13.1 — Les cinq défauts MESURÉS avant toute modification

Chaque défaut ci-dessous est **constaté par lecture du code de production**,
pas supposé. La colonne « conséquence mesurée » décrit ce qui était
réellement indétectable.

| # | Défaut | Conséquence mesurée |
|---|---|---|
| 1 | `_verifierTypeFavori` comparait `parType.keys.first` | **La règle comparée n'était pas celle du service.** `IaUserPrefs.typeFavori` (l.33-38) fait `entries.reduce((a,b) => a.value > b.value ? a : b).key` : la clé de **valeur maximale**. Avec `{'Quinté+':5, 'Simple Gagnant':12}`, le service rend `'Simple Gagnant'` et l'ancien contrôle exigeait `'Quinté+'`. Le refus de dupliquer la règle était légitime ; la remplacer par une règle **différente** ne l'était pas. |
| 2 | `IaUserPrefs.toJson()` sérialise **5** champs ; seul `parType` était lu | Une restauration restituant le seul type de pari — `hippodrome`, `mises`, `discipline`, `heure` perdus — produisait « aucun problème ». |
| 3 | Badges : seules les **identités** étaient comparées | `ia_badges_v1` est `{id: dateIso8601}`. Deux restaurations portant les **mêmes** badges avec des **dates différentes** étaient déclarées cohérentes. |
| 4 | Personnalité : seule `ia_prenom` était comparée, et **uniquement si la clé existait** | `ia_avatar_id`, `ia_bulle_active`, `ia_derniere_bulle` n'étaient jamais confrontées. Une clé **absente** alors que la RAM portait un prénom n'était pas signalée, alors qu'`init()` applique `?? 'Aria'` : le contrat du service est « clé absente ⇒ défaut », pas « clé absente ⇒ ne rien vérifier ». |
| 5 | Alertes et Poids : `if (brut == null) return problemes;` | Une clé restaurée **absente** avec une RAM portant encore des valeurs non-défaut produisait un silence. |
| 6 | QGP : la série `quasiGagnants` **n'était pas dans la boucle** | `storageKey` sérialise `signaux` **et** `quasiGagnants` (`_sauvegarder` l.252-253). Une restauration perdant les quasi-gagnants produisait « aucun problème ». |
| 7 | QGP : comparaison d'**identités** (`courseKey\|typePari`) | Deux séries aux **mêmes identités** et aux **scores différents** étaient déclarées cohérentes. |
| 8 | `avertissementsCoherence` était un **champ d'instance jamais vidé** | La 2ᵉ resynchronisation publiait les avertissements de la 1ʳᵉ **en plus** des siens. |

> **Note sur le point 8, mesurée :** la voie `ELO : RAM non chargée` est
> **INATTEVABLE** après l'étape ELO du coordinateur, qui appelle
> `rechargerDepuisStockage()` et laisse `_charge == true`
> (`elo_service.dart` l.2731). La contamination était donc **réelle mais
> silencieuse** : elle n'ajoutait rien tant qu'aucune exécution n'émettait
> d'avertissement, et devenait visible dès la première.

---

## 13.2 — Ce qui a été corrigé, et à quel niveau

### 13.2.1 — Corrections dans le coordinateur

| Correction | Preuve |
|---|---|
| `_verifierTypeFavori` compare les **5 champs** via `IaUserPrefs.fromJson` — le **décodeur du service**, pas une règle réécrite | `A1`, `A2`, `A3` |
| `_verifierDatesBadges` : dates comparées une à une ; une date **illisible** est signalée comme **donnée perdue** | `B1`, `B2`, `B3` |
| `_verifierPersonnalite` : `ia_avatar_id`, `ia_bulle_active`, `ia_derniere_bulle` comparés ; les **défauts du service** appliqués | `C1`, `C2`, `C3` |
| Alertes et Poids : comparaison au **défaut** quand la clé est absente | `E1`, `E2` |
| Alertes : comparaison ramenée **au niveau modèle** (`AlertConfig.fromJson`) | `E1-bis` |
| QGP : série `quasiGagnants` ajoutée ; **valeurs** comparées via `comparerSeriesPersistees` | `F1`, `F2`, `F3` |
| `avertissementsCoherence` **local** à chaque opération | `D1`, `D2`, `D3`, `G1` |

### 13.2.2 — Le faux positif que MA correction a créé, puis corrigé

**Mesuré, et c'est le point le plus important de cet arbitrage.**

Comparer `AlertService.config.toJson()` au **JSON brut** rend `null` pour toute
clé **absente** du disque. Or `AlertConfig.fromJson` applique un défaut aux
champs manquants — le service le documente lui-même (l.336-337 : « `fromJson`
utilise `?? true` : un réglage ABSENT (ancienne sauvegarde) prend ce défaut »).

**Conséquence :** une sauvegarde ANCIENNE, dépourvue d'un réglage ajouté plus
tard, produisait un problème par réglage absent — et aurait fait **échouer une
restauration parfaitement saine**. C'est exactement le défaut qu'ARB-37 a
corrigé pour le Repository (comparer deux **niveaux d'abstraction** différents),
reproduit ici à l'identique.

**Correction :** la comparaison passe par `AlertConfig.fromJson`. Preuve :
`E1-bis` (sauvegarde à deux réglages ⇒ aucun problème).

### 13.2.3 — Deux défauts de SERVICE corrigés à la source

Révélés par la **série complète** — `C2` passait seul et échouait en série.
C'est le signal d'une **pollution d'état**, pas d'une assertion fragile.

| Service | Défaut mesuré | Correction |
|---|---|---|
| `IaPersonalityService.init()` | `_derniereBulle` **conservait** sa valeur quand `ia_derniere_bulle` avait disparu du stockage : une restauration sans cette clé laissait en RAM une date que le disque ne contenait plus | branche `else { svc._derniereBulle = null; }` — c'est la valeur d'initialisation du champ (l.203) et **aucune date n'est inventée** (ARB-33) |
| `AlertService._load()` | ne remettait **pas** `_config` au défaut quand `alert_config_v2` manquait : la RAM affichait des alertes actives et une heure de rappel alors que le disque était vide | `else { _config = AlertConfig.defaut; }` — c'est la valeur d'initialisation (l.504) et celle du reset (l.4509) ; **aucune écriture disque** |

> ⚠️ **Ces deux corrections restorent un contrat EXISTANT.** Elles n'ajoutent
> aucune règle métier, ne modifient aucun réglage et n'écrivent rien. Le même
> raisonnement était déjà appliqué à `ia_date_installation` (`_dateInstall = null`
> l.370), avec le commentaire ARB-33 correspondant.

---

## 13.3 — Ce que la correction N'INVENTE PAS

- **Aucune priorité de source** : la comparaison utilise le décodeur de chaque
  service (`IaUserPrefs.fromJson`, `AlertConfig.fromJson`) et les modèles QGP
  (`GrosPariSurveiller.fromJson`, etc.).
- **Aucune tolérance choisie** : la comparaison de dates reproduit exactement
  `DateTime.tryParse` d'`init()`. Une entrée illisible est signalée **perdue**,
  jamais assimilée à une absence.
- **Aucune nouvelle définition de « la valeur d'un objet »** : QGP réutilise
  `_ecartEntreSeries`, déjà utilisée par `_verifierApplicationImport`.
- **Aucun comparateur de poids modifié sans preuve** : `_verifierPoidsIa` reste
  au niveau JSON brut. L'**asymétrie** avec les alertes est **déclarée dans le
  code** plutôt que lissée par hypothèse — aucun test ne démontre qu'une
  ancienne sauvegarde omettrait un critère, et modifier un contrôle portant sur
  les **poids** sur simple conjecture serait hors autorisation.

---

## 13.4 — Preuves exécutables

**Fichier :** `test/services/e4_b6_arb42_couverture_controles_test.dart` — **19 tests**.

| Cas | Ce qu'il démontre |
|---|---|
| `A1` | les 5 champs UserPrefs suivent le disque ; un changement d'`hippodrome` seul est appliqué |
| `A2` | la règle `typeFavori` est celle du service (**valeur max**), `keys.first` serait **faux** |
| `A3` | **TÉMOIN** : une restauration convergente ne signale **rien** |
| `B1` | `instantaneDebloques` rend les **dates** et une copie **non modifiable** |
| `B2` | une date illisible est une **donnée perdue**, signalée |
| `B3` | **TÉMOIN** : dates cohérentes ⇒ aucun problème |
| `C1` | `ia_derniere_bulle` **observable** et réellement chargée |
| `C2` | clé absente ⇒ **défauts du service** ⇒ convergence |
| `C3` | avatar et bulle **portés**, pas seulement le prénom |
| `D1` | deux exécutions : diagnostics **identiques**, jamais cumulés |
| `D2` | **10 exécutions** : la taille des avertissements reste **constante** |
| `D3` | une donnée illisible reste **BLOQUANTE**, pas un avertissement |
| `E1` | clé absente ⇒ RAM au **défaut**, aucune écriture |
| `E1-bis` | **ancienne sauvegarde ⇒ AUCUN faux positif** |
| `E2` | **TÉMOIN** : configuration explicite cohérente ⇒ rien |
| `F1` | **même identité + score différent ⇒ DÉTECTÉ**, champ nommé |
| `F2` | **TÉMOIN** : série QGP cohérente ⇒ rien |
| `F3` | une entrée au contenu inattendu n'est pas ignorée |
| `G1` | **concurrence** : bilans distincts, aucune liste partagée |

### Anti-tautologie

Chaque groupe porte un **témoin positif** (`A3`, `B3`, `E2`, `F2`). Sans eux,
un contrôle qui **refuserait toujours** passerait toutes les contre-épreuves
négatives et serait déclaré fonctionnel.

### Non-régression mesurée

| Périmètre | Résultat |
|---|---|
| `test/services/` + `e4_b4_arb39_chemin_legacy_test.dart` | **211 / 211** |
| `restaurateur_test` + `raccordement_backup_test` (**vrais chemins** : `test/data/connaissances/`) | **34 / 34** |
| backup / reset / ARB-40 (8 fichiers) | **50 / 50** |
| `e4_b5_bascule_decisions_effectives_test` (**ARB-41**) | **15 / 15** |
| `e4_b4_arb31_qgp_repo_test` + ARB-42 | **23 / 23** |

> ⚠️ **CORRECTION D'UNE PREUVE FAUSSE DE MON RAPPORT PRÉCÉDENT.** J'avais cité
> `test/restaurateur_test.dart` et `test/raccordement_backup_test.dart` : ces
> chemins **n'existent pas**. Aux chemins réels (`test/data/connaissances/`),
> le résultat est **34/34**. Une commande visant un fichier inexistant ne
> constitue **pas** une preuve et ne doit jamais être lue comme telle.

---

## 13.5 — Ce que ARB-42 NE PROUVE PAS

- **Aucune vérification sur appareil Android réel.** Les chemins SQLite/FFI et
  les plugins natifs ne sont pas exercés ici. **Obligatoire, NON REVENDIQUÉ.**
- **La voie `ELO : RAM non chargée` reste inatteignable** par le flux réel :
  `D1`/`G1` prouvent l'**absence de reprise** entre exécutions, pas l'émission
  d'un avertissement ELO.
- **La concordance des divergences ELO n'est pas démontrée** par ce lot : après
  `rechargerDepuisStockage()`, la RAM est réécrite depuis la source de
  référence, si bien qu'une divergence RAM/disque préexistante n'est pas
  observable. Ce qui **était** à prouver pour 4.5 l'a été par ARB-41.
- **Le contrôle de cohérence ne peut pas, par construction, révéler une
  divergence que le rechargement vient d'effacer.** C'est une **limite
  structurelle** du flux « recharger puis vérifier », déclarée ici et non
  masquée.


---

## 13.6 — Audit des HUIT services : l'échec est-il BLOQUANT ou seulement REMONTÉ ?

**Comment lire ce tableau.** « Bloquant » signifie que le bilan de
resynchronisation passe en **ÉCHEC** (`bilan.reussi == false`), donc que
l'appelant **ne peut pas** considérer la restauration comme réussie.
« Remonté » signifie que l'information est transmise **sans** faire échouer le
bilan.

| # | Service | Ce qui est vérifié par valeurs | Nature de l'échec | Preuve |
|---|---|---|---|---|
| 1 | `IaMemoryService` | `ia_poids_v3` : les 19 critères, **champ à champ** ; clé absente ⇒ comparaison au **défaut `effectif()`** | **BLOQUANT** (`problemes.add`) | `A`-groupe ARB-42 ; `C1` d'ARB-29 |
| 2 | `EloService` | identités **et** 4 champs (`rating`, `nbCourses`, `variationMois`, `nom`) contre la **source de référence réelle** | **BLOQUANT** si divergence ; **REMONTÉ** si la comparaison n'est pas établissable | `J1`–`J6` d'ARB-35 |
| 3 | `AlertService` | `alert_config_v2` **tous champs**, via `AlertConfig.fromJson` ; clé absente ⇒ défaut | **BLOQUANT** | `E1`, `E1-bis`, `E2` |
| 4 | `IaBadgesService` | identités **et** dates de déblocage ; date illisible ⇒ **perdue** | **BLOQUANT** | `B1`, `B2`, `B3` |
| 5 | `IaUserPrefsService` | les **5** champs ; `typeFavori` selon le **contrat du service** | **BLOQUANT** | `A1`, `A2`, `A3` |
| 6 | `IaPersonalityService` | `prenom`, `avatarId`, `bulleActive`, `derniereBulle` ; `ia_date_installation` vérifiée **séparément** avant/après | **BLOQUANT** | `C1`, `C2`, `C3` |
| 7 | `QuasiGrosParisService` | les **3 séries** (`signaux`, `quasiGagnants`, `grosParisGagnants`) par **VALEURS** | **BLOQUANT** | `F1`, `F2`, `F3` |
| 8 | `PronosticResultatsRepository` | contenus via `analyserJsonListe` + `comparerListes` (ARB-37) ; entrées illisibles comptées **perdues** | **BLOQUANT** | `G1`–`G8` d'ARB-31 |

### Pourquoi « bloquant » est le défaut, et non « remonté »

`_verifierCoherence` rend `null` ou une chaîne. Quand elle rend une chaîne, le
coordinateur ajoute un résultat **`reussi: false`** nommé
`vérification-cohérence` (l.378-384), ce qui rend `bilan.reussi == false`
(`BilanResynchronisation.reussi` exige **tous** les résultats en succès,
l.150-153). Une incohérence de valeur est donc **bloquante par construction** :
l'appelant ne peut pas la confondre avec un succès.

### Le seul cas « remonté », et sa justification

`avertissementsCoherence` ne reçoit aujourd'hui que des messages **ELO**
(`_verifierElo`, trois sites : RAM non chargée l.1030, aucune source
décodable l.1118, lecture de référence impossible l.1130). Ces trois cas ont en
commun de rendre la comparaison **impossible**, non de prouver un désaccord :

- il n'y a **rien à comparer** (pas de référence), donc conclure « incohérent »
  serait une **affirmation gratuite** ;
- conclure « cohérent » le serait tout autant.

Les classer en échec ferait échouer des restaurations **saines** ; les taire
serait une dissimulation. Ils sont donc **remontés** — et le sont désormais
**sans contamination** entre opérations (`D1`, `D2`, `G1`).

> ⚠️ **AUCUN de ces trois cas ne peut masquer un échec bloquant** : ils
> n'ajoutent rien à `problemes` et `_verifierElo` ne retourne jamais sans avoir
> soit produit un problème, soit produit un avertissement. La séparation est
> donc étanche, et c'est ce que `D3` mesure.

### 13.7 — Les six clés de Personnalité : pourquoi QUATRE sont couvertes et DEUX ne le sont pas

**Le reproche, énoncé exactement.** `[DÉCLARÉ]` La couverture annoncée portait
sur **4 clés**, alors que le recensement de la Personnalité en compte **6**
(`_keyPrenom`, `_keyAvatarId`, `_keyDateInstall`, `_keyDerniereBuille`,
`_keyBulleActive`, `_keyDernierMsg` — `ia_personality_service.dart:186-192`).
Les deux manquantes ne sont pas un oubli : chacune a une raison **mesurée**, et
la voici, référencée plutôt que re-justifiée.

**Les quatre clés couvertes** (`_verifierPersonnalite`) : `ia_prenom`
(`?? 'Aria'`), `ia_avatar_id` (`?? 'robot'`), `ia_bulle_active` (`?? true`),
`ia_derniere_bulle` (aucun défaut : une valeur illisible est **signalée** comme
perdue au lieu d'être remplacée par une valeur inventée). Preuves : `C1`, `C2`,
`C3` de `e4_b6_arb42_couverture_controles_test.dart`.

**Clé 5 — `ia_date_installation` : vérifiée AILLEURS, et le doublon serait un
défaut.** `[MESURÉ]` Cette clé est contrôlée **spécifiquement** dans
`_executer()` (`coordinateur_resynchronisation_ram.dart:279-305`) : `dateAvant`
et `dateApres` sont comparées, une date écrite indûment produit un
`ResultatResynchronisationService(reussi: false)` **bloquant**, et une
sauvegarde qui n'en portait pas produit un **avertissement**. La vérifier aussi
dans `_verifierPersonnalite` créerait un **second diagnostic** sur le même fait,
pouvant contredire le premier : deux verdicts pour une seule observation. La
couverture existe donc — elle est portée par le contrôle le plus spécifique.

**Clé 6 — `ia_dernier_message_jour` : jamais lue ni écrite par la production.**
`[MESURÉ]` `grep -rn "ia_dernier_message_jour\|_keyDernierMsg" lib/` ne rend que
la déclaration (`ia_personality_service.dart:192`, portant
`// ignore: unused_field`), la liste de sauvegarde (`backup_service.dart:582`)
et des commentaires d'en-tête : **aucune lecture, aucune écriture**. `[MESURÉ]`
`git log -S"setString(_keyDernierMsg"` ne rend **aucun commit**. Il n'existe donc
**aucune valeur persistée** dont la RAM pourrait diverger : la vérifier
comparerait systématiquement deux absences, et un contrôle qui ne peut jamais
échouer n'est pas une preuve.

> ⚠️ **CE QUE CETTE SECTION NE FAIT PAS.** Elle ne supprime aucune exigence :
> les six clés restent recensées, et si `ia_dernier_message_jour` devenait
> persistée, la couverture devrait être complétée. Ce qui est démontré est plus
> étroit et exactement énonçable : les **quatre** clés à état vivant sont
> couvertes, la **cinquième** l'est par un contrôle plus spécifique, la
> **sixième** ne porte aucun état à comparer.

**Fin de l'inscription ARB-42.**

---

# §14 — ARB-43 : INTÉGRITÉ DU ROLLBACK MULTI-SUPPORTS

**Périmètre autorisé par l'arbitre :** `TransactionGlobale.capturer()`,
`TransactionGlobale.annuler()` et leurs raccordements directs de production,
exclusivement pour : délimiter le périmètre des fichiers permanents, restituer
fidèlement leur état antérieur, traiter les fichiers apparus pendant la
transaction, rendre l'exclusion des caches effective, vérifier le résultat du
rollback, préserver les moyens de récupération. **Aucune refonte du mécanisme
transactionnel.** Aucune modification des mécanismes IA, formules, poids,
seuils, gradient, TOP3, ELO, calibration, apprentissage, règles financières,
reset. `kPurgeE1CActivee = false`.

## 14.1 — Les deux défauts MESURÉS, et comment ils ont été révélés

Ils n'ont pas été trouvés par lecture : ils ont été **produits par deux tests
écrits pour les chercher**, après avoir constaté que les 14 premiers tests de
7.8 ne prouvaient le retour arrière que sur **un support sur trois**.

| Réf | Défaut mesuré | Ce que le test a rendu, littéralement |
|---|---|---|
| `G2` | Un fichier **créé pendant la transaction** dans `config/` **survivait** à un retour arrière qui rendait `reussie: true`. | `Expected: false` / `Actual: <true>` sur `orphelin.existsSync()` |
| `H1` | Les caches étaient **réellement capturés** dans l'instantané de retour arrière : `clesPrefs` valait `['ia_poids_v3', 'cache_reunions_06122026']`. | `Expected: not contains 'cache_reunions_06122026'` |

**Asymétrie qui rend `G2` anormal, et non discutable.** `[MESURÉ]` Le code
supprimait **explicitement** les clés SharedPreferences apparues après
l'instantané, avec ce commentaire de production : « Les laisser produirait un
état mixte, où une part serait revenue en arrière et l'autre non. » La même
règle n'était **pas** appliquée aux fichiers. L'état rendu n'était donc pas
celui de l'instantané, alors qu'il s'annonçait restauré.

**Cause exacte de `H1`.** `[MESURÉ]` `grep -rn "\.capturer(" lib/` montre deux
appelants de production (`restaurateur.dart:646` et `:1138`) et **aucun** ne
passe `exclusionsJustifiees`. Le filtre de capture ne dépendait donc **que** de
cet argument : il ne filtrait rien. Une capacité jamais exercée n'est pas une
protection.

## 14.2 — Ce qui a été corrigé, et à quel niveau

### (A) Le périmètre des fichiers est désormais DÉCLARÉ dans le manifeste

`_capturerFichiersPermanents()` rend maintenant, en plus du contenu, les
**racines effectivement parcourues** (`archives`, `config`) avec les fichiers
présents. `capturer()` les transmet au manifeste via le nouveau champ optionnel
`Manifeste.perimetreFichiers`.

Pourquoi la **racine**, et pas la seule liste des fichiers : `[DÉRIVÉ]` la liste
seule ne distingue pas « fichier créé pendant la transaction » (à retirer) de
« fichier supprimé pendant la transaction » (à ne pas recréer). Il faut savoir
**où** le périmètre s'arrête.

### (B) Le retour arrière restitue, VÉRIFIE, puis retire ce qui est apparu

`annuler()` :

1. réécrit chaque fichier capturé ;
2. **relit les octets et les compare** (`_memesOctets`) — `[MESURÉ]`
   `writeAsBytes` peut réussir sans que le contenu attendu soit sur le disque ;
   une restitution non conforme lève, donc **jamais de faux succès** ;
3. parcourt les racines **déclarées** et retire tout fichier qui n'était pas
   dans l'instantané, en vérifiant après coup que la suppression a eu lieu ;
4. compte les retraits dans un champ distinct (`fichiersSupprimes`), pour que
   « 0 » reste distinguable de « périmètre inconnu ».

**Aucune suppression spéculative** : si l'instantané ne déclare pas de
périmètre (`perimetreFichiers == null`), **aucune** suppression. Une map **vide**
est traitée comme inconnue, jamais comme « aucun fichier » — sinon un conteneur
altéré autoriserait un nettoyage général.

**Ce qui est protégé du retrait** : une racine contenant `..` ou `/` est
**refusée** (`StateError`) plutôt que suivie ; `base/` (couvert par l'instantané
SQLite), `sauvegardes/` (sauvegardes de l'utilisateur), `cache/` et `temp/` ne
sont **jamais** parcourus, donc jamais touchés — c'est `J1` qui le mesure.

### (C) L'exclusion des caches est EFFECTIVE, sans seconde politique

`capturer()` compose deux filtres : `_estCleVolatile` (la liste de préfixes
**déjà présente** dans la classe) et `exclusionsJustifiees` (l'argument que
l'appelant peut toujours étendre). Aucune liste nouvelle n'a été inventée.

**Distinction conservée** : `_estCleVolatile` ne contient que des caches
régénérables (`cache_reunions_*`, `ia_audit_cache`, `audit_cache`, `flutter.`).
Les données **indispensables à la récupération** (`ia_poids_v3`, `elo_service`,
la file de notifications) restent capturées — `H1` l'exige explicitement.

### (D) Compatibilité des instantanés historiques : l'empreinte n'est pas cassée

Le périmètre entre dans la matière de l'empreinte globale **uniquement s'il est
connu**. Absent, il n'ajoute **aucun segment** : un instantané d'avant ARB-43
garde donc exactement l'empreinte qu'il portait, et reste rejouable.
`[MESURÉ]` Ajouter `perim:aucun;` inconditionnellement aurait changé son
empreinte recalculée et l'aurait fait déclarer « altéré » — donc des moyens de
récupération détruits par un changement de format. Retirer le périmètre ne peut
pas contourner une suppression : l'absence signifie « inconnu », donc zéro
suppression.

Le retrait du champ du JSON est **additif** : `Manifeste.fromJson` lit
`perimetre_fichiers` s'il est présent, et rend `null` sinon — jamais une map
vide.

## 14.3 — Preuves exécutables

`test/data/connaissances/e4_b7_78_multi_supports_test.dart` — **24 tests,
24 réussis**, `flutter analyze` : `No issues found!`.

| Groupe | Ce qui est prouvé |
|---|---|
| `A1` | Les quatre supports sont nommés dans la production |
| `B1`–`B3` | SQLite : flottants sans arrondi, volumétrie, **TÉMOIN** sans opération |
| `C1`–`C3` | Clé critique signalée et **non recréée** ; cache exclu ; exhaustivité |
| `D1`–`D2` | La boucle de capture ne nomme que `archives`/`config` ; instantané persisté |
| `E1`–`E5` | Intention persistée avant écriture, **TÉMOIN** de succès, interruption, échec partiel, rollback SQLite |
| `F1` | **Rollback des prefs** : valeur ET type restaurés, clé apparue supprimée |
| `G1` | **Rollback des fichiers** : contenu restitué à l'octet près |
| `G2` | **Fichier apparu retiré** (le défaut mesuré) ; fichier capturé conservé |
| `H1` | **Exclusion effective des caches mesurée sur le contenu**, avec contre-épreuve |
| `I1` | Rejeu **idempotent** : `prefsSupprimees == 0` au second passage |
| `J1` | Périmètre / hors-périmètre / **moyens de récupération** (instantané intact) |
| `J2` | Instantané **sans périmètre ⇒ zéro suppression** |
| `J2-bis` | **TÉMOIN DISCRIMINANT** : même scénario **avec** périmètre ⇒ suppression |
| `J3` | **Échec provoqué** (répertoire au nom du fichier) ⇒ `reussie: false`, erreur nommée, instantané conservé, **reprise possible** |
| `J4` | **Cohérence finale** prefs + SQLite + fichiers + `controlerCoherence` |

**Non-régression mesurée** : `restaurateur_test` + `raccordement_backup_test` +
`reprise_restauration_test` → **`+43: All tests passed!`** · `ia_archive_backup`
→ **`+3`** · ARB-39 (legacy + app ouverte) + marqueur ARB-40 → **`+37`** ·
ARB-40 (suspension, interface, valeurs/persistance, jeton) → **`+32`** ·
`test/services/` + `arb39_chemin_legacy` → **`+215`**.

## 14.4 — Ce que ARB-43 NE PROUVE PAS

- **L'atomicité native entre supports** : elle n'existe pas, et rien ici ne la
  prétend. Ce qui est prouvé est la sécurité du **mécanisme de coordination** :
  instantané vérifié, intention persistée, retour arrière rejouable et idempotent.
- **La durabilité physique après coupure d'alimentation.** Une relecture
  immédiate prouve ce que le système de fichiers expose, pas ce que le support
  aura retenu après une coupure.
- **Le comportement sur appareil Android réel** : tout est mesuré sous
  `sqflite_common_ffi` (`[NON REVENDIQUÉ]`).
- **Le chemin d'EXPORT** (`BackupService`) : il n'instancie pas
  `TransactionGlobale`. L'exclusion des caches y est décidée par sa propre liste
  de clés, hors du périmètre de cet arbitrage.

**Fin de l'inscription ARB-43.**
