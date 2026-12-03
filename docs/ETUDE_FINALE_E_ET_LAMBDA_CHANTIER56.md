# CHANTIER 56 — ÉTUDE FINALE DE E ET DE λ

## Structure mathématique validée, coefficients non démontrés

**Date :** 2026-12-03
**Périmètre :** documentation et mesure uniquement. **Aucun code fonctionnel modifié, aucune intégration, aucun push.**
**Statut :** **en attente de validation.**

---

## Convention de lecture

Comme dans les documents précédents :

| Balise | Signification |
|---|---|
| **[MESURÉ]** | Exécuté sur le corpus de 44 courses ou lu dans le code, valeur reproductible par le script cité |
| **[DÉRIVÉ]** | Conséquence algébrique des définitions, sans recours aux données |
| **[DÉCLARÉ]** | Affirmation de l'auteur du code ou d'un document, non vérifiée indépendamment |
| **[HYPOTHÈSE]** | Proposition de travail, non démontrée |
| **[NON MESURABLE]** | Le corpus actuel ne permet aucune estimation |

**Règle appliquée sans exception dans ce rapport :** aucun chiffre n'est cité sans le script
et le fichier de sortie qui le produisent. Les **17 scripts et leurs sorties** sont dans
`docs/etudes/chantier56_confrontation/`. Un chiffre sans script est une erreur.

**Règle de prudence :** une variable rarement observée n'est **jamais** déclarée inutile. Un
coefficient non estimable est noté **NON MESURABLE**, jamais **nul**.

---

# 1. Ce qui était déjà acquis, et ce que cette étude ajoute

## 1.1 Acquis, non rouvert

- La structure `Sᵢ(t) = Bᵢ + [Cᵢ(t) − Cᵢ(t₀)] + λ·Eᵢ(t)` avec β = 1 et `Bᵢ = Cᵢ(t₀)`.
- La simplification `Sᵢ(t) = Cᵢ(t) + λ·Eᵢ(t)`.
- Le calcul exclusivement sur **scores bruts**, avant `_normaliserScores`.
- Aucune amplification, aucune modification du moteur.

## 1.2 Ce que cette étude ajoute, et qui est nouveau

| Apport | Nature |
|---|---|
| Les **deux conventions de poids** (brut 1,26 vs normalisé 1) donnent deux résultats différents pour le même ΔD, et le corpus ne permet pas de trancher | **[MESURÉ + NON MESURABLE]** |
| Le **centrage intra-course** rend non nul l'ajustement de **tous** les chevaux, donc destructeur pour l'attribution des auras — **mais il est neutre sur le classement** (vérifié : `19_centrage_lineaire_est_neutre.py`, 102 = 102, écart 0) | **[MESURÉ + CORRIGÉ]** |
| `placeCorde` existe, est **tout-ou-rien par course**, et **concentré sur une seule journée** | **[MESURÉ]** |
| `enjeux` et `masses d'enjeux` sont **absents du code ET du corpus** — mais le code documente leur existence conceptuelle | **[MESURÉ + DÉCLARÉ]** |
| `combinaisonPmu` est **post-course par construction** | **[MESURÉ]** |
| DATAHIPPIQUE est un **auteur de pronostic externe**, pas un flux de variables | **[MESURÉ]** |
| Mes valeurs de McNemar publiées étaient **doublées** — corrigées | **[AUTOCORRECTION]** |
| Le nombre de courses nécessaire pour une puissance de 0,80 | **[DÉRIVÉ]** |

---

# 2. Inventaire complet des informations externes

## 2.1 Méthode de classement

Chaque champ est classé selon **six catégories mutuellement exclusives**, conformément à la
demande. Le classement porte sur `disponibilité × nature temporelle × redondance`.

| Catégorie | Définition opérationnelle |
|---|---|
| **Nouvelle** | disponible avant la course, non déjà comptée dans les 19 critères |
| **Actualisation** | disponible avant la course, mais déjà comptée → apporte une *valeur actualisée*, pas une information nouvelle |
| **Redondante** | corrélée au marché au point de ne plus rien ajouter (mesure : ρ intra-course) |
| **Indisponible** | absente du corpus et/ou du code |
| **Constante** | présente mais à valeur unique dans tout le corpus → variance nulle |
| **Rare** | présente sur une faible part des partants mais **non constante** → non jugeable |

## 2.2 Tableau complet — 15 champs mesurés

Source : `11_etude_E_et_lambda.py`, sortie `SORTIES_etude_E_lambda.txt`, périmètre S42
(42 courses, 428 partants).

| Champ | dispo | valeurs | dominante | famille | catégorie |
|---|---:|---:|---|---|---|
| `oeilleres` (australiennes) | 428/428 | 2 | 0 ×394 (92,1 %) | nouvelle | **Rare** — 34 actifs |
| `oeilleres` (classiques) | 428/428 | 2 | 0 ×412 (96,3 %) | nouvelle | **Rare** — 16 actifs |
| `indicateurInedit` | 428/428 | 2 | 0 ×411 (96,0 %) | nouvelle | **Rare** — 17 actifs |
| `driverChange` | 428/428 | 2 | 0 ×419 (97,9 %) | nouvelle | **Rare** — 9 actifs |
| `avisEntraineur` (positif) | 203/428 | 2 | 0 ×178 | nouvelle | **Rare** — 25 actifs |
| `avisEntraineur` (négatif) | 203/428 | 2 | 0 ×194 | nouvelle | **Rare** — 9 actifs |
| `deferre` (antérieurs déferrés) | 135/428 | 2 | 1 ×87 | nouvelle | **Nouvelle, utilisable** |
| `deferre` (antérieurs protégés) | 135/428 | 2 | 0 ×93 | nouvelle | **Nouvelle, utilisable** |
| `poidsConditionMonteChange` | 428/428 | 2 | 0 ×423 (98,8 %) | nouvelle | **Rare** — 5 actifs |
| `supplement` | 428/428 | **1** | 0 ×428 | — | **CONSTANTE** |
| `engagement` | 428/428 | **1** | 0 ×428 | — | **CONSTANTE** |
| `dernierRapportDirect` / `Reference` | 428/428 | 338 | 0 ×21 | actualisation | **Actualisation** |
| `dernierRapportReference.rapport` | 428/428 | 146 | 10,0 ×15 | actualisation | **Actualisation** |
| `incident` | 428/428 | 2 | 0 ×337 | post-course | **INDISPONIBLE avant course** |
| `commentaireApresCourse` | 428/428 | 2 | 1 ×388 | post-course | **INDISPONIBLE avant course** |
| `placeCorde` | 124/452 (27,4 %) | 16 | — | nouvelle | **Rare + concentrée** |
| `enjeux` / masses d'enjeux | **0** | — | — | — | **INDISPONIBLE** |
| `combinaisonPmu` | présente dans le code | — | — | post-course | **INDISPONIBLE avant course** |
| DATAHIPPIQUE | présent dans `lib/` | — | — | pronostic externe | **Pas un flux de variables** |

## 2.3 Les trois champs post-course — preuve de fuite temporelle [MESURÉ]

C'est la constatation la plus importante de l'inventaire, et elle est **binaire, pas
statistique** :

```
'incident' renseigné              : 91  | dont avec ordreArrivee : 0    -> POST-COURSE
'commentaireApresCourse' renseigné: 388 | dont avec ordreArrivee : 309  -> POST-COURSE
```

**Un champ dont les 91 porteurs n'ont AUCUNE arrivée ne peut pas être une donnée d'avant
course.** Sur 44 courses, 95 porteurs, 0 arrivée. **Aucune ambiguïté.**

Pour `combinaisonPmu`, la preuve est dans le code et non dans les données
(`lib/models/pmu_models.dart:749-750`) :

```dart
/// Dividende PMU réel récupéré APRÈS la course (pour 1€ misé)
double? dividendePmuReel;

/// Combinaison gagnante PMU (ex: "5-12-3")
String? combinaisonPmu;
```

Une « combinaison **gagnante** » n'existe qu'après l'arrivée. **Le champ est post-course par
construction linguistique.**

**Décision de méthode :** ces trois champs sont **définitivement exclus** de E. Ce n'est pas
un jugement sur leur valeur prédictive — c'est qu'ils ne sont pas disponibles à l'instant où
le pronostic est produit. Un champ post-course n'est pas une information, c'est une réponse.

## 2.4 `enjeux` et masses d'enjeux — absence de preuve, pas preuve d'absence

**Ce qui est mesuré :**

| Vérification | Résultat |
|---|---|
| Occurrences de `enjeu` dans `lib/` | **0** |
| Occurrences de `enjeu` dans le corpus (toutes clés, récursif) | **0** |
| Clés disponibles sur un participant | 50 clés, aucune ne concerne les enjeux |

**Ce qui est déclaré dans le code, et qui change la lecture :**
`lib/services/estimation_best_bet.dart:22-29` contient une règle métier explicite :

```dart
//  La `cote` d'un partant est la cote du pari SIMPLE GAGNANT. Ce n'est pas un
//  dividende. Un Couplé, un Tiercé, un Quarté+ ou un Quinté+ possèdent leur
//  PROPRE rapport, calculé sur leur propre masse de mises
```

**Conclusion honnête :** les masses d'enjeux sont **conceptuellement connues du domaine et
documentées dans le code**, mais **absentes à la fois de l'implémentation et du corpus**.
Ce n'est donc **pas** « les enjeux sont inutiles ». C'est **« les enjeux ne sont pas
disponibles, donc non mesurables, donc leur coefficient reste indéterminé »**. La distinction
est exactement celle que la consigne exige.

## 2.5 DATAHIPPIQUE — ce que c'est réellement [MESURÉ]

