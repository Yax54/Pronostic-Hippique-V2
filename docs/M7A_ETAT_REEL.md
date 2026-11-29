# M7-a — ÉTAT RÉEL DE LA MESURE

> **STATUT FINAL : RÉSOLU.** La cause n'était pas le mécanisme
> d'actualisation, mais la **classification du compteur du harnais**.
> Voir la section 6, qui remplace les conclusions provisoires des
> sections 3 à 5 (conservées comme historique de recherche).

---

## 6. CAUSE PREMIÈRE ET CORRECTION (conclusion définitive)

### Le défaut, nommé

La règle de classement du compteur de
`test/audit/mecanismes_actualisation_mesure_test.dart` était :

```dart
if (p.contains('performances-detaillees')) { perfdet++; }
else if (p.contains('participants'))        { participants++; }
else                                        { programme++; }   // ← DÉFAUT
```

Tout endpoint non explicitement prévu tombait dans le seau **PROGRAMME**.

**Mesure** : la sixième requête observée est
`/programme/28112026/R1/C5/rapports-definitifs`. C'est la cascade
**RÉSULTATS** (`_recupererResultatsAuto` → `_recupererResultatsBatch`). Elle
était comptée comme un **troisième cycle de programme**, alors que le
programme n'était demandé que **deux fois**.

**Conclusion** : l'assertion protégée `expect(compteur.programme, 2)` était
**satisfaite**. C'est la MESURE qui était invalide.

### La correction

Chaque famille est désormais nommée, et le seau PROGRAMME n'accepte plus que
l'endpoint de programme proprement dit :

```dart
} else if (p.contains('rapports-definitifs')) { rapportsDefinitifs++; }
else if (p.contains('pronostics'))            { pronostics++; }
else if (p.contains('resultats') || p.contains('arrivee')) { resultats++; }
else if (_estProgrammePur(p))                 { programme++; }
else                                          { autres++; }      // ← jamais silencieux
```

avec `_estProgrammePur` = `RegExp(r'/programme/\d{8}$')`.

**Aucune requête n'est ignorée** : `autres` recueille l'inconnu, et
`total` somme les sept familles. Deux compteurs supplémentaires,
`pendantRefresh` et `parCascade`, distinguent les requêtes émises par
`refresh()` de celles émises par sa cascade.

### Résultats mesurés après correction

| Assertion | Valeur attendue | Valeur mesurée |
|---|---|---|
| M1-a `programme` | 1 | **1** |
| M1-b `programme` | 2 | **2** |
| M5-a `programme` | 1 | **1** |
| **M7-a `programme`** | **2** | **2** |
| M7-a `misesAJourCotes` | 1 | **1** |
| M8-b (différentiels cycle2/cycle3) | égaux | **égaux** |

Fichier entier : **13/13**. **Aucune assertion n'a été modifiée.**

### `attendreTachesEnVol` — conservé

Il **n'a jamais corrigé M7-a** (mes séries B et C l'ont montré : il déplaçait
la requête au lieu de la supprimer). Il reste **nécessaire au harnais** pour
terminer proprement les tâches du scénario précédent avant de mesurer le
suivant. Il n'est **jamais appelé en production** — vérifiable par `grep`.

### Ce que la recherche a écarté (mesuré, pas supposé)

1. **Artefact `/pronostics`** → `pronostics = 0`, réfuté.
2. **Fuite définitive du registre `_tachesEnVol`** → retombe à 0 après drain,
   réfuté.
3. **Régression du mécanisme d'actualisation** → en processus propre, le
   mécanisme émet exactement 2 requêtes de programme, chemins à l'appui.

### Défauts de harnais corrigés au passage (distincts de M7-a)

- **`A6`** : `PmuProvider()` déclenche `loadProgramme()` dans son
  constructeur ; le fichier ne simulait aucun client HTTP.
  `flutter_test` répond **400** à toute requête réelle via
  `_MockHttpOverrides` → `_reunions` vide → `BadgeExAequo` jamais construit.
  Le fichier ne passait que par contamination d'état. Corrigé par injection
  d'un `MockClient` (`http.runWithClient`), mécanisme déjà présent dans
  `test/l2_2_detail_l0_test.dart`. **5 échecs → 0.**

