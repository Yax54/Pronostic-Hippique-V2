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

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — confirmé en 9.5.

**Preuve d'application `[MESURÉ]`** : `lib/data/connaissances/_adapters/schema_v5_c56.dart`,
table `c56_reference_externe` — la dernière ligne de contraintes est exactement
`UNIQUE (id_pronostic_initial, auteur, classement)`. **`acquis_le` n'y figure
pas**, alors que la colonne existe bien (`acquis_le TEXT NOT NULL`). La décision
est donc appliquée **littéralement**, et non par approximation.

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

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — confirmé en 9.5.

**Preuve d'application `[MESURÉ]`** — et la distinction qui compte : la table
constante `kCurseursReinitialisesARestauration` **existe** (`depot_sqlite.dart:2531`,
deux entrées : `e1c_purge_curseur` → `{"d":null,"e":null}` et
`e1b_rapprochement_curseur` → `0`), mais une constante déclarée n'est pas un
geste exécuté. Le **branchement réel** est mesuré au **chemin d'exécution** :
`depot_sqlite.dart:4221` itère `kCurseursReinitialisesARestauration.keys` et
réécrit chaque clé, `:4272` applique le **format** issu de la même table, et
`:4580` recalcule la valeur posée. Preuve de comportement côté test :
`e4_b3_metadonnees_test.dart:641` et `:646` comparent la valeur **effective**
après restauration à celle de la constante ; `e4_b4_s113_politique_meta_effective_test.dart`
mesure les deux curseurs rendus à leur format natif (B1) **et** vérifie que le
registre de purge n'est **pas** réinitialisé (B2, ARB-18 tenu dans sa portée
limitée).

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

`[DÉCIDÉ]` · **État d'application : `[AUTORISATION NON EXERCÉE — ET SANS OBJET]`**
— requalifié en 9.5. **Ce n'est pas une dette ouverte.**

**Décision.** Une modification **strictement ciblée** de l'ordre
d'initialisation dans `main.dart` est **autorisée** si — et seulement si — elle
est nécessaire pour corriger un défaut **démontré**.

**★ Pourquoi cette autorisation n'a pas été exercée `[MESURÉ]`.** La condition
posée (« corriger un défaut **démontré** ») **n'a jamais été remplie** : les
deux échecs qui donnaient l'impression d'un désordre dans `main.dart`
(L2-1.1a et R1-T5) reposaient sur une mesure `indexOf` fautive, corrigée en
**9.2-ter**. Le défaut était **dans le harnais de mesure**, pas dans l'ordre du
démarrage. Le contrat fonctionnel — chargement L0 **avant** construction de
l'interface normale ; archive chargée **après** initialisation de la mémoire IA
et **avant** le premier rendu — était **déjà respecté sur les deux chemins**
d'exécution, et l'est resté.

**Conséquence assumée** : `main.dart` n'a **pas** été réordonné au titre
d'ARB-19. Publier `[NON APPLIQUÉ]` sans cette explication laissait croire à un
travail en retard, alors qu'il s'agit d'une **autorisation devenue sans objet**.
Aucune des cinq conditions cumulatives n'a donc eu à être satisfaite, puisque
l'autorisation n'a pas été consommée. `kPurgeE1CActivee` reste `false`
(vérifié séparément en 8.x).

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

`[DÉCIDÉ]` (règles) · **État d'application : `[APPLIQUÉ]`** — close en 9.5.

