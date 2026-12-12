# RAPPORT DE CLÔTURE — CHANTIER 56 / É1-C

**Date :** 4 décembre 2026.
**Branche :** `main` uniquement. **Aucun push.**
**Objet :** dernières vérifications de sécurité R-2, R-3, R-6, Z1 ; preuves des
contrôles opérationnels ; clôture d'É1-C.

---

## §0 — RÉSUMÉ DES CONCLUSIONS

| Point | Verdict | Nature |
|---|---|---|
| **R-2** | **SCÉNARIO IMPOSSIBLE** — la file d'attente S2 **n'a aucun écrivain**. Une entrée dégradée reste présente et protège. | `[MESURÉ]` |
| **R-3** | **LIMITE RÉELLE ET BORNÉE** — une entrée L0 à rangs vides protège en mémoire mais disparaît au redémarrage. **Aucun producteur ne crée de tels rangs.** | `[MESURÉ]` |
| **R-6** | **COUVERT** — toute erreur détectable conserve. Signal L0 plus riche que le signal S2. | `[MESURÉ]` |
| **Z1** | **RISQUE RÉEL, BORNÉ, NON CORRIGÉ** — `COURSE_ANNULEE` est écrasable, mais **aucun producteur ne le produit**. | `[MESURÉ]` |
| **DÉFAUT TROUVÉ** | **Le curseur du rapport n'est PAS un point de reprise** — deux tests portaient des noms faux. | `[MESURÉ]` → **corrigé** |
| **Code de production** | **AUCUNE modification** — aucune correction n'a été nécessaire. | `[MESURÉ]` |
| **`kPurgeE1CActivee`** | **`false`** — inchangé. | `[MESURÉ]` |

**Conclusion générale : aucun défaut de sûreté n'a été démontré dans le service
de purge.** Les défauts trouvés sont des **erreurs de documentation de mes
propres tests**, corrigées sans affaiblir aucune assertion.

---

## §1 — R-2 : LE DÉCODAGE SILENCIEUX PEUT-IL OUVRIR R8 À TORT ?

### §1.1 — La question posée

Le scénario redouté était : *une donnée officielle existe → son décodage échoue
→ l'erreur n'est pas signalée → la source paraît vide → R8 devient admissible →
le pronostic est supprimé.*

### §1.2 — Résultat : le scénario est **impossible**, pour deux raisons indépendantes

> **MISE À JOUR DU 12/12/2026 — É10 renforcée / PC-01 (commits `c7e8b5d` et suivant). La « Raison 1 » ci-dessous n'est plus vraie.**
>
> `[MESURÉ]` La file `kResultatOfficielPendingKey` a désormais un écrivain. Une entrée dont l'écriture de mois échoue y est rangée, relue au chargement, rejouée une fois par processus, exportée et restaurée (tests LR-07, LR-08, LR-15, LR-21, LR-22, LR-23 de `test/services/e10_pc01b_limites_residuelles_test.dart`). Cet ajout a été validé par l'arbitrage utilisateur n° 3 du 12/12/2026, sur la perte de données mesurée par LR-07 et LR-15.
>
> `[MESURÉ]` La conséquence prévue au §1.3 (« R-2 redeviendrait atteignable ») est traitée dans le même commit : une file illisible ou partiellement comprise **n'est plus avalée en silence**. Elle renseigne `derniereErreur` (« file d'attente illisible (conservée intacte) »), et la purge tient alors S2 pour douteuse (`purge_pronostics_sqlite.dart:854`). Les tests T3 et P6, qui constataient l'absence de signal, constatent maintenant le signal ; leurs autres assertions (`supprimes == 0`, entrée du shard lue) sont inchangées.
>
> Ce qui reste exact : après une écriture officielle **réussie**, aucune clé de file n'existe (test T1, assertion inchangée) ; et la « Raison 2 » ci-dessous.
>
> Le texte d'origine est conservé tel quel pour la traçabilité.

**Raison 1 — le conteneur muet n'existe pas.** `[MESURÉ]`

R-2 ne pouvait frapper que la **file d'attente** `kResultatOfficielPendingKey`,
seul conteneur dont l'échec de décodage est avalé (`catch (_) { return null; }`,
`resultat_officiel_repository.dart:646`). Or cette file **n'a aucun écrivain** :

| Preuve | Résultat |
|---|---|
| `grep -rn "resultat_officiel_pending_v1" lib/` | **1 occurrence** : la déclaration de la constante `:486` |
| `grep -n "_enAttente"` dans le repository | **7 occurrences** : 1 déclaration, 1 lecture de secours `:673`, 1 lecture `:720`, 1 `addAll` depuis le disque `:601`, 2 `clear()` de test, 1 commentaire |
| Commentaire du code | `:782-792` déclare explicitement : « la file `_enAttente` n'a AUCUN écrivain, dans aucune version de l'historique » |
| **Vérification à l'exécution (test T1)** | Après une écriture officielle **réussie**, `prefs.getKeys().contains(kResultatOfficielPendingKey)` est **faux** |

`[DÉRIVÉ]` **R-2 n'a pas de support de stockage.** On ne peut pas corrompre une
donnée qui n'est jamais écrite. Le risque était **déclaré sans être
atteignable** : je l'ai surestimé dans mon rapport précédent.

**Raison 2 — une entrée dégradée n'est jamais perdue.** `[MESURÉ]`

Le shard mensuel est le **seul** conteneur réellement écrit. Si un champ interne
y est altéré, `fromJson` **ne lève pas** : il dégrade le champ et rend une entrée
**non nulle**.

Mesure directe (test T2, shard réellement écrit par `enregistrer()` puis champ
`rapports` remplacé par `'PAS_UNE_LISTE'`) :

```
derniereErreur        = null          (aucun signal levé)
entreePourIdentite    ≠ null          (l'entrée est PRÉSENTE)
  porteUneArrivee     = false
  porteDesRapports    = false
  estExploitable      = false
  arriveeDefinitive   = null
```

`[DÉRIVÉ]` L'entrée dégradée est **présente**, donc R1 s'applique : **la
suppression est refusée**. Test T2 : `supprimes == 0`, motif
`contradictionS3S2`.

**Test T3** pousse le scénario à son terme : file corrompue **et** entrée réelle
dans le shard ⇒ la file est avalée sans signal (limite confirmée), mais le shard
est lu normalement ⇒ `supprimes == 0`.

### §1.3 — Protection minimale nécessaire

**Aucune.** Le code de production n'a pas été modifié.