Le nom apparaît dans `lib/`. **Mais ce n'est pas un flux de variables.** C'est un **auteur de
pronostic externe**, relayé par l'API PMU. Extrait de
`lib/services/pmu_api_service.dart:262-270` :

```dart
/// ★ PROVENANCE RÉELLE MESURÉE — cet endpoint appartient à l'API PMU et sa
///   réponse porte `source: 'DATAHIPPIQUE'` et `signature: 'DATAHIPPIQUE'`.
///   Ce n'est pas une acquisition Equidia, c'est l'acquisition DATAHIPPIQUE
///   relayée par l'API PMU.
```

Et `lib/data/connaissances/_services/depot_pronostics_externes.dart:58-60` :

```dart
///   /pronostics` publie `source: 'DATAHIPPIQUE'` et
///   `signature: 'DATAHIPPIQUE'` (4/4 courses mesurées le 29/11/2026).
///   La plateforme d'acquisition est donc PMU, mais l'AUTEUR est DATAHIPPIQUE.
```

**Conséquence décisive :** DATAHIPPIQUE est **un pronostic concurrent**, pas un jeu de
variables explicatives. On ne peut donc pas lui attribuer un coefficient `a_k` : ce serait
mélanger un **modèle tiers** avec des **observations**. Intégrer DATAHIPPIQUE dans E
signifierait soit le traiter comme une variable (ce qu'il n'est pas), soit faire entrer un
modèle dans la formule, ce qui contredit la séparation des mécanismes d'apprentissage
(§7 des décisions conservées).

**Deux traitements possibles, aucun validé par ce corpus :**
- **Comme variable de comparaison** : mesurer l'accord/désaccord entre l'IA et DATAHIPPIQUE,
  puis n'utiliser que le **désaccord** comme signal. **Non mesurable** : le corpus ne contient
  aucun pronostic DATAHIPPIQUE.
- **Comme plafond de performance** : comparer la performance de l'IA à la sienne.
  **Non mesurable** pour la même raison.

**Je ne tranche pas. Je signale que ce n'est pas une variable.**

## 2.6 `placeCorde` — nouvelle mesure, et un défaut rédhibitoire [MESURÉ]

Ce champ n'avait pas été examiné dans l'étude précédente. Script
`16_placecorde_par_course.py`, sortie `SORTIES_placecorde.txt` :

| Mesure | Valeur |
|---|---|
| Partants renseignés | **124 / 452 = 27,4 %** |
| Courses où **TOUS** les partants sont renseignés | **12 / 44** |
| Courses **partiellement** renseignées | **0 / 44** |
| Courses **sans aucun** renseignement | **32 / 44** |
| Journées concernées | **20/11 uniquement** (12/22 courses de cette date) |
| Spearman intra-course avec le rang d'arrivée | ρ moyen **−0,0605**, médian **−0,1500**, 7/12 avec \|ρ\| ≥ 0,30 |

**Deux faits décisifs :**

1. **La donnée est tout-ou-rien par course.** 12 courses complètes, 0 partielle, 32 vides.
   Ce n'est pas une donnée éparse : c'est une donnée **présente ou absente par course**,
   probablement selon la discipline (le trot attelé n'a pas de corde au sens du galop).
2. **Elle est concentrée sur une seule journée.** Les 12 courses renseignées sont
   **toutes** du 20/11/2026. C'est **exactement le défaut qui avait invalidé `corde`** dans
   l'étude précédente.

**Conséquence :** `placeCorde` porte peut-être une information réelle (ρ médian −0,1500 sur
12 courses suggère une tendance faible), mais **elle ne peut pas être estimée sur ce corpus
sans confondre l'effet corde avec l'effet de la journée du 20/11**. **NON MESURABLE**, et je
n'attribue **aucun coefficient, pas même nul**.

---

# 3. Formulation proposée pour E

## 3.1 Le problème que la formulation donnée ne résout pas

La consigne donne `Eᵢ(t) = Σₖ aₖ · qₖ,ᵢ(t) · fₖ,ᵢ(t)`. Cette structure est **correcte** mais
**incomplète sur un point qui la rend inutilisable telle quelle** : elle ne définit pas
`q ≠ 0`, donc **la formule n'est pas définie** quand une donnée manque.

**Démonstration du problème [DÉRIVÉ] :** si `q_k = 0` (information absente), le terme `k`
vaut 0 et **disparaît de E**. Mais E est ensuite multiplié par λ. Donc un cheval dont **une**
information manque reçoit un ajustement **plus faible** qu'un cheval identiquement situé mais
mieux renseigné — **à cause de l'absence de donnée, pas de son contenu**.

**Exemple chiffré** (`17_exemples_chiffres.py`, exemple 5) : 3 champs, `aₖ = 1/3`, seul le
premier disponible avec `f = +0,8`. `E = +0,2667` au lieu de `1,0000` possible. Avec λ = 2,
l'ajustement est `+0,5333 pt` au lieu de `±2,0 pt`. **Le manque de données atténue l'effet de
73 %.** Ce n'est pas neutre : c'est un **biais systématique en faveur des chevaux mal
renseignés** (ou contre eux, selon le signe de `a_k`).

## 3.2 Formulation proposée, avec la correction

```
                    Σₖ aₖ · qₖ,ᵢ(t) · fₖ,ᵢ(t)
Eᵢ(t)  =  ────────────────────────────────────────
                     Σₖ aₖ · qₖ,ᵢ(t)
```

**Le dénominateur est une renormalisation conditionnelle.** Il exprime : *« quel est
l'ajustement moyen, pondéré par la confiance, sur les informations effectivement
disponibles ? »*, au lieu de *« combien d'informations sont disponibles ? »*.

**Propriétés [DÉRIVÉ] :**

| Propriété | Sans renormalisation | Avec renormalisation |
|---|---|---|
| `q ≡ 1` (tout disponible) | identique | identique |
| Une donnée manque | E diminue → biais | E inchangé → pas de biais |
| **Toutes** les données manquent | `E = 0` (correct) | **`0/0` → indéterminé** |

**Le cas `0/0` doit être traité explicitement** :

```
Eᵢ(t) = 0   si   Σₖ aₖ · qₖ,ᵢ(t) = 0
```

**Justification :** aucune information disponible ⇒ aucune correction ⇒ l'état actualisé du
moteur, ce qui est **exactement** la sémantique voulue — et **exactement** la réserve
formulée au §2 du brief (ce n'est pas une garantie de non-dégradation par rapport au
pronostic initial, seulement l'absence d'ajout).

## 3.3 Alternatives étudiées, et pourquoi elles sont rejetées ou réservées

| Alternative | Avantage | Défaut | Statut |
|---|---|---|---|
| `E = Σ aₖ·qₖ·fₖ` sans renormalisation | simple | biais selon le renseignement (§3.1) | **rejetée** |
| `E = Σ aₖ·1{qₖ>0}·fₖ / Σ aₖ·1{qₖ>0}` (q binaire) | robuste | ignore la fiabilité graduée | **réserve** si `q` n'est pas mesurable |
| `E = tanh(Σ aₖ·qₖ·fₖ)` | borne | écrase les faibles signaux, déforme les forts | **rejetée** (viole « aucune amplification ») |
| `E = Σ aₖ·sat(fₖ)` avec `sat = tanh` par terme | borne chaque terme, pas la somme | borne arbitraire par terme | **réserve** |
| **`E` renormalisé, `|E| ≤ 1` par construction** | pas de borne arbitraire nécessaire | aucun identifié | **RETENUE** |

**Pourquoi la borne `|E| ≤ 1` est automatique avec la version renormalisée [DÉRIVÉ] :**

```
|E| = | Σ aₖ qₖ fₖ | / Σ aₖ qₖ
    ≤ (Σ aₖ qₖ |fₖ|) / Σ aₖ qₖ      car |Σ x| ≤ Σ|x|
    ≤ (Σ aₖ qₖ · 1) / Σ aₖ qₖ       car |fₖ| ≤ 1
    = 1
