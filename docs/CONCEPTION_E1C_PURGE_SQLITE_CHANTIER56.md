# CHANTIER 56 — É1-C : CONCEPTION DE L'EXÉCUTEUR DE PURGE SQLITE

> **Statut : PROPOSITION — NON IMPLÉMENTÉE, NON ACTIVÉE.**
> Ce document répond à l'exigence de la consigne É1 §4 (É1-C). Aucune ligne de
> code de purge n'a été écrite. Aucun déclencheur n'a été branché. Toute
> activation est subordonnée à votre validation.

---

## 0. La situation mesurée, avant toute conception

| Fait | Preuve |
|---|---|
| Une purge à 90 jours existe **réellement** pour la mémoire IA | `ia_memory_service.dart:1393` `_purgerVieuxPronostics()`, appelée à `:3147` dans `_save()` |
| Elle opère sur `List<IaPronostic> _pronostics` persistée dans **SharedPreferences** | `_pronosticsKey = 'ia_pronostics_v2'` (`:126`) ; `ia_memory_service.dart` n'importe **aucune** classe SQLite |
| Elle protège les pronostics portant un résultat réel | `if (p.resultatsReels) return false;` (`:1398`) |
| Aucun exécuteur de purge n'existe pour la table SQLite `pronostics` | aucun `DELETE FROM` dans tout `lib/` ; `kTablesAPurgeExplicite` n'a **aucun** consommateur hors tests ; `RegistrePolitiques` est purement **déclaratif** |
| La politique déclarée est cohérente avec l'intention | `pronostics_actifs` : purge 90 j sans résultat ; `pronostics_archives` : conservation permanente |

`[DÉRIVÉ]` **La politique est donc à moitié appliquée :** elle l'est réellement
en mémoire IA, et pas du tout en SQLite. É1-C propose de combler **uniquement**
ce second versant, sans toucher au premier — conformément à votre §7
(« Ne pas fusionner la purge SharedPreferences et la future purge SQLite »).

---

## 1. Service responsable