> **MISE À JOUR DU 12/12/2026.** Cette phrase décrit l'état à la clôture d'É1-C. Depuis, l'écrivain de file annoncé ci-dessous comme hypothèse a été introduit (PC-01, arbitrage n° 3), avec la protection correspondante : voir l'encadré du §1.2.

Les deux raisons ci-dessus sont **structurelles** : la file n'est pas écrite, et
le décodage par entrée dégrade au lieu de perdre. Ajouter une protection serait
ajouter du code pour un risque non atteignable — ce que vous m'avez interdit.

**Ce que je maintiens comme limite résiduelle, sans le corriger** `[DÉCLARÉ]` :
si un jour un écrivain de file est introduit dans le repository (fichier
protégé), **R-2 redeviendrait atteignable**. Le commentaire de `:782-792` et ce
rapport doivent alors être relus.

---

## §2 — R-3 : L0, ABSENCE RÉELLE vs ENTRÉE INVALIDE

### §2.1 — La distinction demandée, mesurée

| Situation | En mémoire | Après redémarrage | Test |
|---|---|---|---|
| **Entrée valide** | présente | **présente** | `U1` |
| **Entrée à rangs vides** | **présente** (protège) | **ABSENTE** | `Q7/Q9`, `U2` |
| **Aucune entrée** | absente | absente | `Q8` |
| **Shard illisible** | signé (`parfaite == false`) | signé | `V1` |

**Cause exacte de la disparition** `[MESURÉ]` :
`_decoderShard` (`arrivee_officielle_service.dart:1022`) appelle
`lireOrdreArrivee(v['rangs'])`, qui rend `null` pour une liste vide
(`:665-666` : `if (brut is! List || brut.isEmpty) return null`), puis
`if (rangs == null) continue;` (`:1022`) **écarte l'entrée sans signaler
d'erreur**.

### §2.2 — Ce que cela signifie pour R8

**Mesuré par `U2`** : une course avec `COURSE_ANNULEE`, S2 absente, et une
entrée L0 à rangs vides **en mémoire** est **conservée**. Après **redémarrage**,
la même course devient **admissible** et le pronostic **est supprimé**
(`supprimes == 1`).

`[DÉRIVÉ]` La protection reposait sur un état **non durable**. Ce n'est pas un
défaut de la purge : c'est une propriété du format L0, antérieure à É1-C.

### §2.3 — Cette situation est-elle atteignable en production ?

**NON, à ce jour.** `[MESURÉ]`

| Preuve | Résultat |
|---|---|
| `grep -rn "rangs: <List<int>>\[\]" lib/` | **aucune occurrence** |
| `grep -rn "rangs: const \[\]" lib/` | **aucune occurrence** |
| `grep -rn "rangs: \[\]" lib/` | **aucune occurrence** |

`[DÉRIVÉ]` **Aucun producteur ne crée d'entrée à rangs vides.** Le seul chemin
d'écriture de production (`depuisJsonCourse`) rend `null` — donc **refuse
d'écrire** — dès que `lireOrdreArrivee` rend `null`. Un rangs vide **ne peut pas
entrer** dans L0 par le code de production.

**Conclusion** : R-3 est une **limite de robustesse du décodeur**, pas un risque
actif. La disparition silencieuse est néanmoins **réelle** et doit rester
déclarée.

### §2.4 — Modification du format L0 : **NON**

Vous avez posé la condition « sans nécessité démontrée ». La nécessité **n'est
pas démontrée** : aucun producteur ne crée l'état problématique. **Aucune ligne
de `arrivee_officielle_service.dart` n'a été touchée.**

**Correction minimale proposée, NON appliquée** `[HYPOTHÈSE]` — si un producteur
de rangs vides apparaissait un jour : rendre `lireOrdreArrivee` tolérant n'est
**pas** la bonne voie (il refuse volontairement une arrivée partielle). La voie
correcte serait de **refuser l'écriture** d'une entrée à rangs vides côté
`enregistrerGroupe`, pour que l'état n'existe jamais — plutôt que de le rendre
durable. **Non implémenté, faute de nécessité démontrée.**

---

## §3 — R-6 : TOUTE ERREUR DÉTECTABLE CONSERVE

### §3.1 — Les signaux réellement disponibles

| Source | Signal | Test | Résultat |
|---|---|---|---|
| **S2** — shard illisible | `derniereErreur = 'shard … indécodable'` | `P5` | ⇒ `sourceS2Indisponible`, `supprimes == 0` |
| **S2** — file illisible | **AUCUN signal** (mais file non écrite, cf. §1.2) | `P6`, `T3` | angle mort **sans effet** |
| **S2** — entrée dégradée | aucun signal, mais entrée **présente** | `T2` | ⇒ R1 protège |
| **S4/L0** — shard illisible | `derniereVerification.parfaite == false` + `clesIllisibles` | `V1`, `V2` | ⇒ `sourceL0Indisponible`, `supprimes == 0` |
| **S4/L0** — file illisible | `derniereErreur` | `Q` (groupe) | ⇒ conserve |
| **S3** — lecture courses en erreur | exception capturée | `M2` | ⇒ `sourceS3Indisponible` |
| **Dépôt absent** | `depot_indisponible` | `M1` | ⇒ aucune suppression |

**Test `V2`** : shard L0 corrompu ⇒ `supprimes == 0`,
`parMotif['sourceL0Indisponible'] == 1`, **et** `dependances['l0'] ==
'sourceDouteuse'` — l'état est **déclaré** dans le rapport, pas seulement subi.

### §3.2 — L0 est mieux instrumentée que S2

`[MESURÉ]` L0 expose `derniereVerification` (`VerificationArrivees` :
`clesPresentes`, `clesLues`, `clesIllisibles`, `nbEntrees`, `parfaite`). **S2
n'a pas d'équivalent** : elle n'expose que `derniereErreur`, qui ne dit pas
*combien* de shards ont échoué.

`[DÉRIVÉ]` C'est une **asymétrie de qualité de signal**, pas un défaut de sûreté
(les deux conservent). Elle est déclarée, sans correction : ajouter un compteur
à S2 exigerait de modifier un fichier protégé.

### §3.3 — Ce qui reste hors de portée

`[NON MESURABLE]` Une lecture réussie qui rend « zéro entrée » parce que le
stockage est vide **par accident** (première installation, données effacées par
le système) est **indistinguable** d'un « zéro entrée » légitime. Aucune API ne
permet de trancher. Vous ne demandez pas cette garantie impossible ; je la
déclare comme limite.

---

## §4 — Z1 : STATUT `COURSE_ANNULEE`

### §4.1 — Le risque, mesuré à trois niveaux

