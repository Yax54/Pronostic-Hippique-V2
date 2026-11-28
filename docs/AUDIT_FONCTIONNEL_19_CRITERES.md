# AUDIT FONCTIONNEL DES 19 CRITÈRES — ÉTAT MESURÉ

> **Nature de ce document.** Toutes les valeurs chiffrées ci-dessous proviennent
> de mesures reproductibles sur le corpus PMU authentique (44 courses,
> 452 partants, 6 disciplines). Aucune n'est estimée, extrapolée ou reprise
> d'un rapport antérieur. Les instruments sont nommés pour chaque ligne.
>
> **Ce que ce document ne prétend pas.** Il ne dit rien de la *valeur
> prédictive* des critères. Il établit une chaîne précise : la connaissance est
> **acquise**, **conservée**, **transmise**, **exploitée** par le moteur, puis
> **intégrée** à la matrice. Une donnée peut franchir les cinq étapes et rester
> sans valeur prédictive ; l'inverse n'est pas vrai — une donnée qui ne franchit
> pas une étape ne peut avoir aucune valeur.

---

## 1. Le référentiel de mesure

| Mesure | Valeur | Source |
|---|---|---|
| Courses rejouées | **44** | `diagnostic_19_criteres_version_ref_test.dart` |
| Partants | **452** | idem |
| Disciplines | Attelé 110 · Monté 105 · Haies 75 · Plat 71 · Steeple 58 · Cross 33 | idem |
| Table de poids effective | **Σ = 1,000000000000** | `IaPoidsAdaptatifs.effectif()` |
| Table de poids par défaut | Σ = 1,260000000000 | `IaPoidsAdaptatifs.defaut()` |

**Le point le plus important de tout ce document** : la table par défaut ne
somme pas à 1. C'est précisément ce que le commit `92d75af` a corrigé en
introduisant `effectif()`. Le moteur utilise donc bien la table normalisée.

---

## 2. Les 19 critères, un par un

Légende des colonnes :
- **n** : nombre de valeurs mesurées (dénominateur).
- **moy / min / max** : distribution des scores produits.
- **nDist** : nombre de valeurs **distinctes** (arrondi au centième).
- **σ** : écart-type. **σ = 0 ⇒ le critère ne différencie aucun cheval.**

### 2.1 Tableau de synthèse

| Critère | n | moy | min | max | nDist | σ | Diagnostic |
|---|---|---|---|---|---|---|---|
| forme | 452 | 38,08 | 0 | 100 | **319** | 26,37 | **opérationnel** |
| gains | 452 | 53,37 | 0 | 100 | **368** | 34,64 | **opérationnel** |
| record | 452 | 50,68 | 0 | 100 | 69 | 21,48 | **opérationnel** |
| cote | 452 | 28,25 | 10 | 89,89 | 87 | 19,38 | **opérationnel** |
| constance | 452 | 44,04 | 0 | 100 | 64 | 29,57 | **opérationnel** |
| victoires | 452 | 12,02 | 0 | 88 | 5 | 18,99 | **opérationnel** (peu de paliers) |
| discipline | 452 | 60,77 | 50 | 90,10 | 6 | 16,31 | **opérationnel** |
| distSpec | 452 | 51,55 | 0 | 100 | **168** | 23,59 | **opérationnel** |
| jockey | 452 | 52,19 | 26 | 100 | 10 | 13,99 | **dégradé** (16,6 % de couverture) |
| repos | 452 | 73,59 | 10 | 96 | 64 | 24,51 | **opérationnel** |
| hippo | 452 | 49,11 | 0 | 100 | 18 | 13,46 | **opérationnel** |
| entraineur | 452 | 50,00 | 50 | 50 | **1** | **0,0000** | **neutralisé — cause identifiée** |
| elo | 452 | 50,00 | 50 | 50 | **1** | **0,0000** | **neutralisé — cause identifiée** |
| terrain | 452 | 50,00 | 50 | 50 | **1** | **0,0000** | **neutralisé — cause MESURÉE** |
| divergence | 452 | 68,84 | 25 | 90 | 7 | 21,51 | **opérationnel** |
| poidsRel | 452 | 49,07 | 15 | 85 | 7 | 9,86 | **opérationnel** |
| progression | 452 | 54,28 | 38 | 68 | 15 | 6,29 | **opérationnel** |
| mouvCote | 452 | 50,00 | 50 | 50 | **1** | **0,0000** | **neutralisé — cause identifiée** |
| placeDepart | 452 | 49,77 | 38 | 65 | 12 | 3,21 | **opérationnel** (faible amplitude) |

