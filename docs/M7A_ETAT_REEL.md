# M7-a — ÉTAT RÉEL DE LA MESURE

> Ce document ne propose **aucune formule** et ne modifie **aucun mécanisme**.
> Il consigne une mesure et un mécanisme identifié, pour que la décision soit
> prise en connaissance de cause.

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