**Niveau 1 — le code.** `[MESURÉ]` `upsertCourse` écrit `statut` **sans
condition** dans la branche de mise à jour :
`final Map<String, Object?> champs = {'statut': statut, ...}`
(`depot_sqlite.dart:994`), puis `_executeur.update(...)`. Les autres champs
passent par `siConnu()` ; **`statut` non**. Un `COURSE_ANNULEE` peut donc être
remplacé.

**Niveau 2 — l'exécution.** `[MESURÉ]` Test `W1` : statut posé à
`COURSE_ANNULEE`, puis `upsertCourse` avec `FIN_COURSE` ⇒ la base contient
`FIN_COURSE`. **L'écrasement est réel.**

**Niveau 3 — les producteurs.** `[MESURÉ]`

| Preuve | Résultat |
|---|---|
| `grep -rn "COURSE_ANNULEE" lib/` | **3 occurrences**, toutes dans `purge_pronostics_sqlite.dart` (2 commentaires + la constante `:862`) |
| Producteur réel de `courses.statut` | `zone_turf_service.dart:732` : `statut: (c['statut'] as String?) ?? 'connue'` |
| Introduction du champ | `_persisterCourse` → `upsertCourse` (`zone_turf_service.dart:3895`) |

`[DÉRIVÉ]` **Aucun code de production n'écrit `COURSE_ANNULEE`.** Le statut
provient de `c['statut']`, c'est-à-dire du JSON PMU brut, **sans normalisation
ni filtrage**. Si le PMU publie un jour `COURSE_ANNULEE`, il sera persisté tel
quel ; s'il publie ensuite un autre statut, il écrasera.

### §4.2 — Les deux directions demandées

**Direction A — statut écrasé par une valeur inconnue ⇒ conservation.** `[MESURÉ]`

| Test | Scénario | Résultat |
|---|---|---|
| `F2` | statut = valeur inconnue | conservé, `absenceDePreuve` |
| `W2` | écrasé par `ARRIVEE_DEFINITIVE_COMPLETE` | conservé, `courseCourue` |
| `W3` | écrasé par une chaîne d'espaces | conservé, `absenceDePreuve` |

`[DÉRIVÉ]` **Aucune valeur inconnue ne peut ouvrir R8** : R8 exige
`statut == 'COURSE_ANNULEE'` **exactement** (`:770`), et tout autre statut tombe
en R2, R9 ou R10, tous conservateurs.

**Direction B — statut ancien vs information officielle plus récente.**

Exigence : *« un statut d'annulation ancien ne doit pas permettre une suppression
injustifiée lorsqu'une information officielle plus récente est connue. »*

`[MESURÉ]` **La conservation est obtenue, mais pas par un arbitrage de
fraîcheur.** Test `W4` : `COURSE_ANNULEE` posé, puis une écriture officielle S2
postérieure ⇒ `supprimes == 0`, motif `contradictionS3S2`.

**Pourquoi exactement** `[MESURÉ]` : `grep "dateRecuperation\|la plus récente"`
dans le service de purge ⇒ **une seule occurrence, dans un commentaire**. La
purge **ne compare aucune date**. Ce qui protège ici est **R1/R5** : la simple
**présence** d'une entrée S2 interdit la suppression, quelle que soit son
ancienneté.

Test `W5` mesure la contrepartie honnête : une entrée S2 datée de **2019**
protège la course **qu'elle concerne**, et **seulement** elle — la protection est
indexée par **identité de course**, pas par une date globale.

`[DÉRIVÉ]` Le comportement est **conservateur** (on ne supprime pas), donc
**sûr**, mais il peut **immobiliser** une ligne qu'un statut plus récent
voudrait libérer. Ce n'est pas un risque de perte : c'est un risque de
**non-purge**. À déclarer, pas à corriger dans É1-C.

### §4.3 — `upsertCourse` : **NON MODIFIÉ**

Vous l'avez interdit. Aucune ligne de `depot_sqlite.dart` (hors les primitives
de purge déjà livrées) n'a été touchée pour ce point.

### §4.4 — Risques résiduels impossibles à éliminer avec les informations actuelles

| # | Risque | Pourquoi il est inéliminable ici |
|---|---|---|
| **Z1-a** | Un `COURSE_ANNULEE` persisté puis écrasé par un statut de course courue **avant** que la purge ne s'exécute | `upsertCourse` écrit sans condition. Corriger exige de modifier l'écriture de `courses`, hors périmètre d'É1-C. |
| **Z1-b** | L'inverse : un `COURSE_ANNULEE` **obsolète** bloque indéfiniment une ligne supprimable | La purge ne compare aucune date. Aucune information de fraîcheur fiable n'est disponible : `courses` n'a pas d'horodatage de **changement de statut** distinct de `maj_le`, qui bouge à chaque upsert. |
| **Z1-c** | Un statut PMU **inédit** (ni courue, ni annulée, ni `connue`) | R9 le traite comme « absence de preuve » ⇒ conservation. Sûr, mais aucune purge possible. |
| **Z1-d** | `COURSE_ANNULEE` n'étant **jamais produit** aujourd'hui, R8 est **inatteignable en production réelle** | C'est le fait dominant : la seule branche de suppression est **morte** en l'état. |

`[DÉRIVÉ]` **Z1-d est plus important que Z1 lui-même.** R8 exige un statut que
**personne n'écrit**. Tant que le PMU ne publie pas `COURSE_ANNULEE`, **la purge
ne supprimera jamais rien**, même activée. C'est la protection la plus forte —
et elle est **involontaire**.

---

## §5 — LES CONTRÔLES DU §4 : RÉFÉRENCE ET RÉSULTAT POUR CHACUN

Aucun test existant n'a été recréé. Les références sont les noms exacts des
tests.