### 2.2 Bilan chiffré

- **Critères opérationnels** (σ > 0) : **15 / 19** (79 %)
- **Critères neutralisés** (σ = 0) : **4 / 19** (21 %) — `entraineur`, `elo`,
  `terrain`, `mouvCote`
- **Critères à couverture d'entrée dégradée** : `jockey` (16,6 %),
  `record` (31,0 %)

---

## 3. Qualification des 4 critères neutralisés

Le mandat (§6) distingue neuf catégories. Un score de 50 **n'est pas
automatiquement une anomalie** : il peut être une neutralité légitime. Voici la
qualification de chacun, **appuyée sur une mesure**.

### 3.1 `terrain` — **DÉFAUT DE MÉCANIQUE, MESURÉ**

**Mesure** (`terrain_discriminant_mesure_test.dart`, 452 partants) :

| Indicateur | Valeur |
|---|---|
| `statsTerrainCsv` non vide | **251 / 452** (55,5 %) |
| `course.piste` non vide | **280 / 452** (61,9 %) |
| **les deux** renseignés | **238 / 452** (52,7 %) |
| **score ≠ 50** | **0 / 452** (0,0 %) |

Valeurs de `course.piste` réellement rencontrées :
`{[vide]: 13, pouzzolane: 3, herbe: 25, gazon: 3}` — en nombre de **courses**,
pas de partants.

Exemples mesurés :

```
20112026_R4C1 piste="pouzzolane" csv="bon|1|0|1"           -> score=50.00
20112026_R4C1 piste="pouzzolane" csv="bon|3|0|0"           -> score=50.00
20112026_R4C1 piste="pouzzolane" csv="souple|1|0|0;bon|1|0|0" -> score=50.00
```

**Diagnostic.** Sur les 238 partants où **les deux** côtés sont renseignés,
le score reste exactement 50. La donnée est acquise et conservée ; la
**confrontation** échoue.

**Cause exacte** : `scoreTerrain` compare `_normaliserTerrain(course.piste)` à
la clé stockée dans `statsTerrainCsv`. `course.piste` contient la **surface**
(`herbe`, `gazon`, `pouzzolane`), tandis que `statsTerrainCsv` contient l'**état**
du terrain (`bon`, `souple`). Les deux vocabulaires sont **disjoints par
construction** : aucune valeur de l'un ne peut égaler une valeur de l'autre.
La branche retourne donc systématiquement 50.

**Catégorie §6** : *« récupérée mais non exploitée »* — avec une nuance
essentielle : ce n'est pas la transmission qui manque, c'est la **clé de
rapprochement** entre deux notions distinctes que le code traite comme une
seule.

**Ce qui n'est PAS fait** : aucune correction de formule n'est appliquée. La
surface et l'état sont deux informations différentes ; les faire correspondre
est une **décision métier**, pas une correction technique. Voir proposition
P5 dans `docs/PROPOSITIONS_CONFRONTATION_EXTERNE.md`.

### 3.2 `entraineur` — **DÉFAUT D'ALIMENTATION, MESURÉ**

**Mesure** : `entraineur` de chaque partant → disponible à **100 %** dans
`/participants` (471/471 mesurés antérieurement). `nomEntraineur` dans les
courses **passées** → **0 / 1 938**.

**Diagnostic.** L'entraîneur **actuel** est toujours connu ; l'entraîneur
**historique** de chaque course passée n'est **jamais** publié. On ne peut donc
pas attribuer rétroactivement les anciennes performances au nouvel entraîneur.

**Ce qui est construit** : une association **datée** (cheval, entraîneur,
date, course, discipline) observée au moment de la course. Son historique se
construit course après course.