**Proposition : un service dédié, `PurgePronosticsSqlite`**, et non une méthode
supplémentaire dans `IaMemoryService` (qui n'a aucune dépendance SQLite) ni dans
`DepotSqlite` (qui est un adaptateur de stockage, sans politique).

Justification : la responsabilité « décider quoi supprimer » est une
**politique**, la responsabilité « écrire/lire des lignes » est un **stockage**.
Les mêler reproduirait exactement la confusion que votre §2 interdit.

Le service serait créé dans `lib/data/connaissances/_services/`, dossier des
services de connaissance, à côté de `depot_pronostics_externes.dart`.

---

## 2. Fichiers concernés

| Fichier | Nature de l'intervention |
|---|---|
| `lib/data/connaissances/_services/purge_pronostics_sqlite.dart` | **NOUVEAU** — le service et sa politique |
| `lib/data/connaissances/_core/depot.dart` | Ajout de **deux primitives** : lecture des candidats, suppression par empreinte |
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | Implémentation des deux primitives |
| `lib/data/connaissances/_core/politiques_conservation.dart` | **AUCUNE MODIFICATION** — la politique y est déjà déclarée |
| `lib/data/connaissances/_adapters/schema_sqlite.dart` | **AUCUNE MODIFICATION** — aucun index nouveau n'est nécessaire |
| `lib/services/ia_memory_service.dart` | **AUCUNE MODIFICATION** — votre §1 l'interdit |
| `lib/main.dart` | Branchement du déclencheur (voir §4) |

---

## 3. Condition exacte de suppression

Un pronostic SQLite n'est supprimable **que si les QUATRE conditions suivantes
sont simultanément vraies** :

```
(1) resultat_officiel IS NULL  OU  TRIM(resultat_officiel) = ''
(2) date_course < (aujourd'hui − 90 jours)
(3) archive = 0
(4) l'absence de résultat officiel a été VÉRIFIÉE, pas seulement constatée
```

`[DÉRIVÉ]` **La condition (4) est la seule qui compte** et c'est précisément
l'exigence de votre §5 : « Ne pas considérer une valeur NULL dans
`resultat_officiel` comme une preuve suffisante de l'absence de résultat
officiel. »

**Réalisation de (4) — vérification préalable obligatoire :**

| Étape | Action | Comportement si incertain |
|---|---|---|
| 4.a | Décoder `contenu` → `IdentiteCoursePmu` | identité indéterminable ⇒ **la ligne est CONSERVÉE** |
| 4.b | `ResultatOfficielRepository.entreePourIdentite(identite)` | entrée absente ⇒ **la ligne est CONSERVÉE** (le résultat peut être tardif) |
| 4.c | `resultatOfficielEtabli(entree)` (É1-B) | non-`null` ⇒ **la ligne est CONSERVÉE** (et sera marquée au prochain passage) |
| 4.d | Une erreur, une exception, une source indisponible | **la ligne est CONSERVÉE** |

`[DÉRIVÉ]` **Le principe est : le doute conserve.** Il n'existe qu'un seul
chemin qui supprime — celui où l'on a **la preuve** qu'aucun résultat officiel
n'existe. Tous les autres chemins conservent. C'est le choix qui rend l'erreur
réversible : une erreur de conception ne détruit rien.

---

## 4. Déclencheur et fréquence

**Proposition retenue : déclenchement au démarrage, après le raccordement, au
plus une fois par 24 h.**

```
main() démarre
  └─► EloService.init()                       (existant, ouvre SQLite)
  └─► [NOUVEAU] raccordementHistorique(bornes 90 j)   ← É1-B, AVANT la purge
  └─► [NOUVEAU] PurgePronosticsSqlite.executerSiDu()  ← É1-C, APRÈS
```

**Trois garanties d'ordonnancement, toutes exigées par votre §8 :**

1. **Le raccordement précède la purge.** Une ligne dont le résultat est
   disponible mais pas encore rattaché est marquée **avant** que la purge ne
   l'examine. Sans cet ordre, la purge la verrait sans résultat et la
   supprimerait — c'est exactement le défaut que votre §3 interdit.
2. **La purge revérifie elle-même** (condition 4). L'ordre est une première
   protection ; la revérification est la seconde. Aucune des deux ne remplace
   l'autre.
3. **Au plus une exécution par 24 h**, mémorisée par une clé de préférence
   datée. Évite un balayage à chaque lancement.

**Pourquoi pas un `Timer` périodique ?** Un balayage pendant que l'application
tourne s'exécuterait pendant une écriture concurrente, sur un périphérique où
l'utilisateur peut fermer l'application à tout instant. Le démarrage est le
seul moment où l'état est stable et où l'annulation est sans conséquence.

---

## 5. Gestion transactionnelle

**Proposition : une transaction par LOT, pas une transaction globale.**

| Choix | Motif |
|---|---|
| Lots de 100 candidats | Une transaction unique sur un historique de plusieurs milliers de lignes tiendrait le verrou d'écriture SQLite assez longtemps pour bloquer l'interface |
| Une transaction par lot via `depot.transaction()` | Réutilise le mécanisme **existant** (`depot_sqlite.dart:204`), sérialisé, déjà éprouvé |
| Suppression par `empreinte` uniquement | `empreinte` est PRIMARY KEY et UNIQUE : la cible est exacte, jamais approximative |
| Arrêt au premier lot en erreur | Les lots précédents sont acquis, les suivants ne sont pas tentés : aucune reprise hasardeuse |
| **Aucune écriture hors `DELETE`** | Aucun `UPDATE`, aucun `INSERT` de compensation |

`[DÉRIVÉ]` Une transaction par lot est **reprenable** : un arrêt au milieu laisse
un état cohérent (lots faits / lots non faits), et le passage suivant reprend
là où le précédent s'est arrêté, sans avoir à mémoriser un curseur.

---

## 6. Protections contre les suppressions injustifiées

| # | Protection | Effet |
|---|---|---|
| P1 | Raccordement **avant** purge | Une ligne rattachable est marquée d'abord |
| P2 | Revérification du résultat **par la purge elle-même** | L'ordre n'est pas la seule garantie |
| P3 | Doute ⇒ conservation (§3, 4.a–4.d) | Un seul chemin supprime |
| P4 | `archive = 0` exigé | Une ligne archivée n'est **jamais** quasi-supprimable |
| P5 | Suppression par `empreinte` seulement | Cible exacte, pas de `DELETE ... WHERE date_course = ?` |
| P6 | **Bornes de sécurité** : si le lot demandé dépasse N lignes, ou si le taux de suppression dépasse un seuil, **rien n'est supprimé** et l'anomalie est signalée | Un défaut de logique ne peut pas vider la table |
| P7 | Journalisation du nombre de lignes supprimées et conservées | Toute suppression est **comptée**, donc auditable |
| P8 | Aucun `DELETE` si `date_course` est NULL | Une ligne sans date n'est pas « ancienne » : elle est **indatable**, donc conservée |

`[DÉRIVÉ]` Les protections P6 et P8 sont les plus importantes : ce sont elles
qui transforment un défaut de logique en **incident sans destruction**.

---

## 7. Comportement en cas d'erreur ou de résultat tardif

| Situation | Comportement proposé |
|---|---|
| Résultat officiel reçu **après** une suppression | Le pronostic est **perdu** — c'est irréversible. **Motif pour lequel P4/P6 et la revérification sont obligatoires.** |
| Résultat provisoire au moment de la purge | La ligne est **conservée** (condition 4.c : non établi ⇒ conserver) |
| Caractère définitif inconnu | Idem : **conservée** |
| Résultat disponible mais non rattaché | Marqué par le raccordement (É1-B) **avant** la purge, puis conservé |
| SQLite indisponible | Purge **non exécutée**, rien n'est supprimé |
| Exception pendant un lot | Le lot est annulé (`transaction`), les lots précédents restent acquis |
| Redémarrage pendant la purge | État cohérent par construction (transaction par lot) |
| Résultat tardif découvert plus tard | Il n'y a plus de ligne à rattacher. **C'est une perte définitive, assumée et documentée.** |

`[DÉRIVÉ]` **Le point le plus grave de cette conception est la première ligne.**
Une purge est irréversible. Votre politique la valide (« suppression
automatique après 90 jours ») ; je la rappelle ici pour qu'elle soit choisie en
connaissance de cause, et non subie.

---

## 8. Ce que la purge ne fera JAmaiS

- Ne jamais toucher `archive = 1`.
- Ne jamais toucher une ligne dont le résultat est établi.
- Ne jamais toucher une ligne dont l'identité est indéterminable.
- Ne jamais toucher une ligne sans `date_course`.
- Ne jamais modifier `resultat_officiel`, `contenu`, `empreinte`, `cle_course`,
  `date_course`, `cree_lE` — elle ne fait que `DELETE`.
- Ne jamais modifier la durée de 90 jours.
- Ne jamais créer de seconde politique : elle **applique** celle de
  `RegistrePolitiques.pronostics_actifs`.
- Ne jamais purger la mémoire IA : mécanisme distinct, non touché.

---

## 9. Tests nécessaires (proposition)

| # | Test | Ce qu'il prouve |
|---|---|---|
| 1 | Ligne > 90 j **sans** résultat, aucun résultat disponible ⇒ supprimée | La purge fonctionne |
| 2 | Ligne > 90 j **avec** résultat ⇒ conservée | La protection principale |
| 3 | Ligne > 90 j, résultat **existant mais non rattaché** ⇒ conservée | P1/P2 : le raccordement précède |
| 4 | Ligne > 90 j, résultat **provisoire** ⇒ conservée | Condition 4.c |
| 5 | Ligne > 90 j, caractère définitif **inconnu** ⇒ conservée | Condition 4.c |
| 6 | Ligne > 90 j, `contenu` **illisible** ⇒ conservée | Condition 4.a |
| 7 | Ligne > 90 j, `archive = 1` ⇒ conservée | P4 |
| 8 | Ligne > 90 j, `date_course` NULL ⇒ conservée | P8 |
| 9 | Ligne **< 90 j** ⇒ conservée | Borne exacte (89 j conservée, 91 j purgée) |
| 10 | Deux exécutions consécutives ⇒ même état | Idempotence |
| 11 | Erreur SQLite simulée ⇒ aucune suppression | P3 |
| 12 | `PRAGMA integrity_check` = `ok` après purge | Intégrité |
| 13 | `PRAGMA foreign_key_check` vide | Intégrité référentielle |
| 14 | **Aucune** ligne d'un autre jour supprimée | Périmètre |
| 15 | Le taux de suppression dépasse le seuil ⇒ rien n'est supprimé | P6 |
| 16 | La mémoire IA est **inchangée** après la purge SQLite | §7 : non-fusion |

---

## 10. Impact sur les performances

| Aspect | Évaluation |
|---|---|
| Coût d'un balayage complet | `SELECT` sur `idx_pronostics_date` (index existant) + `N` lectures d'entrée en mémoire |
| Fréquence | ≤ 1 fois / 24 h, au démarrage |
| Verrou d'écriture | 100 lignes par transaction ⇒ quelques millisecondes par lot |
| Coût quand rien n'est à purger | une requête indexée, résultat vide ⇒ négligeable |
| Coût mémoire | aucune ligne chargée en totalité : lecture par lots de 100 |
| `[NON MESURÉ]` | **Le volume réel de la table `pronostics` n'a pas été mesuré.** Le coût en situation réelle est donc une évaluation, pas une mesure. Il faudra l'instrumenter avant d'activer. |

---

## 11. Ce qui doit être vrai AVANT d'écrire cet exécuteur

| # | Précondition | État |
|---|---|---|
| 1 | Le raccordement des résultats officiels est opérationnel | **FAIT — É1-B, 25/25 tests verts** |
| 2 | Le raccordement couvre l'historique (pas seulement le neuf) | **FAIT — `raccordementHistorique`, borné à 90 j** |
| 3 | Le raccordement est idempotent | **FAIT — mesuré, cas 8** |
| 4 | Le raccordement ne rattache jamais un provisoire ni un inconnu | **FAIT — mesuré, cas 6 et 17** |
| 5 | Le volume de la table est mesuré | **NON FAIT** |
| 6 | Votre validation de la présente conception | **EN ATTENTE** |

`[DÉRIVÉ]` Les préconditions 1 à 4 sont satisfaites. La précondition 5 manque,
et la 6 est l'objet de ce document.

---

## 12. Point de décision

La conception qui précède est **complète mais non implémentée**. Trois choix
vous appartiennent et je ne les trancherai pas seul :

1. **Le déclencheur** — démarrage (proposé) ou autre moment ?
2. **L'irréversibilité** — acceptez-vous qu'un résultat officiel publié après
   la purge entraîne la perte définitive du pronostic ? Si non, il faut un
   archivage avant suppression, ce qui **change le périmètre** et exige votre
   autorisation explicite.
3. **Les bornes P6** — quel seuil de suppression anormale doit bloquer
   l'opération ?

Aucun code ne sera écrit avant votre réponse sur ces trois points.