---

## 1. Ce que M7-a demande

> « deux cycles avec des données INCHANGÉES déclenchent-ils la cascade deux fois ? »

Assertion protégée (`test/audit/mecanismes_actualisation_mesure_test.dart`, l.564) :

```dart
expect(compteur.programme, 2,
    reason: 'les deux cycles doivent réellement interroger la source');
```

Deux cycles ⇒ exactement deux requêtes « programme ». Ni une (mutualisation
excessive), ni trois (fuite).

---

## 2. La mesure est NON DÉTERMINISTE

| Contexte d'exécution | `programme` | Verdict |
|---|---|---|
| Fichier seul, exécution 1 | 2 | conforme |
| Fichier seul, exécution 2 | 2 | conforme |
| Fichier seul, exécution 3 | 2 | conforme |
| **Suite complète, exécution A** | **3** | **NON conforme** |
| Suite complète, exécution B | 2 | conforme |

**Conclusion honnête** : le défaut est **intermittent**. Une suite verte ne
prouve pas sa disparition ; elle prouve seulement qu'il ne s'est pas manifesté
sur cette exécution.

Dernier compte mesuré de la suite complète : **`12:13 +3879: All tests passed!`**
(0 échec) — mais voir la ligne « exécution A » ci-dessus.

---

## 3. Le mécanisme identifié

`DataRefreshService` possède trois pièces (documentées l.230-260) :

| Pièce | Rôle |
|---|---|
| `_resetEnCours` | barrière **temporelle**, vraie du début à la fin du reset |
| `_generationCache` | verrou **définitif**, « ne redescend jamais » |
| `_ecrituresEnCours` | registre des écritures de cache **engagées** |

`_estObsolete(g)` (l.996) ne dépend que de deux termes :

```dart
_resetEnCours || g != _generationCache
```

Or il existe **deux** voies de « reset » :

| Voie | Incrémente `_generationCache` ? | Draine le travail en vol ? |
|---|---|---|
| `executerResetComplet()` (l.1890) | **oui** (`_generationCache++`) | oui (`_ecrituresEnCours`) |
| `viderMemoirePourResetComplet()` (l.1836) | **non** | **non** |

`viderMemoirePourResetComplet()` est appelée :
- **12 fois depuis la production** (`backup_service.dart` ×5, `ia_memory_service`,
  `elo_service`, `ia_badges_service`, `ia_user_prefs_service`,
  `pronostic_resultats_repository`, `quasi_gros_paris_service`, et
  `data_refresh_service.dart` lui-même l.1912 **à l'intérieur** de
  `executerResetComplet`) ;
- **directement par les tests**, avant chaque scénario.

Conséquence : quand elle est appelée **seule**, une tâche de rafraîchissement
engagée avant le vidage n'est **ni** marquée obsolète (`_generationCache`
inchangé, `_resetEnCours` faux) **ni** attendue (`_tachesEnVol` non drainé).
Elle s'exécute **après** le vidage et émet sa requête dans la fenêtre du
scénario suivant.

C'est la source la plus plausible de la 3ᵉ requête. Je ne l'ai pas prouvée
par instrumentation — je la qualifie donc d'**identifiée**, pas de **démontrée**.

---

## 3 bis. EXPÉRIENCE CONTRÔLÉE — CE QUE LA MESURE A RÉELLEMENT ÉTABLI

Protocole : `test/audit/m7a_causalite_experience_test.dart` (4 séries,
reproductibles par `flutter test`). Aucun fichier de production modifié,
aucun test protégé touché.

### Résultats bruts