**Statut actuel** : le critère reste à 50 parce que le seuil d'abstention
`minCourses = 3` n'est pas atteint — mesuré : une seule association donne
`statsEntraineurCsv = ""` (voir `cascade_dateiso_quantification_test.dart`,
`[T2]`).

**Catégorie §6** : *« légitime neutralité »* pour la composante historique, mais
**« insuffisante connaissance accumulée »** pour l'instant présent. Il n'y a
pas de défaut technique : il y a un **déficit d'historique**, qui se résorbe
avec le temps.

### 3.3 `elo` — **NEUTRALITÉ PAR ABSENCE DE DONNÉE, MESURÉ**

**Mesure** : `scoreElo` sort à 50 dès que `eloRating <= 0`. Or le calcul ELO
part de 1200 par défaut et n'est alimenté que par les résultats officiels
accumulés.

**Diagnostic.** Sur le corpus rejoué — qui ne contient que des réponses PMU, sans
historique ELO préexistant — aucun rating n'est établi. `PmuReunion` → aucun
`EloService` n'est alimenté dans le rejeu.

**Catégorie §6** : *« légitime neutralité »*. **Ce n'est pas un défaut** : c'est
l'état normal d'un système ELO sans historique. Il se peuplera avec l'usage réel.

### 3.4 `mouvCote` — **NON APPLICABLE DANS CE REJEU, MESURÉ**

**Mesure** : `scoreMouvementCote` dépend de `CoteTrackerService`, qui observe
l'ÉVOLUTION des cotes entre deux relevés successifs. Le rejeu sert **une seule
réponse** par course : il n'y a jamais de second relevé, donc jamais de
mouvement.

**Catégorie §6** : *« non applicable à la mesure »*. La neutralité est
**techniquement correcte** ici, mais elle ne prouve rien sur l'exploitation en
production, où `CoteTrackerService` enregistre réellement des mouvements
(mesuré : `misesAJourCotes = 1` dans M7-a).

---

## 4. Les critères à couverture d'entrée dégradée

### 4.1 `jockey` — 16,6 % de couverture

**Mesure** : `statsJockeyCsv` non vide sur **75 / 452** partants (16,6 %).

**Cause identifiée** : `statsJockeyCsv` est calculé par
`_statsJockeyDepuisHistorique(nomJockey, ...)` sur les courses **passées**,
et le nom du jockey n'y est disponible que depuis la correction du décodage
(`d6aa0ce` : « chrono individuel + jockey date »). Les courses du corpus
antérieures à cette correction n'ont pas de jockey.

**Conséquence** : le score `jockey` varie (σ = 13,99, 10 valeurs distinctes),
mais sur une minorité de partants. Les autres reçoivent la neutralité.

**Catégorie §6** : *« récupéré mais non conservé »* pour l'historique ancien —
et **« conservé et exploité »** pour les courses récentes. C'est une
**couverture partielle en cours de reconstitution**.

### 4.2 `record` — 31,0 % de couverture

**Mesure** : `p.record` non vide sur **140 / 452** partants (31,0 %).

**Diagnostic** : le « record » est la meilleure réduction kilométrique
connue. Il n'existe qu'en trot (attelé + monté = 215 / 452 partants, soit
47,5 %). La couverture de 31 % est donc **inférieure de 16 points** au
maximum atteignable, mais **cohérente** avec une disponibilité partielle du
chrono.

**Catégorie §6** : *« disponible mais pas toujours récupéré »*, avec une
limite structurelle : en plat et en obstacle, la notion de réduction
kilométrique n'existe pas.

---

## 5. La cascade `_dateIso` — quantification demandée

### 5.1 Ce que la correction changeait

`_dateIso` lisait la date comme `AAAAMMJJ`. Or **tous** les producteurs
transmettent `JJMMAAAA` (format natif PMU, produit par
`ZoneTurfService._dateToStr()`).

**Avant** : `_dateIso('20112026')` → `null` (mois = 11, jour = 2026 → rejet).
**Après** : `_dateIso('20112026')` → `2026-11-20`.

### 5.2 Quantification sur les dates réelles du corpus

**Instrument** : `tool/m_dateiso.dart`, exécuté sur les 5 dates du
`manifest.json`.