```

**Aucune fonction de bornage n'est nécessaire.** La borne est une **conséquence** de
`|fₖ| ≤ 1` et de la renormalisation, pas une constante choisie. C'est la différence entre un
bornage **démontré** et un bornage **arbitraire**.

## 3.4 Définition de `qₖ` — ce qu'elle doit contenir, et ce qu'elle ne peut pas contenir

`qₖ,ᵢ(t) ∈ [0, 1]` doit agréger **trois propriétés distinctes**, et leur agrégation est un
choix :

| Composante | Signification | Mesurable sur ce corpus ? |
|---|---|---|
| **Disponibilité** | la donnée existe-t-elle à l'instant `t` ? | **OUI** (binaire, mesuré §2.2) |
| **Fiabilité de la source** | la source se trompe-t-elle souvent ? | **NON** — aucune vérité terrain sur les sources |
| **Fraîcheur** | à quand remonte l'information ? | **NON** — un seul horodatage par course (§5.3 du rapport de confrontation) |

**Proposition, à soumettre :** `qₖ ∈ {0, 1}` dans un premier temps — **binaire**, pas gradué.

**Justification :** des trois composantes, **seule la disponibilité est mesurable**. Un `q`
gradué exigerait de fixer arbitrairement les deux autres, ce qui revient à inventer des
coefficients. **`q` binaire est la seule version démontrable aujourd'hui**, et elle suffit à
corriger le biais du §3.1. La graduation de `q` reste **une piste de travail non validée.**

**Corollaire important :** avec `q` binaire, la formule devient

```
Eᵢ(t) = Σ_{k ∈ Dᵢ(t)} aₖ · fₖ,ᵢ(t)  /  Σ_{k ∈ Dᵢ(t)} aₖ
```

où `Dᵢ(t)` est l'ensemble des champs **disponibles** pour le cheval `i` à l'instant `t`.
C'est une **moyenne pondérée des influences, sur les seules données présentes.** C'est
lisible, borné, et renormalisé.

---

# 4. Méthode de calcul des coefficients individuels `aₖ`

## 4.1 Le problème d'identifiabilité, démontré

**Énoncé [DÉRIVÉ] :** soit κ > 0. La transformation
`(aₖ → aₖ/κ,  λ → λ·κ)` laisse `Sᵢ` **strictement invariant** :

```
λ·E  →  (λ·κ) · (E/κ)  =  λ·E
```

**Vérification numérique** (`17_exemples_chiffres.py`, exemple 2) :

```
a = [0.5, 0.3, 0.2]   lambda = 2.0   ->  E = +0.040000   lambda*E = +0.080000
kappa =  0.50 -> a = [1.0, 0.6, 0.4],   lambda =  1.00  ->  lambda*E = +0.080000
kappa =  2.00 -> a = [0.25, 0.15, 0.1], lambda =  4.00  ->  lambda*E = +0.080000
kappa = 10.00 -> a = [0.05, 0.03, 0.02],lambda = 20.00  ->  lambda*E = +0.080000
```

**Conclusion : `λ·E` est invariant. Seul le produit `λ·aₖ` est identifiable.** Aucune
méthode d'estimation, aussi rigoureuse soit-elle, ne peut séparer `aₖ` de `λ` **sans
convention imposée**. C'est un fait algébrique, pas une limite du corpus.

## 4.2 La convention, et pourquoi ces trois règles

**Convention retenue :**

| Règle | Énoncé | Ce qu'elle fixe |
|---|---|---|
| **(C1)** | `Σₖ aₖ = 1` avec `aₖ ≥ 0` | les `aₖ` deviennent des **parts d'influence**, comparables entre eux, sur une échelle finie |
| **(C2)** | `\|E\| ≤ 1` | **démontré** par construction (§3.3), pas imposé |
| **(C3)** | `λ` en **points de score bruts** | `λ` devient **l'ajustement maximal atteignable**, lisible dans l'unité du moteur |

**Pourquoi ces trois règles et pas d'autres :**

- **(C1) est analogue à la convention du moteur lui-même.** Les 19 poids IA somment à 1 après
  projection (`projeter()`, `ia_memory_models.dart:1012` ; assertion
  `test/audit/poids_projection_test.dart:217`). Adopter la même convention pour `aₖ` rend les
  deux jeux de poids **conceptuellement comparables** : « 0,25 de forme » et « 0,25 sur les
  œillères » sont alors dans la même unité. **Aucune autre convention n'offre cette
  comparabilité.**
- **(C2) est libre**, puisqu'elle découle de (C1) et de `|fₖ| ≤ 1`.
- **(C3) est indispensable** : sans unité, `λ = 1` ne veut rien dire. Avec (C3), `λ = 1` se lit
  « au plus **un point** de score brut », ce qui est **testable contre l'échelle mesurée**
  (§5).

**Ce que la convention ne fait pas :** elle **ne rend pas `aₖ` et `λ` identifiables
séparément** — elle rend leur **produit** interprétable. Les `aₖ` deviennent des **parts
relatives**, et la valeur absolue de l'effet est **entièrement portée par `λ`**. **C'est
honnête : c'est la seule lecture que les données autorisent.**

## 4.3 La méthode d'estimation, en cinq étapes

**Étape 1 — Fixer le signe, avant toute estimation.**

Pour chaque champ, le signe attendu doit être **déclaré** avant mesure, et l'estimation
ultérieure ne peut que le **confirmer ou l'infirmer**, jamais le choisir. Sinon, sur 15
champs et 40 courses, on trouve nécessairement des signes « significatifs » par hasard
(**15 tests, α = 0,05 ⇒ ~0,75 faux positif attendu**, et bien plus avec des essais multiples).

Signes attendus, à soumettre à validation :

| Champ | Signe attendu | Justification du signe |
|---|---|---|
| déferré des antérieurs | **+** | allègement du poids, tradition du trot |
| œillères (première fois) | **?** | effet bidirectionnel documenté : concentration ou affolement |
| cheval inédit | **?** | incertitude, pas direction |
| changement de driver | **?** | dépend du driver, non du fait |
| avis entraîneur positif | **+** | déclaration explicite d'un professionnel |
| avis entraîneur négatif | **−** | idem |
| supplément | **+** | le propriétaire paie pour partant |
| mouvement de cote | **+** | baisse de cote = argent qui arrive |

**Trois champs sur huit n'ont pas de signe attendu défendable.** Ce n'est pas un détail :
**un coefficient ne peut être estimé que si le signe est postulé**, sinon l'estimation mesure
du bruit avec un signe aléatoire.

**Étape 2 — Mesurer l'apport marginal, champ par champ, jamais tous ensemble.**

Le corpus a démontré que l'estimation conjointe échoue : `joint [1..6]` (1,9149) est **pire**
que `mouvement_log` seul (1,8417) dans l'étude ChatGPT, et 4 coefficients sur 7 changent de
signe entre les plis. **L'estimation conjointe sur 4 journées produit de l'instabilité, pas de
l'information.**

**Étape 3 — Imposer (C1) après estimation, non avant.**

Les `aₖ` bruts estimés sont des effets marginaux, non des parts. On les normalise ensuite :
`aₖ ← |âₖ| / Σ|âₖ|`. **L'ordre relatif est préservé, la somme devient 1.** Les signes restent
dans `fₖ`, pas dans `aₖ` — c'est ce qui permet à `aₖ ≥ 0` d'être une vraie part.

**Étape 4 — Refuser tout `aₖ` non significatif, sans le mettre à zéro.**

Un `aₖ` non significatif est **NON MESURABLE**, pas nul. Il sort du calcul par `qₖ = 0`
**pour le moment**, et **reste dans la spécification** en attente de données. Appliquer la
règle de la consigne : *« ne pas attribuer définitivement un coefficient nul à une information
simplement parce que le corpus actuel ne permet pas de mesurer son influence »*.

**Étape 5 — Validation leave-one-day-out obligatoire, avec le paramètre choisi hors du pli.**

C'est le seul protocole qui mesure la **généralisation** et non l'**ajustement**. Le corpus a
4 journées utiles ⇒ 4 plis. **C'est très peu**, et je le dis au §7.

## 4.4 Ce qui ne doit PAS être fait

| Pratique | Pourquoi elle est exclue |
|---|---|
| Estimation conjointe des 15 `aₖ` sur 40 courses | 15 paramètres pour 40 observations ⇒ surapprentissage garanti |
| Choix du signe après estimation | transforme une exploration en 15 tests multiples non corrigés |
| Mise à zéro d'un `aₖ` non significatif | confond « non mesurable » et « nul », interdit par la consigne |
| Apprentissage en production | **interdit sans décision explicite** (§6 du brief) |
| Calibration de `λ` sur les mêmes courses que `aₖ` | fuite ; les deux doivent être validés sur des plis disjoints |

---

# 5. Méthode de détermination de λ

## 5.1 λ a besoin d'une échelle, sinon il n'a pas de sens

Sous (C3), `λ` est en **points de score brut**. Il faut donc savoir **ce que vaut un point**.
La mesure est faite par `12_calibration_lambda.py` (sortie `SORTIES_calibration_lambda.txt`)
sur **380 paires de rangs adjacents** :

| Mesure | en ln(cote) | **en points de score** |
|---|---:|---:|
| Facteur de conversion (critère Cote) | 1 | **2,24** (`0,08 × 28`) |
| Écart minimum | 0,00000 | 0,0000 |
| **Écart médian** | **0,22314** | **0,4998** |
| Écart moyen | 0,30056 | 0,6733 |
| Paires avec écart < 0,25 pt | — | **31,1 %** |
| Paires avec écart < **0,50 pt** | — | **50,3 %** |
| Paires avec écart < 1,00 pt | — | **76,6 %** |
| Paires avec écart < 2,00 pt | — | **95,8 %** |
| Paires avec écart < 3,00 pt | — | **99,2 %** |

**Lecture, et elle est décisive :** **la moitié des chevaux voisins au classement sont séparés
par moins de 0,50 point de score.** Un `λ` de 0,50 pt suffit donc à inverser **la moitié des
paires adjacentes**. Un `λ` de 1,00 pt vaut **deux fois** l'écart médian.

**Ce que cela implique pour le choix de λ :** « λ = 1 » n'est **pas** un petit ajustement.
C'est un bouleversement de la moitié du classement. **Toute proposition de λ doit être lue
contre cette échelle**, sans quoi elle est incompréhensible. Exemple : `λ = 5 pt` représente
**10 fois l'écart médian entre deux rangs voisins** — d'où les 7,60 rangs changés par course
mesurés §6.3.

## 5.2 Le protocole de détermination

**Protocole retenu** (repris de l'étude ChatGPT, qui est meilleure que la mienne sur ce point) :

| Élément | Choix | Justification |
|---|---|---|
| Objectif | **LogLoss** | exploite la marge, pas seulement le rang ; récompense la justesse probabiliste |
| Validation | **leave-one-day-out** (4 plis) | mesure la généralisation à une journée inconnue, pas l'ajustement |
| Sélection | `λ` choisi sur 3 journées, **évalué sur la 4ᵉ** | empêche la fuite |
| Référence | cote de référence seule | identifie ce que `λ·E` ajoute **au-delà** du marché |
| Significativité | **McNemar exact bilatéral, formule explicite** | voir §5.3 — j'ai corrigé mon propre bug |

**Pourquoi le leave-one-day-out et pas un k-fold aléatoire :** les courses d'une même journée
partagent les conditions (météo, état de piste, hiérarchie des chevaux). Un pli aléatoire
mélange des courses quasi identiques entre apprentissage et test, ce qui **surestime** la
performance. **Séparer par journée est la seule découpe qui teste une vraie généralisation.**

## 5.3 Autocorrection — mes p de McNemar étaient doublés [MESURÉ]

**Je dois corriger une erreur de ma part.** Mon script calculait :

```python
p = min(1.0, 2 * binomtest(min(gagne, perdu), gagne + perdu, 0.5).pvalue)
```

`scipy.stats.binomtest` renvoie **déjà** un p **bilatéral**. Le facteur 2 était appliqué à
tort : **toutes mes valeurs publiées étaient le double des valeurs exactes.**

| Signal | Discordances | p publié | **p exact** |
|---|---|---:|---:|
| A_mouvement (λ = 1,00) | 13 / 7 | 0,5264 | **0,2632** |
| B_oeilleres_cls (λ = 1,00) | 3 / 4 | 1,0000 | **1,0000** |
| C_poids_change (λ = 2,00) | 2 / 1 | 1,0000 | **1,0000** |
| D_inedit (λ = 0,50) | 1 / 0 | 1,0000 | **1,0000** |
| F_combine (λ = 5,00) | 15 / 9 | 0,6149 | **0,3075** |

**Vérification indépendante** par somme binomiale exacte écrite à la main
(`2·Σ_{i ≤ min(b,c)} C(n,i)/2ⁿ`), sans bibliothèque : **identique aux cinq valeurs exactes.**
Script et sortie régénérés.

**Conséquence sur la conclusion : elle ne change pas.** Aucun p corrigé n'atteint 0,05 ; le
plus petit est **0,2632**. **« Aucun signal significatif » est maintenu.** Mais un facteur 2
sur un p changerait une conclusion si p valait 0,04 avant doublement — d'où l'abandon, dans ce
rapport, de toute fonction de bibliothèque dont la convention n'est pas vérifiée.

## 5.4 La règle de décision pour λ

**Règle proposée [HYPOTHÈSE] :** λ n'est retenu que si **les trois** conditions sont réunies
sur les 4 plis :

1. **gain de LogLoss hors échantillon** sur **au moins 3 plis sur 4** ;
2. **λ choisi stable** entre les plis (pas de saut d'un facteur 3) ;
3. **McNemar exact p < 0,05** sur la stabilité du classement, avec un nombre de discordances
   suffisant pour que le test ait une puissance réelle (§7.3).

**Aucun signal ne satisfait les trois.** Voir §6.

---

# 6. Résultats des calculs effectivement réalisables

## 6.1 Résultats par champ, hors échantillon [MESURÉ]

Source : `SORTIES_calibration_lambda.txt`, validation leave-one-day-out.

| Signal | λ par pli | LogLoss hors éch. | référence | gain | Verdict |
|---|---|---:|---:|---:|---|
| **A_mouvement** | [1,0 ; 1,0 ; 1,0 ; 0,75] | **1,7592** | 1,9097 | **−0,1505** | seul gain notable |
| **F_combine** | [5,0 ; 5,0 ; 5,0 ; 5,0] | **1,6717** | 1,9097 | **−0,2380** | meilleur gain, **non significatif** |
| B_oeilleres_cls | [1,5 ; 1,0 ; 1,0 ; 0,75] | 1,8606 | 1,9097 | −0,0491 | faible |
| C_poids_change | [2,0 ; 2,0 ; 2,0 ; 3,0] | 1,8890 | 1,9097 | −0,0207 | faible |
| D_inedit | [0,25 ; 0,5 ; 0,5 ; 0,5] | 1,9089 | 1,9097 | −0,0008 | nul |
| **E_avis** | [0,75 ; 0 ; 0 ; 0] | **1,9167** | 1,9097 | **+0,0070** | **dégrade** |

**Trois lectures :**

1. **`E_avis` dégrade, mais ce n'est pas un verdict sur l'avis de l'entraîneur.** Le signe
   positif vient d'un estimateur calculé sur **35 observations non neutres** (§5.6 du rapport
   de confrontation : 25 positifs + 9 négatifs sur 420 partants). **C'est du bruit, pas un
   effet.** Je ne conclus **pas** que l'avis est nuisible.
2. **`F_combine` gagne le plus (−0,2380) mais n'est pas significatif (p = 0,3075)** et
   **change 7,60 rangs par course sur 10,50 chevaux** (§6.3). Un gain de LogLoss obtenu en
   réordonnant 72 % du peloton n'est pas exploitable : il détruit les auras et rend la fenêtre
   explicative incohérente.
3. **`A_mouvement` est le seul signal dont le λ soit stable** ([1,0 ; 1,0 ; 1,0 ; 0,75]) —
   mais `mouvement_log` est une **actualisation de la cote**, pas une information nouvelle
   (§2.2). Il est déjà dans les 19 critères.

## 6.2 Le compromis amplitude / nombre de signaux [MESURÉ]

Sous (C1), `F_combine` est une moyenne de 5 signaux ⇒ `aₖ = 1/5`, donc **λ_total = 5,00 pt
signifie 1,00 pt par signal**. Comparaison à budget d'amplitude **égal** :

| Configuration | Amplitude par signal | LogLoss |
|---|---:|---:|
| `A_mouvement` seul, λ = 1,00 | 1,00 pt | 1,8547 |
| `F_combine`, λ = 5,00 | 1,00 pt | **1,8229** |

**`F_combine` est meilleur à budget égal** : le gain vient donc du **nombre de signaux**, pas
de l'amplitude. **Mais ce gain n'est pas significatif** (p = 0,3075) et `F_combine` utilise
des signaux **centrés**, ce qui détruit l'attribuabilité (§6.4).

## 6.3 Stabilité du classement par course [MESURÉ]

| Signal | λ | Rangs changés / course | Chevaux / course | Part |
|---|---:|---:|---:|---:|
| A_mouvement | 1,00 | 3,77 | 10,50 | 35,9 % |
| B_oeilleres_cls | 1,00 | — | 10,50 | — |
| C_poids_change | 2,00 | — | 10,50 | — |
| **F_combine** | **5,00** | **7,60** | 10,50 | **72,4 %** |
| A_mouvement | 3,00 | 6,83 | 10,50 | 65,0 % |

**`F_combine` à λ = 5,00 change 7,60 rangs sur 10,50 chevaux — 72 % du peloton.** Le
classement devient méconnaissable. **Un ajustement qui réordonne 72 % des chevaux ne peut pas
être présenté comme un « apport d'information » : c'est un autre classement.**

## 6.4 Mesurabilité des auras selon λ [MESURÉ]

Script `13_aura_mesurabilite.py`, sortie `SORTIES_aura_mesurabilite.txt`, sur `F_combine` :

| λ | chevaux déplacés ≥ 0,5 pt | rangs changés / course | **auras / course** |
|---:|---:|---:|---:|
| 0,50 | 0,0 % | 2,65 | **0,00** |
| 1,00 | 0,0 % | 3,77 | **0,00** |
| 1,50 | 3,3 % | 5,00 | 0,07 |
| 2,00 | 6,7 % | 5,65 | 0,20 |
| 3,00 | 28,8 % | 6,83 | 0,33 |
| 5,00 | **58,1 %** | 7,60 | 0,82 |

**Résultat décisif : à λ ≤ 1,00, aucune aura n'est mesurable (0,00 par course).** Le seuil
d'aura est `θ = 0,5 pt` et le déplacement médian est précisément **0,4998 pt** : par
construction, la moitié des chevaux ne peut pas franchir le seuil.

**Corollaire :** `λ` est **borné par le bas** par la nécessité de rendre les auras observables
(λ ≥ 2,00 pour 0,20 aura par course), et **borné par le haut** par la nécessité de garder un
classement stable (λ ≤ 2,00 pour moins de 6 rangs changés). **La fenêtre compatible est
étroite — et aucun signal ne s'y trouve : `A_mouvement` veut λ = 1,00, `F_combine` veut
λ = 5,00.**

## 6.5 Le centrage : neutre sur le classement, problématique pour l'attribution

> **⚠️ CORRECTION DU 2026-12-03 — MON AFFIRMATION PRÉCÉDENTE ÉTAIT TROP FORTE.**
>
> J'écrivais : « la formule finale doit opérer sur des marqueurs bruts, jamais sur des
> signaux centrés », et je parlais d'un « défaut du centrage ». **C'est inexact.**
> Vérification par `19_centrage_lineaire_est_neutre.py` (sortie `SORTIES_centrage_lineaire.txt`) :
>
> | Test | Résultat | Conclusion |
> |---|---|---|
> | Décalage constant sur le score final | rangs changés : **0** puis **0** | **l'ordre est TOUJOURS préservé** |
> | Centrage des 4 signaux binaires (linéaires) | **102** puis **102**, écart **0** | **centrage linéaire = EXACTEMENT neutre** |
> | `tanh(mr/sd)` non centré | **399/420 = 95,0 %** non nuls | le signal continu est déjà non nul partout |
> | `tanh((mr−m)/sd)` centré | **420/420 = 100,0 %** non nuls | +5 points seulement |
>
> **La proposition du §5 du brief est donc vérifiée :** soustraire une constante identique à
> tous les chevaux **ne modifie pas leur classement**. Ce qui diffère, c'est la
> **représentation** et l'**affichage**, jamais l'ordre.

**Ce que le centrage change réellement**, mesuré (`SORTIES_centrage_classement.txt`,
`SORTIES_centrage_lineaire.txt`) :

| Grandeur | Signaux bruts | Signaux centrés |
|---|---:|---:|
| Chevaux à ajustement non nul (4 marqueurs binaires) | **66 / 420** | **333 / 420** |
| Chevaux à ajustement non nul (`F_combine`, 5 signaux) | 9,97 / course | 10,50 / course |
| Rangs changés / course (5 signaux, λ = 2,0) | 5,50 | 5,65 |

**Trois lectures, et elles sont distinctes :**

1. **Sur le classement : neutre pour les signaux linéaires** (102 = 102). Le faible écart
   observé sur `F_combine` (5,50 vs 5,65) **ne vient pas du centrage** mais de la
   **non-linéarité de `tanh`** : centrer *avant* `tanh` n'est pas un décalage constant du
   résultat, puisque `tanh((x−c)/s) ≠ tanh(x/s) − k`. **C'est `tanh`, pas le centrage, qui
   produit cet écart.**
2. **Sur l'attribution : déterminant.** Le centrage rend non nul l'ajustement de
   **333 chevaux sur 420** au lieu de **66**. Un cheval sans aucune information reçoit alors
   un ajustement non nul, donc une aura potentielle.
3. **Sur le signal continu : secondaire.** `tanh(mr/sd)` est déjà non nul sur **95,0 %** des
   chevaux sans centrage. **Le centrage n'y est presque pour rien** — c'est le **signal continu
   lui-même** qui rend l'attribution difficile.

**Correction de méthode qui en découle, et elle remplace ma proscription :**

> **La règle d'attribution des auras ne doit pas reposer sur « ajustement ≠ 0 » mais sur un
> SEUIL d'amplitude : `|Δᵢ| ≥ θ` avec θ = 0,5 pt.**
> **Le centrage reste autorisé comme outil d'étude statistique** (il ne fausse aucun
> classement) ; il est seulement **inadapté à l'attribution individuelle**, où il faut des
> marqueurs bruts ou un seuil explicite.

**Distinction à conserver**, conformément au §5 du brief :

| Objet | Transformation autorisée |
|---|---|
| **Études statistiques** (régression, corrélation, LogLoss) | **centrage et standardisation autorisés** |
| **Ajustements bruts propres à chaque cheval** | **valeurs brutes**, non centrées |
| **Normalisation collective des scores** | mécanisme existant, **intouché** |
| **Attribution des auras et commentaires** | **seuil d'amplitude**, jamais « ≠ 0 » |

## 6.6 Prévalence réelle des marqueurs bruts [MESURÉ]

Sur 40 courses / 420 partants — ce que l'ajustement toucherait réellement :

| Marqueur | Actifs | Prévalence | Courses avec ≥ 1 actif | Max / course |
|---|---:|---:|---:|---:|
| `deferre_ant` | 87 | 20,71 % | 11/40 | 10 |
| `deferre_prot` | 42 | 10,00 % | 12/40 | 7 |
| `oeilleres_aus` | 32 | 7,62 % | 17/40 | 3 |
| `avis_pos` | 25 | 5,95 % | 12/40 | 4 |
| `inedit` | 17 | 4,05 % | 7/40 | 7 |
| `oeilleres_cls` | 14 | 3,33 % | 11/40 | 2 |
| `driver_change` | 9 | 2,14 % | 8/40 | 2 |
| `avis_neg` | 9 | 2,14 % | 5/40 | 4 |
| `poids_change` | 5 | 1,19 % | 4/40 | 2 |

**Lecture :** hors déferrage, **chaque marqueur est actif sur moins de 8 % des partants.** Un
ajustement non nul sur 48,8 % des chevaux (union) reste **élevé**, mais il est **attribuable** :
on sait **quel** marqueur a touché **quel** cheval — ce qu'un signal centré, rendant tous les
chevaux non nuls, ne permet plus.

---

# 7. Justifications mathématiques

## 7.1 Pourquoi `S = C + λ·E` et non `(1+λ)·C − λ·C₀`

**Rappel de ma proposition, invalidée — et je la retire définitivement.**

J'avais proposé `C(t) + λ·[C(t) − C(t₀)]`, qui se développe en `(1+λ)·C(t) − λ·C(t₀)`.
Deux défauts :

1. **Double comptage :** `C(t) − C(t₀)` est **déjà** l'évolution contenue dans `C(t)`.
   L'ajouter une seconde fois avec un poids λ revient à compter deux fois le même mouvement.
2. **Non-conservation d'un cas de contrôle :** pour `C₀ = 70`, `C(t) = 80`, `λ = 0,25`, la
   formule donne `80 + 0,25·10 = 82,5` au lieu de `80`. Elle **ajoute 2,5 points sans
   justification** à un cheval dont rien n'a changé hors son évolution déjà comptée.

**La formulation validée est `S = C(t) + λ·E(t)` :** `E` est un terme **extérieur** à `C`,
jamais une fonction de `C`. C'est ce qui garantit qu'`E = 0` **n'ajoute rien**. **Je concède
que ma formule était algébriquement fausse, et le correctif de l'utilisateur est le bon.**

## 7.2 Pourquoi `β = 1` est le bon choix, et ce que cela implique

`β` multipliait `[C(t) − C(t₀)]`. Or ce crochet **est déjà** la différence des scores bruts.
`β = 1` signifie : « on prend l'évolution telle quelle, sans l'amplifier ni l'atténuer ».

**Trois conséquences [DÉRIVÉ] :**

1. **`S(t) = C(t)` quand `E = 0`.** Le pronostic PMU **coïncide exactement** avec l'analyse IA
   de contrôle actualisée. **Ce n'est pas une garantie de non-dégradation par rapport au
   pronostic initial** — la réserve du §2 du brief, que j'intègre et que je ne contourne pas.
2. **Aucun paramètre cache une amplification.** Avec `β` libre, on aurait deux leviers (`β`,
   `λ`) pour un seul degré de liberté réel. `β = 1` élimine cette redondance.
3. **`λ` est le seul paramètre à estimer.** Un paramètre, sur 40 courses : c'est déjà beaucoup,
   mais c'est **le minimum possible** pour que la formule ait un sens.

## 7.3 Pourquoi les scores bruts, et pas les scores affichés

**Preuve algébrique [DÉRIVÉ]**, développée au §5.5 du rapport de confrontation :
pour un écart brut `δ` constant entre deux chevaux, l'écart affiché est `δ·φ` avec

```
φ = ρ·100/range + (1 − ρ)
```

`φ` dépend de `range = max − min` **de la course**, donc **du champ et de l'instant**. Valeurs
calculées :

| `range` | ρ = 0,40 | ρ = 0,60 | ρ = 0,75 |
|---:|---:|---:|---:|
| 40 | 1,6000 | 1,9000 | **2,1250** |
| 80 | **1,1000** | 1,1500 | 1,1875 |
| 100 | 1,0000 | 1,0000 | 1,0000 |

**Trois conséquences :**

1. **`φ` n'est pas une constante du modèle.** Un même `δ` en points bruts produit des
   déplacements **différents selon la course et selon l'instant**.
2. **`φ = 1` seulement si `range = 100`.** Pour `range < 100`, la normalisation **amplifie** ;
   pour `range > 100`, elle **atténue**. Les deux cas existent.
3. **Toute spécification en points affichés est instable par nature.** Donc : **travail en
   points bruts, projection en points affichés pour l'affichage seulement.**

**Correction demandée, intégrée :** les facteurs `φ` présentés **supposent des bornes
constantes**. Si `min` et `max` évoluent entre `t₀` et `t`, **ces facteurs doivent être
recalculés**, et les valeurs du tableau ne s'appliquent plus. La dérivée n'est exacte que tant
que l'identité des extrêmes ne change pas.

## 7.4 Pourquoi la borne `|E| ≤ 1` n'est pas arbitraire

Démonstration au §3.3 : `|E| ≤ 1` est une **conséquence** de `|fₖ| ≤ 1` et de la
renormalisation. **Aucune constante n'est choisie.**

**Comparaison avec un bornage arbitraire :** appliquer `tanh` à la somme aurait borné `E` aussi,
mais en **déformant** les valeurs intermédiaires (tanh(0,5) = 0,462, soit une atténuation de
8 % dès les petites valeurs) et en **saturant** les grandes. La renormalisation **préserve
l'ordre et les proportions** à l'intérieur de la borne. **C'est la différence entre borner et
écraser.**

## 7.5 Pourquoi `Σaₖ = 1` est nécessaire, et pas seulement commode

Sans (C1), `E` n'est pas borné : si `Σaₖ = 5`, alors `|E| ≤ 5` et `λ` devrait être divisé par
5 pour un résultat identique — c'est exactement le problème d'identifiabilité du §4.1.
**La convention (C1) est ce qui donne un sens à « λ = 2 points »** : sans elle, λ = 2 pourrait
signifier 2 points ou 10 selon l'échelle des `aₖ`.

## 7.6 Le biais de sélection du corpus, et pourquoi il interdit une conclusion forte

**Mesure [MESURÉ] :** 4 journées utiles (5ᵉ inexploitable : `R2C9` sans arrivée), 6
disciplines, 13 hippodromes, **40 courses évaluables**. Un TOP-1 se déplace de **2,50 points
par course** (1/40).

**Conséquence arithmétique :** toute différence de TOP-1 inférieure à **3 courses (7,5 points)**
est indistinguable du bruit. Les écarts observés (+2,50 pt, −2,50 pt) valent **exactement une
course**. **Aucun de ces chiffres n'est interprétable en TOP-1.**

---

# 8. Limites statistiques

## 8.1 Les limites du corpus, chiffrées

| Limite | Mesure | Effet sur les conclusions |
|---|---|---|
| Courses évaluables | **40** (44 brutes, 4 exclues) | 1 course = 2,50 pt de TOP-1 |
| Journées utiles | **4** | leave-one-day-out à 4 plis : IC très larges |
| Partants par course | **10,50** en moyenne | 420 partants au total |
| Champs constants | **2** (`supplement`, `engagement`) | variance nulle, **aucune estimation possible** |
| Champs post-course | **3** (`incident`, `commentaire`, `combinaisonPmu`) | **exclus** : fuite temporelle prouvée |
| Champs concentrés sur 1 journée | **2** (`placeCorde`, `corde`) | effet confondu avec l'effet journée |
| Avis entraîneur non neutres | **35 / 420 = 8,3 %** sur 4 journées | estimateur sur 35 points : **aucune puissance** |

## 8.2 Le problème de puissance, calculé

**Nombre de paires discordantes nécessaires** pour un McNemar à 80 % de puissance, α = 0,05
bilatéral (`n ≈ (z_{α/2} + z_β)² / (4(π − 0,5)²)`) :

| Taux d'amélioration parmi les discordants | Paires nécessaires |
|---:|---:|
| π = 0,65 | **87,2** |
| π = 0,70 | **49,1** |
| π = 0,75 | **31,4** |

**Ce que le corpus fournit réellement :**

| Signal | Discordances observées | Taux par course |
|---|---:|---:|
| A_mouvement | 20 (13/7) | 0,500 |
| F_combine | **24** (15/9) | **0,600** |
| B_oeilleres_cls | 7 (3/4) | 0,175 |
| C_poids_change | 3 (2/1) | 0,075 |
| D_inedit | 1 (1/0) | 0,025 |

**Conversion en nombre de courses nécessaires** (au taux de 0,50 discordance/course) :

| Objectif | Paires | Courses | Journées (10 courses) |
|---|---:|---:|---:|
| π = 0,65 | 87,2 | **174** | **17,4** |
| π = 0,70 | 49,1 | **98** | **9,8** |
| π = 0,75 | 31,4 | **63** | **6,3** |

**Le corpus en fournit 40.** Même dans l'hypothèse la plus favorable (π = 0,75, c'est-à-dire
un signal qui améliore 3 fois sur 4 les cas qu'il modifie), il faudrait **63 courses, soit
1,6 fois le corpus actuel**. Dans l'hypothèse réaliste (π = 0,65), il en faudrait **174, soit
4,4 fois**.

**Conclusion [DÉRIVÉ] : le corpus est structurellement insuffisant pour trancher.** Ce n'est
pas une opinion, c'est un calcul de puissance. Aucun traitement statistique ne peut extraire
de ces 40 courses une significativité qui n'y est pas.

## 8.3 Le McNemar exact, quand les discordances sont rares

Avec très peu de paires discordantes, le test exact ne peut **mathématiquement** pas être
significatif. Valeurs calculées exactes :

| b | c | n discordantes | **p exact bilatéral** | Conclusion possible ? |
|---:|---:|---:|---:|---|
| 1 | 0 | 1 | **1,0000** | **impossible** |
| 2 | 1 | 3 | **1,0000** | **impossible** |
| 3 | 4 | 7 | **1,0000** | **impossible** |
| 4 | 1 | 5 | 0,3750 | non |
| 5 | 2 | 7 | 0,4531 | non |
| 6 | 1 | 7 | 0,1250 | non |
| 10 | 3 | 13 | 0,0923 | non |
| **13** | **7** | **20** | **0,2632** | non |
| **15** | **9** | **24** | **0,3075** | non |

**Le minimum atteignable avec 1 seule discordance est p = 1,0000.** Avec 3 discordances,
p = 1,0000 également. **Il faut au moins 6 discordances toutes dans le même sens pour
descendre sous 0,05** (`b = 6, c = 0 → p = 0,0313`).

**Conséquence pour `D_inedit`, `C_poids_change`, `B_oeilleres_cls` : leur non-significativité
est une impossibilité arithmétique, pas un résultat.** Avec 1, 3 et 7 discordances, le test
**ne peut pas** produire p < 0,05. **Je ne peux donc rien conclure sur ces champs — ni en
positif, ni en négatif.**

## 8.4 Les tests multiples

**15 champs × plusieurs valeurs de λ × 6 signaux = des centaines de tests** ont été parcourus
dans les deux études. À α = 0,05, on attend **5 % de faux positifs** — soit plusieurs
« découvertes » purement aléatoires.

**Aucune correction n'a été appliquée**, et c'est **délibéré** : avec des p tous ≥ 0,26, une
correction de Bonferroni (seuil 0,05/15 = 0,0033) ne changerait **rien** à la conclusion.
**Mais l'absence de correction interdit de présenter le moindre p isolé comme probant.**

## 8.5 La limite la plus lourde : `E` n'est pas isolé de `C`

**Tous les signaux mesurés sont, en totalité ou en partie, déjà dans `C` :**

| Signal | Déjà dans les 19 critères ? | Critère concerné |
|---|---|---|
| mouvement de cote | **OUI, intégralement** | `mouvCote` (poids 0,06) + critère R |
| cote de référence | **OUI, intégralement** | `cote` (poids 0,08) |
| forme, gains, record, etc. | OUI | 19 critères |
| œillères, déferrage, inédit, driver, avis | **NON** | — |

**Seuls 5 marqueurs sont réellement extérieurs au moteur.** Les deux signaux qui « gagnent »
dans les mesures (`A_mouvement`, `F_combine` qui le contient) sont **majoritairement composés
d'actualisation de la cote**. **Leur gain mesure donc l'actualisation, pas un apport nouveau.**

**Cette limite est structurelle et ne se corrige pas par plus de données** : elle exige de
mesurer l'apport **au-delà** de `C`, ce qui suppose de connaître `C(t)` — donc d'históriser
`ScoreBrutControle(t₀)`, qui **n'existe pas aujourd'hui** (`participations` sans writer,
`pronostics` sans colonne de type).

---

# 9. Coefficients non démontrés — et pourquoi ce n'est pas « nuls »

## 9.1 Le tableau de vérité

| Champ | Démontré | Calculable | Hypothèse | **Non évaluable** | Donnée requise |
|---|:---:|:---:|:---:|:---:|---|
| `deferre_ant` | — | ✔ (87 actifs) | signe + | — | corpus multi-journées |
| `deferre_prot` | — | ✔ (42 actifs) | — | ✔ | idem + signe attendu |
| `oeilleres_aus` | — | ✔ (32 actifs) | — | ✔ | N ≥ 200 courses |
| `oeilleres_cls` | — | ✔ (14 actifs) | — | ✔ | N ≥ 250 courses |
| `indicateurInedit` | — | ✔ (17 actifs) | — | ✔ | N ≥ 200 courses |
| `driverChange` | — | ✔ (9 actifs) | — | ✔ | N ≥ 300 courses |
| `avisEntraineur` | — | ✔ (35 non neutres) | — | ✔ | **N ≥ 400 courses** |
| `poidsConditionMonteChange` | — | ✔ (5 actifs) | — | ✔ | N ≥ 400 courses |
| `supplement` | **constante** | ✘ | — | ✔ | corpus avec suppléments |
| `engagement` | **constante** | ✘ | — | ✔ | corpus avec engagements |
| `placeCorde` | **1 journée** | ✘ | — | ✔ | corde sur ≥ 15 journées |
| `corde` (ChatGPT) | **1 journée** | ✘ | — | ✔ | idem |
| `hippodrome` | **référentiels non appariés** | ✘ | — | ✔ | normalisation des libellés |
| `incident` | **post-course** | ✘ | — | **exclu définitivement** | — |
| `commentaireApresCourse` | **post-course** | ✘ | — | **exclu définitivement** | — |
| `combinaisonPmu` | **post-course** | ✘ | — | **exclu définitivement** | — |
| `enjeux` / masses | **absent du code et du corpus** | ✘ | — | ✔ | **nouveau flux de données** |
| DATAHIPPIQUE | **n'est pas une variable** | ✘ | — | ✔ | décision de traitement |

**Aucun champ n'est démontré.** C'est le résultat honnête de cette étude, et il doit être dit
sans détour.

## 9.2 Les trois raisons distinctes pour lesquelles un coefficient n'est pas démontré

Il serait malhonnête de traiter ces trois cas de la même façon :

| Raison | Champs | Traitement |
|---|---|---|
| **A — Variance nulle** (`supplement`, `engagement`) | 2 | le coefficient **existe peut-être**, mais **aucune donnée ne le porte**. Ni nul, ni mesurable. |
| **B — Confondu avec la journée** (`placeCorde`, `corde`) | 2 | la donnée est **structurellement bonne**, mais le **plan d'expérience est confondu**. Un corpus mieux réparti suffirait. |
| **C — Effectif trop faible** (9 champs binaires) | 9 | la donnée est **présente et exploitable**, l'**échantillon** ne suffit pas. Le remède est **plus de courses**, pas une autre méthode. |

**Cette distinction commande la règle provisoire du §10.**

## 9.3 Ce que je refuse explicitement de faire

| Pratique | Pourquoi elle est refusée |
|---|---|
| Écrire `aₖ = 0` pour un champ non mesurable | confond absence de mesure et absence d'effet — **interdit par la consigne** |
| Estimer un `aₖ` sur 9 observations (`driverChange`) | un coefficient sur 9 points mesure le bruit de 9 points |
| Estimer `a_avis` sans trancher si `NEUTRE` est une information | deux lectures ⇒ deux `q` ⇒ deux résultats |
| Retenir `F_combine` parce qu'il « gagne » | son gain est non significatif **et** il réordonne 72 % du peloton **et** il repose sur des signaux centrés non attribuables |
| Présenter `A_mouvement` comme un apport | c'est une **actualisation de la cote**, déjà dans `C` |

---

# 10. Solutions provisoires — règle conservatrice soumise à approbation

## 10.1 Le principe

**La règle conservatrice a une forme unique et se déduit des trois raisons du §9.2 :**

> **Tant qu'aucun `aₖ` n'est démontré, aucun ajustement n'est appliqué.**
> Autrement dit : **λ = 0, donc `Sᵢ(t) = Cᵢ(t)`.**

**Justification, et elle n'est pas un refus de faire :**

1. **La structure est validée, le paramètre ne l'est pas.** `S = C + λ·E` avec `λ = 0` **est**
   la formule validée, appliquée à un paramètre non identifié. Ce n'est pas un abandon.
2. **À λ = 0, `S = C(t)`** : le pronostic PMU **coïncide avec l'analyse IA de contrôle
   actualisée**. C'est **exactement** le comportement décrit au §2 du brief — **et cela ne
   garantit pas l'absence de dégradation par rapport au pronostic initial**, réserve que
   j'intègre sans la contourner.
3. **Tout λ > 0 non démontré est une dégradation possible non mesurée.** Les mesures
   existantes vont d'ailleurs dans ce sens : `E_avis` **dégrade** (+0,0070), et `F_combine`
   réordonne 72 % du peloton sans significativité.
4. **Rien n'est perdu :** le corpus ne contient **aucune preuve d'apport**, mais il ne contient
   **aucune preuve d'absence non plus** (§9). La structure est prête ; il manque la mesure.

## 10.2 Ce que la règle doit permettre dès maintenant, sans ajuster

**Rien dans la règle n'empêche de préparer le terrain.** Quatre travaux sont **indépendants de
la valeur de λ** et peuvent être engagés **sur décision explicite** :

| Travail | Dépend de λ ? | Ce que cela apporte |
|---|---|---|
| **Históriser `ScoreBrutControle(t₀)`** | **NON** | rend `C(t) − C(t₀)` calculable ; **prérequis absolu de toute mesure future** |
| **Collecter `avisEntraineur` en continu** | NON | 35 points aujourd'hui ; il en faut ~400 courses |
| **Collecter `placeCorde` sur toutes les disciplines** | NON | lève la confusion avec la journée du 20/11 |
| **Obtenir un flux d'enjeux** | NON | seule voie pour évaluer les masses d'enjeux |
| **Trancher `NEUTRE` = information ou absence** | NON | conditionne `q` pour l'avis |

**Le premier point est le plus urgent et le plus indépendant :** sans historique de
`ScoreBrutControle(t₀)`, **aucune des mesures de ce rapport ne peut être refaite en
production**. C'est un prérequis technique, pas une décision de modèle.

## 10.3 Les trois options soumises à votre décision

**Option 1 — λ = 0 jusqu'à démonstration (règle conservatrice stricte).**
Aucun ajustement. Le pronostic PMU coïncide avec l'analyse IA actualisée. **Aucun risque de
dégradation imputable à `E`. Aucun apport non plus.** C'est ce que les données justifient
aujourd'hui.

**Option 2 — λ = 0, mais collecte active et mesure en coulisse.**
Comme l'option 1 pour l'affichage, **plus** la mise en place de l'histórisation et de la
collecte. Le jour où les seuils du §11 sont atteints, une mesure est faite et **vous décidez**
sur pièces. **C'est l'option que je recommande** : elle ne prend aucun risque et ne renonce à
rien.

**Option 3 — λ > 0 sur un périmètre restreint et explicitement assumé.**
Par exemple, déferrage seul, avec un `λ` dérivé de la seule mesure stable (`A_mouvement`
λ ≈ 1,00) — **mais `A_mouvement` n'est pas un apport nouveau**, et aucun autre signal n'a de
λ stable. **Cette option n'a aujourd'hui aucun support mesuré**, et je la présente uniquement
pour être complet : **je ne la recommande pas.**

**Je ne choisis pas à votre place.** Les trois options sont techniquement défendables ;
l'option 1 est la seule que les données **imposent** ; l'option 2 est celle qui **prépare**
sans s'engager.

## 10.4 Ce que je m'interdis

| Interdit | Portée |
|---|---|
| Apprentissage automatique des `aₖ` en production | **interdit sans décision explicite** — je ne l'engage pas |
| Fixer `aₖ = 0` pour un champ non mesurable | la spécification garde le champ, avec `q = 0` |
| Modifier les 19 poids, les seuils, la normalisation, le critère R | **protection absolue** |
| Présenter un `λ` mesuré comme « démontré » | aucun `λ` ne l'est |

---

# 11. Formule consolidée complète

## 11.1 La formule

Sous les conventions (C1) `Σaₖ = 1, aₖ ≥ 0` ; (C2) `|E| ≤ 1` ; (C3) `λ` en points de score brut :

```
┌──────────────────────────────────────────────────────────────────────────┐
│                                                                          │
│   Sᵢ(t)  =  Cᵢ(t)  +  λ · Eᵢ(t)                                          │
│                                                                          │
│                  Σₖ aₖ · qₖ,ᵢ(t) · fₖ,ᵢ(t)                               │
│   Eᵢ(t)  =  ─────────────────────────────────      si  Σₖ aₖ·qₖ,ᵢ(t) > 0 │
│                    Σₖ aₖ · qₖ,ᵢ(t)                                       │
│                                                                          │
│   Eᵢ(t)  =  0                                      si  Σₖ aₖ·qₖ,ᵢ(t) = 0 │
│                                                                          │
└──────────────────────────────────────────────────────────────────────────┘
```

**Les grandeurs, une par une :**

| Symbole | Définition | Domaine | Statut actuel |
|---|---|---|---|
| `Cᵢ(t)` | score **brut** du cheval `i` à l'instant `t`, moteur IA inchangé | réel | **existe** (`_calculerScoreBrutEtCriteres`) |
| `Cᵢ(t₀)` | score brut au moment du pronostic initial figé | réel | **n'existe pas** — à históriser |
| `t₀` | instant du pronostic initial, **défini explicitement** | — | **à décider** |
| `aₖ` | part d'influence du champ `k`, `Σaₖ = 1` | `[0, 1]` | **aucun démontré** |
| `qₖ,ᵢ(t)` | disponibilité du champ `k` pour le cheval `i` | `{0, 1}` | **mesurable** (binaire) |
| `fₖ,ᵢ(t)` | influence normalisée du champ `k` sur le cheval `i` | `[−1, 1]` | **à spécifier** champ par champ |
| `λ` | ajustement maximal atteignable | `≥ 0`, en points bruts | **non démontré** |
| `Sᵢ(t)` | score du Pronostic IA + PMU | réel | **dérivé** |

## 11.2 La définition de `fₖ` — ce qui reste à spécifier

`fₖ` est **la seule grandeur encore entièrement à définir**, et c'est là que se concentre le
risque. Proposition de structure, **à soumettre** :

```
fₖ,ᵢ(t)  =  signeₖ  ·  intensitéₖ,ᵢ(t)
```

| Composante | Contenu | Statut |
|---|---|---|
| `signeₖ ∈ {−1, 0, +1}` | direction **postulée avant mesure** | 5 champs sur 8 ont un signe défendable (§4.3) |
| `intensitéₖ,ᵢ(t) ∈ [0, 1]` | force du signal pour ce cheval | **non spécifiée** |

**Trois règles de neutralisation, indispensables :**

1. **Donnée absente** ⇒ `qₖ = 0` ⇒ le terme sort de la somme **au numérateur ET au
   dénominateur** ⇒ **aucun effet, mais aucun biais** (§3.2).
2. **Information contradictoire** ⇒ traitée **dans `f`**, pas dans `a`. Deux avis opposés de
   poids égaux s'annulent (`E = 0`) ; de poids inégaux, ils laissent un résidu **dans le sens
   du plus fort** (`17_exemples_chiffres.py`, exemple 6 : `f = (+1,0 ; −0,4)` ⇒ `E = +0,3000`).
   **C'est un choix de modèle linéaire, non démontré**, et une pénalité quadratique de
   désaccord donnerait un autre résultat. **Je ne tranche pas.**
3. **Variation extrême** ⇒ bornée par `|fₖ| ≤ 1`, **sans `tanh`** : la borne est structurelle
   (§3.3), pas une déformation des valeurs.

## 11.3 Les règles d'attribution individuelle (auras et commentaires)

**Le point le plus fragile, et il est mesuré.**

| Règle | Énoncé | Fondement |
|---|---|---|
| **R1** | l'ajustement est calculé **par cheval**, jamais par différence à la moyenne de la course | §6.5 : le centrage rend 333/420 chevaux non nuls au lieu de 66 |
| **R2** | un marqueur **inactif** ⇒ `f = 0` ⇒ **aucune aura**. Un cheval non concerné **ne bouge pas** | conséquence de R1 |
| **R3** | l'aura se décide sur **`Δaᵢ` (ajustement propre)**, jamais sur `Δrᵢ` (variation de rang) | décision déjà validée (plan fonctionnel §3.1) |
| **R4** | `Δaᵢ ≥ +θ` (θ = 0,5 pt) **ET** rang non amélioré ⇒ **pas d'aura**, mais mention explicite du désaccord dans la fenêtre | décision déjà validée |
| **R5** | le commentaire explique le **marqueur réellement actif**, avec sa valeur avant/après | exige R1 et R2 |

**Ce que R1 garantit, chiffré :** sans centrage, **5,12 chevaux sur 10,50 (48,8 %)** reçoivent un
ajustement — donc un peu moins de la moitié du peloton, **et on sait lequel et pourquoi**. Avec
centrage, **10,50 sur 10,50 (100 %)**, et **on ne sait plus pourquoi**.

**Limite résiduelle, à assumer :** à `λ = 2,00`, seuls **6,7 %** des chevaux dépassent 0,5 pt
(§6.4). **Si λ est trop faible, aucune aura n'est observable** (0,00 par course pour λ ≤ 1,00).
**Une aura qui ne se déclenche jamais n'est pas une fonctionnalité : c'est un réglage cassé.**
Ce point doit être tranché lors de la décision sur λ.

## 11.4 Ce que la formule ne fait pas

| Ce qu'elle ne fait pas | Pourquoi c'est voulu |
|---|---|
| Ne modifie pas `C` | le moteur IA est intouchable |
| Ne modifie pas les 19 poids | protection absolue |
| Ne touche pas la normalisation | travail en brut, projection à l'affichage seulement |
| Ne touche pas au critère R | R reste le différentiel de cote existant |
| Ne contient aucun terme quadratique | choix linéaire **non démontré** — signalé, non imposé |
| N'amplifie rien | `β = 1`, `aₖ` ne sont pas des amplificateurs |
| N'apprend rien en production | interdit sans décision explicite |

---

# 12. Conditions de validation définitive

## 12.1 Ce qui est validé aujourd'hui

- [x] **La structure** `S = C + λ·E`, β = 1, scores bruts.
- [x] **L'identifiabilité** et la convention (C1)(C2)(C3) qui la résout.
- [x] **La renormalisation** qui supprime le biais de données manquantes.
- [x] **La borne** `|E| ≤ 1` par construction (pas de constante arbitraire).
- [x] **L'exclusion définitive** des 3 champs post-course.
- [x] **La distinction** entre centrage (autorisé pour les études, neutre sur le classement)
  et attribution individuelle (seuil d'amplitude obligatoire) — **corrigée le 2026-12-03**.

## 12.2 Ce qui n'est pas validé, et ce qu'il faudrait pour l'être

| Élément | Condition de validation définitive |
|---|---|
| **`aₖ` d'un champ binaire** | **≥ 63 courses** (π = 0,75) à **≥ 174 courses** (π = 0,65) selon l'effet réel, sur **≥ 15 journées** distinctes |
| **`a_avis`** | **≥ 400 courses** : 35 points non neutres sur 420 partants, soit 8,3 % ⇒ il faut ~12 fois plus de partants pour 400 points |
| **`a` du déferrage** | **≥ 63 courses** au taux actuel de 20,7 % d'actifs ⇒ ~2 100 partants déferrés |
| **`placeCorde` / `corde`** | corde renseignée sur **≥ 15 journées** et **toutes disciplines**, sinon l'effet reste confondu |
| **`supplement` / `engagement`** | un corpus où ces champs **varient** — condition préalable à toute estimation |
| **`enjeux`** | **un flux de données qui n'existe pas** — décision d'acquisition à prendre |
| **`λ`** | les 3 conditions du §5.4 réunies sur **≥ 4 plis** avec **≥ 6 discordances unidirectionnelles** |
| **`t₀`** | une **décision explicite** : dernier rafraîchissement complet ? T−10 ? autre ? |
| **`fₖ` (intensité)** | spécification champ par champ, **postulée avant mesure** |
| **`NEUTRE` de l'avis** | **une décision** : information ou absence ? |

## 12.3 Le seuil minimum, en une ligne

> **Aucun `aₖ` ne peut être validé en dessous de 63 courses réparties sur au moins 15 journées
> distinctes, avec au moins 6 discordances unidirectionnelles dans le même sens.**
> **Le corpus actuel en contient 40 sur 4 journées.** Il manque **au minimum un facteur 1,6**,
> et **un facteur 4,4** dans le scénario réaliste.

## 12.4 Ce que je ne ferai pas sans décision explicite

| Action | Statut |
|---|---|
| Intégrer la formule dans `lib/` | **interdit** — aucune intégration |
| Apprendre les `aₖ` en production | **interdit** sans décision explicite |
| Modifier un poids, un seuil, la normalisation, R | **interdit** — protection absolue |
| Migration SQLite | **interdit** |
| Push GitHub | **interdit** — en attente de validation |
| Trancher `t₀` seul | **je ne tranche pas** |

---

# 13. Conclusion

**Ce que cette étude démontre :**
la structure `S = C + λ·E` est **mathématiquement cohérente**, **identifiable sous convention**,
**bornée par construction**, et **sans biais de données manquantes** une fois renormalisée.
Ces quatre propriétés sont **démontrées**, pas supposées.

**Ce que cette étude ne démontre pas :**
**aucun `aₖ`, et pas `λ`.** Le corpus de 40 courses sur 4 journées est **structurellement
insuffisant**, et je l'ai chiffré : il faudrait **de 63 à 174 courses** pour une puissance de
0,80 selon l'effet réel. Ce n'est pas une précaution oratoire, c'est un calcul.

**Ce que cette étude corrige de mes travaux précédents :**

| Correction | Nature |
|---|---|
| Mes p de McNemar étaient **doublés** | erreur de ma part, corrigée, conclusion inchangée |
| J'avais accusé ChatGPT sur le critère D/O | **erreur de ma part**, erratum posé |
| Ma formule `C + λ[C−C₀]` était **fausse** | concédé, correctif de l'utilisateur retenu |
| « Neutre par construction » **surinterprétait** | retiré : garantit l'absence d'ajout de `E`, **pas** la non-dégradation vs le pronostic initial |
| Les facteurs `φ` **supposent des bornes constantes** | intégré : à recalculer si min/max bougent |
| Mes signaux étaient **centrés** ⇒ 100 % des chevaux bougent | mesuré : **le centrage est NEUTRE sur le classement** (102 = 102) ; il n'est problématique que pour **l'attribution**, d'où la règle du **seuil d'amplitude** à la place de ma proscription — **correction du 2026-12-03** |

**Ce que je recommande :** l'**option 2** du §10.3 — **λ = 0** pour l'affichage, **collecte
active** en coulisse, **et mesure soumise à votre décision** quand les seuils du §12.3 sont
atteints. Elle ne prend aucun risque, ne renonce à rien, et prépare le seul travail qui
conditionne tout le reste : **históriser `ScoreBrutControle(t₀)`**.

**Aucun code fonctionnel n'a été modifié. Aucune formule n'a été intégrée. Aucune migration.
Aucun push. `git status --porcelain -- lib/ test/` est vide.**

**Le travail s'arrête ici. J'attends votre validation.**

---

# 14. Reproductibilité — scripts et sorties

Tous dans `docs/etudes/chantier56_confrontation/`. **Aucun script laissé dans `/tmp`.**

| Script | Objet | Sortie |
|---|---|---|
| `01_chatgpt_calculs_ORIGINAL.py` | Script ChatGPT n°1, **non modifié** (md5 `570ab859…`) | `SORTIES_script1.txt` |
| `02_chatgpt_suite_ORIGINAL.py` | Script ChatGPT n°2, **non modifié** (md5 `70e4d11b…`) | `SORTIES_script2.txt` |
| `03_controle_purpython_script1.py` | réimplémentation sans numpy | `SORTIES_script1_controle_purpython.txt` |
| `04_diagnostic_variables.py` | NaN et valeurs distinctes avant imputation | `SORTIES_diagnostic_variables.txt` |
| `05_comparaison_ensembles_communs.py` | S42 / S40 / mon ensemble | `SORTIES_comparaison.txt` |
| `06_test_critere_D.py` | critère O (discret) | `SORTIES_test_D.txt` |
| `07..10_genspark_*.py` | mes mesures d'origine | `SORTIES_genspark_*.txt` |
| **`11_etude_E_et_lambda.py`** | **4 niveaux : dispo, redondance, apport, identifiabilité** | `SORTIES_etude_E_lambda.txt` |
| **`12_calibration_lambda.py`** | **λ, leave-one-day-out, McNemar (corrigé)** | `SORTIES_calibration_lambda.txt` |
| **`13_aura_mesurabilite.py`** | **auras par λ** | `SORTIES_aura_mesurabilite.txt` |
| **`14_repartition_avis_entraineur.py`** | **répartition des 452 valeurs** | `SORTIES_repartition_avis.txt` |
| **`15_prevalence_non_centree.py`** | **effet du centrage** | `SORTIES_prevalence_non_centree.txt` |
| **`16_placecorde_par_course.py`** | **`placeCorde` : complétude et redondance** | `SORTIES_placecorde.txt` |
| **`17_exemples_chiffres.py`** | **les 7 exemples de ce rapport** | `SORTIES_exemples.txt` |

**Environnement :** `numpy 2.1.3`, `scipy 1.14.1` dans `/home/user/archive_chatgpt/venv`.
`17_exemples_chiffres.py` n'a **aucune dépendance** — il tourne avec le Python système.

**Corpus :** `/home/user/archive_chatgpt/corpus.zip` (526 210 octets, 90 entrées),
arborescence `<root>/test/fixtures_corpus/`.

**Reproduction complète :**
```bash
V=/home/user/archive_chatgpt/venv/bin/python
C=/home/user/archive_chatgpt/corpus.zip
cd /home/user/flutter_app/docs/etudes/chantier56_confrontation
$V 11_etude_E_et_lambda.py      "$C" > SORTIES_etude_E_lambda.txt
$V 12_calibration_lambda.py     "$C" > SORTIES_calibration_lambda.txt
$V 13_aura_mesurabilite.py      "$C" > SORTIES_aura_mesurabilite.txt
$V 14_repartition_avis_entraineur.py "$C" > SORTIES_repartition_avis.txt
$V 15_prevalence_non_centree.py "$C" > SORTIES_prevalence_non_centree.txt
$V 16_placecorde_par_course.py  "$C" > SORTIES_placecorde.txt
python3 17_exemples_chiffres.py      > SORTIES_exemples.txt
```