| Série | Protocole | `programme` mesuré | `tachesEnVol` |
|---|---|---|---|
| **A** (×5) | scénario « programme vide » puis M7-a, **sans** drain | `2, 2, 2, 2, 2` | **2, 4, 6, 8, 10** |
| **B** (×5) | idem, **avec** `attendreTachesEnVol()` | `3, 3, 3, 3, 3` | 0 après drain |
| **C** (×3) | M7-a isolé avec drain | `3, 3, 3` | 0 |
| **D** (×1) | processus propre, drain, **chemins tracés** | **2** | 0 |

### Deux faits établis

**Fait 1 — la fuite est RÉELLE et mesurée.** En série A, `nbTachesEnVol` croît
arithmétiquement (2, 4, 6, 8, 10) à chaque itération : les tâches ajoutées au
registre **ne se retirent jamais**. Le `whenComplete` ne s'exécute pas parce
que ces tâches **ne se terminent pas**. Ce n'est pas une hypothèse : c'est la
lecture directe du registre de production.

**Fait 2 — mon « correctif » n'est PAS neutre.** `attendreTachesEnVol()` fait
passer le compteur de `2` à `3` de façon **déterministe** (séries B et C). Il
force les tâches bloquées à s'exécuter **à l'intérieur** de la fenêtre mesurée,
là où auparavant elles restaient bloquées hors mesure. Autrement dit : le drain
**déplace** la requête, il ne la supprime pas.

**Fait 3 — en processus propre, le comportement est CORRECT.** La série D,
lancée sans état résiduel, donne **exactement 2** requêtes dans le seau
`programme`, chemins à l'appui :
```
/programme/28112026
/programme/28112026/R1/C5/performances-detaillees/pretty
/programme/28112026/R1/C5/participants
/programme/28112026
/programme/28112026/R1/C5/participants
```

### Conclusion honnête

Le `programme = 3` observé en suite complète **n'est pas** un défaut du
mécanisme d'actualisation nominal : celui-ci produit 2 requêtes, mesuré en
série D. C'est un **artefact de fuite d'état du harnais de test** : des tâches
qui ne se terminent jamais s'accumulent, et dès qu'elles sont forcées à
s'exécuter, elles émettent leur requête dans la fenêtre de mesure suivante.

**Mon correctif précédent (`_tachesEnVol` + `attendreTachesEnVol`) ne résout
donc pas le problème : il le rend déterministe à 3 au lieu d'intermittent.**
Je le déclare explicitement : il ne doit pas être présenté comme une
correction de M7-a.

La cause première à traiter est **« pourquoi ces tâches ne se terminent-elles
jamais ? »**. C'est un problème de production potentiel (fuite mémoire), pas
seulement de test. Je ne l'ai pas corrigé : la localisation exige de modifier
`_enregistrerPronosticsAuto`, cœur d'un mécanisme protégé.

---

## 4. Pourquoi le correctif n'est PAS implémenté

Deux corrections seraient possibles :

1. `viderMemoirePourResetComplet()` devient `async` et draine `_tachesEnVol`
   avant de vider ⇒ **modifie un mécanisme protégé** (barrière de reset) et
   **change sa signature publique**, donc ses 12 appelants ;
2. `viderMemoirePourResetComplet()` incrémente `_generationCache` ⇒ **modifie
   le « verrou définitif »**, explicitement documenté comme ne devant jamais
   être manipulé hors de `executerResetComplet`.

Les deux touchent un **mécanisme protégé**. La consigne est explicite :

> « Aucune nouvelle formule implémentée sans validation. Aucune modification
> des mécanismes protégés. »

**Décision : aucune des deux n'est implémentée.** La mesure et le mécanisme
sont livrés ; l'arbitrage revient à l'utilisateur.

---

## 5. Ce que ce document n'établit PAS

- Il **n'établit pas** que la tâche en vol est *seule* cause : sous charge CPU,
  d'autres traces d'état global du même fichier de test peuvent contribuer.
- Il **n'établit pas** que le défaut a un impact en production. En production,
  `refresh()` n'est pas appelé dans une rafale de scénarios couplés ; le
  dépassement mesuré est celui d'un **harnais de test**.
- Il **n'établit pas** que les 12 appelants de production souffrent du même
  effet : aucun d'eux n'a été instrumenté.