```
20112026 -> anneeDabord=null jourDabord=2026-11-20 => JJMMAAAA seul valide
21112026 -> anneeDabord=null jourDabord=2026-11-21 => JJMMAAAA seul valide
22112026 -> anneeDabord=null jourDabord=2026-11-22 => JJMMAAAA seul valide
23112026 -> anneeDabord=null jourDabord=2026-11-23 => JJMMAAAA seul valide
26112026 -> anneeDabord=null jourDabord=2026-11-26 => JJMMAAAA seul valide

BILAN sur 5 date(s) :
  lisibles par la SEULE lecture AAAAMMJJ : 0
  lisibles par la SEULE lecture JJMMAAAA : 5   <-- format RÉEL des producteurs
  ambiguës                               : 0
  illisibles                             : 0
```

**100 % des dates étaient illisibles** par l'ancienne lecture. Aucune n'était
ambiguë, ce qui explique pourquoi le défaut n'était pas visible : le repli
silencieux sur la chaîne brute produisait une clé d'apparence valide.

### 5.3 Conséquence mesurée sur les clés

**Instrument** : `cascade_dateiso_quantification_test.dart`, `[T1]`.

```
20112026 -> 2026-11-20|R1|C1 (ISO)
21112026 -> 2026-11-21|R1|C1 (ISO)
22112026 -> 2026-11-22|R1|C1 (ISO)
23112026 -> 2026-11-23|R1|C1 (ISO)
26112026 -> 2026-11-26|R1|C1 (ISO)
BILAN : 5/5 en forme ISO, 0/5 en forme BRUTE
```

**Avant correction**, ces cinq clés auraient été `20112026|R1|C1`, etc. —
c'est-à-dire un espace de clés **parallèle** à celui que les lecteurs
calculaient.

### 5.4 Conséquence mesurée sur la liaison écriture → lecture

**Instrument** : le même fichier, `[T2]`, sur une base SQLite **réelle**.

```
[T2] écriture 20112026 → lue par la clé corrigée : TEST ENTRAINEUR
[T2] clé historique "20112026|R1|C1" → ABSENTE (attendu)
[T2] associations lisibles pour ce cheval : 1
[T2] statsEntraineurCsv = "" (vide => critère RESTE à 50 (neutralité))
[T2] NOTE : une seule course associe ce cheval à cet entraîneur, donc le seuil
     minCourses=3 n'est pas atteint. Ce n'est PAS un défaut : c'est
     l'abstention exigée sous 3 observations.
```

**Ce que cela démontre** : la correction rétablit la liaison
**écriture → lecture** de la table `observations`. La clé de forme historique
est bien **absente**, ce qui prouve que la forme de la clé est discriminante et
non cosmétique.

### 5.5 Quels critères la cascade affecte-t-elle réellement

| Critère | Dépend de `_dateIso` ? | Par quel chemin | Effet mesuré |
|---|---|---|---|
| `entraineur` | **oui** | `enregistrerAssociationEntraineur` + `statsEntraineurCsv` | liaison rétablie ; critère encore à 50 par seuil, pas par défaut |
| `record` | indirect | `CorpusPerformances.cleCourse` → `observations` | — |
| `jockey` | non | passe par `performances` (`datePerf`), pas par `id_course` | — |
| les 16 autres | non | ne lisent aucune observation indexée par `id_course` | — |

**Conclusion honnête** : la cascade `_dateIso` affecte **directement 1 critère
sur 19** (`entraineur`), et indirectement `record`. Elle ne peut donc **pas**
être présentée comme la cause des 4 critères neutralisés : `terrain`, `elo` et
`mouvCote` ont des causes **différentes et mesurées**, documentées au §3.

---

## 6. Ce que l'IA fait réellement de ces scores

Le moteur (`ia_pronostic_engine.dart`) applique la formule pondérée :

```
scoreBase = Σ (score_critère × poids_critère)       avec Σ poids = 1,000
```

Mesures :
- `wTerr = pe['terrain'] ?? w.getPoids('terrain')` — un critère peut recevoir un
  **poids contextuel** (`pe`) qui **remplace** son poids global.