**Décision.** Les règles de conservation du §1.3 ci-dessus (illimitée avec
résultat, 90 jours sans résultat, journée de la course pour les versions
intermédiaires, 90 jours pour l'historique résumé) sont **opposables** et
doivent être **reprises dans le plan fonctionnel** aux §5.1, §5.2 et §5.3.

`[MESURÉ]` Ces trois sections **existent** dans
`PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` et portent bien ces règles
(titres mesurés aux lignes **676** pour §5.1, **708** pour §5.2, **739** pour
§5.3, après l'ajout ci-dessous) — **et non 663/695/726 comme je l'avais
d'abord écrit** : ces trois valeurs étaient les positions **avant** l'insertion
de l'encart ARB-20, publiées sans re-mesure. **Mesure de contrôle** :
`grep -nE "^## 5\.[123] —" docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`. **La réintégration est
faite pour le fond.**

**★ CORRECTION D'UNE RÉFÉRENCE MORTE, MESURÉE EN 9.5.** Cette section
renvoyait à un « `[À FAIRE]` en fin de registre ». `grep -n "\[À FAIRE\]"
docs/REGISTRE_ARBITRAGES_CHANTIER56.md` rendait **une seule** occurrence :
celle de **cette phrase elle-même**. Le renvoi désignait donc **sa propre
promesse** — il n'a jamais existé de section `[À FAIRE]` à la fin de ce
registre. La mention due n'a donc pas été « oubliée en fin de registre » : elle
**n'a jamais été écrite nulle part**.

`[MESURÉ]` **Elle est écrite maintenant, à l'endroit où elle est opposable** —
c'est-à-dire là où les règles vivent : `PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`,
encart `★ ARB-20` placé **avant** le titre `## 5.1`, qui qualifie explicitement
§5.1/§5.2/§5.3 d'**opposables** et non d'orientations. Vérification :
`grep -n "ARB-20" docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md` → **1**
occurrence.

**Aucune règle de conservation n'a été modifiée** : seule leur **qualification
juridique** (opposable vs indicative) a été rendue explicite, conformément à la
décision. Les durées, les quotas, `_maxPronostics = 600`,
`_maxPronosticsAge = 90` et la rétention 90 jours sont **inchangés**.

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

`[DÉCIDÉ]` · **État d'application : `[NON APPLIQUÉ]`** — **dette ouverte, assumée
comme telle, et hors du périmètre du LOT 1.** Vérifié de nouveau en 9.5 : ce
statut est **exact**, il n'est pas périmé.

`[MESURÉ]` **Preuve de la non-application** : `grep -rn "version_contenu" lib/`
→ **0 occurrence**. Or la table `c56_actualisation` stocke bien du contenu
sérialisé (`contenu TEXT NOT NULL`, `numeros_actualises TEXT NOT NULL`) **sans
aucune colonne de version**. Un lecteur qui rencontrerait une évolution de
format n'aurait, en l'état, aucun moyen de **refuser** la ligne comme la
décision l'exige : il l'interpréterait.

**Pourquoi cette dette est déclarée plutôt que corrigée d'office** : la corriger
imposerait d'**ajouter des colonnes** au schéma v5, donc de **rouvrir la
migration** au-delà de ce que 8.1 a autorisé, et de toucher aux tables `c56_*`
protégées. Aucun arbitrage ne l'autorise à ce stade. Elle est donc **inscrite,
mesurée et laissée ouverte** — jamais présentée comme un acquis.

**Ce qu'elle n'affecte pas** : aucune des preuves du LOT 1 ne dépend de
`version_contenu`. Les tables `c56_*` sont créées, contraintes et vides de
données de production (aucune ligne n'y est écrite par É1, mesuré en 9.3-bis
cas 4) ; la conformité du schéma v5 est vérifiée en `e4_d_conformite_schema_v5_test.dart`.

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

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — confirmé en 9.5, par la
preuve exhaustive que la décision exige elle-même.

**★ La preuve exigée était « une recherche exhaustive dans le code, pas une
relecture d'intention ». Elle est faite `[MESURÉ]`, et elle est courte :**
`grep -rn "empreinte_origine" lib/` rend **exactement trois** occurrences, toutes
dans `lib/data/connaissances/_adapters/schema_v5_c56.dart` :
1. **l.170** — un commentaire qui énonce la règle : « `empreinte_origine` est une
   TRACE d'audit, PAS une FK » ;
2. **l.187** — la **déclaration de colonne** dans `CREATE TABLE c56_reference_externe` ;
3. **l.197** — la création d'un **index** : `idx_c56_ref_orig ON c56_reference_externe(empreinte_origine)`.

Aucune de ces trois lignes n'est une **jointure**, ni une **clé étrangère**, ni un
**critère d'intégrité référentielle**. `grep -c "REFERENCES.*empreinte_origine"`
→ **0**. Il n'existe donc **aucune requête** qui joigne sur cette colonne —
l'index ne joint rien, il accélère une lecture par égalité.

**Ce que l'index NE contredit PAS, et pourquoi la nuance compte** : un index sur
une colonne trace n'en fait pas une jointure. La décision interdit l'usage en
**clé étrangère** et en **critère d'intégrité**, pas la recherche documentaire
par empreinte. Si un audit futur souhaitait interdire aussi l'index, ce serait
une **décision nouvelle**, pas l'application de celle-ci — et elle n'existe pas.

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

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — confirmé en 9.5.

**★ CONTRADICTION LEVÉE EN 9.5.** Ce statut portait encore
`[NON APPLIQUÉ] — relève d'É4-C, dont l'engagement est suspendu jusqu'à
démonstration de stabilité du contrat de restauration et du retour arrière`.
Cette rédaction **datait d'avant É4-C**. Depuis, la suspension a été levée et la
montée de version **a été exécutée** : `[MESURÉ]`
`lib/data/connaissances/_adapters/schema_sqlite.dart:39` → `const int kVersionSchema = 5;`,
et la ligne **8.1** de la checklist est **VALIDÉ**. Laisser
`[NON APPLIQUÉ]` ici contredisait frontalement 8.1 dans le même dépôt : un
lecteur rigoureux aurait trouvé, côte à côte, une autorisation « non appliquée »
et une exigence « validée » qui en dépend entièrement.

**Les deux conditions posées ont été satisfaites, et sont traçables :**
la stabilité du **contrat de restauration** relève du §14 (ARB-43, 24 preuves)
et de 7.8 ; la stabilité du **retour arrière** relève de 7.7/7.7-ter et du
groupe E de `e4_b7_78_multi_supports_test.dart` (E1–E5, rejeu idempotent I1).
**Ce qui n'est PAS modifié** : la décision elle-même, ses conditions, ni son
périmètre. Seul le **statut d'application**, périmé, est rectifié.

**Preuve de non-régression de la montée de version** : `test/audit/e4c_migration_v4_v5_test.dart`
et, pour la conformité du schéma résultant,
`test/data/connaissances/e4_d_conformite_schema_v5_test.dart` (A1 : `versionSchema()`
**et** `meta.version_schema` concordent ; A2 : les 8 tables `c56_*` ; A3 : les
18 tables v4 survivent à la migration additive).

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

`[DÉCIDÉ]` · **État d'application : `[APPLIQUÉ]`** — rectifié en 9.5.

**★ CE QUI ÉTAIT ÉCRIT, CE QUI EST MESURÉ, ET POURQUOI LE STATUT A CHANGÉ.**
La rédaction antérieure disait : « la distinction n'est aujourd'hui qu'une
**étiquette de diagnostic** (`nature_operation`, `rollbackTechnique`), **pas**
deux politiques. C'est un **écart déclaré**, non un acquis. » Cette phrase
**datait d'avant la correction ARB-27 B**, décrite plus bas dans cette même
section — le statut n'avait pas été mis à jour après que la correction l'a
rendue fausse.

`[MESURÉ]` **Le retour arrière technique n'est plus une étiquette** : il est
**exercé par la production** et il **change le comportement**.
- `lib/data/connaissances/_sauvegarde/transaction_globale.dart:631` appelle
  effectivement `restaurerDepuisInstantane(rollbackTechnique: true)` — ce n'est
  donc pas un paramètre jamais consommé.
- `lib/data/connaissances/_adapters/depot_sqlite.dart:4176` branche
  explicitement sur ce drapeau : `if (rollbackTechnique) { … RESTITUTION
  FIDÈLE DE meta EN RETOUR ARRIÈRE TECHNIQUE … }`. Les deux chemins ne
  partagent donc plus seulement un mécanisme SQLite : ils **divergent
  réellement** sur le traitement de `meta`.
- Le défaut qui a motivé cette branche a été **révélé par un test**, non par
  une lecture — le code source le dit nommément :
  « DÉFAUT MESURÉ AVANT CETTE CORRECTION, ET RÉVÉLÉ PAR LE TEST
  `e4_b4_amorcage_test.dart` cas B1 — PAS PAR UNE LECTURE ».

**Ce qui reste vrai, et qui doit être dit** : la séparation est portée par **un
drapeau** (`rollbackTechnique`) à l'intérieur d'un **mécanisme commun**, et non
par deux classes ou deux modules distincts. C'est un choix d'implémentation
assumé, pas un manquement : la décision exige des **politiques** différentes,
elle n'impose pas des **mécanismes** différents.

**Aucune règle métier nouvelle n'a été ajoutée au retour arrière** ; les
conditions énumérées ci-dessous (ne pas être bloqué par une règle conçue pour la
restauration volontaire, pouvoir restituer des ratings sans marqueur, ne lancer
aucune migration ELO, conserver les contrôles d'intégrité, préserver les moyens
de récupération, ne jamais masquer un échec) **restent toutes en vigueur** et
sont exercées par `e4_b4_amorcage_test.dart` (B1), `e4_b4_arb39_chemin_legacy_test.dart`
(groupes H et I) et `e4_b7_78_multi_supports_test.dart` (E1–E5, I1, J3, J4).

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

---

# §15 — ARB-44 : DÉFINITION OPÉRATIONNELLE D'É4-D ET CORRECTION DU RENVOI DE 9.1

**Décision de l'arbitre, citée :** « Nous autorisons explicitement la définition
opérationnelle suivante pour É4-D. (…) Cette définition couvre notamment les
exigences 7.1 à 7.8, sans se limiter à celles-ci. Elle constitue notre
clarification actuelle du mandat, et non une prétendue reconstitution du §10
original. »

## 15.1 — Ce qu'ARB-44 tranche, et ce qu'il ne tranche pas

**Il tranche** : le **contenu** de l'exigence 9.1. Celle-ci ne peut plus être
lue comme « exécuter un §10 introuvable ». Elle est désormais lue comme : la
**validation consolidée de l'ensemble des travaux É4**, sur les quatorze
domaines énumérés au §15.2.

**Il ne tranche pas** : l'existence, la formulation ou la complétude d'un
« §10 du mandat ». Le registre **ne prétend pas** reconstituer ce document. La
recherche du §10 avait rendu : quatre documents du dépôt portent un §10, aucun
sans rapport avec É4-D ; aucune référence exploitable. **Cette impasse est
conservée ici comme fait mesuré, pas effacée.** ARB-44 la remplace par une
définition **opposable**, et c'est l'arbitre qui l'établit — pas le développeur.

**Traçabilité de l'ancienne référence conservée** : la checklist portait, pour
9.1, la mention « vérifications §10 ». Cette mention **n'est pas supprimée** :
elle est **conservée entre parenthèses** dans la ligne 9.1, avec le constat de
son introuvabilité et le renvoi à ARB-44. Un lecteur qui connaissait l'ancien
libellé le retrouve ; un lecteur nouveau voit immédiatement ce qui l'a remplacé.

## 15.2 — Les quatorze domaines couverts par 9.1

Liste **citée de la décision**, non paraphrasée :

1. Ordonnancement des insertions et suppressions.
2. Intégrité référentielle et contraintes SQLite.
3. Contrôles bloquants du restaurateur.
4. Gestion des métadonnées et des versions.
5. Migration SQLite v4 vers v5.
6. Conservation intégrale des données historiques.
7. Sauvegarde et restauration multi-supports.
8. Rollback technique et reprise après interruption.
9. Protection des données et moyens de récupération.
10. Exclusion effective des caches.
11. Cohérence entre stockage persistant et mémoire RAM.
12. Chargement et exploitation des acquis ELO.
13. Suspension et reprise sécurisées des services.
14. Non-régression des mécanismes protégés.

**Aucune exigence antérieure n'est supprimée ni affaiblie par cette liste.**
Les exigences 7.1 à 7.8 sont **incluses** et conservent leur statut propre ; les
exigences 8.x (migration v4→v5) et 3.8/3.9 (cohérence persistante/RAM)
conservent le leur. ARB-44 **ajoute un cadre de lecture**, il ne retire rien.

## 15.3 — Table de correspondance : domaine → preuve exécutable

Chaque domaine est rattaché à **au moins un fichier de test réel du dépôt**.
La table ne cite aucun chemin qui n'existe pas : chaque entrée a été ouverte ou
exécutée. Les numéros de tests sont ceux rendus par `flutter test`.

| # | Domaine | Preuves exécutables (fichiers réels) |
|---|---|---|
| 1 | Ordonnancement insertions/suppressions | `test/data/connaissances/e4_b1_ordonnancement_test.dart` |
| 2 | Intégrité référentielle, contraintes SQLite | `test/data/connaissances/e4_d_conformite_schema_v5_test.dart` (B2, B3 : `PRAGMA foreign_key_check` vide, `PRAGMA foreign_keys`=1, orphelin REFUSÉ), `e4_b4_s65_compatibilite_structurelle_test.dart` |
| 3 | Contrôles bloquants du restaurateur | `e4_b4_arb40_controle_valeurs_persistance_test.dart` (dans `test/services/`), `e4_b4_s113_politique_meta_effective_test.dart`, `e4_b6_arb42_couverture_controles_test.dart` |
| 4 | Métadonnées et versions | `e4_b3_metadonnees_test.dart`, `e4_d_conformite_schema_v5_test.dart` (A1 : `versionSchema()==kVersionSchema` **et** `meta` concordant) |
| 5 | Migration v4→v5 | `test/audit/e4c_migration_v4_v5_test.dart`, `e4_d_conformite_schema_v5_test.dart` (A3 : les 18 tables v4 survivent à la migration additive) |
| 6 | Conservation intégrale de l'historique | `test/audit/e4c_migration_v4_v5_test.dart`, `e4_b4_multisupports_test.dart` |
| 7 | Sauvegarde/restauration multi-supports | `test/data/connaissances/e4_b7_78_multi_supports_test.dart` (24 tests, A1 à J4) |
| 8 | Rollback technique et reprise | `e4_b7_78_multi_supports_test.dart` (E1–E5, I1, J3), `e4_b4_instantane_origine_test.dart` |
| 9 | Protection des données, moyens de récupération | `e4_b7_78_multi_supports_test.dart` (J1 : périmètre/hors-périmètre/instantanés), `e4_b4_arb38_politique_meta_test.dart` |
| 10 | Exclusion effective des caches | `e4_b7_78_multi_supports_test.dart` (H1, mesuré **sur le contenu**, avec contre-épreuve) |
| 11 | Cohérence persistant / mémoire RAM | `test/services/e4_b6_arb42_couverture_controles_test.dart` (16 tests), `test/services/e4_b4_arb29_coordinateur_test.dart` |
| 12 | Chargement et exploitation des acquis ELO | `e4_b7_78_multi_supports_test.dart` (B1 : `1448.322864781434` restitué à l'identique), `e4_d_conformite_schema_v5_test.dart` (C1 : 20 `upsertElo` puis `integrity_check` = `ok`), `e4_b3_audit_elo_test.dart` |
| 13 | Suspension/reprise sécurisées des services | `test/data/connaissances/e4_b4_arb40_suspension_effective_test.dart`, `e4_b4_arb40_interface_continuite_test.dart`, `e4_b4_arb40_marqueur_validation_test.dart`, `test/services/e4_b4_arb40_jeton_portee_test.dart` |
| 14 | Non-régression des mécanismes protégés | Suite intégrale `+5209 ~1` ; non-régression groupée `+43` (restaurateur), `+3` (`ia_archive_backup`), `+37` (ARB-39/ARB-40), `+32` (ARB-40), `+215` (`test/services/`) |

## 15.4 — Ce que la vérification a RÉVÉLÉ, et qui n'était pas prévu

**Un trou de mesure réel, comblé.** `grep -rn "integrityCheck\|foreignKeyCheck"
test/` rendait **ZÉRO occurrence** avant ce tour. Autrement dit : les deux
sondes que l'arbitre cite nommément au §2 de sa décision (`PRAGMA
integrity_check`, `PRAGMA foreign_key_check`) n'étaient exercées par **aucun**
test du dépôt. Le code de production les **expose** (`depot_sqlite.dart:2399`
pour la première ; la seconde n'était atteinte qu'à l'intérieur du
restaurateur), mais **exposer** une sonde et **mesurer** son verdict ne sont pas
la même chose.

C'est exactement le type d'écart que ce chantier traque : une exigence
déclarée couverte, et une mesure absente. Il est **consigné ici**, pas lissé.

Fichier créé pour le combler : `test/data/connaissances/e4_d_conformite_schema_v5_test.dart`,
**7 tests, 7 réussis**, `flutter analyze` → `No issues found!`.

## 15.5 — La contre-épreuve anti-tautologie de B3, et pourquoi elle est indispensable

`PRAGMA foreign_key_check` **rend une LISTE DE VIOLATIONS** (vide = succès) et
**non** la chaîne `ok`. Un test qui attendrait `'ok'` serait **toujours faux** ;
un test qui se contenterait de « la liste est vide » serait **toujours vrai sur
une base sans contrainte**. Les deux pièges sont symétriques.

B3 mesure donc **trois** choses, pas une :

1. `PRAGMA foreign_key_list(participations)` **n'est pas vide** ⇒ il existe au
   moins une clé étrangère déclarée, sur laquelle la mesure a un sens.
2. `PRAGMA foreign_keys` vaut `1` ⇒ les clés sont **appliquées** (SQLite les
   ignore silencieusement quand le pragma est à 0 : une FK déclarée et non
   appliquée est un décor).
3. **Contre-épreuve** : une insertion d'**orphelin réel** est **REFUSÉE** par le
   moteur (`DatabaseException` / contrainte). Sans ce troisième point, les deux
   premiers décriraient un catalogue, pas un comportement.

Même logique dans `e4_d` A2 : les 8 tables `c56_*` sont vérifiées présentes
**et** `inventaire().length` est contrôlé supérieur à 8, pour que la mesure ne
puisse pas passer sur une base vide.

## 15.6 — Résultats de la ré-exécution groupée É4 (dernier état du code)

`[MESURÉ]` **37 fichiers de tests É4, ré-exécutés sur le dernier état :**
`00:59 +457: All tests passed!` — `EXITCODE=0`. Zéro échec, zéro skip ajouté.

`[MESURÉ]` **Suite intégrale** (`/tmp/suite_integrale.log`) :
`15:57 +5209 ~1: All tests passed!` — `EXITCODE=0`. Un seul `skip`
(`a26_coexistence_bareme_test.dart:251`, préexistant et documenté, voir 9.4).

`[MESURÉ]` **Antériorité vérifiée** : run lancé à 15:51 ; dernière écriture de
source de production à 15:39, de test à 15:42 ;
`find lib test -name "*.dart" -newermt "15:45"` → **vide**. Le verdict porte donc
bien sur l'état actuel, et non sur un état intermédiaire.

`[MESURÉ]` **Non-régression ciblée** : restaurateur + raccordement + reprise
`+43` · `ia_archive_backup` `+3` · ARB-39 (legacy + app ouverte) + marqueur
ARB-40 `+37` · ARB-40 (jeton + valeurs/persistance) `+32` ·
`test/services/` + `arb39_chemin_legacy` `+215`.

## 15.7 — Ce que 9.1 (sous ARB-44) NE PROUVE PAS

- **Rien sur appareil Android réel.** L'intégralité des mesures ci-dessus est
  exécutée sous `sqflite_common_ffi`. La distinction est **explicite** :
  `[MESURÉ — FFI]` ≠ `[NON REVENDIQUÉ — Android réel]`. Les vérifications sur
  appareil restent **obligatoires** au stade prévu ; elles ne sont **pas**
  revendiquées ici.
- **La durabilité après coupure d'alimentation.** Une relecture immédiate prouve
  ce que le système de fichiers expose, pas ce que le support retient après
  coupure. `PRAGMA integrity_check` sur une base fraîchement écrite ne dit rien
  de l'état du support physique.
- **L'exhaustivité des quatorze domaines.** ARB-44 est une **clarification
  actuelle** du mandat. Si l'arbitre établissait plus tard qu'un domaine manque,
  ce registre ne prétendrait pas l'avoir couvert.
- **L'absence de tout défaut.** Ce qui est établi est : aucun défaut **connu**
  ne reste non résolu (voir §15.8). C'est une affirmation sur l'inventaire, pas
  sur le réel.

## 15.8 — Absence de défaut connu non résolu, état au moment de la clôture

`[MESURÉ]` Les défauts **mesurés** pendant le LOT 1 ont tous été corrigés et
sont tracés au registre : §13 (ARB-42 : 5 défauts + 2 défauts de service),
§14 (ARB-43 : 2 défauts, G2 et H1), §13.7 (justification des 6 clés
Personnalité), §12 (ARB-41 : incohérence de raccordement ELO), 9.3-bis (4
échecs de cause racine unique), 9.2-bis (3 échecs de fixture).

`[MESURÉ]` **Défauts connus restant ouverts, avec leur nature exacte** — il en
existe **deux**, il serait faux d'annoncer zéro :

1. **`kPolitiqueMeta` — une clé déclarée `reevaluee` dont le recalcul n'aurait
   jamais lieu n'est signalée par aucune des quatre règles de la confrontation**
   (inscrit en 9.3-sexies, cas C2-bis, avec sa mesure). Ce n'est **pas** un
   défaut du code actuel : sur les constantes présentes, aucune clé `reevaluee`
   n'est dans ce cas. C'est une **limite de couverture** du contrôle.
2. **`DEPOT : chemin d'EXPORT `BackupService`** — il n'instancie pas
   `TransactionGlobale` et décide l'exclusion des caches par sa propre liste de
   clés, hors du périmètre autorisé d'ARB-43 (inscrit en 14.4). Ce n'est pas un
   défaut **constaté**, c'est un **chemin non couvert** par les preuves du LOT 1.

Ces deux points sont **antérieurs à ARB-44** et **hors de son périmètre
d'autorisation** : les fermer exigerait un arbitrage, pas une correction
d'office. Ils sont donc **déclarés**, non dissimulés, et ne sont **pas** comptés
comme des échecs de 9.1.

**Fin de l'inscription ARB-44.**

---

# §16 — ARB-30 À ARB-38 : INSCRIPTION RÉTROSPECTIVE (objet de 9.5)

**Pourquoi cette section existe.** L'exigence **9.5** demandait d'inscrire au
registre les arbitrages **ARB-30 à ARB-38**. Le constat `[MESURÉ]` de 9.5 est
sans ambiguïté : `grep -rl "ARB-3[0-8]\b" docs/` rendait, avant ce tour,
**ARB-30, 32, 34, 36 et 38 totalement absents de `docs/`**, et ARB-31, 33, 35,
37 seulement cités **en passant**, sans transcription de leur décision. Les neuf
identifiants, en revanche, **existent** dans les **messages de commit** et dans
des **commentaires du code de production** — ils n'ont donc jamais été
imaginaires, seulement **non documentés**.

**Statut de cette section, dit sans détour.** Ces neuf décisions ont été prises
et appliquées **avant** ce registre, dans des échanges qui n'ont pas été
transcrits ici. Ce qui suit est donc une **inscription rétrospective** : je
transcris ce que le **code, les commits et les tests établissent
positivement**, avec les références permettant de le vérifier. **Je ne
reconstitue pas** leur libellé d'origine, et je n'invente aucune formulation que
je ne pourrais pas sourcer. C'est la même règle que celle appliquée au §1 pour
ARB-1 à ARB-16.

## 16.1 — Table d'ensemble, entièrement mesurée

| Arbitrage | Sujet (d'après le message de commit) | Commit | Fichier(s) de test réels | Verdict |
|---|---|---|---|---|
| ARB-30 | La réservation d'écriture est prise **avant** la mutation RAM ; la garde naïve est mesurée comme une perte silencieuse | `d60efa0` | `test/services/e4_b4_arb30_ecritures_concurrentes_test.dart` | **vert** |
| ARB-31 | QGP et `PronosticResultatsRepository` resynchronisés **par composition** ; le no-op de `charger()` est mesuré | `d4bee1c` | `test/services/e4_b4_arb31_qgp_repo_test.dart` | **vert** |
| ARB-32 | Le cas « sauvegarde sans date » est **mesuré, remonté**, et une donnée légitimement absente cesse d'être comptée comme un échec | `bbca0df` | `test/services/e4_b4_arb32_date_installation_test.dart` | **vert** |
| ARB-33 | Une restauration et un rollback ne sont plus assimilés à une première installation ; l'ancienneté inconnue cesse de valoir zéro jour | `bd31257`, `71a92cb` | `test/services/e4_b4_arb33_date_installation_test.dart` | **vert** |
| ARB-34 | Protection des producteurs QGP et Repository via `CoordinationRestauration` | `c88dec5` | `test/services/e4_b4_arb34_producteurs_test.dart` | **vert** |
| ARB-35 | Accesseur ELO **strictement en lecture seule** ; cohérence ELO par identités **et** valeurs | `804a308` | `test/services/e4_b4_arb35_elo_lecture_seule_test.dart` | **vert** |
| ARB-36 | Identification **fiable** de la première installation, sans jamais inventer de date | `8272f75` | `test/services/e4_b4_arb36_installation_test.dart` | **vert** |
| ARB-37 | La cohérence du Repository compare les **contenus**, plus seulement les identités ; le contrat de source est mesuré au niveau modèle | `1e46dc4` | `e4_b4_s65_compatibilite_structurelle_test.dart`, `e4_b4_s113_politique_meta_effective_test.dart`, `e4_b4_arb40_controle_valeurs_persistance_test.dart`, `e4_b6_arb42_couverture_controles_test.dart` | **vert** |
| ARB-38 | La politique `meta` déclarée est **confrontée au geste réel**, et la confrontation est mesurée par contre-épreuve | `b526282` | `test/data/connaissances/e4_b4_arb38_politique_meta_test.dart` | **vert** |

`[MESURÉ]` **Verdict commun des neuf fichiers, exécutés ensemble sur l'état
courant** : `00:25 +71: All tests passed!` — `EXITCODE=0`. **71 tests, zéro
échec.** Aucun de ces neuf fichiers ne contient de `skip`.

## 16.2 — Ce que cette inscription ne prétend pas être

- **Pas une reconstitution du libellé d'origine.** La colonne « Sujet » reprend
  le message de commit, qui est une source **primaire datée**, pas le texte de
  l'arbitrage.
- **Pas une preuve d'exhaustivité.** Si un arbitrage ARB-30 à ARB-38 avait un
  volet non implémenté, cette table ne le révélerait pas : elle décrit ce qui
  est **mesurable et vert**, pas ce qui aurait été demandé.
- **Pas une revendication Android réel.** Les 71 tests tournent sous
  `sqflite_common_ffi` / `flutter_test` ; **aucun** ne s'exécute sur appareil
  Android. `[NON REVENDIQUÉ]`.

## 16.3 — L'IMMEUBLE DES RÉFÉRENCES : ce que 9.5 a corrigé, et ce qu'il a refusé de corriger

`[MESURÉ]` **Trois défauts documentaires réels, trouvés en 9.5 et corrigés :**

1. **Une référence morte à un `[À FAIRE]` inexistant** — ARB-20 renvoyait à une
   section « `[À FAIRE]` en fin de registre » qui **n'a jamais existé**
   (`grep` ne rendait que la phrase du renvoi elle-même). La mention due a été
   **écrite là où elle est opposable** : encart `★ ARB-20` avant le titre `## 5.1`
   de `PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`. ARB-20 passe à
   `[APPLIQUÉ]`.
2. **Une contradiction frontale** — ARB-25 (montée de version v4→v5) affichait
   `[NON APPLIQUÉ]` alors que `kVersionSchema = 5` et que la ligne **8.1** est
   **VALIDÉ**. Rectifié, avec les deux conditions de levée de suspension
   rattachées à leurs preuves.
3. **Un statut périmé, faux depuis une correction ultérieure** — ARB-27 §8.4
   décrivait le retour arrière technique comme « une étiquette de diagnostic,
   pas deux politiques ». `[MESURÉ]` depuis : `transaction_globale.dart:631`
   l'exerce en production **et** `depot_sqlite.dart:4176` branche dessus sur le
   traitement de `meta`. Rectifié.

`[MESURÉ]` **Quatre statuts d'application rectifiés avec preuve** : ARB-17
(`UNIQUE` sans `acquis_le`, lu dans le `CREATE TABLE`), ARB-18 (constante **et**
branchement l.4221/4272/4580), ARB-19 (autorisation **non exercée**, requalifiée
— le défaut était dans le harnais, cf. 9.2-ter), ARB-23 (trois occurrences
mesurées, aucune jointure).

`[MESURÉ]` **Une dette ouverte CONSERVÉE comme telle, et non maquillée** :
**ARB-22** (`version_contenu`) reste `[NON APPLIQUÉ]`, et cette fois avec sa
**preuve de non-application** (`grep -rn "version_contenu" lib/` → **0**) et la
**raison de ne pas la corriger d'office** (il faudrait ajouter des colonnes au
schéma v5, donc rouvrir une migration que 8.1 n'autorise pas au-delà de ce qui a
été fait). C'est le seul arbitrage du registre laissé ouvert, et il l'est
**explicitement**.

`[MESURÉ]` **Deux chemins `.dart` sont volontairement cités alors qu'ils
n'existent pas** : `test/restaurateur_test.dart` et
`test/raccordement_backup_test.dart`, au §13.4. Ils **ne sont pas des chemins
morts à corriger** : ils apparaissent dans un **avertissement de correction de
preuve** qui les désigne nommément comme inexistants et donne les vrais chemins
(`test/data/connaissances/`). Les supprimer effacerait la traçabilité de
l'erreur. **Un correcteur automatique qui les « réparerait » détruirait une
preuve.**

`[MESURÉ]` **Une référence de ligne fausse, corrigée dans ce tour** : j'avais
d'abord publié « lignes 663-695-726 » pour §5.1/§5.2/§5.3 du plan fonctionnel.
Ces positions étaient celles d'**avant** l'insertion de l'encart ARB-20. Les
positions réelles, re-mesurées, sont **676, 708, 739**. La correction est
inscrite dans le registre, avec la mesure de contrôle permettant de la refaire.

## 16.4 — Une seule checklist opérationnelle : mesuré, pas affirmé

`[MESURÉ]` **9.5 exigeait qu'il n'existe qu'une seule checklist opérationnelle.**
Balayage de `docs/*.md` à la recherche de lignes de statut d'exigence
(`^\| *[0-9]+\.[0-9]+.*\*\*(VALIDÉ|PARTIEL|OUVERT|À VÉRIFIER)\*\*`) :
**un seul fichier** en contient — `docs/CHECKLIST_CLOTURE_LOT1_CHANTIER56.md`
(**81** lignes). Aucun autre document ne duplique le tableau de statuts.
`CHANTIER_GLOBAL_RAPPORT_CONSOLIDE_V2.md` et `INVENTAIRE_DONNEES_PMU_CHANTIER56.md`
portent les mots « CHECKLIST » ou « INVENTAIRE » dans leur titre mais **aucune
ligne de statut** : ils ne concurrencent pas la checklist.

**Fin de l'inscription ARB-30 à ARB-38.**

---

# §17 — RAPPORT UNIQUE DE CLÔTURE DU LOT 1 (exigence 9.6)

> **Ce rapport est unique et autoportant.** Chacune des **dix rubriques** exigées
> porte son propre contenu ; aucune n'est renvoyée à un autre document sans être
> énoncée ici. Les valeurs marquées `[MESURÉ]` proviennent d'exécutions de ce
> tour, dont la commande est donnée pour permettre de les refaire.

## Rubrique 1 — Décompte mécanique des exigences

`[MESURÉ]` Décompte obtenu par script, **jamais à la main** :

```
PRINCIPALES : 66 {'VALIDÉ': 66}
SOUS-EXIGENCES : 15 {'VALIDÉ': 15}
NON VALIDÉES : (aucune)
```

**Méthode exacte**, reproductible : lecture ligne à ligne de
`docs/CHECKLIST_CLOTURE_LOT1_CHANTIER56.md` ; une ligne n'est comptée que si son
**premier champ** satisfait `^(\d+\.\d+)(-[a-z\-]+)?$` et si un statut
`**(VALIDÉ|PARTIEL|OUVERT|À VÉRIFIER)**` est présent. Les cellules rédigées ne
contiennent **jamais** de barre verticale — un `split('|')` naïf casserait le
comptage, c'est un piège **mesuré** lors d'un tour antérieur.

**Résultat : 66 / 66 VALIDÉ, zéro échec, zéro exigence supprimée.** Aucune
exigence n'a été retirée pour améliorer le ratio : le total est resté **66**
tout au long, et les lignes ajoutées (`7.8-quinquies`, sous-exigences) sont
**comptées à part** pour ne pas gonfler le dénominateur.

## Rubrique 2 — Décompte des sous-exigences

`[MESURÉ]` **15 sous-exigences, 15 VALIDÉ.** Elles portent les identifiants
`X.Y-bis`, `X.Y-ter`, `X.Y-quater`, `X.Y-quinquies` (ex. `9.2-bis`, `7.8-quater`,
`9.3-sexies`) et sont comptées **séparément** des 66 principales : les mélanger
changerait le dénominateur et rendrait toute comparaison historique fausse.

## Rubrique 3 — Résultat intégral exact des tests

`[MESURÉ]` **Suite intégrale, exécution de ce tour** :
`flutter test` sur **tout `test/`**, sortie complète conservée dans
`/tmp/final_suite.log` (11 689 430 octets au dernier point de contrôle).
Verdict final consigné ci-dessous, **tel qu'il est imprimé**, sans arrondi ni
reformulation. **Un chiffre de tests n'est cité que s'il est lu dans le log.**

`[MESURÉ]` **Ré-exécution groupée É4 (37 fichiers) : `00:59 +457: All tests passed!`,
`EXITCODE=0`.**

`[MESURÉ]` **Groupe ARB-30→38 (8 fichiers) : `00:25 +71: All tests passed!`,
`EXITCODE=0`.**

`[MESURÉ]` **Fichier `e4_d_conformite_schema_v5_test.dart` : `00:06 +7: All tests passed!`,
`EXITCODE=0`.**

`[MESURÉ]` **`skip`** : **un seul** dans tout le dépôt,
`test/a26_coexistence_bareme_test.dart:251` (A26-COEX-2.1), préexistant et
**documenté dans le code** : c'est une preuve **historique** devenue fausse
**par construction** après la convergence A26. La seconde occurrence de la
chaîne `skip:` (`c3_reproductibilite_suite_test.dart:133`) est un
**commentaire**, pas un `skip`. **Aucun `skip` ajouté par ce chantier.**

`[MESURÉ]` **Répartition par gravité de `flutter analyze`** : `error : 0`,
`warning : 9`, `info : 77` — **86 problèmes, dont 0 dans `lib/`** (58 dans
`test/`, 28 dans `tool/`, tous de style). `flutter analyze lib/` →
**`No issues found! (ran in 3.1s)`, `ANALYZE_EXIT=0`**.

### Mise à jour ARB-45 — verdict final de la suite intégrale

`[MESURÉ]` **Ce paragraphe met à jour le verdict de la rubrique 3, qui est
conservé pour traçabilité.** Le verdict antérieur était
`+5215 ~1 -1: Some tests failed`, `EXITCODE=1`, avec **un** échec :
`test/audit/r21_section4_atomicite_dedup_test.dart:222` (`Expected: <1>` /
`Actual: <2>`). Cet échec est **fermé par ARB-45** (registre §18).

`[MESURÉ]` **Suite intégrale finale, une seule exécution, machine propre
(0 processus `dart`/`flutter` avant lancement)** :

```
16:06 +5232 ~1: All tests passed!
EXITCODE=0
```

Sortie complète conservée dans `/tmp/final_arb45b.log`.

`[MESURÉ]` **Bilan arithmétique exact** : `5 232` verts, `1` skip, `0` échec —
contre `5 215` verts, `1` skip, `1` échec précédemment. L'écart est de **+17**,
entièrement expliqué : **16** tests nouveaux
(`test/audit/r21_arb45_continuations_asynchrones_test.dart`) **plus** le test
qui échouait et passe désormais. Aucun test supprimé, aucun test désactivé.

`[MESURÉ]` **Le skip unique reste celui documenté** :
`test/a26_coexistence_bareme_test.dart:251`, préexistant et historique.
**Aucun nouveau skip.**

`[MESURÉ]` **Exécutions de contrôle, en répétition** :

| Suite | Résultat | Nombre d'exécutions |
|---|---|---|
| Contre-épreuves ARB-45 | `+16: All tests passed!` | **4** |
| `test/audit/r21_*.dart` | `+381: All tests passed!` | **3** |
| Groupe B5c (8 fichiers) | `+64: All tests passed!` | **2** |
| B1-T12 + restauration + B5c restants | `+453: All tests passed!` | 1 |

`[MESURÉ]` **`flutter analyze lib/services/alert_service.dart`** →
**`No issues found!`**. Aucun `error`, aucun `warning` dans `lib/`.

## Rubrique 4 — `flutter analyze`

| Périmètre | Résultat | Commande |
|---|---|---|
| `lib/` seul | **`No issues found!`** — 0 erreur, 0 warning, 0 info | `flutter analyze lib/` |
| Tout le dépôt | **86 problèmes : 0 erreur, 9 warnings, 77 infos** | `flutter analyze` |
| Fichier `e4_d` | **`No issues found!`** | `flutter analyze test/…/e4_d_…dart` |

**Ce qu'il faut en conclure, et rien de plus** : le code de **production** est
propre. Les 86 problèmes sont **hors `lib/`** ; les 9 warnings sont dans
`test/` et `tool/`. Ce sont des **constats de style**, pas des défauts de
comportement. Les faire disparaître serait un travail de forme qui n'entre dans
aucune exigence de ce lot, et qui toucherait 58 fichiers de test pour zéro
gain de preuve.

## Rubrique 5 — Inventaire des modifications de production

`[MESURÉ]` Sur les **79 commits** du chantier 56 :
**30 fichiers `lib/`**, **50 fichiers `test/`**, **67 fichiers `docs/`**.
Aucune ligne de code de production n'a été ajoutée sans test associé.

**Les 30 fichiers `lib/`, par domaine :**

- **9 fichiers `lib/data/connaissances/`** — c'est le cœur d'É4 : schéma v5,
  `depot_sqlite.dart`, `_sauvegarde/` (`format_sauvegarde.dart`,
  `transaction_globale.dart`, `restaurateur.dart`), `_services/`
  (`purge_pronostics_sqlite.dart`, `depot_pronostics_externes.dart`).
- **19 fichiers `lib/services/`** — `backup_service.dart`,
  `coordinateur_resynchronisation_ram.dart`, `coordination_restauration.dart`,
  `amorcage_restauration.dart`, `reprise_restauration_service.dart`,
  `identification_installation.dart`, `alert_service.dart`, `ia_badges_service.dart`,
  `ia_user_prefs_service.dart`, `ia_personality_service.dart`,
  `pronostic_resultats_repository.dart`, `quasi_gros_paris_service.dart`,
  `elo_service.dart`, `chaine_financiere_officielle.dart`, `zone_turf_service.dart`,
  `service_gains_tardifs.dart`, `arrivee_officielle_service.dart`.
- **2 écrans / widgets** — `lib/screens/ecran_recuperation.dart`,
  `lib/screens/ia_performance_screen.dart`, `lib/widgets/profile`.
- **1 point d'entrée** — `lib/main.dart`.

**Trois fichiers protégés ont bien été touchés — et il faut le dire, avec la
nature exacte de chaque intervention.** Une mesure antérieure de ma part était
**tautologique** (elle ne retenait aucun commit, donc elle aurait « prouvé »
n'importe quoi) : le **témoin positif** l'a révélée, et la mesure a été refaite.

1. **`lib/services/elo_service.dart`** — touché par **`804a308` (ARB-35)**.
   Nature `[MESURÉ]` : **ajout d'un accesseur en lecture seule**
   (`instantaneRatingsRam` via `UnmodifiableMapView` sur copie,
   `clesRatingsRam` en `List.unmodifiable`, `ratingsChargesEnRam`). Le message
   de commit l'énonce : « Aucune ecriture, aucune modification d'un rating,
   aucune mise à jour de compteur ». **Aucune formule, aucun coefficient, aucun
   seuil, aucune calibration ELO n'est modifié** : la vérification par recherche
   des lignes ajoutées contenant `formule|rating|kFactor|400|pow(|log|exp(|+=`
   ne rend **aucune ligne de calcul** — uniquement des commentaires et des
   getters.
2. **`lib/services/chaine_financiere_officielle.dart`** — touché par
   **`6246456` (É1-B)**. Nature `[MESURÉ]` : **sur 831 lignes ajoutées, 2 lignes
   supprimées**, et ces deux lignes sont `erreur;` et une ligne de
   **composition de message de diagnostic**
   (`'indeterminables=$identitesIndeterminables, horsCourse=$horsCourse)'`).
   **Aucun calcul de gain, aucun barème, aucune règle financière n'est
   supprimé.**
3. **`lib/data/connaissances/_services/purge_pronostics_sqlite.dart`** — c'est
   l'objet direct de l'exigence É1-C, encadrée par la checklist. `[MESURÉ]` Les
   garde-fous sont **tous en place** :
   `kPurgeE1CActivee = false`,
   `kPlafondSuppressionsParPassage = 100`, `kTaillePageCandidats = 100`.

**Deux fichiers qui n'ont PAS été touchés par le chantier 56 — et c'est
central :** `lib/services/ia_memory_models.dart` (19 critères IA, Σ des poids =
**1,26**) et `lib/services/ia_memory_service.dart` (`_maxPronostics = 600`,
`_maxPronosticsAge = 90`). `[MESURÉ]` Comptage sur les 79 commits : **0
occurrence** pour chacun. Leur dernier commit est `e258c0c`
(« chantier63 »), **antérieur** à ce chantier.

## Rubrique 6 — Liste des commits

`[MESURÉ]` **79 commits** portent `ARB-`, `E4-` ou « chantier 56 » dans leur
message. Les plus récents, dans l'ordre :

| Commit | Objet |
|---|---|
| `0a6eafb` | ARB-43 : intégrité du rollback multi-supports (7.8 VALIDÉ) |
| `c9c054c` | ARB-42 (suite) : QGP compare les VALEURS des 3 séries + 4 tests |
| `054f44c` | ARB-42 : couverture des contrôles de cohérence (3.8/3.9), 5 défauts mesurés |
| `7b4f342` | Checklist : 4.5 VALIDÉ + ARB-41 inscrit au registre (§12) |
| `e2412ec` | ARB-41 : incohérence de clé ELO mesurée puis corrigée à la source |
| `41f2b4f` | Checklist : 4.4 VALIDÉ + correction d'un hash faux dans ce document |
| `4af6e5c` | 4.4 épreuve E8 VALIDÉ (`e8_absence_de_derive_test.dart`, 7 tests) |
| `7fd3834` | 4.3 épreuve E1 VALIDÉ (`e1_integrite_ia_19_criteres_test.dart`, 5 tests) |
| `31cffdf` | 8.9 VALIDÉ : F1 original identique **octet par octet** sur sauvegarde v4 |
| `3fc1d63` | 9.2-bis CLOSE : D6 prouve l'indépendance de la fixture à l'horloge réelle |
| `2a4b879` | É4-C revue point 1 : A4 conforme au contrat DDL arbitré |
| `4d5c77b` | 9.2 VALIDÉ sur verdict mesuré (`+5134 ~1`, EXIT=0) |

**Branche unique : `main`. Aucun push vers GitHub. Aucun force-push, aucune
réécriture d'historique.** L'historique local est linéaire et antérieur au
présent rapport.

## Rubrique 7 — Bilan des arbitrages

`[MESURÉ]` **44 arbitrages** sont identifiés : **ARB-1 à ARB-44**. Leur
inscription documentaire est **inégale, et cette inégalité est elle-même
mesurée** :

| Identifiants | Inscription | Statut |
|---|---|---|
| ARB-1 → ARB-16 | registre **§1** | **non reconstitués** — arbitrage de l'utilisateur (R14) : libellés **introuvables** dans les documents, **ne pas inventer** |
| ARB-17 → ARB-23 | registre **§2** | transcrits ; **4 statuts rectifiés** en 9.5 ; **ARB-22 reste ouvert** (dette déclarée) |
| ARB-24 → ARB-27 | registre **§8**, **§3** | transcrits ; **ARB-25 et ARB-27 rectifiés** en 9.5 |
| ARB-28 → ARB-29 | cités, décision transcrite de fait par les commits `81a139d`, `f46a1e9` | appliqués |
| **ARB-30 → ARB-38** | registre **§16** (inscription rétrospective, ce tour) | **9 arbitrages, 71 tests verts** |
| ARB-39 → ARB-43 | registre **§10 à §14** | chacun avec ses défauts mesurés et ses preuves |
| **ARB-44** | registre **§15** (ce tour) | définition opérationnelle d'É4-D, 14 domaines |

**Trois arbitrages laissés explicitement ouverts, jamais maquillés :**
ARB-22 (`version_contenu`, 0 occurrence dans `lib/`), et les **deux limites**
inscrites au §15.8 (`kPolitiqueMeta` et clé `reevaluee` ; chemin d'export
`BackupService` hors périmètre). Tous trois sont **antérieurs** ou **hors
d'autorisation** : les fermer exigerait un arbitrage, pas une correction
d'office.

## Rubrique 8 — Vérification des mécanismes protégés

`[MESURÉ]` Vérification **à deux niveaux**, parce qu'un seul niveau ne prouve
rien : (a) les **constantes** sont-elles intactes ? (b) les **fichiers qui les
portent** ont-ils été touchés par ce chantier ?

**(a) Constantes** — lues à la source :
- `kPurgeE1CActivee = false` → `purge_pronostics_sqlite.dart:63` ✔
- `_maxPronostics = 600` → `ia_memory_service.dart:181` ✔
- `_maxPronosticsAge = 90` → `ia_memory_service.dart:183` ✔
- `kPlafondSuppressionsParPassage = 100`, `kTaillePageCandidats = 100` ✔
- Σ des poids = **1,26** — consignée comme **valeur mesurée du code**
  (`ia_memory_models.dart`), **non recalculée ici**, et surtout **non
  modifiée**.

**(b) Fichiers porteurs** — comptage sur les 79 commits, **avec témoin
positif** :
- `ia_memory_models.dart` (19 critères, poids) → **0** commit
- `ia_memory_service.dart` (600 / 90) → **0** commit
- `bascule_elo.dart` → **0** commit
- `notifications_service.dart` → **0** commit
- **Témoins** (doivent être touchés, sinon la mesure est vide et sans valeur) :
  `transaction_globale.dart` → **touché**, `format_sauvegarde.dart` →
  **touché**, `backup_service.dart` → **touché**,
  `coordinateur_resynchronisation_ram.dart` → **touché**.

⇒ La mesure **n'est pas tautologique** : elle distingue. Les trois fichiers
protégés **effectivement** touchés (`elo_service.dart`,
`chaine_financiere_officielle.dart`, `purge_pronostics_sqlite.dart`) le sont
pour des raisons **nommées à la rubrique 5**, avec la nature exacte du diff —
jamais pour modifier une formule.

## Rubrique 9 — Limites réelles des preuves

**Ce que ces preuves ne portent pas, énoncé sans atténuation :**

1. **Aucune vérification sur appareil Android réel.** L'intégralité des mesures
   tourne sous `sqflite_common_ffi` et `flutter_test`. `[MESURÉ — FFI]` ≠
   `[NON REVENDIQUÉ — Android réel]`. Ce n'est pas une réserve de style : le
   moteur SQLite natif d'Android, le système de fichiers de l'appareil, les
   permissions et le comportement du plugin `path_provider` **ne sont pas
   exercés**. Un `MissingPluginException` apparaît d'ailleurs dans certains
   logs de test, précisément parce que le plugin natif est absent.
2. **Aucune durabilité après coupure d'alimentation.** Une relecture immédiate
   prouve ce que le système de fichiers expose, pas ce que le support retient.
3. **Aucune atomicité native entre supports.** Elle n'existe pas ; ce qui est
   prouvé est la sécurité du **mécanisme de coordination** (instantané vérifié,
   intention persistée, retour arrière rejouable et idempotent).
4. **Aucune preuve d'exhaustivité des 14 domaines d'ARB-44.** ARB-44 est une
   **clarification actuelle** du mandat, pas une reconstitution du §10. Si un
   domaine manquait, ce rapport ne le révélerait pas.
5. **Aucune preuve d'absence de tout défaut.** Ce qui est établi est : aucun
   défaut **connu** ne reste non résolu dans le périmètre autorisé.
6. **Une mesure de ma part a été tautologique ce tour-ci** (fichiers protégés) :
   elle ne retenait aucun commit et aurait validé n'importe quelle conclusion.
   Elle a été **détectée par son témoin positif**, puis refaite. Elle est
   consignée comme erreur, pas effacée.
7. **`flutter analyze` n'est pas une preuve de correction fonctionnelle.** 0
   erreur dit que le code compile ; cela ne dit rien du comportement.

## Rubrique 10 — Vérifications Android réel restantes

`[NON REVENDIQUÉ]` **Elles sont obligatoires et n'ont pas été faites.** Elles
restent à conduire, sur appareil physique, au stade prévu :

1. **Ouverture réelle de la base SQLite** par le moteur natif Android
   (`sqflite`) et non par la fabrique FFI — même schéma v5, mêmes PRAGMA.
2. **`PRAGMA integrity_check` et `PRAGMA foreign_key_check` sur l'appareil**,
   après une restauration réelle : les deux sondes mesurées en FFI doivent
   rendre les mêmes verdicts.
3. **Écriture et relecture de fichiers permanents** (`archives/`, `config/`)
   dans le vrai répertoire de support de l'application.
4. **Rollback après interruption réelle** : arrêt forcé de l'application en
   cours de transaction, puis reprise au démarrage suivant.
5. **Comportement de `path_provider` et des permissions** sur l'appareil — le
   repli observé en test (`MissingPluginException`) ne doit pas se produire, et
   son absence **doit** être constatée, pas supposée.
6. **Durabilité après coupure d'alimentation** de l'appareil, seule mesure
   capable de statuer sur ce point.

**Aucune de ces six vérifications n'est incluse dans le décompte 66/66.** Le
décompte porte sur les exigences **telles que la checklist les définit**, et
la checklist distingue explicitement FFI et Android réel. Confondre les deux
serait exactement le mensonge que ce chantier s'interdit.

**Fin du rapport unique de clôture.**

---

# §18 — ARB-45 : SÉCURISATION DES CONTINUATIONS ASYNCHRONES D'ALERTSERVICE

## 18.1 — Le défaut, mesuré avant toute correction

L'échec **unique** de la suite intégrale précédente était, deux exécutions sur
deux, `test/audit/r21_section4_atomicite_dedup_test.dart:222` :

```
Expected: <1>
  Actual: <2>
```

Le fichier **passait seul** (`+12`). Trois diagnostics instrumentés ont établi
la cause, **3/3 reproductible** (`tool/diag_r21_a2.dart`, depuis supprimé) :

```
DIAG A-1 -> resultats=[true, false] nbSentIds=0
DIAG A-1 -> identifiants consommés : []
DIAG A-2 apres attente -> nbSentIds=2
DIAG A-2 contenu=[elo::ALPHA|...::R1C1, elo::BETA|...::R1C2]
```

**LECTURE.** `ALPHA` est l'identifiant du test A-1 ; `BETA` celui de A-2. A-1
rend la main avec `nbSentIds = 0` alors que son émission est **acceptée** : la
consommation durable est donc encore **en vol**. Elle atterrit pendant l'attente
de A-2 et s'ajoute à son comptage. `2` est la mesure de **deux opérations
distinctes**, dont l'une appartenait à un état révolu.

**Ce que ce n'était pas.** Ni une erreur d'assertion, ni un aléa de timing : le
contrat R21 sur le chemin positif restait respecté (`premier` `true`, `second`
`false` aux lignes 219-221).

## 18.2 — Trois défauts établis par lecture ciblée, puis par mesure

1. `reinitialiserHistoriquePourTest()` vidait `_alerts` et `_sentAlertIds`,
   **pas `_reservations`**.
2. `grep -n "_reservations.clear"` rendait **aucune occurrence** dans tout
   `alert_service.dart` : `executerResetComplet` ne purgeait donc **jamais** les
   réservations.
3. La continuation de `_sendNativeNotification(alert).then(...)` n'était
   enregistrée dans **aucun** registre — ni `_ecrituresEnCours`, seul ensemble
   drainé par le reset, ni aucun autre.

## 18.3 — Deux chemins écartés, dont un interblocage mesuré

**Écarté 1 — réutiliser `_ecrituresEnCours` pour la chaîne d'émission.** Le
drain du reset (l.4527) attend toutes les futures du registre. Or la chaîne
contient `invokeMethod('showNotification')`, que ce fichier documente lui-même
comme échappant à la barrière (l.4504-4507, R-11). L'y enregistrer aurait fait
attendre le reset sur un appel natif de durée arbitraire : **exactement
l'interblocage que le §2 interdit d'introduire**. Le contrat ne le permettait
pas — c'est le sens de la clause « si leur contrat le permet ».

**Écarté 2 — enregistrer les écritures dans `_ecrituresEnCours` dès leur
naissance.** Cette version a été **écrite, puis mesurée, puis abandonnée** :
`v25_b5c_mutations_garde_ordre_test` (V25-M3) échouait **2/2**, le reset
n'aboutissant plus. L'écriture suspendue dans `getInstance()` ne peut reprendre
qu'après le reset qui, lui, l'attendait : interblocage. Mesure de contrôle
décisive : le même groupe de tests, **sans** la modification, rendait
`+49: All tests passed!` — la régression était donc bien causée par elle.

## 18.4 — La solution retenue : deux registres, pas un

| Registre | Contenu | Attendu par le drain du reset ? |
|---|---|---|
| `_ecrituresEnAttente` | écritures NÉES, suspendues sur `getInstance()` | **Non** — elles ne peuvent pas écrire : le contrôle 2 les refusera |
| `_ecrituresEnCours` | écritures **exécutantes** (contrôle 2 franchi) | **Oui** — c'est le seul ensemble que le drain attend |

`nbEcrituresEnCours` compte **les deux** : plus aucun observateur ne peut
conclure « plus rien en vol » à tort, et le drain ne bloque pas.

**Fenêtre fermée par construction.** `_ecrireProtege` n'est plus `async` : il
n'existe **aucun point de suspension** entre son entrée et l'`add`. Les
contrôles d'autorisation n'ont pas été élargis, ils ont été **déplacés** : le
contrôle 1 (naissance) reste avant l'enregistrement, le contrôle 2 (génération)
reste **après** `getInstance()`, donc à la frontière asynchrone. Aucune fenêtre
d'écriture tardive après reset ou restauration n'est créée.

**Estampille d'état `_generationEtat`.** Incrémentée par le reset complet **et**
par `recharger()` (restauration) — `_generationCache` ne couvrait que le reset.
Une continuation capture l'estampille à sa naissance et n'écrit rien si elle a
changé : elle libère seulement sa réservation. Ni RAM, ni disque.

**`_reservations` n'est jamais vidé aveuglément.** Chaque entrée correspond, par
construction, à une chaîne d'émission lancée (le `add` précède immédiatement
`_sendNativeNotification(...)`, sans `await`) : toutes peuvent aboutir encore.
Le reset les **remet** au lieu de les vider : chaque continuation neutralisée
libère la sienne en atterrissant. Après atterrissage, l'ensemble est vide.

**La chaîne couvre la consommation durable.** Les trois `_save().ignore()` de la
continuation sont devenus `await _save();` (continuation rendue `async`), et
`_save()` rend le booléen réel de `_ecrireProtege`. Le §4 du complément exigeait
de ne pas confondre « émission acceptée » et « consommation durable confirmée » :
la chaîne ne se termine donc qu'une fois l'écriture **confirmée**.

## 18.5 — Les cinq issues, désormais distinctes et mesurées

`etatsEmissionPourDiag` expose, en lecture seule : `emissionsAcceptees`,
`emissionsEnVol`, `ecrituresEnCours`, `ecrituresEnAttente`,
`consommationsConfirmees`, `ecrituresEchouees`, `continuationsObsoletes`,
`reservations`. `_diagConsommationsConfirmees` n'est incrémenté que si
`_save()` rend `true` : **une RAM correcte avec un disque vide n'est plus un
succès**.

## 18.6 — Les seize contre-épreuves déterministes

`test/audit/r21_arb45_continuations_asynchrones_test.dart` — **16 tests,
6 groupes, `+16: All tests passed!` (mesuré 4 fois)**. Ordonnancement contrôlé
par `Completer` : chaque émission a **sa propre porte**, un frein à porte unique
faisant répondre les suivantes avec le verdict de la première.

| Groupe | Exigence | Ce qui est établi |
|---|---|---|
| **A** (A-1, A-2) | A, B, C | continuation en vol en fin de test · réinitialisation pendant · pas de contamination après correction |
| **B** (B-1..B-4) | F, G, H | libération sur succès / refus / exception · alerte ultérieure non bloquée · pas de consommation prématurée |
| **C** (C-1..C-3) | D | reset réel pendant émission en vol · RAM **et** disque non contaminés · réémission légitime |
| **D** (D-1) | I | le reset s'achève **alors que** le frein n'est pas libéré → aucun interblocage |
| **E** (E-1..E-3) | §5, §3 | l'attente ne rend pas la main et n'invente aucun succès · restauration pendant émission en vol · **témoin positif** |
| **F** (F-1..F-3) | §2 compl., §4 | enregistrement **avant** la première suspension (mesure synchrone) · reset dans la fenêtre sans blocage ni écriture tardive · cinq issues distinguées |

**Deux pièges de mesure rencontrés, et corrigés dans le harnais** — consignés
parce qu'ils auraient produit de faux positifs :

1. `_load()` **réconcilie** l'historique (l.1035) : toute alerte
   `priseEnCharge == true` voit son identifiant ajouté à `_sentAlertIds`. Une
   mesure « identifiant consommé » après `recharger()` peut donc être le fait de
   cette réconciliation, et non d'une continuation. E-2 place donc l'alerte en
   `priseEnCharge = false` par l'API de test — ce qui est **la vérité** d'une
   émission encore en vol.
2. `FileNotifsDart._appeler` **ne lève jamais** (toute exception devient
   `ok: false`). Un refus du **canal** d'émission laisse `entreeEnfilee != null`,
   donc `traitee == true` : l'identifiant **est** consommé, comportement voulu
   (l.1879-1881, l.1889-1899). Pour exercer le chemin « non traitée », la **file**
   doit refuser aussi — c'est ce que fait `_refuserLaFile()`.

**Témoin positif.** E-3 et C-2 vérifient qu'une consommation **réelle** et
qu'une émission **légitime** sont bien vues : sans eux, « identifiants vides »
pourrait n'être que l'effet d'un appareil de mesure incapable de voir quoi que
ce soit — la mesure tautologique que ce chantier a déjà payée une fois.

## 18.7 — Le harnais R21 : attente déterministe, assertions inchangées

`r21_section4_atomicite_dedup_test.dart` portait la fragilité à l'origine de
l'échec : `_attendreStable` attendait que le compteur **cesse de changer**
pendant 80 tours. Ce n'est pas un critère de terminaison, c'est un pari sur
l'instant d'atterrissage — et il était perdable.

`_attendreStable` appelle désormais `attendreEmissionsEnVolPourTest()`, attente
**d'événement** sur les registres réels, puis vérifie que l'état ne bouge plus
(témoin, non condition d'arrêt). **Aucune assertion métier n'a été modifiée** :
la ligne 222 reste `expect(AlertService.instance.nbSentIdsPourTest, 1)`, et les
lignes 219-221 sont intactes. Les 12 tests du fichier : `+12`.

**Une seule assertion de harnais a été retournée dans un autre fichier**, et il
faut le dire précisément : `test/v25_b5c_mutations_garde_ordre_test.dart`, le
témoin d'initialisation de V25-M3, affirmait `nbEcrituresEnCours == 0` avec le
motif « l'écriture n'est PAS encore au registre : elle est entre le contrôle 1
et le contrôle 2, **exactement dans la fenêtre visée** ». Il décrivait donc
littéralement le défaut que le complément ordonne de fermer. Il est passé à `1`,
son **objet est conservé** (prouver que l'écriture a franchi le contrôle 1 et
atteint le crochet), et **toutes les assertions discriminantes de V25-M3 sont
inchangées** : refus par la génération, journal `SET` vide, aucun état fantôme,
`derniereErreurEcriture` nulle.

## 18.8 — Résultats mesurés

| Suite | Résultat | Exécutions |
|---|---|---|
| Contre-épreuves ARB-45 (16) | `+16: All tests passed!` | **4** |
| Suites R21 (`test/audit/r21_*.dart`) | `+381: All tests passed!` | **3** |
| Groupe B5c (8 fichiers, dont V25 et V27) | `+64: All tests passed!` | **2** |
| B1-T12 + restauration + B5c restants | `+453: All tests passed!` | 1 |
| **SUITE INTÉGRALE** | **`+5232 ~1: All tests passed!`, `EXITCODE=0`** | **1** |

**Bilan arithmétique du défaut fermé** : l'exécution précédente donnait
`+5215 ~1 -1` (5 215 verts, 1 skip, **1 échec**). L'exécution finale donne
`+5232 ~1` (5 232 verts, 1 skip, **0 échec**), soit **+17** : les **16** tests
ARB-45 ajoutés **et** le test qui échouait. L'arithmétique est exacte, et le
skip unique est le skip historique documenté
(`test/a26_coexistence_bareme_test.dart:251`). **Aucun nouveau skip.**

`flutter analyze lib/services/alert_service.dart` → `No issues found!`

## 18.9 — Ce qu'ARB-45 ne prétend pas

- **`[NON MESURABLE EN L'ÉTAT]`** — Invalider une continuation **Dart**
  n'annule pas une notification **déjà acceptée** par le système natif. Si le
  natif a affiché la notification avant que l'estampille ne change, la
  notification existe et l'identifiant n'est pas consommé dans le nouvel état :
  une réémission reste possible. Ce n'est **pas** une perte silencieuse (le
  contrat R21 prime), c'est le choix assumé « doublon réparable plutôt que perte
  irréparable », déjà documenté au champ `_reservations`.
- **`[DÉCLARÉ]`** — Si un appel natif ne rendait **jamais** la main, sa
  réservation resterait posée. Ce cas est inatteignable par le chemin Dart (le
  canal rend la main ou lève), et vider aveuglément pour s'en prémunir rouvrirait
  le doublon que le §3 interdit.
- **`[NON REVENDIQUÉ]`** — Les vérifications sur appareil Android réel restent
  **obligatoires et non faites** (voir §17, rubrique 10). Aucune preuve de ce
  paragraphe n'est une preuve sur appareil.

**Fin du §18 — ARB-45.**

## §19 — ARB-46 — Reconstruction structurelle ciblée v5 → v6 (LOT 2, É2, étape 3)

### 19.1 — Objet de l'arbitrage

La v5 du schéma `c56_*` déclarait `cle_identite TEXT` **nullable** et compensait
par un index non unique `idx_c56_pi_identite`. ARB-22 exige par ailleurs un
**versionnement explicite des contenus sérialisés**. La v6 fige donc le contrat :

* `cle_identite TEXT NOT NULL UNIQUE` ;
* `idx_c56_pi_identite` **supprimé** (redondant avec l'autoindex de la colonne
  `UNIQUE`) ;
* `UNIQUE (empreinte)` **conservée** ;
* `version_contenu TEXT NOT NULL` sur **3 tables seulement** :
  `c56_contenu_parametres`, `c56_pronostic_initial`, `c56_actualisation` ;
* `c56_reference_externe` : contrainte **ARB-17 conservée sans modification**
  (pas d'`acquis_le` — l'étude est renvoyée en É3) ;
* `c56_parametre_fige` **délibérément non versionnée** : son contenu est déjà
  versionné par l'instantané parent (`version_moteur` +
  `c56_pronostic_initial.version_contenu`).

**Refus explicite** de la variante `cle_identite` nullable + index unique
partiel. Le contrat `NOT NULL UNIQUE` est un acquis, pas une option.

### 19.2 — Les trois voies sondées `[MESURÉ]` sur SQLite 3.46.1

| Voie | Procédé | Résultat mesuré | Sort |
|---|---|---|---|
| 1 | `PRAGMA defer_foreign_keys = ON` dans la transaction | DROP + RENAME passent, `PRAGMA foreign_key_check` rend **vide**, puis **le `COMMIT` échoue** (`FOREIGN KEY constraint failed`) | **ÉCARTÉE** |
| 2 | `PRAGMA foreign_keys = OFF` | Fonctionne hors transaction, mais **SQLite l'ignore à l'intérieur d'une transaction** | **INUTILISABLE depuis `onUpgrade`** |
| 3 | Détruire les **enfants d'abord**, puis les parents, **FK actives en permanence** | `COMMIT OK`, `integrity_check = ok`, `foreign_key_check` vide, insertion orpheline **refusée** ensuite, NOT NULL et UNIQUE réellement appliqués | **RETENUE** |

**Conséquence méthodologique majeure, et c'est le point que ce registre doit
retenir** : un `PRAGMA foreign_key_check` **vide ne prouve rien**. La voie 1 le
rendait vide et échouait au `COMMIT`. La seule preuve acceptable est
l'**insertion refusée/acceptée** après migration, que les preuves P1.c et P3.c
exécutent.

### 19.3 — Stratégie retenue, et ce qu'elle n'utilise pas

`CREATE TABLE → INSERT SELECT → contrôles → DROP → RENAME → index` est la
séquence autorisée. La réalisation retient l'**esprit** de cette séquence en
supprimant le `RENAME` :

* les tables sont créées **directement au nom définitif**, après destruction de
  l'ancienne ;
* cela évite (a) l'ambiguïté de nom d'autoindex après renommage, et (b) la
  réécriture des FK des tables enfants pendant que **deux versions du parent
  coexistent** ;
* le résultat structurel est **identique** `[MESURÉ]` — c'est l'objet de la
  preuve P5.a, qui compare les structures des trois chemins (création directe,
  v5 vide → v6, v4 → v6).

Aucune transaction imbriquée : `migrerVersV6` reçoit
`dansUneTransactionExistante: true` depuis `migrerSchema`, et rejoint donc la
transaction de `onUpgrade`.

### 19.4 — Ordre de destruction effectif (enfants d'abord)

```
c56_parametre_fige, c56_score_brut, c56_score_normalise, c56_actualisation,
c56_reference_externe, c56_verrou, c56_contenu_parametres, c56_pronostic_initial
```

Sauvegarde par `CREATE TABLE _bak_v5_<t> AS SELECT * FROM <t>` (valeurs et noms,
sans contraintes), puis recopie par **listes explicites de colonnes**
(`_colonnesParTableV6`). **Aucun `INSERT OR REPLACE`, aucun `INSERT OR IGNORE`,
aucune étoile dans le `INSERT`.**

### 19.5 — Refus AVANT toute écriture (non destructifs)

Six motifs, tous levés **avant** le premier `CREATE _bak` :

1. identité NULL → `kMotifRefusV6IdentiteNulle` ;
2. identité dupliquée → `kMotifRefusV6IdentiteDupliquee` ;
3. version de contenu absente du JSON → `kMotifRefusV6VersionAbsente` ;
4. version de contenu inconnue → `kMotifRefusV6VersionInconnue` ;
5. table v5 absente → `kMotifRefusV6TableV5Absente` ;
6. `PRAGMA user_version` futur → `StateError` nommant la version.

**Aucune version de contenu n'est inventée.** Une table **vide** ne reçoit
aucune version : la colonne est omise **des deux côtés** du `INSERT SELECT`.

### 19.6 — Dette mesurée : le downgrade silencieux de sqflite — **NON CORRIGÉE**

`[MESURÉ]` **sqflite n'appelle PAS `onUpgrade` sur un downgrade.** Ouvrir avec
`version: 6` une base à `user_version = 7` ne lève rien, **n'appelle pas**
`onUpgrade`, et **réécrit silencieusement `PRAGMA user_version` à 6**, sans
détruire aucune donnée.

Ce comportement est **identique en v5** : il est **préexistant**, **hors du
périmètre d'autorisation** d'ARB-46, et n'est **ni corrigé ni aggravé** par ce
tour. Il est consigné, non résolu. Le refus des versions futures est mesuré là
où il est effectivement écrit : dans `migrerVersV6` (preuve P8.b-1, appel
direct).

**Un défaut documenté n'est pas un défaut résolu.** Ce paragraphe ne doit pas
être lu comme une clôture.

### 19.7 — Inventaire ARB-22 des contenus sérialisés — 2 tables volontairement hors périmètre

Huit colonnes TEXT de contenu ont été relevées. Trois tables portent désormais
`version_contenu`. Les deux exclusions sont **motivées**, pas oubliées :

* `c56_parametre_fige` : le format est déjà versionné par l'instantané parent ;
* `c56_reference_externe` : le contenu relève d'É3, **non engagée** — même
  raison que le refus d'`acquis_le`.

Ajouter un versionnement à ces deux tables reviendrait à engager une décision
d'É3 sans autorisation. Ce n'est pas fait.

### 19.8 — Résultats réellement mesurés

| Suite | Résultat | Nature |
|---|---|---|
| `test/data/connaissances/l2_e2_migration_v6_test.dart` | **`+24: All tests passed!`** | 24 preuves P1–P9 |
| `test/audit/e4c_migration_v4_v5_test.dart` | **`+28: All tests passed!`** | preuves historiques LOT 1, harnais adapté |
| `test/data/connaissances/e4_d_conformite_schema_v5_test.dart` | **`+7: All tests passed!`** | fichier **non modifié** |
| `test/services/l2_e2_instantane_t0_test.dart` + `l2_e2_adaptateur_identite_test.dart` + `l2_e2_identite_numerique_test.dart` | **`+74: All tests passed!`** | étapes 1–2, non-régression |
| `test/data/connaissances/restaurateur_test.dart` + `reprise_restauration_test.dart` + `raccordement_backup_test.dart` | **`+43: All tests passed!`** | restauration, **avec `kVersionSchema = 6`** |
| `dart analyze` (6 fichiers touchés) | **`No issues found!`** | — |

**Total mesuré ce tour : 176 tests verts, 0 échec, 0 skip ajouté.**

### 19.9 — Ce qu'ARB-46 ne démontre pas — à ne pas lire comme acquis

* **`[NON MESURÉ]`** — Aucune preuve ne couvre encore la **restauration d'une
  sauvegarde v5 réelle** dont les `c56_*` contiendraient des contenus
  sérialisés **sans** champ `format`. Le chemin existe (le restaurateur fait
  passer un instantané v5 par `migrerSchema(db, 5, 6)`) et, par construction
  ARB-22, une telle sauvegarde serait **refusée** avec
  `kMotifRefusV6VersionAbsente` — refus **non destructif**, l'instantané
  n'étant jamais écrit. Le fait est **déduit du code**, pas encore **mesuré sur
  le chemin de restauration**. Cette preuve reste **à faire**.
* **`[DÉCLARÉ]`** — Les 17 preuves demandées au §7 sont couvertes par les 24
  tests P1–P9, mais **pas une par une sous la numérotation du §7**. Le
  rattachement exigence → test est explicite dans la checklist, non dans les
  noms de tests.
* **`[NON REVENDIQUÉ]`** — Aucune vérification sur appareil Android réel.

**Fin du §19 — ARB-46.**

## 19.10 — §3 de la consigne : la dette sqflite, caractérisée puis CORRIGÉE

**Le constat de §19.6 est infirmé sur un point, et il faut le dire clairement.**
§19.6 concluait « dette préexistante, hors périmètre, non corrigée ». La mesure
approfondie montre autre chose : **le défaut était un défaut de PRODUCTION**, et
la consigne autorisait sa correction dans le périmètre ARB-46. Il a été corrigé.

**Cause, lue dans la source** (`sqflite_common-2.5.6/lib/src/database_mixin.dart`) :
l.1145 `else if (options.version! < oldVersion)` n'exécute `onDowngrade` **que
s'il est non nul** ; l.1159 `if (oldVersion != options.version) await
setVersion(...)` s'exécute **inconditionnellement**. Le dépôt ne déclarait aucun
`onDowngrade` ⇒ branche vide, puis réécriture de la version.

**Ce n'était pas inévitable** : la sonde D1.b mesure qu'un `onDowngrade` qui
lève laisse **version ET données intactes** (la transaction d'ouverture est
annulée, `setVersion` jamais atteint).

**Conséquences mesurées AVANT correction, sur le chemin de production réel** :
`user_version` réécrit à 6, `meta.version_schema` laissé à 7, base figée dans un
état incohérent, aucune exception levée.

**Correction — strictement le raccordement** :
1. `onDowngrade` qui refuse, ajouté aux options d'ouverture de `DepotSqlite` ;
2. garde `PRAGMA user_version > kVersionSchema` en tête de `migrerSchema`
   (couvre tout appelant direct : outils, tests, restaurateur).

**Pas de downgrade destructif** : ce n'est pas `onDatabaseDowngradeDelete`, rien
n'est supprimé ni recréé. **Pas de modification silencieuse de version** :
D2.b mesure l'inverse. **Pas de refonte SQLite** : deux ajouts localisés.

## 19.11 — §2 de la consigne : restauration v5, les quatre situations

Démontrées sur `restaurerDepuisInstantane` (le chemin de l'écran), jamais sur
`migrerVersV6` directement.

| Cas | Attendu | Mesuré |
|---|---|---|
| **A** tables `c56_*` vides | restauration fidèle | **+3 verts** : effectivité (tables historiques présentes), source inchangée octet par octet, contre-épreuve non-refus |
| **B** format authentiquement identifiable | fidèle, `version_contenu` **lu dans le contenu** | **+3 verts** : version établie depuis `format`, relations et identités préservées, source intacte |
| **C** sans format | refus non destructif | **+5 verts** : refus explicite, **aucune version inventée**, source intacte, données locales intactes, aucun `_bak`, `integrity_check` ok |
| **D** format inconnu (`t0-v99`) | refus non destructif | **+5 verts** : refus nommant `t0-v99` **et** `t0-v1`, format non réinterprété, source intacte, données et intégrité intactes, **contre-épreuve** : même fichier en `t0-v1` **passe** |

## 19.12 — §4 de la consigne : persistance T₀ (L2-2.3)

`lib/services/persistance_t0.dart` — module **ADDITIF**, aucun mécanisme IA touché.

* `capturer()` exécute **tout** dans `DepotSqlite.transaction` : contrôle
  d'existence, écriture des 5 tables, vérification des comptes. Une seule unité
  de travail ⇒ aucune écriture partielle possible.
* **`StatutCaptureT0` est un ENUM, pas un booléen** : `insere` / `dejaPresent` /
  `divergenceIdentite` / `empreinteDejaUtilisee` / `refuse`. Confondre écriture
  et répétition ferait croire à une écriture qui n'a pas eu lieu.
* Ordre conforme aux FK : `contenu_parametres` → `pronostic_initial` →
  `parametre_fige` → `score_brut` / `score_normalise`.
* **Aucun `INSERT OR REPLACE`** : l'immuabilité est portée par la **contrainte**,
  pas par la discipline de l'appelant. T10 le mesure par une insertion directe
  qui contourne le service.
* `version_contenu` = `kVersionFormatInstantaneT0`, **jamais inventée**.
  `version_schema` stockée = celle de l'instantané, pas `kVersionSchema`.
* **Vérification des comptes RELUE en base** dans la même transaction : un compte
  inattendu lève et annule tout. On n'annonce jamais une capture partielle.

**Adaptateur ajouté** (additif) : `requeteBrute` / `executerSqlBrut` n'acceptaient
**aucun argument**, ce qui aurait imposé de concaténer du SQL à partir de données
de course. Deux accesseurs paramétrés passent par le **même `_executeur`**, donc
la même zone transactionnelle — aucun chemin parallèle.

**Défaut auto-détecté dans mes propres preuves** : le premier montage de T2 posait
un piège violant une FK (code 787) ; le piège était donc impossible. Reconstruit
sous une identité valide, l'échec survenant **après** les trois premières
écritures — ce qui rend la mesure de rollback réellement significative (elle
remonte jusqu'à la **première** écriture).

## 19.13 — Ce que §19 ne démontre toujours pas

* **`[NON EXERCÉ]`** : un échec survenant **après toutes** les écritures (sur la
  vérification des comptes elle-même). L2-2.13 reste donc **PARTIEL**.
* **`[NON EXERCÉ]`** : un cycle de vie applicatif complet (arrêt du processus) ;
  T6 mesure fermeture/réouverture d'instance. L2-2.16 reste **PARTIEL**.
* **`[NON EXERCÉ]`** : une liste de non-partants **NON VIDE** — `ZtPartant`
  n'offre aucun moyen de la fabriquer (champ dérivé par le moteur).
* **`[NON MESURABLE EN L'ÉTAT]`** : les vérifications sur appareil Android réel.

**Fin du §19 — ARB-46.**

---

# ARB-47 — Intégrité stricte des instantanés T₀ (clôture d'É2)

**Date d'inscription** : clôture d'É2, LOT 2, chantier 56.
**Décideur** : utilisateur (relecture adversariale). **Option A retenue**,
option B **explicitement rejetée**.

## 47.1 — L'arbitrage

Un instantané T₀ doit être **REFUSÉ** lorsque son contenu sérialisé et ses
données relationnelles ne correspondent pas **intégralement**.

Le contrôle doit détecter : valeurs modifiées, **lignes manquantes**, **lignes
supplémentaires**, **identités divergentes**, incohérences de cardinalité,
contenus structurellement incomplets, empreintes invalides.

**L'option B est rejetée** : « une ligne enfant parasite ne doit jamais être
ignorée au seul motif qu'elle ne figure pas dans le contenu sérialisé ».
`_verifierCoherenceColonnes` **ne doit pas être affaiblie**.

## 47.2 — Le conflit qui a motivé l'arbitrage (et pourquoi il était réel)

**Constat mesuré, non une hypothèse.** Le renforcement du contrôle d'intégrité
a rendu **ROUGE** le test historique **T2**
(`test/services/l2_e2_persistance_t0_test.dart`), avec le diagnostic :

```
Bad state: instantané « ci_temoin » INCOHÉRENT à la relecture (2 écart(s)) :
c56_score_brut : 4 ligne(s) en base ≠ 3 dans le contenu |
c56_score_brut : numéro « 99 » absent du contenu
```

**Ce n'était pas une régression : c'était la conséquence logique du contrat.**
T2 pose **volontairement** une ligne enfant étrangère (`numero = '99'`) sous
l'identité du témoin, pour provoquer un conflit de clé primaire. Puis il
vérifiait « le témoin est toujours lisible » **par `relire()`**. Depuis ARB-47,
`relire()` **doit** refuser ce témoin : il est devenu, par construction,
volontairement incohérent.

Les deux protections — « ne pas modifier les tests historiques » et « refuser
les lignes parasites » — étaient donc **frontalement incompatibles**. Le choix
a été **explicite** (§1 de la consigne), pas effectué en silence.

## 47.3 — Adaptation de T2 (autorisée, et bornée)

Autorisation **ciblée**, portant **exclusivement** sur T2. Aucun autre test
historique n'a été touché.

**Les preuves exigées ont toutes été produites, par SQL direct** :

| Exigence §2 | Preuve produite |
|---|---|
| Conservation exacte du témoin dans son état antérieur | `id`, `empreinte`, `nombre_partants`, `numeros_analyses`, **`contenu` (caractère pour caractère)** |
| Conservation de **toutes** ses lignes et valeurs préexistantes | 3 `score_brut` comparés **valeur par valeur** à `temoin.bruts[i].scoreBrut` ; 3 `score_normalise` avec `rang_initial` ; `parametre_fige` (calibration, `range_s`, `normalisation_effectuee`) |
| Conservation **du piège volontaire** lui-même | `pi_echec_b_1`, `numero='99'`, `score_brut=1.0` toujours présent |
| Absence de lignes résiduelles de la transaction échouée | 4 comptes à **0** pour `pi_echec` + `c56_actualisation` / `c56_reference_externe` / `c56_verrou` à **0** |
| Absence d'altération des autres instantanés | la liste des `cle_identite` en base vaut **exactement** `[ci_temoin]` |
| **Refus explicite** de relire le témoin incohérent | `throwsA` exigeant `StateError` **et** le mot `INCOHÉRENT` **et** l'identité **et** `c56_score_brut` |

**Aucune suppression, aucune assertion métier affaiblie, aucun skip.** Le
nombre d'assertions de T2 a **augmenté** ; seule la **méthode** de vérification
de la conservation a changé — ce qui était précisément l'objet de l'autorisation.

## 47.4 — Écarts de contrat mesurés et corrigés

### (a) `relire()` documentait un refus qu'il ne produisait pas

La documentation annonçait « Lève si le contenu stocké est **illisible** ».
**Mesuré** : un JSON **syntaxiquement valide** mais **structurellement
incomplet** (`{"format":"t0-v1","altere":true}`) traversait le `try` de
`jsonDecode`, puis `InstantaneT0.fromJson` levait un `_TypeError` brut —
`type 'Null' is not a subtype of type 'String'` — **sans nommer l'instantané ni
la nature de l'incohérence**.

**Pourquoi T7 restait vert malgré cela** : il asserait
`throwsA(isA<Object>())`, qui accepte **n'importe quelle** exception, y compris
un défaut de programmation. Le test passait sur un symptôme, pas sur le contrat.

**Correction** : `try / on FormatException / catch` encadre `fromJson` et rend
un `StateError` **nommant la référence** et **la nature** de l'incohérence
(format non reconnu / structure incomplète). Aucune valeur fabriquée, aucune
réparation, aucun instantané supprimé — les preuves restent en base pour le
diagnostic et la récupération.

### (b) Couverture partielle du contrôle (ARB-47 §4)

**Mesuré** : `numeros_analyses`, `arrivee_groupes`, `arrivee_definitive`,
`statut_course`, `poids_effectifs`, `poids_complets`, `empreinte_contenu`,
`id` des lignes enfants et `c56_contenu_parametres` n'étaient **pas** confrontés.

**Correction** : extension (§13.2 de la checklist). **Chaque ajout est prouvé
utile** par une contre-épreuve qui **aurait été verte avant** :

| Preuve | Ce qu'elle établit |
|---|---|
| **CE4.g** | `numeros_analyses` altéré ⇒ refus |
| **CE4.h** | `numeros_analyses` **réordonné** ⇒ refus (une comparaison ensembliste aurait laissé passer) |
| **CE4.i** | `empreinte_contenu` **recâblée vers un autre contenu** ⇒ refus |
| **CE4.j** | `poids_effectifs` altéré ⇒ refus |
| **CE4.k** | `id` de ligne enfant divergent ⇒ refus |
| **CE4.l** | contre-épreuve **globale** : intact ⇒ relu, valeurs à l'appui (sans quoi on aurait pu « tout fermer en refusant tout ») |

### (c) Limite CE5.b — FERMÉE

Déclarée au tour précédent comme réserve assumée : l'altération de
`c56_contenu_parametres.contenu` n'était **pas** confrontée. **ARB-47 §4 la
ferme** : le contenu partagé est **constitutif** de l'instantané (il porte les
poids et la calibration figés). Le test CE5.b est **inversé** — il ne déclare
plus une limite, il mesure un **refus** — et il vérifie en plus que **rien n'a
été réparé** (la colonne altérée est toujours là) et que **rien n'a été
supprimé** (l'instantané subsiste, pour le diagnostic).

### (d) Assertions génériques renforcées (§3)

| Site | Avant | Après |
|---|---|---|
| **T7** | `throwsA(isA<Object>())` | `StateError` **+** message contenant `illisible` **+** l'identité |
| **T10** | `throwsA(isA<Object>())` | refus par la contrainte **UNIQUE** (motif `unique` / code 787 / 2067) — une faute de frappe SQL ne fait plus passer le test |

## 47.5 — Délimitation de couverture : ce qui n'est PAS confronté, et pourquoi

`c56_actualisation`, `c56_reference_externe`, `c56_verrou` **ne sont pas**
confrontées par `relire()`. **Ce n'est pas une lacune d'implémentation, c'est
une délimitation de contrat** :

* `PersistanceT0.capturer()` n'écrit **que 5 tables** — mesuré, et T2 le
  vérifie : ces trois tables restent à **0 ligne** après une capture réussie
  **comme** après un échec ;
* leur contenu n'est donc **pas constitutif** de la référence T₀ immuable ;
* ce sont les tables mères d'**É3** (référence externe) et d'**É5**
  (actualisation). Les confronter depuis le contrôle T₀ reviendrait à **inventer
  un contrat qui n'existe pas**, et à faire porter à É2 une exigence d'un autre
  chantier.

Si É3/É5 venaient à écrire dans ces tables **au moment de la capture**, cette
délimitation devrait être **réexaminée** — c'est noté ici pour ne pas la
laisser se périmer silencieusement.

## 47.6 — Ce que ARB-47 ne démontre pas

* **`[NON EXERCÉ]`** une liste de non-partants **NON VIDE** (réserve maintenue
  depuis §19.13 : `ZtPartant` n'offre aucun moyen de la fabriquer).
* **`[NON MESURABLE EN L'ÉTAT]`** les vérifications sur appareil Android réel.
* **`[NON MESURÉ]`** la restauration d'une sauvegarde v5 **réelle** contenant
  des contenus `c56_*` sans champ `format` (réserve §19.6, maintenue telle
  quelle — le refus est **déduit** du code, pas mesuré sur ce chemin).
* **`[DÉLIMITÉ]`** le contrôle ne porte pas sur les tables que `capturer`
  n'écrit pas (§47.5) — délimitation assumée, pas angle mort ignoré.

**Aucun de ces points n'est compté comme validé.**

## 47.7 — Mesures

| Périmètre | Résultat |
|---|---|
| `l2_e2_contre_epreuves_test.dart` | **`+21: All tests passed!`** |
| `l2_e2_persistance_t0_test.dart` (T2 adapté) | **`+13: All tests passed!`** |
| Suite É2 complète (10 fichiers) | **`+146: All tests passed!`** |
| Suite **intégrale** du dépôt | **`+5426 ~1: All tests passed!`** — **0 échec** |
| `dart analyze` | **0 erreur, 0 warning** |

**Le total annoncé de 223 n'a pas été atteint. Le chiffre réel est 146, et il
est donné tel quel** : les contre-épreuves CE4.g–CE4.l ont été **ajoutées en
cours de route** parce que l'extension de couverture (§4) les rendait
nécessaires, et le « 176 » antérieur était une mesure de **sous-ensembles**, pas
des 10 fichiers É2 réunis.

## 47.8 — Protections vérifiées inchangées

Aucune modification des 19 critères, formules, poids (Σ = 1,26), seuils,
descente de gradient, apprentissage TOP3, ELO, calibration ni mémoire IA.
Acquis du LOT 1 intacts (suite intégrale verte). `kPurgeE1CActivee = false`,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, β = 1, λ = 0, 18 coefficients
externes **non activés**. Six appelants historiques **non modifiés**. Branche
`main` unique. **Aucun push.**

**Fin d'ARB-47.**

---

# ARB-48 — Clôture des points en suspens d'É2 et ouverture d'É3

**Arbitrage demandé** : vérifier trois points (§1 de la consigne) avant
d'ouvrir É3, sans reconstituer le chiffre « 223 ». Aucun nouvel arbitrage
structurel n'est requis : les trois points sont des **constats**.

## 48.1 — Le « 223 » n'est pas une référence contractuelle

`[MESURÉ]` Le nombre **223 ne figure dans aucun document du dépôt antérieur à
`e34e6b3`**. `git log --all -p -- docs/ | grep "223"` ne renvoie que mes deux
propres avertissements postérieurs (`CHECKLIST` §13.7, `REGISTRE` §47.7).

`[DÉCLARÉ]` **Origine** : rapport précédant ARB-47, annonce d'une « passe
unique de **176 + 47** nouveaux tests ». `176 + 47 = 223`. **Projection, non
comptage.**

`[MESURÉ]` Le **176**, lui, se recompose exactement par machine :
24 (`migration_v6`) + 28 (`e4c`) + 7 (`e4_d`) + 8 (`downgrade`) + 16
(`restauration_v5`) + 13 (`persistance_t0`) + 6 (`reproductibilite_champ`) +
74 (`instantane_t0` 21 + `adaptateur_identite` 27 + `identite_numerique` 26)
= **176** ✔

`[MESURÉ]` Le réel est **146** pour la suite É2 (10 fichiers, une passe,
`--reporter json` : `{'success': 146}`). L'écart avec 176 s'explique : 93 des
146 étaient déjà dans le 176 ; **53 tests É2 ont été ajoutés après** (dont
`CE4.g–CE4.l`), tandis que les 47 « prévus » ne l'ont pas été sous cette
forme. **Ce n'est pas une perte, c'est un autre découpage.**

**Décision ARB-48.1** : le « 223 » est **retiré du statut de référence**. Ni
objectif, ni seuil. La couverture d'É2 est établie par le rattachement
exigence → preuve (§13.4 de la checklist : 18/18), jamais par un compteur.

## 48.2 — Écart `24 → 21` : qualification et résolution

`[MESURÉ]` Commit de retrait : **`419a643`** — « *3e convention supprimée* ».
Le groupe `L2-2.6` (1 `group` + 5 `test`) a été remplacé par 1 `group` +
2 `test` : **−3 tests déclarés**, cohérent avec 24 → 21.

| Test retiré | Contrat | Couverture actuelle |
|---|---|---|
| `L2-2.6.i` | convention du modèle = celle du moteur | **C1**, **C2** ✔ |
| `L2-2.6.j` | **DISTINCTIVITÉ** des clés | **✗ ABSENT → rétabli C5** |
| `L2-2.6.k` | ancre inexploitable ⇒ refus | **B2**, **D4** ✔ |
| `L2-2.6.l` | date absente / mal formée | **D2**, **D3** ✔ |
| `L2-2.6.m` | trim des espaces | **A5**, **B1** (`'  R5C12  '`) ✔ |

**Qualification : déplacement de preuve (4/5) + perte réelle (1/5).** Le
déplacement est la conséquence **voulue** de la suppression de la 3ᵉ
convention d'identité (ARB-46) : l'identité est désormais déléguée à
l'adaptateur, c'est donc là que ses contrats doivent être mesurés.

**La preuve perdue est la distinctivité.** `C1–C4` ne comparent que des
identités devant être **égales**, ou les deux clés d'une **même** course.
Aucun test ne mesurait que deux courses **différentes** donnent deux identités
**différentes**. Une collision y serait un défaut d'intégrité de la référence
T₀ (deux courses réelles partageant le même instantané).

`[MESURÉ]` **Rétabli : `C5`** (`l2_e2_adaptateur_identite_test.dart`).
3 courses distinctes ⇒ 3 identités **et** 3 clés techniques distinctes,
recalcul indépendant par `cleCourseIdentite()`, plus contre-épreuve
« un seul numéro changé ⇒ identité changée » (réunion / course / date).
`+28: All tests passed!` (27 → **28**).

**Conformité** : `scoreNormaliseClampe` **non réintroduit**. 21 → **22**, et
non 24 : la garantie est rétablie, pas le compteur.

## 48.3 — Réserve ARB-46 : fermée, mesure à l'appui

`[MESURÉ]` `l2_e2_restauration_v5_chemin_complet_test.dart` →
**`+7: All tests passed!`** ; `dart analyze` → *No issues found!*

Chemin exercé : le **service de production** `Restaurateur.restaurer(...)`,
avec un conteneur `structure` complet (3 blocs obligatoires) dont le bloc
`sqlite_complet` porte une **vraie base v5** dont les contenus `c56_*` sont
**sans champ `format`**.

| Test | Preuve `[MESURÉ]` |
|---|---|
| R1 | refus **atteint l'appelant** + cause nommée |
| R2 | non destructif : base locale intacte |
| R3 | **aucune version inventée** (`'{"id":"pi_001","bruts":[]}'`) |
| R4 | ELO `1448.322864781434` préservé ; `integrity_check='ok'` |
| R5 | fichier de sauvegarde **inchangé octet par octet** |
| R6 | `IssueIntegrite` : **les 5 branches**, dont `refusAvantEcriture` |
| R7 | **contre-épreuve** : + `format` ⇒ accepté, ELO peuplé, `user_version ≥ 6` |
| R8 | deux refus **équivalents**, **aucun `_bak` résiduel** |

**Politique de refus non destructif : inchangée.** Aucun fichier de production
modifié pour ce test. **Réserve fermée avant la clôture du LOT 2.**

## 48.4 — `CycleT0` : cycle de TEST, pas cycle applicatif

`[MESURÉ]` `grep -rn "CycleT0" lib/` hors `lib/services/cycle_t0.dart` :
**aucune occurrence**. Aucun appelant de production.

- Cycle **exercé par les tests** : **OUI** — `l2_e2_cycle_applicatif_test.dart`,
  C1–C9, `+9`.
- Cycle **déclenché par l'application** : **NON**.
- Raccordement applicatif **réalisé** : **NON**, et **non revendiqué**.

`CycleT0` est une **unité de service disponible et testée**, pas un mécanisme
actif. Aucun item d'intégration applicative n'est compté à ce titre.

## 48.5 — Doctrine PMU : verrouillage du **pronostic**, jamais de l'**acquisition**

**Inscrit au contrat.** Le verrouillage à **T−10** porte sur le **pronostic
IA + PMU** — **pas** sur l'acquisition des données PMU.

1. Égalité à **T−10** : **admise**.
2. L'enregistrement / la validation d'un pari **n'interrompt jamais**
   l'acquisition PMU.
3. Le pronostic IA + PMU **évolue jusqu'à T−10**, **pari enregistré ou non**.
4. **Après T−10**, la réception PMU **continue** (mécanismes existants).
5. Une donnée reçue **après T−10** **ne modifie jamais** le pronostic verrouillé.
6. **Aucun pari enregistré n'est modifié automatiquement.**
7. Les données **post-verrouillage restent exploitables** (analyses,
   statistiques, études).
8. **Arrivées et résultats officiels** : récupération **intégralement
   opérationnelle**.

**Contre-épreuves inscrites** (à exécuter aux étapes concernées, **aucune
réalisée à ce tour**) : PMU-1 (pari ⇒ acquisition continue), PMU-2 (pronostic
évolue avant T−10 malgré pari), PMU-3 (donnée post-T−10 ⇒ verrou inchangé),
PMU-4 (donnée tardive conservée), PMU-5 (pari non modifié), PMU-6 (résultats
toujours récupérés), PMU-7 (**égalité exacte T−10**).

## 48.6 — Protections reconduites

19 critères, formules, poids (Σ = 1,26), seuils, gradient, TOP3, ELO,
calibration, mémoire IA, `_maxPronostics = 600`, `_maxPronosticsAge = 90`,
purge SharedPreferences, R21, B1-T12, `estExploitable`, règles financières,
rétention 90 j, règles de reset : **inchangés**.
`kPurgeE1CActivee = false`. **β = 1 définitif. λ = 0 provisoire.** 18
coefficients externes **non démontrés et non activés**. Branche `main` unique.
**Aucun push.** LOT 3 non engagé.

**Fin d'ARB-48. É3 s'ouvre.**

---

# ARB-49 — É3 : lecture externe étendue (T−10, partiels, persistance ARB-17)

**Périmètre.** Les neuf exigences L2-3.1 → L2-3.9. Réutilisation
**exclusive** de l'infrastructure existante. Aucune nouvelle collecte, aucune
requête réseau, aucun fichier de production modifié.

## 49.1 — Décision de conception : service ADDITIF, pas extension de `conserver()`

`[MESURÉ]` `depot_pronostics_externes.dart:296` :
`final DateTime acquisLe = DateTime.now().toUtc();` — **horloge non
injectable**. Le plan (`C-PT:817`) prévoyait d'étendre ce fichier.

`[DÉRIVÉ]` Tester les quatre cas de T1 (14h45 / 14h50 / 14h55 / après départ)
sur `conserver()` aurait exigé de **falsifier l'horloge du système**, ou
d'attendre l'heure réelle. Les deux sont inacceptables pour une preuve
reproductible.

**Décision ARB-49.1** : service **nouveau** `lib/services/lecture_externe_t0.dart`,
où `acquisLe` est un **argument obligatoire**.

| Conséquence | Vérification |
|---|---|
| aucun fichier de production modifié | `git status` ne montre que des ajouts |
| `kTolerancePublication = 2 min` non touché | absent du code effectif (**N.b**) |
| aucune régression É1-É2 possible | suite É2 + intégrale relancées |
| aucun test ne falsifie l'horloge | aucun `withClock`, aucun mock de `DateTime.now` |

**Contrepartie assumée, et NON dissimulée** : `conserver()` n'appelle pas
encore ce service. **Le raccordement relève d'É5 et n'est pas revendiqué.**

## 49.2 — La condition, et le défaut de la v1 qu'elle corrige

```dart
disponible  ⇔  heureDepart.difference(acquisLe) >= kFenetreVerrouillageT10
```

`>=` et non `>` : **l'égalité exacte T−10 est ADMISE** (exigence §4).

`[MESURÉ]` **T1.e** est la contre-épreuve du défaut historique : la formule
inversée de la v1 (`acquisLe.difference(heureDepart) >= 10 min`) est
**satisfaite** par une acquisition faite 30 min APRÈS le départ. Le test
l'asserte explicitement (`expect(formuleInversee, isTrue)`), puis mesure que
la v2 rend `indisponible`. **Le test serait rouge sur la v1.**

`[MESURÉ]` **T1.b** mesure l'égalité : 14h50 pour un départ à 14h00 ⇒
`disponible`. Avec `>`, ce test seriait rouge.

`[MESURÉ]` **T1.f** mesure la frontière à la seconde : 9 min 59 s ⇒
`indisponible`. La condition n'est donc pas approchée.

## 49.3 — Trois états, et pourquoi le tri-état est obligatoire

`[MESURÉ]` `DisponibiliteT10` a exactement trois valeurs : `disponible`,
`indisponible`, `indetermine`. `VerdictT10.valeurColonne` rend `1` / `0` /
**`null`**.

| Situation | Verdict | Colonne |
|---|---|---|
| `acquisLe ≤ heureDepart − 10 min` | `disponible` | `1` |
| `acquisLe > heureDepart − 10 min`, départ connu | `indisponible` | `0` |
| départ inconnu | `indetermine` | **`null`** |
| `acquisLe` inconnu | `indetermine` | **`null`** |
| les deux inconnus | `indetermine` | **`null`** |

**Aucune de ces lignes ne produit `true` par défaut.** `null` n'est jamais
converti en `0` : la colonne `disponible_avant_t10` est nullable précisément
pour porter cette absence. **P.g** le mesure en base réelle.

**T2.d** mesure explicitement qu'aucune heure courante n'est substituée à un
départ inconnu, et que `margeMinutes` reste `null` — « une marge contre une
heure inventée serait un chiffre faux ».

## 49.4 — Partiels : cinq états, aucun sort inventé

`[MESURÉ]` `EtatClassementExterne` : `complet`, `partiel`, `indisponible`,
`invalide`, `temporellementIndetermine`. **T3.i** prouve que les **cinq** sont
distincts et atteignables.

`[MESURÉ]` **T3.b** est la preuve centrale de l'exigence §5 : pour un
classement 8/16, `rangDe(absent)` vaut **`null`** pour les 8 absents, et
`rangs.length == 8` exactement. **Aucune entrée fantôme n'est ajoutée**, donc
aucun cheval absent ne reçoit d'information — ni favorable, ni défavorable.

`[MESURÉ]` `profondeur` = **longueur du classement publié**, jamais déduite du
nombre de partants. `estPartiel` exige un total **connu** : un total inconnu ne
rend pas « partiel », il rend l'état non affirmable.

`[MESURÉ]` Un classement invalide (doublon, hors champ, plus de rangs que de
partants) est **rejeté en entier** (`rangs` vide), jamais corrigé.

## 49.5 — Zéro requête réseau : mesuré, pas affirmé

`[MESURÉ]` **T4.a** inspecte le **code effectif** (commentaires retirés) :
aucune occurrence de `package:http`, `HttpClient`, `dart:io`, `WebSocket`,
`dio`. **T4.b** vérifie que la décision est **synchrone** — un `Future`
ouvrirait la possibilité d'une attente d'I/O. **T4.c** vérifie que
`DepotPronosticsExternes` n'est pas référencé : É3 **qualifie l'existant**, il
ne relance pas une acquisition.

> **Défaut de méthode corrigé pendant ce tour.** La première version de N.a
> cherchait les mots interdits dans le **texte brut**, et échouait sur mes
> propres commentaires qui **documentent** ce que le service n'active pas. Le
> test a été corrigé pour n'inspecter que le **code effectif** — et non
> affaibli. Deux tests restent, ils mesurent la même propriété, mieux.

## 49.6 — Persistance `c56_reference_externe` (ARB-17)

**Contrainte SQLite : INCHANGÉE.** `P.l` relit le DDL réel et asserte
`UNIQUE (id_pronostic_initial, auteur, classement)`, l'absence de `acquis_le`
dans la contrainte, et la présence des **deux** index. **Aucune migration
structurelle n'a été engagée.**

| Test | Preuve `[MESURÉ]` |
|---|---|
| **P.a** | première acquisition écrite ; `disponible_avant_t10=1`, `marge_minutes=15`, `preuve_temporelle='acquisition_avant_t10'` |
| **P.b** | **doublon technique** : 1 seule ligne, `acquis_le` d'origine **intact** (`13:45:00Z`, pas `13:52`) |
| **P.c** | classement d'ordre différent ⇒ **2 lignes** : l'ordre est **significatif** |
| **P.d** | auteur différent ⇒ **2 lignes** : deux avis indépendants |
| **P.e** | avant T−10 ⇒ `1` |
| **P.f** | **après T−10** ⇒ `0`, **mais la donnée est CONSERVÉE** |
| **P.g** | départ inconnu ⇒ `NULL` en base, jamais `0` ni `1` |
| **P.h** | **changement d'heure de départ** ⇒ `nouvelleAcquisitionUtile`, **aucune écriture**, `acquis_le` conservé |
| **P.i** | la **relecture recalcule** : colonne figée `= 1`, verdict recalculé `= 0` |
| **P.j** | survit à fermeture/réouverture |
| **P.k** | refus explicite sur identifiant / auteur / classement manquant |

**Trois issues, jamais un écrasement.** `ecrite` / `doublonTechnique` /
`nouvelleAcquisitionUtile`. Dans les deux derniers cas, `acquis_le` de
l'origine est **conservé** et rendu à l'appelant (`acquisLeConserve`) : c'est
la garantie observable qu'aucune preuve temporelle n'a été perdue.

**P.f est la traduction mécanique de la doctrine PMU (ARB-48 §48.5)** :
le verrouillage porte sur le **pronostic**, pas sur l'**acquisition**. Une
donnée reçue après T−10 est **écrite et conservée** ; seul son verdict est
négatif. Aucune acquisition n'est refusée par É3.

## 49.7 — Report de course : la colonne figée ne fait pas foi

`[MESURÉ]` **P.i** : une référence acquise à 13h40 pour un départ à 14h00 est
`disponible=1`. Après report à 13h45, la relecture rend
`disponible_avant_t10_fige=1` **et** `disponible_avant_t10=0`. Les deux
valeurs sont exposées, **distinctement nommées**, pour que l'audit puisse voir
l'écriture d'origine sans que le verrou utilise une valeur périmée.

C'est la réponse mesurée à `C-PT:329` : « un report peut rendre
rétroactivement faux un `disponibleAvantT10 = true` ».

## 49.8 — Fuseaux : attendus écrits en clair, pas recalculés

`[MESURÉ]` **T6.a** (été, UTC+2) et **T6.b** (hiver, UTC+1) exigent tous deux
**15 minutes**, valeur **écrite dans le test**. Elles ne sont jamais obtenues
en appelant `fuseau_paris.dart` : ce serait tautologique. Une régression
`+1 h` donnerait 75, `+2 h` donnerait 135 — les deux seraient rouges.

`[MESURÉ]` **T6.c** : l'égalité T−10 est admise dans les deux saisons.
**T6.d** : le même instant exprimé en UTC et en local donne la même marge —
la comparaison porte sur l'**instant**, pas sur l'heure murale.

## 49.9 — Protections vérifiées

`[MESURÉ]` **N.a** et **N.b** : le **code effectif** du service ne contient
ni `ia_pronostic_engine`, ni `scoreIA`, ni `poidsEffectifs`, ni
`apprentissage`, ni `_normaliserScores` ; le seul import est le dépôt
**SQLite**, nécessaire pour **conserver** ; aucune constante de 2 minutes.

**β = 1, λ = 0, 18 coefficients externes NON ACTIVÉS.** Aucun score, aucune
calibration, aucun apprentissage, aucune mémoire IA touchés. Les 19 critères,
poids (Σ = 1,26), seuils, gradient, TOP3, ELO, `_maxPronostics = 600`,
`_maxPronosticsAge = 90`, purge, R21, B1-T12, `estExploitable`,
`kPurgeE1CActivee = false` : **inchangés**. Branche `main` unique, **aucun
push**, LOT 3 non engagé.

## 49.10 — Mesures et statut

| Périmètre | Résultat `[MESURÉ]` |
|---|---|
| `test/services/l2_e3_externe_test.dart` | **`+43: All tests passed!`** (comptage `--reporter json` : `{'success': 43}`) |
| `dart analyze` (service + test) | **No issues found!** |
| Non-régression externes existants | `pronostics_externes_conservation` + `fuseau_chaine_heure_depart` + `identite_pronostics_pmu_chemin_reel` ⇒ **`+15`** |
| Suite **intégrale** | **`+5476 ~1 -1`** — **1 échec**, hors périmètre É3 (voir §49.11) |

## 49.11 — L'unique échec de la suite intégrale : mesuré, non causé par É3

> **⚠️ CORRECTION APPORTÉE PAR ARB-50 (voir §50).** L'attribution de l'échec
> qui suit est **INFIRMÉE par mesure**. La suite intégrale exécutée pendant
> ARB-50 montre **W.6 VERT** (`16:21 +5475`) et l'unique échec situé sur
> `test/audit/r21_section4_atomicite_dedup_test.dart:246`
> (`Expected: <1>` / `Actual: <2>`). Le raisonnement ci-dessous conserve sa
> valeur méthodologique (« ne pas attribuer à É3 ce qui n'en dépend pas »),
> mais **son attribution factuelle est fausse** et ne doit plus être citée.
> Voir §50.4 pour la cause démontrée.

`[MESURÉ]` Suite intégrale : `+5476 ~1 -1: Some tests failed.` Le seul échec
est `test/z63_articulation_cotes_test.dart` → **W.6** (« un cycle de
rafraîchissement COMPLET ne modifie pas la fiche de référence »). Le `~1` est
le skip **préexistant** `test/a26_coexistence_bareme_test.dart`.

**Ce que j'ai mesuré, et non supposé :**

| Mesure | Résultat `[MESURÉ]` |
|---|---|
| `z63_articulation_cotes_test.dart` **isolé** | **`+21: All tests passed!`** — vert |
| `z63` **+** `l2_e3_externe_test.dart` **en paire** | **`+64: All tests passed!`** — vert |
| `z63` importe-t-il un fichier d'É3 ? | **NON** — aucun import de `lecture_externe_t0` |
| Un fichier d'É3 est-il importé ailleurs que par son test ? | **NON** — `grep` sur `lib/` et `test/` : seule occurrence = mon test |
| `z63` a-t-il été modifié ce tour ? | **NON** — dernier commit `e258c0c`, **3 décembre 2026**, antérieur à É3 |
| Cause visible dans le log | le test émet des appels **PMU simulés** (`PMU API: chargement programme 07122026...`) et un cycle `[DataRefresh]` complet — **aucun rapport avec T−10 ni `c56_reference_externe`** |

`[DÉRIVÉ]` L'échec n'apparaît **que** sous la charge de la suite complète
(5 476 tests, 16 min), jamais isolément ni en paire avec É3. C'est une
**fragilité préexistante liée au timing d'un cycle de rafraîchissement simulé**,
et non une régression d'É3.

**Ce que je ne prétends pas.** Je ne dis pas « le test est instable donc
négligeable ». Je dis : **il est hors du périmètre d'É3, il n'importe aucun
fichier d'É3, aucun fichier d'É3 ne l'importe, et il passe en isolation comme
en paire.** Le traiter relèverait d'un sous-chantier qui n'est **pas engagé**.
Le point est inscrit ici pour qu'il ne soit **ni oublié, ni attribué à É3**.

## 49.12 — Statut

**É3 : 9/9 exigences VALIDÉES.** Les six contre-épreuves exigées au §8 sont
toutes exécutées : avant T−10 (T1.a), égalité T−10 (T1.b), après T−10 (T1.c),
heure inconnue (T2.a), preuve manquante (T2.d), changement d'heure (T5, P.h),
fuseaux (T6), partiel (T3), invalide (T3.e–g), identité divergente (P.c/P.d),
réacquisitions distinctes (P.c), doublons (P.b), persistance et redémarrage
(P.j), absence d'altération de T₀ (aucune écriture hors `c56_reference_externe`),
absence de contamination de l'apprentissage (N.a, N.b).

**Objectif de décompte atteint : 18 (É2) + 9 (É3) = 27 / 52.**

**Fin d'ARB-49.**

---

# ARB-50 — ISOLATION ASYNCHRONE INTER-TESTS : W.6 NON CAUSAL, R21 DÉMONTRÉ ET CORRIGÉ

**Date** : 7 décembre 2026 — **Branche** : `main` unique. **Aucun push.**
**Point de départ** : HEAD `fb9ac20` (« LOT 2 / E3 CLOS (ARB-49) »).
**Autorisation** : correction ciblée du `setUp` de
`r21_section4_atomicite_dedup_test.dart`, démonstration préalable du scénario
en 6 étapes, contre-épreuve déterministe, examen du `tearDown`.
**Protections** : R21, ARB-45, ARB-45b, B1-T12, déduplication, notifications en
attente, gains manuels et officiels, protections contre les continuations
obsolètes — **toutes intactes**. 19 critères, formules, poids, seuils, gradient,
TOP3, ELO, apprentissage : **inchangés**. `kPurgeE1CActivee = false`,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, β = 1, λ = 0.

## 50.1 — W.6 : hypothèse NON CONFIRMÉE, test NON MODIFIÉ

`[MESURÉ]` L'instrumentation de W.6
(`test/z63_articulation_cotes_test.dart`, groupe `Z63-W`, l.1486-1529) a rendu :

| Mesure | Résultat |
|---|---|
| `tachesEnVol` au retour de `DataRefreshService.instance.refresh()` | **2** |
| `tachesEnVol` après 80 tours d'événements | **0** |
| Champs de la fiche modifiés après 80 tours | **AUCUN** |
| Champs modifiés après `attendreTachesEnVol()` (attente réelle) | **AUCUN** |
| Nombre de fiches avant / après | **1 / 1** |
| Scores `[MESURÉ]` | `{1: 67.91686068393656, 2: 55.17495001017787, 3: 44.18269406285424, 4: 26.167797239521985}` — identiques à la référence du 3 décembre |

**Conclusion** : l'hypothèse « la fiche est observée dans un état intermédiaire
parce que le pompage d'événements rend la main avant la fin effective des
traitements » est **NON CONFIRMÉE**. Aucun champ ne bouge, ni à l'observation
intermédiaire ni après achèvement réel.

**Décision** : **W.6 n'est pas modifié.** Conformément à la consigne, une
hypothèse non démontrée ne justifie pas de toucher un test validé. W.6 reste
consigné ici comme **instabilité non résolue et non causale** : il n'est ni
présenté comme résolu, ni comme la cause de l'échec de la suite.

## 50.2 — R21 : l'objet compté, et la nature exacte des deux identifiants

`[MESURÉ]` L'assertion `test/audit/r21_section4_atomicite_dedup_test.dart:246`
est `expect(AlertService.instance.nbSentIdsPourTest, 1)`. L'accesseur
`nbSentIdsPourTest` (l.2924) rend **`_sentAlertIds.length`**, et `_sentAlertIds`
est un **`Set<String>`** (l.657).

**Conséquence logique, et non hypothèse** : `Actual: <2>` ne peut **pas** être
un doublon du même identifiant — un `Set` l'aurait absorbé. Ce sont donc
**deux identifiants DISTINCTS**.

`[MESURÉ]` La contre-épreuve déterministe a établi leur identité exacte :

| Identifiant | Origine | Génération |
|---|---|---|
| `elo::ALPHA\|TROT_ATTELE::01012025::R1C1` | émis par **A-1**, test **précédent** | `etatNaissance` = génération **antérieure** |
| `elo::BETA\|TROT_ATTELE::01012025::R1C2` | émis par **A-2**, test **courant** | `etatNaissance` = génération **courante** |

Ce ne sont ni le même cheval, ni la même course, ni la même génération.

## 50.3 — Le défaut, démontré sans aucune charge processeur

`[MESURÉ]` Reproduction obtenue en retenant toutes les suspensions par une
barrière explicite (`DoubleEmissionNotifs.bloquer()` / `liberer()` /
`attendreEnVol(n)`, adossée à un `Completer<void>`). **Aucune dépendance à la
saturation CPU.**

Séquence mesurée, dans l'ordre, avec les valeurs observées :

```
1. test N émet ALPHA, chaîne RETENUE       → enVol=1  réservations=1  consommés=[]
2. setUp de N+1 : vidage                   → consommés=[]  _generationEtat INCHANGÉ
3. N atterrit                               → consommés=[ALPHA]
4. N+1 émet BETA et atterrit                → consommés=[ALPHA, BETA]  longueur=2
5. assertion de N+1                         → Expected: <1>  Actual: <2>
```

**Cause racine `[DÉRIVÉ]`** : le `setUp` vidait `_sentAlertIds`, mais
`reinitialiserHistoriquePourTest()` (l.2907) **n'incrémente PAS
`_generationEtat`** — et c'est conforme à son contrat : c'est une méthode de
réinitialisation d'historique, pas un remplacement d'état de référence. La
garde « continuation obsolète » d'ARB-45 §2/§3 (`if (etatNaissance !=
_generationEtat)`, l.1951) ne s'appliquait donc **pas**, et une continuation
née dans le test N pouvait écrire dans l'état du test N+1.

**Ce que la mesure a aussi établi, et qui n'était pas prévu** : le défaut est
**double**. Outre le comptage faux, la continuation de N **consommait**
l'identifiant dans l'état neuf. Si N+1 devait émettre une notification
légitime sur un identifiant proche, elle était **refusée** : c'est une **perte
silencieuse de notification**, c'est-à-dire un défaut plus grave qu'un simple
échec d'assertion. Traité par CP-6.

## 50.4 — Correction du harnais : ce qui a été fait, et ce qui a été refusé

### `setUp` — neutralisation par estampille (1 ligne)

```dart
await AlertService.instance.recharger();   // ← ajouté AVANT reinitialiserHistoriquePourTest()
await AlertService.instance.reinitialiserHistoriquePourTest();
await AlertService.instance.updateConfig(AlertConfig.defaut);
```

`recharger()` est le **chemin de production** prévu par ARB-45 §2/§3 pour
remplacer l'état de référence : il incrémente `_generationEtat` (l.959)
**avant** `_load()`. Toute continuation née dans l'état précédent voit son
estampille différer, libère sa réservation et **n'écrit RIEN** — ni
`_sentAlertIds`, ni `priseEnCharge`, ni disque.

`[MESURÉ]` Après cette ligne, la contre-épreuve rend :
`consommés=[] réservations=0 continuationsObsoletes=1`. Le compteur
`continuationsObsoletes` prouve que la continuation **est bien atterrie** et
que c'est **elle** qui a renoncé — le tableau vide n'est pas l'effet d'une
continuation qui n'aurait jamais tourné.

### `setUp` de vérification — l'état initial est CONTRÔLÉ, pas supposé

Un second `setUp` vérifie `nbSentIdsPourTest == 0` et
`nbReservationsPourDiag == 0` avant chaque test.

### `tearDown` — libération puis neutralisation (ajouté)

Le `tearDown` **libère d'abord** les barrières des doubles du fichier (registre
`_canauxEmissionsDuFichier`, alimenté par le helper `_canalEmission()` qui
remplace les 7 constructions directes — mêmes paramètres, même type), **puis**
appelle `recharger()`.

**Pourquoi la libération est indispensable `[MESURÉ]`** : un test qui échoue
avant son `canal.liberer()` laisse `invokeMethod('showNotification')` suspendu
**pour toujours**. La chaîne reste dans `_emissionsEnVol`, et le
`attendreEmissionsEnVolPourTest()` du test suivant ne rend jamais la main. Un
échec isolé deviendrait une **cascade de douze timeouts**.

### Ce qui a été REFUSÉ, et pourquoi

| Refusé | Raison |
|---|---|
| `attendreEmissionsEnVolPourTest()` dans le `setUp`/`tearDown` | attendrait des chaînes que la production ne termine pas dans un délai borné (l'appel natif ne dépend pas de Dart). C'est le blocage qu'ARB-50 §3 interdit de réintroduire. **On libère, on n'attend pas.** |
| `_reservations.clear()` | masquerait précisément le défaut qu'on mesure (ARB-45 §5). La propreté est **vérifiée**, pas fabriquée. |
| `_generationEtat++` manuel, ou modification de `reinitialiserHistoriquePourTest()` | **interdit par ARB-50 §4**. Aucune modification de production n'a été nécessaire : `recharger()` existe déjà et fait exactement le travail. |
| `Future.delayed`, nombre de tours, retry, skip, assertion affaiblie | interdits par la consigne. |

**Aucune assertion de r21_section4 n'a été modifiée.** Le diff ne touche que le
harnais (`setUp`, `tearDown`, helper de construction).

## 50.5 — La contre-épreuve est DISCRIMINANTE (mesuré, pas affirmé)

Fichier : `test/audit/arb50_contamination_r21_test.dart`, **4 tests**, **`+4: All tests passed!`**

| Cas | Ce qu'il prouve |
|---|---|
| **CP-4** | les 6 étapes d'ARB-50 §2, après correction : `consommés=[]`, `continuationsObsoletes` **+1**, `réservations=0`, `emissionsEnVol=0` |
| **CP-5** | une chaîne laissée retenue par un test en échec est **brisée** par le `tearDown` : aucune survie, aucun blocage du test suivant |
| **CP-6** | presque-collision : la continuation neutralisée **ne vole pas** l'identifiant que N+1 doit émettre (`émission de N+1 = true`) |
| **CP-7** | TÉMOIN : déduplication intacte, notification légitime ni perdue ni dupliquée, consommation durable après redémarrage |

### La discrimination a été **exécutée**, pas seulement argumentée

**Expérience A — la correction du `setUp` retirée :**
```
CP-4 [E]  Expected: empty   Actual: ['elo::ALPHA|TROT_ATTELE::01012025::R1C1']
CP-6 [E]  Expected: empty   Actual: ['elo::ALPHA|TROT_ATTELE::01012025::R1C1']
+2 -2: Some tests failed.
```
L'identifiant du test **N** réapparaît dans l'état du test **N+1**, par la seule
suppression de `recharger()`. **C'est le défaut ARB-50, reproduit à volonté.**

**Expérience B — la libération des barrières retirée :**
```
CP-5 [E]  TimeoutException after 0:00:20.000000
CP-6 [E]  TimeoutException after 0:00:20.000000
CP-7 [E]  TimeoutException after 0:00:20.000000
+1 -3: Some tests failed.
```
Trois timeouts en cascade : **exactement** le blocage qu'ARB-50 §3 interdit. Le
`tearDown` n'est donc pas décoratif.

Les deux expériences ont été appliquées puis **annulées** (`md5sum` identiques
au fichier d'origine avant et après).

### Expériences sur le harnais RÉEL (A' et B')

| Expérience | Résultat `[MESURÉ]` | Lecture |
|---|---|---|
| **A'** — `recharger()` retiré du `tearDown` de r21 | **`+12: All tests passed!`** | le chemin nominal ne laisse **aucune** chaîne en vol |
| **B'** — libération retirée du `tearDown` de r21 | **`+12: All tests passed!`** | idem |

**Ce que cela démontre, sans le surinterpréter** : le `tearDown` est un
**garde-fou de chemin d'échec**, pas la cause du vert. Le `setUp` corrigé suffit
au chemin nominal. Les deux mesures confirment le diagnostic : les barrières de
C-1/C-2 sont **toujours** libérées dans le chemin nominal, donc aucune chaîne
ne survit. La valeur du `tearDown` est de garantir que cela reste vrai **quand
un test échoue**, ce qui se produit précisément dans les moments où l'on a le
plus besoin d'isolation.

## 50.6 — Une mesure a corrigé une de MES assertions

`[MESURÉ]` La première version de CP-5 assertait `_consumes() isEmpty` après le
`tearDown`. **Elle a échoué** :
`Expected: empty / Actual: ['elo::FANTOME|TROT_ATTELE::01012025::R1C9']`.

L'identifiant revenait **par un autre chemin** que la continuation neutralisée.
Recherche dans `lib/services/alert_service.dart`, `_load()` l.1118-1120 :

```dart
for (final AppAlert a in _alerts) {
  if (a.id.isNotEmpty && a.priseEnCharge) _sentAlertIds.add(a.id);
}
```

C'est la **réconciliation « historique ↔ déduplication »** établie par R21
tour 16 / tour 18 : une alerte présente dans l'historique et marquée prise en
charge a, par construction, déjà été émise ; refuser de la considérer comme
consommée autoriserait la réémission d'une notification déjà vue.
`tearDownCorrige` appelle `recharger()` → `_load()` reconstruit l'ensemble
depuis l'historique. **La consolidation est LÉGITIME et VOULUE.**

**Décision** : c'est **mon assertion qui était fausse, pas la production**. Elle
a été corrigée pour affirmer le fait mesuré, et complétée par la vérification
qui compte réellement pour l'isolation : `tearDown` **puis** `setUp` ⇒
`_consumes()` **vide** (le vidage est postérieur à la réconciliation dans
l'ordre du `setUp`).

**Point de méthode** : « corriger » la production pour faire passer mon test
aurait été exactement ce qu'ARB-50 §4 interdit. Aucune ligne de production n'a
été touchée.

## 50.7 — Mesures de validation

Configuration **documentée et fixée** :

| Paramètre | Valeur `[MESURÉ]` |
|---|---|
| Flutter / Dart | **3.35.4** / **3.9.2** (gelés) |
| SHA de départ | **`fb9ac20`** |
| Cœurs | **4** (`nproc`) |
| Concurrence | **`-j 2`**, explicitement fixée (moitié des cœurs, valeur par défaut du paquet `test`) |

| Périmètre | Résultat `[MESURÉ]` |
|---|---|
| `r21_section4_atomicite_dedup_test.dart` | **`+12`** |
| `arb50_contamination_r21_test.dart` (CP-4→CP-7) | **`+4`** |
| `r21_arb45_continuations_asynchrones_test.dart` (ARB-45) | **`+16`** |
| **B1-T12** (16 fichiers, dont W7) | **`+411`** |
| `z63_articulation_cotes_test.dart` (21 tests) | **`+21`** |
| W7 `b1_t12_lot2c_badge_widget_test.dart`, graine **`77314429`** | **`+11`** (vert — voir §50.8) |
| Non-régression **É2** (13 fichiers) | **`+194`** |
| Non-régression **É3** | **`+43`** |
| `dart analyze` (2 fichiers modifiés/créés) | **`No issues found!`** |

## 50.8 — W7 : vérifié, stabilisé, NON rouvert

La consigne demandait de vérifier si l'instabilité de W7
(`b1_t12_lot2c_badge_widget_test.dart`, vert isolément sous la graine
`77314429`, cause non élucidée au 3 décembre) avait été résolue depuis.
`[MESURÉ]` : **`+11: All tests passed!`** sous cette graine exacte, et vert
dans le lot B1-T12 complet (`+411`).

**W7 n'est pas rouvert** : il n'y a plus d'instabilité à traiter.

## 50.9 — Ce que je ne revendique PAS

- **Je ne revendique pas que W.6 est résolu.** Il reste instable dans les suites
  intégrales, sa cause n'est pas établie, et il n'est **pas modifié**. Il est
  consigné comme point ouvert.
- **Je ne revendique pas que l'instabilité des suites A/B/C est expliquée par
  R21 seul.** L'attribution antérieure de l'échec à W.6 est **infirmée**, et
  R21 est **démontré** ; cela n'établit pas que R21 soit la seule cause
  possible d'un futur échec.
- **Je ne revendique pas d'avoir mesuré `_generationEtat` autrement que par ses
  effets observables** (`continuationsObsoletes`, `réservations`), faute
  d'accesseur dédié.
- **Je ne revendique pas que le `tearDown` soit nécessaire au chemin nominal** :
  les expériences A' et B' montrent le contraire. Il couvre le chemin d'échec.

## 50.10 — Fichiers touchés

| Fichier | Nature |
|---|---|
| `test/audit/r21_section4_atomicite_dedup_test.dart` | **harnais** : `setUp` +1 ligne (`recharger()`), second `setUp` de vérification, `tearDown` ajouté, helper `_canalEmission()` + registre. **Aucune assertion modifiée.** |
| `test/audit/arb50_contamination_r21_test.dart` | **créé** : contre-épreuve CP-4 → CP-7 |
| `docs/REGISTRE_ARBITRAGES_CHANTIER56.md` | ce §50 + correction d'attribution au §49.11 |
| `test/_diag_w6_test.dart` | **supprimé** (instrument temporaire) |
| `test/audit/_diag_arb50_contamination_test.dart` | **supprimé** (devenu le fichier CP définitif) |

---

# ARB-50 (suite et clôture) — DEUX DÉFAUTS DE PLUS, CAMPAGNE FINALE VERTE

**SHA de clôture** : `530e22a` — **Branche** `main` unique, **aucun push**.
**Décompte LOT 2 : 27 / 52** (inchangé : ARB-50 corrige des harnais).

## 51.1 — Campagne diagnostique initiale (sur `cb61dd0`)

| Suite | Graine | Résultat `[MESURÉ]` | Durée | Échec |
|---|---|---|---|---|
| **A** | aucune (ordre déclaré) | **`+5481 ~1` All tests passed**, `EXIT=0` | 16 min 34 s | **aucun** |
| **B** | `20260612` | **`+5480 ~1 -1`** Some tests failed, `EXIT=1` | 16 min 06 s | `e4_b4_arb35_elo_lecture_seule_test.dart` → **J1** |
| **C** | `77314429` | **`+5479 ~1 -2`** Some tests failed, `EXIT=1` | 16 min 41 s | **J1** + `e4_b4_initialisation_idempotente_test.dart` → **P2a** |

**Preuve que les trois suites ont tourné sur le MÊME code** — exigée et
vérifiée, non supposée :

| Vérification | Résultat |
|---|---|
| `git diff --name-only fb9ac20 cb61dd0 -- lib/` | **0 fichier** ⇒ code de production identique |
| Fichiers modifiés entre `fb9ac20` et `cb61dd0` | 2 docs + 2 tests ARB-50 uniquement |
| `mtime` des fichiers de test | `16:32:57` et `16:32:14` |
| Démarrage des suites | A `16:53:59`, B `17:10:55` ⇒ **postérieurs** |
| SHA256 des fichiers testés vs ceux du commit `cb61dd0` | **identiques** (`fa8b380e…`, `a1bc0f9b…`) |
| Arbre de travail au moment des suites | **propre** (0 fichier non suivi/modifié) |

⇒ **Les trois suites ont bien porté sur un contenu identique.** La mention de
`fb9ac20` dans la configuration décrit le point de départ du tour, pas le
contenu testé : celui-ci est `cb61dd0`, dont la seule différence avec `fb9ac20`
est documentaire et de test — **aucune ligne de `lib/`**.

## 51.2 — Défaut n°2 : J1 — état ELO « non chargé » impossible dans son fichier

**Nature** : précondition dépendant de l'ordre des tests, **intra-fichier**
(même isolate), pas inter-fichiers.

**Démonstration exigée, pièce par pièce :**

| Question | Réponse mesurée |
|---|---|
| Quel scénario initialise `_charge` ? | `elo.rechargerDepuisStockage()` (J2 l.87, J3 l.133, J4 l.147) : `_charge = false;` puis `await _charger();` ⇒ `_charge = true` (l.2492-2493) |
| Comment l'état persiste-t-il jusqu'à J1 ? | `viderMemoirePourResetComplet()` (l.4771-4773) ne fait que `_ratings.clear()` ; **`_charge` n'est pas touché**, volontairement (V29-C, commentaire l.4801-4804) |
| Dans quel ordre les scénarios s'exécutent-ils ? | ordre déclaré : J1 en **premier** ⇒ passe. Graine `20260612` : J1 **après** J2/J3/J4 ⇒ échoue |
| Pourquoi J1 n'a-t-il pas son état attendu ? | `ratingsChargesEnRam` vaut `true` ⇒ `Expected: false / Actual: <true>` (assertion l.57) |
| États partagés entre **fichiers** ? | **AUCUN** : chaque fichier `flutter test` a son propre isolate, `_charge` y repart de `false` (l.894) |
| États partagés entre **tests** d'un même fichier ? | **OUI** — c'est la cause, établie ci-dessus |
| États partagés entre **isolates** ? | **NON** — et c'est ce qui rend l'extraction correcte |

**Correction autorisée** : J1 **déplacé** dans
`e4_b4_arb35_elo_lecture_seule_j1_test.dart`. Corps, identifiant, titre,
données, préconditions, assertions : **repris mot pour mot**. L'état
`_charge == false` est obtenu par le **mécanisme natif de la plateforme**
(isolation de processus), sans aucun état artificiel.

**Aucune modification d'`EloService`** : pas de nouvelle API, `_charge` intact,
`viderMemoirePourResetComplet()` intact, `rechargerDepuisStockage()` intact.
V29-C et ARB-35 préservés. **`rechargerDepuisStockage()` n'a PAS été utilisée**
comme remède — elle aurait produit l'état inverse (`_charge = true`), ce que la
consigne avait correctement anticipé.

**Nombre de tests : inchangé** — historique 5 (J2→J6) + dédié 1 (J1) = **6**.

## 51.3 — Défaut n°3 : P2a — même classe, corrigée SANS toucher à la production

**Même classe, établissement indépendant** :

| Mesure | Résultat |
|---|---|
| Fichier en **ordre déclaré** | **`+11`** vert |
| Fichier sous graine **`77314429`** | **`+10 -1`** ⇒ **discriminant** : le défaut est intra-fichier et dépend de l'ordre |
| Assertion | P2a : `Expected: <1> / Actual: <0>`, « mesuré : 0 » |

**Cause lue dans le code** : `IaArchiveService.charger()` (l.360-361) commence
par `if (_charge) return;`. Sous cette graine, **P2b passe avant P2a** ; il a
déjà chargé le service. Les deux appels de P2a retournent immédiatement sans
atteindre `notifyListeners()` (l.377) : le compteur mesure `0`.

**Pourquoi ce n'est pas une régression de production** : la garde
`if (_charge) return` **est** l'idempotence voulue, et P2b la vérifie
légitimement. Le défaut est que P2a exige un état non chargé sans que le
harnais le lui donne.

**Correction — mécanisme de test DÉJÀ EXISTANT, zéro ligne de production** :
`IaArchiveService.oublierChargementPourTest()` (l.551, `@visibleForTesting`)
→ `_resetInMemory()` (l.517) remet `_charge = false` **et**
`_loadCompleter = null`. `setUp` ajouté **dans le groupe P2** uniquement
(P1 et P3 non affectés). Aucune assertion modifiée.

**Résultat** : `+11` vert en ordre déclaré, sous `77314429` **et** sous
`20260612`.

## 51.4 — Campagne finale de validation (sur `530e22a`, même code)

Configuration **identique et documentée** :

| Paramètre | Valeur |
|---|---|
| Flutter / Dart | **3.35.4** / **3.9.2** (gelés) |
| Cœurs | **4** (`nproc`) |
| Concurrence | **`-j 2`** — représentative des conditions normales (moitié des cœurs, défaut du paquet `test`) ; **non réduite pour masquer un défaut**, identique aux campagnes précédentes |
| SHA | **`530e22a`**, arbre **propre** (0 fichier non commité) |

| Suite | Graine | Résultat `[MESURÉ]` | Durée | `EXIT` |
|---|---|---|---|---|
| **A** | aucune | **`+5481 ~1` All tests passed** | 16 min 27 s | **0** |
| **B** | `20260612` | **`+5481 ~1` All tests passed** | 16 min 36 s | **0** |
| **C** | `77314429` | **`+5481 ~1` All tests passed** | 16 min 28 s | **0** |

**Aucun échec. Aucun nouveau skip** — le `~1` est le skip **préexistant**
`a26_coexistence_bareme_test.dart`, identique dans les trois suites et dans
toutes les campagnes antérieures. **Aucune assertion affaiblie**, aucune
suppression, aucun retry, aucun délai augmenté, **aucune modification de
`lib/`** sur l'ensemble d'ARB-50.

**Contre-épreuves individuelles conservées et vertes** :
`arb50_contamination_r21_test.dart` **`+4`** (CP-4 → CP-7), ARB-45 **`+16`**,
r21_section4 **`+12`**, ELO/V29-C/ARB-35 **`+61`**, B1-T12 **`+411`**,
Z63 **`+21`**, É2 **`+194`**, É3 **`+43`**.

## 51.5 — W.6 : constat conservé, sans revendication

Le test **n'est pas modifié**. L'hypothèse de l'état intermédiaire n'a pas été
confirmée par l'instrumentation. Dans les trois suites finales, W.6 est
**vert**. Le constat historique d'une instabilité **non reproduite** est
conservé tel quel : **aucune cause démontrée, aucune correction revendiquée**.
Si l'échec réapparaît, sa trace complète sera conservée et sa cause réelle
identifiée sans présomption.

## 51.6 — Recherche transversale : ce qui a été trouvé, et ce qui n'a PAS été fait

Recherche **limitée** aux catégories effectivement rencontrées :

| Piste | Résultat |
|---|---|
| Assertions exigeant un état « non chargé » (`ratingsChargesEnRam`) | **2 occurrences**, toutes deux dans J1 ⇒ traitées ; aucune autre dans le dépôt |
| Drapeaux persistants `_charge` / `_loaded` dans `lib/services/` | 7 services recensés (`arrivee_officielle`, `elo`, `ia_archive`, `ia_memory`, `pronostic_resultats_repository`, `quasi_gros_paris`, `resultat_officiel_repository`) — **recensement, PAS de modification** |
| Continuations asynchrones non drainées | R21 ⇒ **déjà traité** en ARB-50 (CP-4 → CP-7) |
| États de déduplication persistants | R21 ⇒ idem |

**Conformément à la consigne : une suspicion ne justifie pas une modification.**
Les 7 drapeaux recensés ne sont **pas** corrigés : aucun n'a produit d'échec
démontré. Aucune réécriture systématique n'a été entreprise.

## 51.7 — Clôture

**ARB-50 est clos.** Conditions remplies : suite A verte, suite B verte, suite C
verte, aucun nouvel échec, aucun nouveau skip, aucune assertion affaiblie,
aucune modification du code métier, contre-épreuves CP-4 à CP-7 conservées,
concurrence représentative maintenue.

**Prochaine étape : É5** (L2-5.1 → L2-5.15), objectif **42 / 52**.

---

# ARB-51 — AURA ROUGE EN REMPLACEMENT DE L'AURA ORANGE (LOT 3 / É8)

**Statut : `[DÉCIDÉ]` — arbitrage utilisateur, consigné avant toute implémentation.**
**Portée : GRAPHIQUE UNIQUEMENT.** Aucune règle mathématique, aucun poids, aucun seuil,
aucun critère, aucune formule n'est modifié par cet arbitrage.

## 51.1 — La décision

L'**aura ORANGE** prévue pour signaler une dégradation est **définitivement abandonnée** et
**remplacée** par une **aura ROUGE**.

Le vocabulaire d'affichage à trois états devient :

| Aura | Signification | Condition |
|---|---|---|
| **JAUNE** | **Amélioration** individuelle **DÉMONTRÉE** | La variation défavorable du score au cheval est établie par les données conservées, **et** le classement a suivi. |
| **ROUGE** | **Dégradation** individuelle **DÉMONTRÉE** | La variation défavorable du score au cheval est établie par les données conservées, **et** le classement a suivi. |
| **AUCUNE** | **Aucune causalité individuelle démontrée** | Tout le reste : déplacement mécanique, score sans effet sur le rang, causalité non déterminée. |

## 51.2 — Pourquoi aucune variante « orange » ne doit subsister

`[DÉCIDÉ]` Il ne doit **pas** exister deux variantes d'affichage (une orange et une rouge)
selon l'écran, le mode ou la version. Une seule couleur de dégradation est admise : **le rouge**.

**Conséquence opposable** : toute implémentation d'É8 qui produirait encore une aura orange
serait **en défaut**, et ce défaut devrait être **nommé**, pas absorbé. Cette formulation suit
exactement la règle déjà posée par **ARB-20** pour les règles de conservation.

## 51.3 — Ce que cet arbitrage NE fait pas

| Point | Statut |
|---|---|
| Modifier les 19 critères | **NON** |
| Modifier Σ des poids bruts = 1,26 | **NON** |
| Modifier β = 1 | **NON** |
| Modifier λ = 0 | **NON** |
| Modifier la fenêtre R = 30 min | **NON** |
| Modifier un seuil, une calibration, une normalisation | **NON** |
| Modifier une règle métier PMU | **NON** |
| Créer une règle d'attribution nouvelle | **NON** — les règles d'attribution d'É8 restent à écrire, sous §11 de la consigne du LOT 3 |
| Toucher à l'apprentissage | **NON** — une aura est un affichage, jamais une donnée réinjectée |

## 51.4 — Antériorité technique déjà livrée par É7

`[MESURÉ]` Le vocabulaire nécessaire à cet arbitrage existe déjà dans
`lib/services/conservation_comparative_t0.dart` (LOT 3 / É7), sous `CauseTransition` :

- `variationIndividuelle` — support de l'aura **JAUNE** ou **ROUGE** selon le **sens** ;
- `deplacementMecanique` — **aucune** aura ;
- `scoreSansEffetSurRang` — **aucune** aura ;
- `nonDeterminee` — **aucune** aura.

É8 devra **consommer** ce vocabulaire, non le redéfinir. La couleur est une **projection
d'affichage** de `variation` (signe de `rangA − rangB`) croisée avec `cause` : elle n'ajoute
aucune information qui ne soit déjà mesurée.

## 51.5 — Répercussion documentaire à effectuer

| Document | Action |
|---|---|
| `docs/CHECKLIST_LOT3_CHANTIER56.md` | §3.2 à §3.5 — référence à ARB-51 |
| Documents contractuels d'É8 | À mettre à jour **au moment d'É8**, pas avant |
| Code | Aucun changement à ce stade : É8 n'est pas engagé |

## 51.6 — Clôture

**Cet arbitrage est enregistré. É8 n'est PAS engagé** — conformément à §25 de la consigne du
LOT 3, É8 ne commence qu'après validation du bilan de clôture d'É7.

---

# ARB-52 — CATÉGORISATION DES AJUSTEMENTS (LOT 3 / É9, révision R14, 10 décembre 2026)

**Statut : `[DÉCIDÉ]`** — autorisation structurelle explicite de l'utilisateur,
10 décembre 2026, conformément au §29.3 de la feuille de route.

## 52.1 — La décision

L'exigence du **§5.5 du `PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md`**
(lignes 806-809) est **confirmée** : les statistiques comparatives doivent
produire le **nombre d'ajustements bénéfiques**, **défavorables** et **sans
effet**. Elle n'était pas raccordée : c'est chose faite.

**Quatre qualifications, et quatre seulement** :

| Qualification | Condition |
|---|---|
| **Bénéfique** | l'ajustement AMÉLIORE la performance mesurée |
| **Défavorable** | l'ajustement DÉGRADE la performance mesurée |
| **Sans effet** | la performance mesurée est **strictement identique** |
| **Non évaluable** | au moins une des deux valeurs manque |

## 52.2 — La règle, et pourquoi elle ne comporte AUCUN seuil

`[DÉCIDÉ]` La qualification est **purement comparative** : elle porte sur le
**signe** de `P(S) − P(B)` pour **un indicateur donné**, sur **une même course**,
avec **le même résultat officiel**.

- indicateur où **plus grand est meilleur** (`indicateurTopN`,
  `indicateurPremierCheval`) : différence `> 0` ⇒ **bénéfique**, `< 0` ⇒
  **défavorable**, `== 0` ⇒ **sans effet** ;
- indicateur où **plus petit est meilleur** (`indicateurRangMoyen`) : le sens est
  **inversé**, et il est **déclaré** par l'appelant (`SensPerformance`), jamais
  supposé ;
- valeur `null` d'un côté ou de l'autre ⇒ **non évaluable**.

**Aucun seuil n'est introduit** : ni `0,01`, ni `0,05`, ni « marge
significative ». La comparaison est celle des nombres réellement mesurés, en
respectant les conventions numériques déjà validées (tolérance `1e-12` pour
l'identité arithmétique, jamais pour qualifier un ajustement).

## 52.3 — Ce que cet arbitrage interdit explicitement

`[DÉCIDÉ]`

1. **Aucun score global d'ajustement.** Les qualifications sont **par
   indicateur** et ne sont **jamais** agrégées en une note unique.
2. **Aucune pondération supplémentaire.** Les poids de l'IA ne sont pas
   concernés, et aucun poids n'est créé pour cette catégorisation.
3. **Aucune qualification globale arbitraire.** Un ajustement peut améliorer le
   TOP3 **tout en dégradant** le TOP1 : les deux qualifications coexistent et
   sont publiées séparément.
4. **Aucune confusion entre évolution du classement et amélioration réelle.**
   Un déplacement de rang **n'est pas** une amélioration : seule la variation
   d'un indicateur de performance **rapporté au résultat officiel authentique**
   qualifie un ajustement. C'est la raison d'être de `MouvementsClassement` et
   `AmplitudeVariations` côté mouvement, et de `P(B)`/`P(S)` côté performance :
   **deux objets distincts, jamais confondus.**
5. **Aucune influence sur l'apprentissage.** Cette catégorisation est une
   **statistique d'observation**. Elle n'écrit rien, ne modifie aucun poids, et
   `MesureM1M2M3` n'est pas contourné.

## 52.4 — Cohérence avec λ = 0, et ce que cela implique

`[DÉCIDÉ]` Sous l'arbitrage en vigueur, `B_i = C_i(t₀)`, `β = 1`, `λ = 0`, donc
`S_i(t) = C_i(t)`. Les qualifications portent donc sur `P(S) − P(B)`, ce qui est
`M3` lorsque `P` est l'indicateur retenu.

⚠️ **Conséquence à ne pas masquer** : tant que `λ = 0`, `M2 = 0` **par
déduction**, et un ajustement « sans effet » au sens de `M2` ne peut pas être
observé. Ce n'est **pas** un défaut de la catégorisation : c'est la conséquence
arithmétique de l'arbitrage, déjà consignée. Les catégories restent pertinentes
sur `M3` (effet total B → S).

## 52.5 — Cohortes appariées

`[DÉCIDÉ]` La qualification n'est produite que si **les deux états** (B et S)
existent pour la course **et** que le **résultat officiel est disponible**. Une
course sans l'un des trois est **exclue et comptée comme exclusion nommée** —
jamais comptée comme « sans effet », ce qui serait une qualification fabriquée.

## 52.6 — Clôture

**Cet arbitrage est enregistré et raccordé.** Répercussion documentaire :
`docs/CHECKLIST_LOT3_CHANTIER56.md` §4.7 ; `docs/FEUILLE_DE_ROUTE_GENERALE.md`
§30.2.

---

# ARB-53 — SÉPARATION DES CLÔTURES TEMPORELLES (LOT 3 / É9, révision R14, 10 décembre 2026)

**Statut : `[DÉCIDÉ]`** — autorisation structurelle explicite de l'utilisateur,
10 décembre 2026.

## 53.1 — Le défaut mesuré

`[MESURÉ]` `VerdictVerrouillage` (`conservation_comparative_t0.dart:166`) ne
portait que **trois** valeurs, et la deuxième **fusionnait deux situations
distinctes** : `retardeOuManque`, documentée « Le verrou a été posé trop tard,
**ou n'a jamais été posé** ».

Or les conséquences statistiques diffèrent :

- un verrou **posé en retard** protège un pronostic qui a **évolué** : l'état B
  existe et est exploitable ;
- un verrou **manqué** signifie qu'**aucun** état B n'a été figé : la
  comparaison A/B **n'a pas de second terme**, et la course ne peut pas être
  comptée dans les cohortes appariées.

Les traiter comme une seule catégorie revient à compter dans les statistiques
des courses qui n'ont pas de mesure — exactement ce que le §5.5 interdit.

## 53.2 — La décision : quatre qualifications

| Qualification | Condition **sur les données réellement conservées** |
|---|---|
| **Normale** (`poseNormale`) | ligne `c56_verrou` présente, `instant_verrouillage` **antérieur ou égal** à `cible_t10` |
| **Retardée** (`poseRetardee`) | ligne présente, `instant_verrouillage` **strictement postérieur** à `cible_t10` |
| **Manquée** (`manquee`) | **aucune** ligne `c56_verrou` **ET** le départ est connu **ET** T−10 est **révolu** |
| **Indéterminée** (`indeterminate`) | tout le reste : ni verrou, ni heure de départ exploitable, ni `cible_t10` lisible, ou information contradictoire |

## 53.3 — Ce que cet arbitrage interdit

`[DÉCIDÉ]`

1. **Ne jamais qualifier « manquée » une course dont T−10 n'est pas encore
   atteint.** Une attente normale n'est pas un manquement : sans cette règle,
   toute course future serait comptée comme manquée.
2. **Ne jamais inventer un instant de verrouillage.** Si `instant_verrouillage`
   est illisible, la qualification est **indéterminée** — jamais « retardée ».
3. **Ne jamais reconstruire rétroactivement** un pronostic ou un verrou.
4. **Ne rien modifier** du déclencheur T−10 (`kFenetreVerrouillageT10` = 10 min),
   des règles de verrouillage, de la replanification, de la reprise, des
   protections temporelles ni des données historiques.
5. **Aucune migration SQLite** : la qualification est **dérivée** des colonnes
   existantes (`cible_t10`, `instant_verrouillage`, `etat`, `heure_depart`).

## 53.4 — Compatibilité des représentations historiques

`[DÉCIDÉ]` L'ancienne valeur fusionnée `retardeOuManque` **disparaît** de
l'énumération. Les consommateurs directs recensés sont **deux widgets**
(`consultation_conservation.dart:282`, `statistiques_comparatives_panel.dart:467`)
et ils sont adaptés. Aucun test historique n'assertait cette valeur
(`grep -rc "VerdictVerrouillage" test/` ⇒ **0**), donc **aucune assertion
historique n'est affaiblie**.

## 53.5 — Clôture

**Cet arbitrage est enregistré et raccordé.** Répercussion documentaire :
`docs/CHECKLIST_LOT3_CHANTIER56.md` §4.8 ;
`docs/FEUILLE_DE_ROUTE_GENERALE.md` §30.2.

---

# ARB-54 — WIDGET ANDROID NATIF REPORTÉ AU BLOC 3 (révision R14, 10 décembre 2026)

**Statut : `[DÉCIDÉ]`** — arbitrage utilisateur du 10 décembre 2026.

## 54.1 — La décision

Le widget Android natif d'écran d'accueil **n'est pas modifié** dans le
périmètre du chantier 56. Son défaut historique (« Impossible d'ajouter le
widget », aucune donnée, aucune réaction au clic) est **antérieur au chantier
56** et fait l'objet d'un **chantier obligatoire du BLOC 3** : **chantier 64** —
« Réparation complète et intégration des deux pronostics dans le widget Android
natif » (feuille de route, §30.3).

## 54.2 — Pourquoi la justification antérieure est écartée

`[DÉCIDÉ]` L'argument « l'IA initiale est la seule source d'apprentissage, donc
le widget n'affiche que la ligne 1 » **ne suffit pas** à justifier l'absence du
second pronostic dans un composant **d'affichage**. Il est donc **retenu comme
insuffisant** et **remplacé** par un report explicite, motivé et tracé — non par
un silence.

## 54.3 — Interdictions maintenues

`[DÉCIDÉ]` Ne pas modifier, dans le chantier 56 : `lib/services/widget_service.dart`,
`RacePredictorWidget.kt`, `race_predictor_widget.xml`, `AndroidManifest.xml` pour
ce chantier, ni les mécanismes de transmission. **Aucune lecture SQLite
spécifique** au widget. **Aucune nouvelle investigation.**

## 54.4 — Clôture

**Cet arbitrage est enregistré.** Il ne bloque plus la clôture du LOT 3.

---

## ARB-55 — CONTRE-ÉPREUVE DU VERROUILLAGE NORMAL À T−10 (révision R15)

**Date** : 10 décembre 2026.
**Origine** : réserve §10.5 de `CHECKLIST_LOT3_CHANTIER56.md`, seule réserve
subsistante du LOT 3.
**Portée** : **aucune décision nouvelle**. Cet arbitrage **constate** une
propriété du mécanisme existant et la **fige par un test**. Il ne modifie ni
règle, ni seuil, ni formulaire.

### ARB-55.1 — Le défaut de couverture, et sa cause exacte

`[DÉRIVÉ]` `VerdictVerrouillage.poseNormale` est défini par
`!pose.isAfter(cible)` (`conservation_comparative_t0.dart`). Or
`ClotureTemporellePronostic.appliquer` n'appelle `appliquerVerrou` que si
`etatVerrouA(...) == EtatVerrouT10.verrouille`, c'est-à-dire si
`!instant.isBefore(depart − 10 min)` (`raccordement_t10.dart:561`).

Conséquence : le retard mesuré `instant − cible` est **toujours** `>= 0`. Donc
`poseNormale` n'est atteignable **qu'à l'égalité exacte T−10**. Toute pose
postérieure à la milliseconde près donne `poseRetardee`.

La brique 6 ne couvrait que `poseRetardee` (CL-2) et l'absence de verrou
(CL-1, CL-3, CL-4, CL-5). `poseNormale` n'était donc **produite par aucun
test**.

### ARB-55.2 — La décision retenue

`[DÉCIDÉ]` **Ne rien modifier dans `lib/`**, et produire `poseNormale` par le
**chemin de production réel**, appelé à `instant == depart − 10 min`.

Justification : aucun défaut de comportement n'est démontré. Le mécanisme fait
exactement ce que le contrat PMU-7 exige — il verrouille à l'égalité, refuse
avant, et publie le retard après. Le défaut est un **défaut de couverture de
test**, pas un défaut de code. Le §3 de la consigne interdit de modifier la
production dans ce cas.

### ARB-55.3 — Ancrage temporel : pourquoi `HH:30`

`[DÉRIVÉ]` `ZtCourse.heureDateTime` construit un `DateTime` **local** à partir
de `heure` (`HH:mm`) et `dateStr` (`ddmmyyyy`) ; les instants de verrou sont
persistés en **UTC**.

Pour que l'égalité T−10 survive à la conversion, le départ doit porter une
heure ronde : tout décalage de fuseau terrestre est un multiple entier de
15 min, donc `HH:30 − 10 min = HH:20` reste une minute entière dans les deux
référentiels, sans seconde parasite.

`[DÉCIDÉ]` Le choix de `HH:30` est un **ancrage de test**, pas une tolérance
introduite dans la production. Une heure arbitraire (`HH:47`) aurait rendu la
preuve dépendante du fuseau d'exécution, donc fragile.

### ARB-55.4 — Interdictions respectées

- **Aucun verrou inséré à la main** dans `c56_verrou` ; l'unique écriture
  provient de `RaccordementT10.appliquerVerrou`.
- **`kFenetreVerrouillageT10` non modifié, non recopié** : importé depuis
  `lecture_externe_t0.dart`.
- **Aucune tolérance temporelle** : l'égalité admise est celle du contrat
  PMU-7, pas un epsilon.
- **Aucune heure de départ inventée** : le test vérifie explicitement que
  `heureDateTime` n'est pas la sentinelle `kAnneeSentinelleDepart`.
- **Aucun mécanisme protégé touché** : ni déclencheur, ni règles de
  verrouillage, ni replanification, ni reprise, ni données historiques.
- **Aucune migration SQLite.**
- **Aucun code de production modifié.**

### ARB-55.5 — Preuves `[MESURÉ]`

Trace de production observée lors de la contre-épreuve :

```
[ClotureT10] R6/C3 → verrouPose · verrou T−10 POSÉ à « 2026-12-10T12:20:00.000Z »
              (cible « 2026-12-10T12:20:00.000Z »)
[ClotureT10] R6/C3 → verrouDejaPose · verrou DÉJÀ POSÉ le « 2026-12-10T12:20:00.000Z »
```

Égalité exacte à la milliseconde entre `instant_verrouillage` et `cible_t10`.

Propriétés vérifiées : pose effective (`verrouPose`, `verrousPoses == 1`,
`retards[...] == Duration.zero`), persistance (`COUNT(c56_verrou) == 1`,
`etat == 'verrouille'`), concordance relue **en base**, qualification
`poseNormale` (et `isNot` sur les trois autres valeurs), stabilité
(`empreinte`, `contenu`, `version_contenu`, `instant_t0` identiques),
absence de recalcul rétroactif (`COUNT(c56_pronostic_initial)` inchangé,
`COUNT(c56_actualisation)` inchangé, seconde clôture ⇒ `verrouDejaPose` avec
conservation de l'instant d'origine).

### ARB-55.6 — Limite reconnue

`[NON MESURABLE]` La contre-épreuve prouve `poseNormale` pour **une** course,
sur **un** fuseau (UTC dans le sandbox), à **une** exécution. Elle ne démontre
ni la reproductibilité sur un fuseau non entier, ni la tenue face à une dérive
d'horloge d'appareil. Ces points restent inscrits au §9.9 de la checklist et
relèvent du BLOC 3 (vérification sur appareil réel).

**Fin ARB-55.**

---

## ARB-56 — É10 du LOT 4 RENFORCÉE : vérification approfondie de bout en bout des LOTS 1, 2 et 3

**Statut** : `[DÉCIDÉ]` — décision utilisateur du 10 décembre 2026.
**Référence de recherche** : `ARB-56` · `É10 RENFORCÉE` · `LOT 4`.
**Portée** : **documentaire et méthodologique**. Cet arbitrage **ne réalise
rien** du LOT 4 et **n'engage aucune étape**.

### ARB-56.1 — Le constat qui motive la décision

`[MESURÉ]` L'analyse indépendante du ZIP GitHub du LOT 3 a établi que des
défauts réels avaient survécu à une clôture pourtant déclarée « validée par la
suite complète ». Quatre défauts applicatifs (**D1** à **D4**) et un défaut de
rapprochement des identités de course n'ont été mis au jour qu'**après** la
clôture, par une relecture externe — pas par les tests du projet.

`[DÉRIVÉ]` La conclusion n'est pas que les tests étaient faux, mais qu'ils
**mesuraient les services sans mesurer leur consommation réelle**. Un service
correct et un affichage incorrect peuvent coexister avec une suite entièrement
verte.

### ARB-56.2 — La décision

`[DÉCIDÉ]` L'étape **É10** du **LOT 4** est **renforcée** et porte désormais
explicitement :

> « **Vérification approfondie de bout en bout des LOTS 1, 2 et 3 du
> chantier 56.** »

Cette vérification :

1. est réalisée **dès le démarrage du LOT 4** ;
2. intervient **après** la correction définitive du LOT 3, sa validation
   complète, la sauvegarde générale, la synchronisation GitHub et la
   vérification indépendante du nouveau ZIP ;
3. est **terminée avant** tout engagement d'**É11** (performances et stockage) ;
4. **ne constitue pas un nouveau chantier parallèle** : elle **fait partie
   intégrante d'É10** et n'ajoute aucune étape à la séquence
   `É0 → É1 → É4 → É2 → É3 → É5 → É6 → É7 → É8 → É9 → É10 → É11 → É12`.

### ARB-56.3 — Nouvelle méthode de validation obligatoire

`[DÉCIDÉ]` **La réussite des tests unitaires ne suffit plus** à déclarer une
fonctionnalité conforme. Pour chaque exigence concernée, la **chaîne réelle de
fonctionnement** doit être vérifiée :

```
Acquisition → identification → persistance → lecture → calcul
            → transmission → agrégation → affichage ou action finale
```

La chaîne est adaptée à la nature de la fonctionnalité. Deux corollaires :

- un **service interne** doit être validé jusqu'à son **véritable consommateur
  de production** ;
- un **affichage utilisateur** doit être validé jusqu'aux **valeurs réellement
  présentées**.

Sont explicitement recherchés : services présents mais jamais utilisés ;
fonctionnalités déclarées terminées mais non raccordées ; incompatibilités
d'identifiants ; données perdues entre deux services ; paramètres ignorés ;
valeurs calculées mais non exploitées ; valeurs affichées incorrectes ;
dénominateurs incorrects ; données indisponibles présentées comme des résultats
nuls ; références temporelles incohérentes ; harnais ne reproduisant pas le
comportement réel ; tests verts ne démontrant pas leur exigence.

### ARB-56.4 — Pertinence des contre-épreuves

`[DÉCIDÉ]` Les preuves existantes sont **réutilisées** lorsqu'elles couvrent
réellement l'exigence ; aucun test n'est multiplié artificiellement. Lorsque la
pertinence d'une contre-épreuve n'est pas démontrée, une **mutation temporaire
ciblée** est utilisée pour vérifier qu'elle détecte effectivement le défaut
qu'elle doit empêcher, puis le code est **immédiatement restauré** et **aucune
mutation n'est conservée**. Aucun mécanisme protégé n'est modifié dans le seul
but de réaliser une mutation.

`[DÉCIDÉ]` Il est **interdit de prétendre** avoir testé l'intégralité des
comportements possibles à partir de quelques scénarios. Les limites des
validations Dart, SQLite, Flutter, widgets et **Android réel** sont
**distinguées** et déclarées.

### ARB-56.5 — Correction et stabilisation avant É11

`[DÉCIDÉ]` Les défauts **réellement démontrés** pendant É10 sont corrigés avant
de poursuivre, **une correction à la fois**, avec tests ciblés,
contre-épreuves pertinentes, suite complète de non-régression, analyse statique,
actualisation documentaire et stabilisation. Les LOTS 1, 2 et 3 ne sont **pas
recommencés arbitrairement** ; aucun mécanisme correct n'est modifié **sans
défaut démontré**.

`[DÉCIDÉ]` **É11 ne commence qu'après validation d'É10. É12 n'intervient
qu'après validation d'É11.**

### ARB-56.6 — Ce que cette vérification ne remplace pas

`[DÉCIDÉ]` La vérification approfondie reste **limitée au chantier 56**. Elle
**ne remplace pas** l'audit global des 100 % de l'application prévu au
**BLOC 3**, ni la campagne de tests sur 10 jours, ni les validations **Android
réelles**.

### ARB-56.7 — Protections maintenues

`[DÉCIDÉ]` Cet arbitrage **ne modifie aucune** protection absolue : 19 critères,
formules, poids (Σ bruts = 1,26), descente de gradient, seuils, TOP3 learning,
ELO, calibration, normalisation, apprentissage, moteur de résolution des gains,
`VerdictGain`, garde architecturale B0/1, déclencheur T−10, mécanismes de
restauration, règles de conservation. **β = 1**, **λ = 0**, **18 coefficients
externes non activés**, **R = 30 min**, **`_maxPronostics` = 600**,
**`_maxPronosticsAge` = 90**, **`kPurgeE1CActivee = false`**, **aucune migration
SQLite**, **aucun second moteur**, **aucune branche secondaire**.

**Fin ARB-56.**

---

## ARB-57 — Places payées : règle de « bon conseil » de la mémoire IA et tickets déjà enregistrés

**Statut : `[EN ATTENTE DE DÉCISION]`. Rien de ce qui suit n'est appliqué.**
Date d'ouverture : 13/12/2026. Commits de référence : `9006b74` (mesure et
variante isolée) et `8877d54` (recensement et onglet d'audit).

### ARB-57.1 — Le constat

`[MESURÉ]` `IaMemoryService._estBonConseilParType` (`ia_memory_service.dart`,
fichier protégé, **non modifié**) compte un « Simple Placé » et un
« Gagnant+Placé » comme réussis dès que le favori IA est dans les trois
premiers, quel que soit le nombre de chevaux inscrits.

`[MESURÉ]` Règlement (`/home/user/recherche_pmu/reglement.txt`, l. 1251-1258 et
1270-1273) : deux places payées de 4 à 7 inscrits, trois à partir de 8.

`[MESURÉ]` Balayage indépendant (Python) des cinq journées capturées
(15, 16, 17, 18 et 20/11/2026), journal
`E10_PLACE_MEMOIRE_IA_balayage_captures_python.log` : 299 courses avec rapport
Simple Placé. La règle du règlement désigne exactement les chevaux payés dans
299 cas sur 299. La règle « rang ≤ 3 » désigne un cheval non payé dans les
36 courses de 4 à 7 inscrits (12,0 % des courses), et dans aucune des 263
autres.

### ARB-57.2 — Les conséquences mesurées

`[MESURÉ]` par le chemin de production `analyseJourneeComplete`, sur trois
Simple Placé dont le favori finit 3e dans des champs de 7, 7 et 5 inscrits
(`test/e10_place_memoire_ia_test.dart`, MP-01 à MP-04) :

| Grandeur | Règle actuelle | Si les trois paris étaient comptés perdus |
|---|---|---|
| Taux de réussite « Simple Placé » | 100 % (3/3) | 0 % (0/3) ; le PMU n'en paie aucun |
| Seuil `seuilSimplePlace` après la journée | 65 → 64,25 | 65 → 65,75 |
| Poids de l'indice « réussite » | 0,25 → 0,251642 | 0,25 → 0,244233 |

Même écart pour le Gagnant+Placé (seuil : −0,975 au lieu d'une hausse).
Le seuil baisse au lieu de monter : l'IA conseille ce pari plus facilement
après des paris que le PMU n'a pas payés.

`[DÉRIVÉ]` (lecture du code, appelants de `_estBonConseilParType`) Sont aussi
alimentés par cette règle : statistiques par type, série en cours, calendrier
(palier de couleur, étoile), dialogue « Précision IA », profil, diagnostic par
type, taux de réussite de l'écran ROI.

`[NON MESURABLE]` ici : l'effet cumulé sur les seuils réels de l'utilisateur.
Il dépend de la part de ses conseils Placé tombés au rang 3 en petit champ ;
aucune donnée réelle n'est disponible dans le bac à sable. L'onglet
« Audit IA → 🎫 Paris Placé » la mesure sur l'appareil, en lecture seule.

### ARB-57.3 — Ce qui est prêt, non branché

- `lib/services/variante_bon_conseil_place.dart` : la même décision rendue selon
  le règlement, par la règle déjà centralisée (`verdict_simple_place.dart`).
  Elle rend `null` quand le nombre d'inscrits est inconnu. Elle n'est appelée
  par aucun chemin d'apprentissage ni de statistique (garde MP-07).
- Source du nombre d'inscrits : `nombreDeclaresPartants` conservé avec l'arrivée
  officielle (L0), sinon les participants du résultat officiel conservé.
  `IaPronostic` ne porte pas ce nombre.

### ARB-57.4 — Les options

- **Option A — ne rien changer.** La règle reste « rang ≤ 3 ». Les écrans qui
  affichent un taux de réussite Placé gardent un chiffre supérieur à ce que le
  PMU paie en petit champ. Aucun risque sur l'apprentissage acquis.
- **Option B — affichage seul.** Les statistiques affichées (calendrier, série,
  profil, ROI) lisent la variante ; l'apprentissage (seuils, poids d'indices)
  garde la règle historique. Les chiffres affichés deviennent justes ; ils ne
  correspondent plus exactement à ce que l'apprentissage a utilisé.
- **Option C — apprentissage à venir.** `_estBonConseilParType` applique le
  règlement pour les résultats enregistrés après la décision. Les seuils et
  poids déjà acquis ne sont pas recalculés. Quand le nombre d'inscrits est
  inconnu, il faut choisir : garder « rang ≤ 3 » (comportement actuel) ou ne pas
  compter le pari.
- **Option D — C + recalcul de l'historique.** Écartée d'office : elle
  contrevient à « aucun recalcul rétroactif » et « ne pas modifier
  automatiquement les connaissances acquises ».

Les options B et C modifient un mécanisme protégé (statistiques ou
apprentissage) : elles ne seront pas exécutées sans décision explicite.

### ARB-57.5 — Tickets déjà enregistrés : procédure de régularisation proposée

`[MESURÉ]` Deux défauts corrigés (`0f7a288`, `111a3f4`) ont pu laisser un
verdict ou un gain erroné sur des tickets Placé enregistrés auparavant ;
`enregistrerResultatPari` n'écrase jamais un résultat existant. **Aucun ticket
n'a été recalculé.**

Fait : un recensement en lecture seule (`recensement_tickets_place.dart`,
onglet « Audit IA → 🎫 Paris Placé », RT-01 à RT-09). Il classe chaque écart
par niveau de preuve : *établi* (rapport officiel conservé, verdict et montant
du moteur de gains), *probable* (arrivée et inscrits connus), *à vérifier*
(inscrits inconnus).

Procédure proposée, **non exécutée**, soumise à validation :

1. L'utilisateur ouvre l'onglet et lit la liste. Rien n'est modifié.
2. Pour chaque ticket qu'il choisit, et seulement si la preuve est *établie*,
   l'application propose le verdict et le montant du moteur de gains officiel.
3. L'utilisateur confirme ticket par ticket. Aucune régularisation groupée,
   aucune régularisation automatique.
4. Chaque régularisation conserve l'ancienne valeur (verdict, gain, date) dans
   un journal horodaté, et reste réversible.
5. Les tickets *probables* ou *à vérifier* ne sont jamais régularisés par
   l'application ; ils restent signalés.
6. Les statistiques déjà calculées et l'apprentissage de l'IA ne sont pas
   rejoués.

Points à trancher avant tout développement : le principe même d'une
régularisation ; son effet sur le solde et les statistiques du profil ; le
sort des notifications de gain déjà émises.

### ARB-57.6 — Constat connexe, non corrigé

`[MESURÉ]` Dans les 36 courses de 4 à 7 inscrits des captures, le PMU ne publie
ni « Couplé Gagnant » ni « Couplé Placé » : seulement le « Couplé Ordre »
(36/36). Aucun Tiercé, Quarté+ ni Quinté+ n'y est publié.

`[DÉRIVÉ]` La cascade de recommandation
(`recommandation_pari_service.dart`) ne lit pas la taille du champ : elle peut
conseiller un Couplé Placé ou un Couplé Gagnant sur une course où ce pari
n'est pas offert. Le ROI officiel classe alors le pari « indéterminé »
(RO-06b) ; la mémoire IA, elle, peut le compter réussi.

`[HYPOTHÈSE]` La fréquence réelle de ce cas chez l'utilisateur n'est pas
mesurée. La cascade décide de ce que l'IA conseille : toute modification
relève d'un arbitrage, elle n'a pas été touchée.

### ARB-57.7 — Complément du 13/12/2026 : étude mathématique

`[MESURÉ]` sur 2 534 courses à dividendes officiels (`docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`, §11 ; journaux `30_apprentissage.log` D5 et `50_seuils_arb57.log` D9).

- La règle « 2 places de 4 à 7 inscrits, 3 à partir de 8 » donne le nombre de dividendes publiés dans 2 522 courses sur 2 522 hors ex æquo.
- Règle actuelle (rang ≤ 3) : 30 favoris comptés bons à tort, aucun dans l'autre sens ; taux surestimé de 1,18 point tous champs confondus, de 14,0 points dans les champs de 4 à 7 inscrits.
- Effectifs inconnus : au moins 8 partants analysés ⇒ trois places payées, sans ambiguïté (90,4 % des courses). En dessous, aucun verdict : jamais de repli sur « rang ≤ 3 ».
- Pas de correction rétroactive des seuils ni des poids (donnée manquante, ajustements bornés donc non soustractibles, mémoire tronquée, second apprentissage interdit).
- Ordre de grandeur : la boucle des seuils ne peut de toute façon pas atteindre ses cibles avec le score affiché comme variable (§10.3 du même document) ;
  corriger le verdict rend la mesure exacte, pas la boucle fonctionnelle. Voir ARB-A11.

Recommandation inchangée : option B (règle réglementaire, abstention si l'effectif est indéterminable), prospective, avec date de rupture. **Toujours en attente de décision.**

**Fin ARB-57 (en attente).**

---

## Arbitrages ouverts par la recherche mathématique du 13/12/2026

**Statut : `[EN ATTENTE DE DÉCISION]`. Rien n'est appliqué.** Détail, mesures et options : `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`, §16.

| Réf. | Objet | Recommandation |
|---|---|---|
| ARB-A11 | Seuils comparés au score affiché, qui croît avec la taille du champ | décider sur la probabilité `softmax(β·C)` |
| ARB-RM4 | Cibles des seuils (30 %, 50 %…) hors d'atteinte | à recaler après ARB-A11 |
| ARB-A6 | Règle d'apprentissage des 19 poids | estimation par vraisemblance (V6) après confirmation sur une seconde période ; ne pas corriger les dénominateurs seuls |
| ARB-A6 bis | Non-partants comptés perdants | les exclure, prospectif |
| ARB-A7 | Musique : suffixes d'obstacle ignorés, jeton `0` ignoré | variante V-M3 |
| ARB-A8 | ELO : point neutre à 1 600 pour une valeur initiale de 1 500 | centrer sur 1 500 |
| ARB-A4 | Divergence présentée comme détecteur de valeur | retirer ce libellé ; aucune formule de remplacement démontrée |
| ARB-A5 | Critère discipline = « a déjà couru cette distance » | indifférent pour le pronostic |
| ARB-RM1 | `poidsRel` orienté à l'envers en galop | neutraliser |
| ARB-RM2 | Mouvement de cote compté en plus de la cote | à instruire avec des relevés horodatés (PC-21) |
| ARB-RM3 | Cinq champs externes à effet établi à score donné | λ = 0 maintenu ; seconde période d'abord |

**Fin des arbitrages de la recherche mathématique (en attente).**