| Point demandé | Test(s) existant(s) | Résultat `[MESURÉ]` |
|---|---|---|
| **Raccordement concurrent** | `L1`, `S8` | `L1` : résultat rattaché après décision ⇒ conservé. `S8` : `total + restant == 20`, aucun doublon. |
| **Correction officielle concurrente** | `L1`, `P11`, `W4` | Contradiction **nommée** (`contradictionS3S2`), jamais fondue. |
| **Restauration / réinitialisation concurrente** | **AUCUN avant ce mandat** → ajoutés `X7`, `X8` | `X7` : réinitialisation pendant un passage ⇒ aucun plantage, `compter() ≤ 1`. `X8` : deux `viderPourTest()` concurrents ⇒ état cohérent. |
| **Interruption pendant le traitement** | `J1`, `J3`, `X3` | `J1` : budget 0 ⇒ `examines == 0`, rien de supprimé. `X3` : budget 1 ms ⇒ `budgetDepasse == true`. |
| **Deux déclenchements simultanés** | `S7`, `S8` | `S7` : deux simulations concurrentes, aucune erreur. `S8` : deux exécutions, plafond respecté. |
| **Plafond de 100 après interruption / erreur / redémarrage** | `I1`, `I2`, `X3` | `I1` : 150 admissibles ⇒ **exactement 100** supprimés, 50 restants. `X3` : après reprise, **`supprimes ≤ 100` sur chaque passage**. |
| **Persistance de la fréquence de 24 h** | `K1`, `K2`, `K3`, **`X1` (nouveau)** | `X1` : après **redémarrage réel** (fermeture + réouverture SQLite), le passage suivant rend `erreur == 'intervalle_non_ecoule'`, `examines == 0`. |
| **Progression du curseur** | `H1`, `H2`, `N1`, `N2`, **`X4` (rectifié)** | Progression **dans un passage** : déterministe, bornée, sans boucle infinie (`H1` : 120 conservés puis le 121ᵉ atteint). **RECTIFICATION** : le curseur du rapport **n'est pas** un point de reprise inter-passages (voir §6). |
| **Importation de nouvelles lignes anciennes** | **AUCUN avant ce mandat** → ajoutés `X5`, `X6` | `X5` : ligne de 400 jours importée après un passage ⇒ examinée au suivant (`examines` 1 → 2). `X6` : ligne ancienne **avec** résultat ⇒ conservée (`resultatOfficielRattache`). |
| **Simulation intégralement en lecture seule** | `G1`, `G2`, `G3`, `R14`, `S5` | `G1` : aucun `DELETE`, aucun `UPDATE`, aucune méta. `G3` : la simulation **ne consulte même pas** la méta de réussite. `S5` : L0 intacte, 24 h non consommées. |
| **Mesures synthétiques du coût** | `J2` (+ **`X9` ajouté**) | `X9` : **300 lignes, simulation, 135 ms, 451 µs/ligne** (voir §7). |

---

## §6 — DÉFAUT TROUVÉ DANS MA PROPRE DOCUMENTATION, ET CORRIGÉ

### §6.1 — Le fait mesuré

`[MESURÉ]` `executerPassage` **n'accepte aucun paramètre de curseur** :

```dart
Future<RapportPurge> executerPassage({
  ModePurge mode = ModePurge.simulation,
  bool respecterIntervalle = true,
  DateTime? maintenant,
  int? budgetMsPourTest,
  int? limitePagePourTest,
}) async
```

`curseurDate` / `curseurEmpreinte` sont des **variables locales**
(`purge_pronostics_sqlite.dart:482-483`), exposées dans le rapport (`:259`) et
sérialisées dans la méta `e1c_purge_rapport` (`:610`), mais **jamais relues**
pour reprendre un passage.

### §6.2 — Deux noms de tests étaient faux

| Test | Ancien nom | Problème | Nom corrigé |
|---|---|---|---|
| `J3` | « reprise : le curseur du rapport **permet de continuer** » | affirme une capacité inexistante | « RECTIFIÉ : un passage complet voit toutes les lignes ; la « reprise » par curseur **n'existe PAS** » |
| `X4` (nouveau) | assertion `curseurDate != null` après interruption | **échouait** : budget épuisé avant toute page ⇒ curseur nul | mesure la progression intra-passage **et** l'absence de reprise inter-passages |

### §6.3 — Portée réelle de cette découverte

`[DÉRIVÉ]` **Ce n'est pas un défaut de sûreté** :