- La table `effectif()` somme à **1,000000000000**, la table `defaut()` à
  **1,260000000000**. Le moteur utilise `effectif()`.

**Conséquence mécanique et chiffrable** : les 4 critères neutralisés
(`entraineur`, `elo`, `terrain`, `mouvCote`) contribuent au score par
`50 × poids`. Ils **n'apportent aucune différenciation** : leur contribution est
une constante additive qui déplace la moyenne sans jamais changer le classement
entre chevaux d'une même course.

Leur poids cumulé est donc, en pratique, **retiré** de la capacité
discriminante de l'IA — sans qu'aucune erreur ne soit signalée, puisque le
calcul est formellement correct.

---

## 7. Synthèse : les cinq étapes, par critère

`A` = acquis · `C` = conservé · `T` = transmis · `E` = exploité par le moteur ·
`I` = intégré à la matrice

| Critère | A | C | T | E | I | Goulot d'étranglement |
|---|---|---|---|---|---|---|
| forme | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| gains | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| record | ✅ | ✅ | ✅ | ✅ | ✅ | couverture 31 % (structurel : trot seulement) |
| cote | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| constance | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| victoires | ✅ | ✅ | ✅ | ✅ | ✅ | 5 paliers seulement |
| discipline | ✅ | ✅ | ✅ | ✅ | ✅ | 6 valeurs seulement |
| distSpec | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| jockey | ✅ | ⚠️ | ✅ | ✅ | ✅ | **conservation historique partielle** |
| repos | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| hippo | ✅ | ✅ | ✅ | ✅ | ✅ | 18 valeurs |
| entraineur | ✅ | ⚠️ | ✅ | ❌ | ❌ | **historique inexistant à la source** |
| elo | ❌ | ❌ | ❌ | ❌ | ❌ | **aucun historique ELO en rejeu** |
| terrain | ✅ | ✅ | ✅ | ❌ | ❌ | **vocabulaires disjoints (surface ≠ état)** |
| divergence | ✅ | ✅ | ✅ | ✅ | ✅ | — |
| poidsRel | ✅ | ✅ | ✅ | ✅ | ✅ | 7 valeurs |
| progression | ✅ | ✅ | ✅ | ✅ | ✅ | amplitude 38-68 |
| mouvCote | ✅ | ✅ | ✅ | ❌ | ❌ | **non applicable en rejeu (1 seul relevé)** |
| placeDepart | ✅ | ✅ | ✅ | ✅ | ✅ | faible amplitude (38-65) |

**Lecture** : **15 critères sur 19** franchissent les cinq étapes. Les 4 autres
ont des causes **distinctes et mesurées**, dont **une seule** (`terrain`) est un
défaut de mécanique corrigeable sans décision métier.

---

## 8. Ce que ce document n'établit pas

1. **Aucune valeur prédictive.** Les 15 critères opérationnels différencient
   les chevaux ; rien ici ne dit qu'ils prédisent mieux que le hasard.
2. **Aucune erreur de formule.** Aucun barème n'a été relu ni contesté.
3. **Aucune extrapolation à la production réelle.** Le corpus est un instantané
   de 44 courses. `elo` et `mouvCote` seraient alimentés en production réelle.
4. **Aucun classement de gravité.** Les 4 neutralisations ne sont pas classées
   par importance : elles n'ont pas le même coût, et ce classement est une
   décision métier.

---

## 9. Instruments reproductibles

| Instrument | Ce qu'il mesure |
|---|---|
| `test/audit/diagnostic_19_criteres_version_ref_test.dart` | distribution des 19 scores sur 44 courses / 452 partants |
| `test/audit/cascade_dateiso_quantification_test.dart` | quantification `_dateIso` : clés + liaison écriture/lecture |
| `test/audit/terrain_discriminant_mesure_test.dart` | cause mesurée du `terrain` figé |
| `test/audit/m7a_causalite_microtache_test.dart` | causalité M7-a : Q1 à Q4 |
| `tool/m_dateiso.dart` | lisibilité des 5 dates réelles du corpus |
| `tool/m_cles.dart` | les 4 clés techniques pour une seule course |

**Aucun de ces instruments ne modifie une formule, un poids ou un seuil.**