- aucune suppression indue (le plafond, l'intervalle et les règles tiennent) ;
- aucune boucle infinie (trois conditions de sortie) ;
- aucune perte (un passage complet voit toutes les lignes).

C'est une **limite d'efficacité** : si un passage est interrompu par le budget,
le suivant **réexamine depuis le début**, ce qui peut, sur un très gros volume,
empêcher d'atteindre le fond. Je l'avais présenté comme une reprise
fonctionnelle : **c'était faux, et deux tests le répétaient.**

**Aucune assertion n'a été affaiblie** ; les noms et commentaires ont été
corrigés pour décrire le comportement mesuré.

**Correction du code ? NON.** Rendre le curseur persistant serait une
**fonctionnalité nouvelle**, non demandée, et toucherait la méta. La limite est
**déclarée**.

### §6.4 — Correction d'un commentaire faux dans `P5`

`[MESURÉ]` Le commentaire de `P5` affirmait : *« la file d'attente corrompue fait
lever `_decoderMapEntrees` ⇒ `derniereErreur` est renseignée »*. **C'est le
contraire** de ce que `P6` mesure (`derniereErreur == null`). Commentaire
**corrigé** ; **aucune assertion modifiée**.

---

## §7 — MESURE SYNTHÉTIQUE DU COÛT

`[MESURÉ]` Test `X9`, 300 lignes candidates, mode simulation, SQLite via FFI :

```
300 lignes, simulation, duree=135 ms, parLigne=451,2 µs
```

`[DÉRIVÉ]` À ce rythme, un passage examinerait **~3 300 lignes** dans le budget
de 1 500 ms. Ce chiffre est un **ordre de grandeur reproductible**, pas une
prévision.

**Ce que cette mesure ne permet pas de dire** `[DÉCLARÉ]` :

1. Le volume d'une base **réelle** reste **inconnu** (limite R-1).
2. Un poste FFI n'est **pas** un téléphone Android : les accès disque y sont
   différents.
3. La mesure porte sur une **simulation** (aucune écriture) : une exécution avec
   suppressions est plus coûteuse, de façon non mesurée ici.

---

## §8 — ÉTAT DES TESTS

| Fichier | Tests | Résultat `[MESURÉ]` |
|---|---|---|
| `e1c_purge_pronostics_test.dart` | **44** | **44/44** |
| `e1c_purge_sources_reelles_test.dart` | **23** | **23/23** |
| `e1c_cloture_verifications_test.dart` (**nouveau**) | **22** | **22/22** |
| **Total É1-C** | **89** | **89/89** |

**Nouveaux tests, par groupe :**

| Groupe | Tests | Objet |
|---|---|---|
| **T** (R-2) | `T1`, `T2`, `T3` | file sans écrivain ; entrée dégradée présente ; file corrompue sans effet |
| **U** (R-3) | `U1`, `U2` | durabilité d'une entrée valide ; disparition d'une entrée vide et son effet sur R8 |
| **V** (R-6) | `V1`, `V2`, `V3` | signal L0 ; conservation sur shard illisible ; erreur de lecture non silencieuse |
| **W** (Z1) | `W1`–`W5` | écrasement mesuré ; 3 directions de conservation ; **absence de comparaison de dates** |
| **X** (opérationnel) | `X1`–`X9` | 24 h après redémarrage ; suppressions persistées ; plafond après reprise ; curseur (rectifié) ; import de lignes anciennes ; réinitialisation concurrente ; coût |

**Aucun test existant n'a été supprimé ni rendu moins exigeant.** Deux noms et
trois commentaires ont été corrigés.

---

## §9 — PROTECTIONS MAINTENUES

`[MESURÉ]` Aucune modification de code de production dans ce mandat :

| Élément | État |
|---|---|
| Politique de conservation 90 jours | inchangée (`kAgeMinimumJoursPurge = 90`, test `D3`) |
| Conservation illimitée avec résultat officiel | inchangée (test `O2`, `X6`) |
| Conservation en cas d'incertitude | inchangée (`M1`, `M2`, `V2`, `W3`) |
| `ia_memory_service.dart` | **non modifié** |
| `arrivee_officielle_service.dart` | **non modifié** |
| `resultat_officiel_repository.dart` | **non modifié** |
| `chaine_financiere_officielle.dart` | **non modifié** |
| `schema_sqlite.dart` | **non modifié** — schéma **v4** |
| `main.dart` | **non modifié** dans ce mandat |
| Poids, seuils, gradient, TOP3, ELO, normalisation | **non modifiés** |
| `kPurgeE1CActivee` | **`false`** |
| Migration SQLite | **aucune** |
| Tables `c56_*` | **aucune** |

**Vérification par empreinte SHA-256** (12 premiers caractères) entre
`8d4f702` et l'arbre de travail : identique pour les six fichiers protégés
(`ia_memory_service`, `arrivee_officielle_service`, `pont_elo`,
`resultat_officiel_repository`, `chaine_financiere_officielle`,
`schema_sqlite`). Voir §9 du rapport précédent, inchangé.

---

## §10 — CE QUE CE RAPPORT NE PROUVE PAS

- Il **ne prouve pas** que la purge est sûre **en production** : elle n'y a
  jamais tourné.
- Il **ne prouve pas** que R-2 est définitivement clos : si un écrivain de file
  est ajouté à `resultat_officiel_repository.dart` (fichier protégé), le risque
  **revient**.
- Il **ne prouve pas** que R-3 est sans conséquence : la disparition silencieuse
  au rechargement **existe** ; elle est seulement **inatteignable** par les
  producteurs actuels.
- Il **ne prouve pas** que le volume réel est compatible avec le budget de
  1 500 ms : **aucune base de production** n'est mesurée.
- Il **ne prouve pas** que `COURSE_ANNULEE` restera absent : le statut est
  persisté **tel que le PMU le publie**, sans normalisation.
- Il **ne prouve pas** que Z1 est éliminé : il est **borné et déclaré**.

---

## §11 — POINT D'ARRÊT

**Aucun défaut de sûreté démontré dans le service de purge.**
**Aucune correction de code de production nécessaire.**
**Deux erreurs de documentation de mes propres tests, trouvées et corrigées.**

```text
kPurgeE1CActivee = false
Aucune suppression réelle en production
Aucune migration SQLite — schéma v4
Aucune table c56_*
Une seule branche : main
Aucun push
Aucun passage à É4
```

**É1-C peut être clos**, sous réserve que vous acceptiez les limites déclarées
ci-dessus comme des **propriétés connues du système**, et non comme des défauts
à corriger dans ce chantier.

---

# ═══════════════════════════════════════════════════════════════════════════
# ADDENDUM — CORRECTIFS F-1 ET F-2 (5 décembre 2026)
# ═══════════════════════════════════════════════════════════════════════════

> **Ce qui précède reste valide.** Ce qui suit a été **ajouté**, pas substitué.
> Deux défauts DÉMONTRÉS après la rédaction de ce rapport ont été corrigés.
> Le §11 ci-dessus (« aucune correction de code nécessaire ») est **désormais
> FAUX** et doit être lu comme l'état au 4 décembre, avant F-1 et F-2.

## A. RÉTRACTATION D'UNE CONCLUSION ERRONÉE — R8 EST ACCESSIBLE

Le présent rapport, et le rapport d'arbitrage qui l'a suivi, concluaient que R8
(`S3 = COURSE_ANNULEE ∧ S2 absent ∧ S4 absent ∧ S1 vide`) était **inatteignable**
en pratique, faute de producteur de `COURSE_ANNULEE`.

**CETTE CONCLUSION ÉTAIT FAUSSE. ELLE EST RÉTRACTÉE.**

`[MESURÉ]` Le producteur existe : `zone_turf_service.dart:732` écrit
`statut: (c['statut'] as String?) ?? 'connue'`, sans aucune normalisation. La
valeur `COURSE_ANNULEE` **est** une valeur PMU externe. R8 compare cette chaîne
à l'identique (`purge_pronostics_sqlite.dart`, `_kStatutCourseAnnulee`).

Preuve exécutée (`e1c_chaine_reelle_pmu_test.dart`, 8 tests) :
`[Y3-MESURE] examines=1 admissibles=1 supprimes=1 parMotif={preuveAbsencePubliee: 1}`,
sur la fixture réelle `prog_18112026.json` (réunion 4, AMIENS, 7 courses
`COURSE_ANNULEE` à `participants: []`). Aucun filtre amont n'élimine une course
annulée sans participants `[Y1-MESURE] réunions produites = [1, 2, 4, 6]`,
31 courses persistées, quiescence stable.

## B. DÉFAUT 1 — LES ENTRÉES L0 REJETÉES ÉTAIENT SILENCIEUSES (CORRIGÉ F-1)

**Défaut démontré.** `_decoderShard` rejetait une entrée par l'un de quatre
`continue`, **sans jamais renseigner `derniereErreur`** : le shard restait
décodable, donc comptait dans `clesLues`, donc `VerificationArrivees.parfaite`
restait `true`. Conséquence mesurée : une entrée d'arrivée **à rangs vides**
protégeait un pronostic en mémoire (R3), puis **disparaissait au redémarrage**,
faisant basculer le même pronostic en R8 — donc en **suppression**.

**Correction (commit `9a934b8`).** Trois modifications ciblées :
`VerificationArrivees` gagne `entreesRejetees` + `motifsRejet`, et
`parfaite` exige `clesIllisibles.isEmpty && entreesRejetees == 0` ; chaque
`continue` du décodeur dépose un motif nommé ; la purge lit la vérification
**après** `charger()` et traite trois cas d'ignorance comme douteux
(vérification absente, imparfaite, erreur globale).

**Format L0, règles d'admission, ex æquo, rattachement : INCHANGÉS.**

`[MESURÉ]` Test U2 retourné : il affirmait `supprimes == 1` (le défaut), il
affirme désormais `supprimes == 0`, `parMotif['sourceL0Indisponible'] == 1`,
`dependances['l0'] == 'sourceDouteuse'` — **avant ET après redémarrage**.

## C. DÉFAUT 2 — LE CURSEUR N'ÉTAIT PAS UN POINT DE REPRISE (CORRIGÉ F-2)

**Défaut démontré.** `executerPassage` n'acceptait aucun curseur en entrée.
`curseurDate`/`curseurEmpreinte` étaient des **variables locales**, sérialisées
dans `kMetaRapport` mais **jamais réinjectées**. Mesure : avec un budget qui
coupe avant le fond, le cumul des examens stagnait (les mêmes premières lignes
réexaminées) et une cible située derrière des milliers de lignes restait
inatteignable en 40 passages.

**Correction (commit `6bfa568`).**

| Élément | Rôle |
| --- | --- |
| `kMetaCurseur` | point de reprise, `{"d":"<date>","e":"<empreinte>"}`, relu **en exécution seulement**, remis à `null` au fond atteint |
| `kMetaSupprimesFenetre` | **horodatages** des suppressions validées (≤ 100) — une fenêtre glissante exacte, pas un compteur + date |
| `kFenetrePlafondSuppressions` | 24 h — **distinct** de `kIntervalleEntrePassages` |

**Plafond cumulé.** Le plafond effectif d'un passage est
`min(100 par passage, quota restant dans la fenêtre)`, contrôlé **avant** la
suppression.

**Atomicité.** L'écriture du registre se fait **dans la transaction** qui
supprime, via l'exécuteur transactionnel : rollback annule suppression **et**
comptabilisation ; une erreur d'écriture de la méta annule la suppression.

**Concurrence.** Le quota est **relu et revérifié dans la transaction** (commit
`4e8acca`), car la lecture en début de passage pouvait devenir obsolète.
Protection intra-processus : booléen, en **exécution seulement** (le test S7
démontre que la simulation ne doit pas être bloquée).

**Deux défauts internes trouvés et corrigés avant livraison** `[MESURÉ]` :
le registre était réécrit en fin de passage **en plus** de la transaction
(double comptage ⇒ plafond effectif 50) ; le plafond était testé **après** la
suppression (dépassement d'une unité par passage borné).

## D. RÉSULTATS DÉFINITIFS

| Contrôle | Résultat |
| --- | --- |
| Tests É1-C | **161 réussis, 0 échec** |
| Suite intégrale | **4 738 réussis, 1 skip, 0 échec** (`EXIT=0`, 8/8 lots) |
| `flutter analyze lib` | aucun problème |
| `PRAGMA integrity_check` | `ok` |
| `PRAGMA foreign_key_check` | aucune ligne (aucune violation) |
| `PRAGMA foreign_keys` | `1` (actives) |
| `PRAGMA user_version` / `kVersionSchema` | `4` / `4` |
| Tables `c56_*` | **0** |
| Fichiers protégés `dfdd3e5..HEAD` | **7 identiques** (diff vide) |

## E. MESURES DE PERFORMANCE (synthétiques — PAS de production Android)

`[MESURÉ]` SQLite via FFI, poste de développement du bac à sable. Un poste FFI
n'est pas un téléphone : ces chiffres ne préjugent **pas** du coût réel en
production. Le budget de 1 500 ms reste un **objectif technique**.

| Volume | Mode | Examinés | Supprimés | Durée | µs/ligne | ≤ 1 500 ms |
| --- | --- | --- | --- | --- | --- | --- |
| 600 | simulation | 600 | 0 | 338 ms | 563,6 | oui |
| 3 000 | simulation | 3 000 | 0 | 1 513 ms | 504,5 | **non** |
| 10 000 | simulation | 10 000 | 0 | 4 352 ms | 435,2 | **non** |

**`[MESURÉ]` Le budget de 1 500 ms est DÉPASSÉ dès 3 000 lignes en simulation**
sur ce poste. Ce n'est pas un défaut de correction : c'est la constatation que
le budget cible ne borne pas un passage complet sur un stock de cette taille.
Le parcours étant désormais **reprenable**, un dépassement de budget n'empêche
plus la progression : le passage suivant reprend au curseur.

Exécution (4 passages, horloge avancée de 25 h pour simuler l'expiration) :
400 suppressions au total dans chaque cas (100 par passage) — `[MESURÉ]`.

**Rectification §4 respectée** : `_maxPronostics = 600` ne concerne que la
mémoire IA active. Il ne limite **pas** le stock SQLite. Test `G-loi` : 601
lignes stockées, 601 examinées.

## F. LIMITES RÉSIDUELLES DÉMONTRÉES

> ⚠️ **RELECTURE OBLIGATOIRE — révision R7.** Les points **1** et **2** ci-dessous
> décrivent l'état **avant** correctif. Ils sont **périmés en tant que défauts** :
> `L-F2-a` est corrigé (§H) et `L-F2-b` est corrigé (§I). Ce qui subsiste est
> nommé `L-F2-a′`, `L-F2-b′`, `L-F2-c` et `L-F2-d`, détaillé en **§H.5**, **§I.4**
> et au point 3 ci-dessous. Ne pas citer les points 1 et 2 comme des états courants.

1. ~~**Disparition de la méta de fenêtre**~~ `[MESURÉ, test D6, **PÉRIMÉ**]` :
   avant correctif, le service ne distinguait pas « registre absent car première
   utilisation » de « registre disparu après usage ». **Corrigé en §H** : la
   disparition détectable ne restitue plus de quota. Limite résiduelle
   subsistante : la disparition **simultanée** registre + marqueur (§H.5, `D6d`).
2. ~~**Recul de l'horloge système**~~ `[MESURÉ, test B4, **PÉRIMÉ**]` :
   avant correctif, un recul plaçait les horodatages hors fenêtre et libérait du
   quota. **Corrigé en §I** : les horodatages futurs sont désormais **comptés**.
   Limite résiduelle subsistante : un saut d'horloge vers l'**avant** reste
   indiscernable d'une attente réelle (§I.4, `B4c`).
3. **Deux processus simultanés** : démontré mécaniquement (test E1, deux
   connexions indépendantes ⇒ cumul ≤ 100). L'architecture réelle n'ouvre
   qu'**une** connexion d'écriture par processus (`PontElo` singleton, ouvert
   par `elo_service.dart:2439`). Le cas multi-processus de l'application
   elle-même n'est **pas** instrumenté : non mesuré.
4. **Volume de production inconnu** : aucune mesure sur base réelle.

## G. POINT D'ARRÊT — INCHANGÉ

```text
kPurgeE1CActivee = false
Aucune suppression réelle en production
Politique des 90 jours inchangée
Conservation illimitée avec résultat officiel
Conservation en cas d'incertitude
Aucune migration SQLite — schéma v4
Aucune table c56_*
Une seule branche : main
Aucun push
Aucun passage à É4
```

**É1-C est clos** sur les correctifs F-1 et F-2, avec les limites ci-dessus
déclarées comme propriétés connues du système.

---

# ADDENDUM 2 — CORRECTIFS L-F2-a ET L-F2-b (5 décembre 2026, révision R7)

> **Ce qui précède reste valide.** Ajout, non substitution.
> Les deux limites résiduelles déclarées dans l'ADDENDUM 1 (§F : `L-F2-a` et
> `L-F2-b`) sont **désormais corrigées**. Le paragraphe §F de l'ADDENDUM 1 doit
> être lu comme l'état **avant** cette révision pour ces deux lignes seulement.

## §H — Correctif L-F2-a : preuve de vie du registre

### H.1 — Défaut, tel qu'il était mesuré

Le registre de fenêtre, seul, ne distingue pas **trois** situations opposées :

| Situation | Ce que le service voyait | Comportement attendu | Comportement constaté |
|---|---|---|---|
| Première utilisation | registre absent | quota plein | quota plein — **correct** |
| Expiration réelle | registre absent | quota plein | quota plein — **correct** |
| **Disparition après usage** | registre absent | **conservation** | quota plein — **DÉFAUT** |

Mesure d'origine : `[D6-MESURE] disparition de la méta ⇒ quota=100`.

### H.2 — Correction retenue

Une méta complémentaire, dans la table `meta` **existante** :

```
e1c_purge_derniere_suppression   →  horodatage (ms epoch UTC) en clair
```

Écrite **dans la même transaction** que la comptabilisation du registre, avec
l'horodatage réel de la suppression validée. Il ne peut donc exister aucun état
persisté où le registre compte une suppression que le marqueur ignore.

`RegistreFenetre.confronter(registre, marqueur, maintenant)` tranche :

| Registre | Marqueur | Écart marqueur → maintenant | Verdict |
|---|---|---|---|
| vide | absent | — | **première utilisation** ⇒ quota plein |
| vide | présent | **< 24 h** | **DISPARITION** ⇒ conservation |
| vide | présent | **≥ 24 h** | **expiration légitime** ⇒ quota plein |
| non vide | absent | — | **INCOHÉRENCE** ⇒ conservation |
| non vide | présent | — | normal ⇒ registre fait foi |

**Justification du seuil.** Si le marqueur date de **moins** de 24 h, la
suppression qu'il atteste est encore **dans** la fenêtre : le registre devrait
donc contenir au moins cette entrée. Le trouver vide est une **contradiction
démontrable**, pas une hypothèse. À 24 h ou plus, la suppression est sortie de
la fenêtre : un registre vide est exactement ce qu'on attend.

### H.3 — Mesures

```
[D6-MESURE]  registre vidé + marqueur récent  ⇒ quota=0   corrompu=true
[D6b-MESURE] registre vidé + marqueur 25 h    ⇒ quota=100 corrompu=false
[D6d-MESURE] disparition simultanée            ⇒ quota=100 : LIMITE DÉCLARÉE
```

| Test | Assertion | Résultat |
|---|---|---|
| **D6** | disparition détectable ⇒ `r.supprimes == 0`, `r.registreCorrompu == true` | vert |
| **D6b** | expiration réelle ⇒ quota plein **et** le service supprime normalement | vert |
| **D6c** | registre non vide sans marqueur ⇒ conservation | vert |
| **D6d** | disparition simultanée ⇒ limite consignée, non contournée | vert |

### H.4 — Conséquences maîtrisées

1. **Aucun blocage injustifié.** Une expiration réelle rend le quota (D6b) : le
   cas normal du fonctionnement temporel n'est pas entravé.
2. **Blocage borné en cas d'incohérence.** Un état incohérent (registre non vide
   sans marqueur) bloque la suppression, mais les entrées finissent par expirer,
   l'élagage les retire, le registre devient vide et le service repart — en
   **au plus 24 h**. Jamais de blocage définitif.
3. **Marqueur jamais réinventé.** Il n'est écrit qu'à la validation d'une
   suppression réelle. Le réécrire en fin de passage à `now` aurait constitué une
   preuve de vie **inventée**, blanchissant un registre disparu. Le marqueur n'est
   retiré que lorsque le registre devient vide **par expiration**.

### H.5 — Limite résiduelle — **déclarée, non masquée**

> **Si le registre ET le marqueur disparaissent simultanément, l'état est
> indiscernable d'une première utilisation.**

Aucun mécanisme existant (`meta`, `journal_operations`, `bilans`) ne permet de
le détecter sans **table nouvelle** ni **migration** — les deux sont interdites.
Conformément au mandat (§1 : « ne pas prétendre pouvoir détecter une disparition
simultanée de toutes les preuves si aucun mécanisme existant ne le permet »),
la limite est **consignée par le test D6d** et non dissimulée.

Choix assumé : bloquer le premier usage pour couvrir ce cas serait **pire** que
le risque qu'il représente — un service qui refuse de démarrer est un défaut
certain, une disparition simultanée de deux clés distinctes est un événement
non observé.

## §I — Correctif L-F2-b : recul de l'horloge

### I.1 — Défaut, tel qu'il était mesuré

La borne haute de la fenêtre était `t <= maintenant`. Un recul d'horloge de 2 h
plaçait les suppressions **réellement effectuées** dans le « futur » : elles
sortaient de la fenêtre, et **100 suppressions de plus** étaient autorisées.

Mesure d'origine : `[B4-MESURE] après recul de 2 h : dansFenetre=0`.

### I.2 — Correction retenue : comptabiliser, ne rien détruire

La fenêtre devient `]maintenant − 24 h, +∞[`. **La borne haute est supprimée.**

| Solution envisageable | Retenue ? | Pourquoi |
|---|---|---|
| **Compter les horodatages futurs** | **OUI** | minimale : une condition retirée. Ne rend aucun quota, ne détruit rien, ne dépend d'aucune hypothèse sur l'heure |
| Suspendre les suppressions tant que l'incohérence dure | non | plus intrusive : elle introduit un état de suspension à gérer, alors que compter suffit et reste borné |

Un horodatage postérieur à `maintenant` n'a qu'une origine concevable : une
suppression réelle, horodatée, puis une horloge revenue en arrière. Il est donc
**compté** comme n'importe quelle suppression. Compter est conservatoire par
construction : cela **consomme** du quota, cela n'en **rend** jamais.

### I.3 — Mesures

```
[B4-MESURE]  après recul de 2 h : dansFenetre=100   (était 0 AVANT le correctif)
```

| Test | Assertion | Résultat |
|---|---|---|
| **B3** | un horodatage futur **consomme** du quota (`2` comptés sur `2`, quota `98`) | vert |
| **B4** | recul de 2 h ⇒ `dansFenetre == 100`, quota `0`, `r2.supprimes == 0`, `horodatageFuturObserve == true` | vert |
| **B4b** | recul partiel ⇒ quota restant = complément exact, reprise cohérente | vert |
| **B4c** | saut **avant** ⇒ jamais plus de 100, aucun blocage injustifié | vert |

### I.4 — Ce qui est garanti, et ce qui ne l'est pas

**Garanti `[MESURÉ]` :**
- aucun quota artificiellement rendu après un recul d'horloge ;
- les horodatages sont **conservés**, aucun historique de consommation perdu ;
- la frontière normale des 24 h est respectée (`B2`, borne basse exclusive) ;
- reprise cohérente quand l'heure redevient valide (`B4` fin, `B4b`) ;
- aucun blocage en fonctionnement temporel normal (`D6b`, `B5`, suite É1-C).

**Non garanti, et déclaré `[HYPOTHÈSE]` :**
- **aucune durée physique exacte.** Sans référence temporelle fiable, un saut
  **avant** de 25 h est indiscernable d'une attente réelle de 25 h. Le test `B4c`
  ne prétend donc pas l'empêcher : il vérifie seulement que le comportement
  reste **borné** (jamais plus de 100) et **non bloquant**.
- Aucun service réseau ni dépendance externe n'a été introduit. L'horloge des
  tests est **contrôlée** (`maintenant:`) et aucune assertion ne dépend de la
  vitesse de la machine.

## §J — Non-régression des garanties antérieures

Les deux corrections ne touchent ni la lecture transactionnelle du quota, ni la
vérification avant suppression, ni la comptabilisation atomique, ni le rollback,
ni le plafond cumulé, ni la garde anti-déclenchement simultané.

| Groupe | Tests avant | Tests après | Delta | Statut après correctifs |
|---|---|---|---|---|
| **A** — plafond cumulé | 6 | 6 | 0 | vert |
| **B** — fenêtre glissante | 5 | **7** | **+2** (B4b, B4c ajoutés ; **B3 modifié**, non ajouté) | vert |
| **C** — atomicité | 5 | 5 | 0 | vert |
| **D** — métadonnées | 7 | **10** | **+3** (D6b, D6c, D6d ; **D6 modifié**) | vert |
| **E** — concurrence | 4 | 4 | 0 | vert |
| **F** — curseur et simulation | 3 | 3 | 0 | vert |
| **G** — performance | 7 | 7 | 0 | vert |
| **TOTAL F-2** | **37** | **42** | **+5** | **42/42 verts** |
| **TOTAL É1-C** | **156** | **161** | **+5** | **161/161 verts** |

*Contrôle de cohérence de ce tableau* : 6 + 7 + 5 + 10 + 4 + 3 + 7 = **42**. Le nombre
de tests est relevé sur la **liste nominative** produite par le runner
(`--reporter json`), pas estimé par un comptage de motifs.

**La limite multi-processus reste inchangée et déclarée** : aucune garantie n'est
affirmée sur deux **processus applicatifs** distincts simultanés. `E1` démontre le
mécanisme entre deux connexions, pas la topologie Android réelle. Aucune
refactorisation d'architecture n'a été engagée pour ce seul point.

## §K — Rectification des performances

> **Ne pas présenter le coût d'exécution comme indépendant du volume de stockage
> de manière générale.**

Formulation rectifiée : le plafond cumulé de 100 borne les **suppressions**, pas
le nombre de pronostics **examinés**. Dans les scénarios mesurés, le coût
d'exécution observé est borné *parce que* les candidats admissibles sont
suffisamment nombreux pour saturer le quota dès la première page, et que le
passage s'arrête alors. Ce n'est **pas** une propriété générale.

Les scénarios mesurés doivent être décrits par six grandeurs distinctes :

| Scénario | Stock total | Candidats examinés | Admissibles | Suppressions | Budget consommé | Passages |
|---|---|---|---|---|---|---|
| `G-SIM-600` | 600 | 600 | 0 (simulation) | 0 | 600 000 ms alloués, 287–367 ms réels | 1 |
| `G-SIM-3000` | 3 000 | 3 000 | 0 (simulation) | 0 | 600 000 ms alloués, 1 194–1 560 ms réels | 1 |
| `G-SIM-10000` | 10 000 | 10 000 | 0 (simulation) | 0 | 600 000 ms alloués, 3 230–4 477 ms réels | 1 |
| `G-EXEC-600` | 600 | 100 × 4 | 600 | 400 | budget par défaut | **4** |
| `G-EXEC-3000` | 3 000 | 100 × 4 | ≥ 400 | 400 | budget par défaut | **4** |
| `G-EXEC-10000` | 10 000 | 100 × 4 | ≥ 400 | 400 | budget par défaut | **4** |

> **Les durées sont données en INTERVALLE, pas en valeur unique** `[MESURÉ]` :
> deux exécutions successives sur la même machine ont donné, pour la simulation à
> 3 000 lignes, **1 194 ms** puis **1 560 ms** ; à 10 000 lignes, **4 477 ms** puis
> **3 230 ms**. Ces durées dépendent de la charge du bac à sable, pas du code.
> Aucune valeur unique ne doit être citée comme « la » mesure.
> Seules grandeurs **stables** d'une exécution à l'autre : le **nombre
> d'examens**, le **nombre de suppressions** et le **nombre de passages**.
> En exécution, la durée totale observée est de **2 803 à 3 406 ms** pour
> 4 passages.

**Lecture rectifiée** : en exécution, **400 examinés** pour 400 supprimés, sur
4 passages. Ce qui borne le coût n'est pas la taille du stock mais
`kPlafondSuppressionsParPassage` : la boucle s'arrête au plafond, avant d'avoir
parcouru les 10 000 lignes. **Aucune campagne de performance nouvelle** : ces
mesures suffisent à documenter la distinction.

**Fin ADDENDUM 2.**
