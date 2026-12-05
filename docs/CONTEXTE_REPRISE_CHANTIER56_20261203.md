# CONTEXTE DE REPRISE — CHANTIER 56 — ARRÊT DU 3 DÉCEMBRE 2026

> **Document de reprise autonome.**
> Il doit permettre de **reprendre le travail dans une conversation neuve
> sans perdre une seule décision**, sans dépendre de la mémoire d'un quelconque
> historique de discussion.
>
> **Il ne remplace pas** `docs/FEUILLE_DE_ROUTE_GENERALE.md` (qui reste le point
> d'entrée général du projet) : il le **complète** pour le chantier 56.
>
> **Jalon de référence :** le commit de sauvegarde du 3 décembre 2026 sur
> `main`. Le SHA exact est reporté au **rapport final de sauvegarde** et dans la
> ligne « Jalon » ci-dessous par la révision suivante — *un fichier ne peut pas
> citer son propre commit à l'intérieur de lui-même* (règle §14.3-3 de la
> feuille de route).
>
> **Convention d'étiquetage — obligatoire dans tout ce document et dans toute
> réponse future :**
>
> | Étiquette | Signification |
> |---|---|
> | `[MESURÉ]` | constaté par exécution, lecture de code ou commande, avec la preuve citée |
> | `[DÉRIVÉ]` | conséquence logique d'un fait mesuré |
> | `[DÉCLARÉ]` | décision de l'utilisateur, non démontrable |
> | `[HYPOTHÈSE]` | supposition explicitement non vérifiée |
> | `[NON MESURABLE]` | aucune mesure possible dans l'état actuel |

---

## §1 — RÈGLES ABSOLUES (non négociables, cumulatives)

Ces règles s'appliquent à **toute** reprise. Elles ne sont jamais abandonnées,
même implicitement, même si une demande ultérieure semble les contredire sans
le dire explicitement.

| # | Règle | Nature |
|---|---|---|
| **RA1** | **Répondre en français.** | `[DÉCLARÉ]` |
| **RA2** | **Aucune assertion non prouvée. Aucun chiffre, hash, nom de fichier ou mesure inventé. Aucune hypothèse présentée comme une preuve.** Chaque affirmation est étiquetée. | `[DÉCLARÉ]` |
| **RA3** | Flutter **3.35.4** / Dart **3.9.2** / Android compileSdk 36 · minSdk 24 · build-tools 35.0.0 / Java 17. **NE JAMAIS METTRE À JOUR.** | `[DÉCLARÉ]` |
| **RA4** | **Une seule branche : `main`.** Aucune branche secondaire. Aucun force-push. Aucune réécriture d'historique. | `[DÉCLARÉ]` |
| **RA5** | **Aucun push GitHub avant validation explicite de l'utilisateur.** | `[DÉCLARÉ]` |
| **RA6** | **Protection absolue de l'IA** — voir §2. Aucune modification sans décision écrite et explicite. | `[DÉCLARÉ]` |
| **RA7** | **Aucun test neutralisé, supprimé ou affaibli** pour obtenir un résultat favorable. | `[DÉCLARÉ]` |
| **RA8** | **Une compilation réussie n'est pas une preuve de comportement.** Toujours distinguer production / test unitaire / test d'intégration / simulation / prototype / compilation / test réel. | `[DÉCLARÉ]` |
| **RA9** | **Ne pas déclarer une protection acquise sur la seule base d'une hypothèse structurelle.** | `[DÉCLARÉ]` |
| **RA10** | **Une seule étape à la fois.** Ne pas rouvrir É0, ni la phase mathématique, ni une décision fonctionnelle déjà validée. | `[DÉCLARÉ]` |
| **RA11** | **Ne rien laisser d'indispensable dans `/tmp` seul.** Tout script et tout résultat reproductible est conservé dans `docs/etudes/`. | `[DÉCLARÉ]` |
| **RA12** | **Ne supprimer aucune étude antérieure. Ne pas refaire l'inventaire.** | `[DÉCLARÉ]` |
| **RA13** | **Ne pas masquer un échec.** Une limite se déclare, elle ne se tait pas. | `[DÉCLARÉ]` |
| **RA14** | **Ne pas fusionner la purge SharedPreferences et la future purge SQLite.** Chaque mécanisme conserve sa responsabilité propre. | `[DÉCLARÉ]` |
| **RA15** | **En cas d'impossibilité temporaire de vérifier l'existence d'un résultat officiel, CONSERVER la donnée.** Aucune suppression fondée sur une simple absence de renseignement du champ `resultat_officiel`. | `[DÉCLARÉ]` |
| **RA16** | **Les chantiers terminés ne se rouvrent pas.** Un chantier à moitié fait ne se déclare pas terminé. | `[DÉCLARÉ]` |

---

## §2 — DOMAINES À PROTECTION ABSOLUE — inventaire nominatif

**Aucun de ces éléments ne peut être modifié, déplacé, renommé ou « amélioré »,
même si une étape ultérieure semble l'exiger.** Une modification exige une
décision écrite, explicite et préalable de l'utilisateur.

### §2.1 — Moteur de pronostic

| Élément | Localisation de référence | État au 3 décembre 2026 |
|---|---|---|
| Les **19 critères** | `lib/services/ia_pronostic_engine.dart` | **non modifié** `[MESURÉ]` — absent du diff |
| Formules de calcul | idem | **non modifiées** |
| Poids initiaux et appris (Σ = 1,26) | `lib/services/ia_memory_models.dart`, `ia_memory_service.dart` | **non modifiés** |
| Seuils IA | idem | **non modifiés** |
| Descente de gradient | idem | **non modifiée** |
| TOP3 learning | idem | **non modifié** |
| ELO | idem | **non modifié** |
| Calibration | idem | **non modifiée** |
| Normalisation (`_normaliserScores`) | `ia_pronostic_engine.dart` | **non modifiée** |
| Critère **R** + sa **fenêtre de 30 minutes** | idem | **non modifié** |
| `cascadeRecommandation` | idem | **non modifiée** |
| Règles PMU | ailleurs | **non modifiées** |
| Calculs de gains | `lib/services/gain_calculator.dart` | **non modifiés** |
| Notifications | `lib/services/alert_service.dart`, `notification_service.dart` | **non modifiées** |
| Historiques d'apprentissage | `ia_memory_service.dart` | **non modifiés** |
| Pronostic initial de fiche (et ses **3 gardes anti-doublon** `:3454`, `:3603`, `:6905`) | idem | **non modifié** |
| `_purgerVieuxPronostics()` | `ia_memory_service.dart:1393`, appel unique `:3147` | **non modifiée** |
| `_maxPronostics = 600` | `ia_memory_service.dart:181` | **inchangé** |
| `_maxPronosticsAge = 90` | `ia_memory_service.dart:183` | **inchangé** |
| Mémoire IA (SharedPreferences, clé `ia_pronostics_v2` à `:126`) | `ia_memory_service.dart` | **non touchée** |
| Sauvegarde / archivage | idem | **non modifiés** |

**Preuve d'intégrité `[MESURÉ]`** : `git status --porcelain` ne liste **aucun** de
ces fichiers ; `git status --short | grep -cE "ia_memory|ia_pronostic"` = **0**.

**Décompte des 19 critères `[MESURÉ]`** : `ScoresCriteres.toJson` sérialise
`f g r c k v d ds j rp hp en el tr dv pr pg mc pd` = **19 clés**.

### §2.2 — Fonctionnalités déjà validées — ne pas réintroduire ni « corriger »

- **A26 / barème parallèle** : supprimé, décision canonique transportée. **Clos.**
- **B5c** et **V10 / T2** : terminés. **NE PAS RÉINTRODUIRE.**
- **B1-T12** (gains officiels tardifs) : terminé.
- **Chantier 41 / A26** : clos techniquement (révision R3 de la feuille de route).
- **Chantier 62** : non rouvert. L'instabilité `W7` reste **consignée comme non élucidée**,
  sans revendication de cause.
- **Chantier 63** : clos le 3 décembre 2026 (`docs/CLOTURE_CHANTIER_63_20261203.md`).

---

## §3 — FORMULE MATHÉMATIQUE COMMUNE — enregistrement définitif

**Source :** `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` §7 (formule
consolidée). **Statut : validée dans sa structure** `[DÉCLARÉ]`.

```
Sᵢ(t) = Bᵢ + [ Cᵢ(t) − Cᵢ(t₀) ] + λ × Eᵢ(t)

avec  Bᵢ = Cᵢ(t₀)

                 Σₖ aₖ · qₖ,ᵢ(t) · fₖ,ᵢ(t)
Eᵢ(t) = ──────────────────────────────────────  si  Σₖ aₖ·qₖ,ᵢ(t) > 0
                     Σₖ aₖ · qₖ,ᵢ(t)

Eᵢ(t) = 0                                       si  Σₖ aₖ·qₖ,ᵢ(t) = 0
```

### §3.1 — Décisions figées

| # | Décision | Statut |
|---|---|---|
| 1 | `β = 1` **définitivement** — l'évolution est prise telle quelle | `[DÉCLARÉ]` |
| 2 | `λ = 0` **provisoirement** — affiché à 0, collecte active en coulisse | `[DÉCLARÉ]` |
| 3 | Calcul sur **scores bruts** (avant `_normaliserScores`) | `[DÉRIVÉ]` — `φ = ρ·100/range + (1−ρ)` dépend du champ |
| 4 | **Paramètres de référence figés à `t₀`** | `[DÉCLARÉ]` |
| 5 | **Absence d'amplification supplémentaire** — aucune constante arbitraire | `[DÉRIVÉ]` |
| 6 | **Séparation absolue entre actualisation IA et apport externe** | `[DÉRIVÉ]` — `E` ne doit pas être fonction de `C`, sinon double comptage |
| 7 | **18 coefficients externes** : **NON DÉMONTRÉS**, et **NON déclarés définitivement nuls** | `[DÉCLARÉ]` — les champs **restent dans la spécification** avec `q = 0` |
| 8 | **Aucune activation automatique** | `[DÉCLARÉ]` |
| 9 | **Aucun apprentissage automatique supplémentaire** | `[DÉCLARÉ]` |
| 10 | `Σₖ aₖ = 1`, `aₖ ≥ 0` (C1) | `[DÉRIVÉ]` — résout l'identifiabilité `(aₖ → aₖ/κ, λ → λκ)` |
| 11 | `|E| ≤ 1` par construction (C2) | `[DÉRIVÉ]` — conséquence de `|fₖ| ≤ 1` et de la renormalisation |
| 12 | `λ` exprimé en **points de score brut** (C3) | `[NÉCESSAIRE]` — sans unité, `λ = 1` n'a pas de sens |
| 13 | Seul le produit **`λ·aₖ`** est identifiable | `[DÉRIVÉ]` |

### §3.2 — Les quatre états de `q` (distinction essentielle, conservée)

| Situation | `q` | `f` | Effet |
|---|---|---|---|
| Information disponible et orientée | 1 | ± intensité | ajuste, **entre au dénominateur** |
| Information disponible et **neutre** (`avis = NEUTRE`) | **1** | **0** | n'ajuste pas, **mais compte au dénominateur** |
| Information **absente** (`avis = None`) | **0** | — | n'ajuste pas, ne compte pas |
| Information **non mesurable** (coefficient indéterminé) | **0** | — | idem, **et le champ reste dans la spécification** |

**La différence entre les deux dernières lignes est documentaire, pas numérique,
et elle est essentielle** : un champ à `q = 0` parce qu'absent peut redevenir
`q = 1` demain ; un champ à `q = 0` parce que **non mesurable** ne redeviendra
`q = 1` qu'après validation de son `aₖ`. **Les deux doivent être distingués dans
les données enregistrées** `[DÉCLARÉ]`.

### §3.3 — Mesures d'échelle acquises

| # | Mesure | Valeur | Statut |
|---|---|---|---|
| 1 | Écart médian entre rangs adjacents | **0,4998 point** (380 paires) | `[MESURÉ]` |
| 2 | Conversion `ln(cote)` → points | `0,08 × 28 = 2,24` (`_scoreCote`) | `[MESURÉ]` |
| 3 | Centrage linéaire neutre sur le classement | 102 = 102 | `[MESURÉ]` |
| 4 | Seuil d'attribution des auras | `|Δᵢ| ≥ θ`, θ = 0,5 pt | `[MESURÉ]` — 95 % non nuls sans centrage, d'où le seuil |
| 5 | Transformation DATAHIPPIQUE | `X = 1 − 2(r−1)/(n−1)`, `X ∈ [−1,+1]` | `[DÉRIVÉ]` — vérifié n = 2…20 |
| 6 | Exclusion des 3 champs post-course | `incident`, `commentaireApresCourse`, `combinaisonPmu` | `[MESURÉ]` — 91 porteurs, 0 arrivée |

### §3.4 — Coefficients RESTANT à déterminer — AUCUN n'est déterminé

**`λ` n'est pas déterminé. Aucun `aₖ` n'est déterminé.**
Ils sont **NON MESURABLES**, jamais « nuls ».

| # | À déterminer | Taux observé | Donnée requise |
|---|---|---|---|
| 1 | `λ` | — | ≥ 63 courses, ≥ 15 journées |
| 2 | `a` déferrage antérieurs | 87/420 = 20,7 % | ≥ 63 courses |
| 3 | `a` déferrage protégés | 42 actifs = 10,0 % | ≥ 63 courses |
| 4 | `a` œillères australiennes | 32 = 7,6 % | ≥ 200 courses |
| 5 | `a` œillères classiques | 14 = 3,3 % | ≥ 250 courses |
| 6 | `a` cheval inédit | 17 = 4,1 % | ≥ 200 courses |
| 7 | `a` changement de driver | 9 = 2,1 % | ≥ 300 courses |
| 8 | `a` avis entraîneur | 35/452 = 7,7 % | **≥ 400 courses** |
| 9 | `a` changement de poids | 5 = 1,2 % | ≥ 400 courses |
| 10 | `a` supplément | **CONSTANTE** dans le corpus | corpus où il varie |
| 11 | `a` engagement | **CONSTANTE** dans le corpus | corpus où il varie |
| 12 | `a` `placeCorde` | **1 seule journée** (12/44 courses) | corde sur ≥ 15 journées |
| 13 | `a` DATAHIPPIQUE | **aucune donnée lisible** | chemin de lecture + collecte |
| 14 | `a` enjeux / masses | **absent du code ET du corpus** | nouveau flux |
| 15 | `a` combinaisons PMU | **partiellement post-course** | à instruire |
| 16 | `f` intensité de chaque champ | **non spécifiée** | décision de spécification |
| 17 | `θ` seuil d'aura | 0,5 pt **hérité du moteur**, non réévalué | décision |
| 18 | `t₀` formellement | décidé fonctionnellement, **pas enregistré** | développement futur |

**Compter 18 lignes ici et « 18 coefficients externes » au §3.1-7 est cohérent :**
la ligne 1 est `λ`, les lignes 2 à 15 sont quatorze `aₖ` de champs externes,
les lignes 16 à 18 sont des grandeurs de spécification (`f`, `θ`, `t₀`) et non
des coefficients. `[DÉRIVÉ]`

### §3.5 — Trois mesures séparables — identité algébrique

**M3 = M1 + M2** `[DÉRIVÉ]`

| Mesure | Objet |
|---|---|
| **M1** | performance de l'**actualisation IA** seule |
| **M2** | performance de l'**apport externe** seul |
| **M3** | performance **globale** |

Les **quatre pronostics conservés par course** permettent cette séparation.

### §3.6 — Décisions issues de la confrontation ChatGPT / Genspark

Toutes conservées, aucune perdue :
- Script 1 de ChatGPT reproduit **au caractère près** (`usable 42 excluded
  Counter({'missing/invalid odds': 1, 'winner not unique': 1}) runners 428`).
- Script 2 reproduit à l'identique (7 coefficients, 3 modèles combinés ;
  `mouvement_log full [0.757]`, `corde full [-0.251]`).
- Les 4 validations par journée tenues à l'écart donnent **1.00** les quatre fois.
- **Ce que la reproduction ne prouve pas** `[MESURÉ]` : reproduire un calcul
  prouve que la **chaîne d'exécution** est reproductible, **pas que les entrées
  sont valides**. Trois entrées sont dégénérées : `corde` (71,0 % de NaN,
  30/42 courses sans aucune valeur), `hippodrome_historique` (79,4 % de NaN,
  20/42 courses sans correspondance), `forme_historique` (convention « non
  placé = 0 »).
- **Option 2 retenue** : `λ = 0` affiché, collecte active et mesure en coulisse.

---

## §4 — DÉCISIONS TECHNIQUES VALIDÉES

| # | Décision | Statut |
|---|---|---|
| T1 | **Persistance dédiée au chantier 56** (tables `c56_*`), sans toucher `ia_poids_v3` | `[DÉCLARÉ]` |
| T2 | **Huit tables SQLite** envisagées (voir §4.1) | `[DÉCLARÉ]` |
| T3 | **Migration additive groupée v4 → v5**, prévue **uniquement en É4**, idempotente (motif existant vérification préalable avant création) | `[DÉCLARÉ]` |
| T4 | **Méthode sœur** réutilisant les calculs existants — **aucune duplication des 19 critères** | `[DÉCLARÉ]` |
| T5 | **Isolation de `_dernierDiagnosticDiscipline`** (S5) — à appliquer en **É2**, pas en É1 | `[DÉCLARÉ]` |
| T6 | **Conservation des paramètres et états adaptatifs à `t₀`** | `[DÉCLARÉ]` |
| T7 | **Conservation du chemin existant** de collecte et de lecture DATAHIPPIQUE | `[DÉCLARÉ]` |
| T8 | **Absence de seuil supplémentaire θ pour les auras** — le 0,5 pt du moteur est conservé | `[DÉCLARÉ]` |
| T9 | **Règles d'attribution individuelle des auras** | `[DÉCLARÉ]` |
| T10 | **Condition temporelle exacte T−10** | `[DÉCLARÉ]` |
| T11 | **Identité algébrique M3 = M1 + M2** | `[DÉRIVÉ]` |
| T12 | **Intégration dans toute l'application** — 13 fichiers, `grep -rc "partantsParRangIA" lib/` = **87 occurrences** `[MESURÉ]`. La liste des emplacements est un **plancher, jamais un plafond**. | `[DÉCLARÉ]` |
| T13 | **Source unique de référence** | `[DÉCLARÉ]` |
| T14 | **Séparation absolue du pronostic initial et du pronostic IA + PMU** | `[DÉCLARÉ]` |

### §4.1 — Les huit tables `c56_*` envisagées

1. `c56_contenu_parametres` — `empreinte_contenu` **unique, partageable entre courses**
2. `c56_pronostic_initial` — `empreinte` **unique**
3. `c56_parametre_fige`
4. `c56_score_brut`
5. `c56_score_normalise`
6. `c56_actualisation`
7. `c56_reference_externe` — `empreinte_origine` en **trace**, **pas** en clé étrangère
8. `c56_verrou`

**Corrections de la version 2, toutes conservées `[DÉCLARÉ]` :**
- **S1** — `UNIQUE` déplacé de `c56_parametre_fige` vers `c56_contenu_parametres`
  (deux courses aux paramètres identiques auraient été bloquées).
- **S2** — **FK vers `pronostics` supprimée** ; `empreinte_origine` devient une
  **trace**. Une FK vers une table purgable soit casse, soit **bloque la purge**
  (`ON DELETE RESTRICT`). **C'est une décision de conception majeure : elle
  sépare la persistance 56 de la table purgable.**
- **S3** — `etat_ordre_arrivee TEXT` → `arrivee_groupes` + `arrivee_definitive` +
  `statut_course` (cinq états distincts étaient confondus en une colonne).
- Ajout de `cle_identite` — rapprochement indépendant de la graphie de l'hippodrome.
- Ajout de `numeros_analyses` / `numeros_actualises` (Q5) — identité réelle des chevaux.
- Ajout de `discipline_normalisee` — `poidsEffectifsPourDiscipline` normalise, la discipline brute ne suffit pas.

**Aucune table `c56_*` n'existe dans le code au 3 décembre 2026** `[MESURÉ]` —
vérifié par le test n°4 de la suite É1.

---

## §5 — ORDRE DES ÉTAPES (figé, ne pas modifier sans autorisation)

```
É0 → É1 → É4 → É2 → É3 → É5 → É6 → É7 → É8 → É9 → É10 → É11 → É12
```

**Remarque capitale :** l'ordre est **V-A**, c'est-à-dire que **É4 précède É2**
(migration avant capture des paramètres de référence). Ce n'est pas une
coquille : c'est l'ordre validé, motivé par la dépendance des tables avant
toute écriture.

| Étape | Objet | État au 3 décembre 2026 |
|---|---|---|
| **É0** | Périmètre, décisions ouvertes, arrêt de principe | **TERMINÉ ET VALIDÉ** `[DÉCLARÉ]` |
| **É1** | Raccorder `resultat_officiel` | **É1-A terminé · É1-B socle réalisé et testé · É1-C conception seule** |
| **É4** | Migration additive groupée v4 → v5 | **NON COMMENCÉE** |
| **É2** | `t₀` : capture des paramètres de référence | **NON COMMENCÉE** |
| **É3** | Lecture externe étendue : T−10 et partiels | **NON COMMENCÉE** |
| **É5** | Moteur de contrôle à paramètres figés | **NON COMMENCÉE** |
| **É6** | Les trois mesures | **NON COMMENCÉE** |
| **É7** | Historisation, archivage, purge | **NON COMMENCÉE** |
| **É8** | Affichage des deux lignes, comportement réel des auras | **NON COMMENCÉE** |
| **É9** | Intégration transverse : les 13 fichiers | **NON COMMENCÉE** |
| **É10** | *(à préciser au plan)* | **NON COMMENCÉE** |
| **É11** | *(à préciser au plan)* | **NON COMMENCÉE** |
| **É12** | *(à préciser au plan)* | **NON COMMENCÉE** |

---

## §6 — POLITIQUE DE CONSERVATION ET DE PURGE — décision définitive

| Situation | Décision | Statut |
|---|---|---|
| Pronostic **avec** résultat officiel | **conservation sans limite de durée** | `[DÉCLARÉ]` |
| Pronostic **sans** résultat officiel | **suppression automatique après 90 jours**, sous réserve des vérifications nécessaires | `[DÉCLARÉ]` |
| Plafond de **600** pronostics en mémoire active | **inchangé** | `[DÉCLARÉ]` |
| Application de cette politique aux différents supports de stockage | **oui** | `[DÉCLARÉ]` |
| Distinction mémoire active / archives / données intermédiaires | **à maintenir** | `[DÉCLARÉ]` |

### §6.1 — Constats techniques — à ne jamais confondre

| # | Constat | Statut |
|---|---|---|
| **M1** | `_purgerVieuxPronostics()` **existe** et fonctionne sur la **mémoire IA SharedPreferences**. Protégé. **Ne doit pas être modifié.** | `[MESURÉ]` — `ia_memory_service.dart:1393`, appel unique `:3147`, `if (p.resultatsReels) return false;` |
| **M2** | **Aucun exécuteur de purge SQLite n'existe.** | `[MESURÉ]` — aucun `DELETE FROM` ; `kTablesAPurgeExplicite = ['pronostics']` (`schema_sqlite.dart:450`) **sans consommateur hors tests** ; `RegistrePolitiques` (`politiques_conservation.dart:100`) **purement déclaratif, sans exécuteur** |
| **M3** | É1-C ne contient **qu'une conception**. | `[MESURÉ]` — `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md`, aucun code |
| **M4** | **Aucune suppression SQLite automatique n'est active.** | `[MESURÉ]` |
| **M5** | **Aucun nouvel exécuteur ne doit être activé sans validation utilisateur.** | `[DÉCLARÉ]` |

**Interdiction de fusion** : M1 et M2 sont deux mécanismes **distincts**, à
responsabilité propre. **Ils ne doivent jamais être fusionnés** `[DÉCLARÉ]`.

**Politiques déclarées dans le registre `[MESURÉ]` :**
- `pronostics_actifs` (`:166`) → purge 90 jours
- `pronostics_archives` (`:177`) → `conservationPermanente: true`

---

## §7 — ÉTAT EXACT DU CHANTIER 56 — NE PAS ARRONDIR

### §7.1 — Ce qui est terminé

| Jalon | État |
|---|---|
| Phase de recherche mathématique du chantier 56 | **TERMINÉE** |
| Confrontation des études ChatGPT et Genspark | **TERMINÉE** |
| Formule mathématique commune | **VALIDÉE DANS SA STRUCTURE** |
| Option 2 (`λ = 0` affiché, collecte active) | **RETENUE** |
| Plan technique de réalisation | **VALIDÉ** |
| **É0** | **TERMINÉ ET VALIDÉ** |
| **É1-A** | **TERMINÉ** |
| **É1-C** | **IMPLÉMENTÉ, TESTÉ (67 tests), NON ACTIVÉ** — voir §7.5 |

### §7.2 — Ce qui est partiel — et ne doit PAS être présenté comme terminé

| Jalon | État exact |
|---|---|
| **É1-B** | **Socle de raccordement réalisé et testé, mais NON RACCORDÉ à un déclencheur de production.** Disponible, pas actif. |
| **É1-C** | **Implémenté et testé le 4 décembre 2026** (service `PurgePronosticsSqlite`, 67 tests). **Désactivé en production** : `kPurgeE1CActivatee = false`. Aucune suppression réelle n'a jamais eu lieu. |
| **É1 (dans son ensemble)** | **NON TERMINÉE** — la purge n'est pas activée. |

### §7.5 — É1-C au 4 décembre 2026 : ce qui est fait, ce qui ne l'est pas

**Fait `[MESURÉ]` :**

| Élément | Preuve |
|---|---|
| Service de purge `PurgePronosticsSqlite` | `lib/data/connaissances/_services/purge_pronostics_sqlite.dart` |
| Collecte des 4 sources sans court-circuit | Temps 1 de l'algorithme, règles R0–R10 en Temps 2 |
| **Préparation explicite de S2 et L0** avant toute conclusion | `if (!_s2.estCharge) await _s2.charger();` — corrige le défaut « non chargée = vide » |
| État des dépendances déclaré dans le rapport | champ `dependances` (`sourcePrete` / `sourceDouteuse` / `sourceIndisponible`) |
| 67 tests (44 + 23) | `e1c_purge_pronostics_test.dart`, `e1c_purge_sources_reelles_test.dart` |
| Accroche dans `main.dart` **après** `runApp` | 14 lignes, désactivée par défaut |

**Non fait, et qu'il ne faut pas laisser croire fait `[MESURÉ]` :**

1. **La purge n'est pas activée.** `kPurgeE1CActivatee = false`. Un seul
   passage réel supprimerait des lignes ; cela n'a jamais été exécuté.
2. **Aucune mesure de volume réel.** Le nombre de candidats dans une base de
   production n'est pas connu (limite R-1). La limitation à 100 suppressions
   par passage n'a donc **pas** été confrontée à un volume réel.
3. **`archive = 1` n'est jamais produit par le code de production** (limite R-4) :
   la protection par archivage est écrite et testée, mais son déclencheur réel
   n'existe pas.
4. **La source S3 (`courses.statut`) est écrasable** par `upsertCourse` : le
   statut `COURSE_ANNULEE` peut être remplacé (limite Z1). La branche
   `ADMISSIBLE` (R8) n'est donc pas protégée contre un écrasement de statut.

**Conséquence honnête `[DÉRIVÉ]` :** « É1-C est implémenté et testé » est
**exact**. « Les pronostics SQLite sont purgés » serait **faux**.

### §7.3 — Ce qui n'est pas commencé

**É4 et toutes les étapes suivantes : NON COMMENCÉES.**

### §7.4 — La limitation à ne jamais masquer

> **La protection effective des pronostics SQLite contre une purge
> n'est PAS encore opérationnelle.**

Trois raisons cumulatives :

1. **Un exécuteur de purge existe désormais** (É1-C, 4 décembre 2026) — mais il
   est **désactivé** (`kPurgeE1CActivatee = false`). La protection est donc
   écrite et testée, **pas active**. `[MESURÉ]`
2. Le raccordement `resultat_officiel` fonctionne, **mais n'est branché sur aucun
   déclencheur de production** (L5). Un pronostic dont le résultat est disponible
   **ne sera pas marqué automatiquement** aujourd'hui. `[MESURÉ]`
3. `archive = 1` **n'est jamais écrit par le code de production** (limite R-4) :
   la branche de protection par archivage est inatteignable en l'état. `[MESURÉ]`

**Conséquence honnête `[DÉRIVÉ]` :** dire « les pronostics sont protégés » serait
**faux**. Dire « le service de purge existe, il est testé sur 67 cas, il est
désactivé, et la protection par archivage n'est pas encore déclenchable » est
**exact**.

---

## §8 — TRAVAIL RÉALISÉ EN É1 — inventaire probant

### §8.1 — Trois fichiers de `lib/` modifiés, **798 insertions, 0 suppression**

```
125  0  lib/data/connaissances/_adapters/depot_sqlite.dart
104  0  lib/data/connaissances/_core/depot.dart
569  0  lib/services/chaine_financiere_officielle.dart
```

`git diff lib/ | grep -c "^-[^-]"` = **0** `[MESURÉ]` — aucune ligne existante
retirée ni remplacée.

### §8.2 — Méthodes ajoutées

| Méthode | Rôle |
|---|---|
| `DepotConnaissances.chargerPronosticsAvecEmpreinte(String)` | lit `empreinte`, `contenu`, `date_course`, `cle_course`, `resultat_officiel`, `cree_le` |
| `DepotConnaissances.marquerResultatOfficiel({empreinte, resultatOfficiel})` | écrit **seulement** `resultat_officiel` + `maj_le` |
| `DepotSqlite.requeteBrute(String)` | `rawQuery` en lecture, pour les `PRAGMA` |
| `integriteSqliteOk(DepotSqlite)` | `PRAGMA integrity_check == 'ok'` |
| `violationsClesEtrangeresSqlite(DepotSqlite)` | `PRAGMA foreign_key_check` |
| `raccorderResultatOfficielCourse({identite, …})` | raccorde **une course** |
| `raccorderResultatsOfficielsDuJour({date, numerosCourse, numReunion})` | raccorde **des courses nommées** d'un jour |
| `raccordementHistorique({dateDebut, dateFin, maxJours})` | raccorde un intervalle **borné** |
| `resultatOfficielEtabli(EntreeResultatOfficiel?)` | **la** décision : établi ou non |
| `resultatOfficielDepuisArrivee(List<List<int>>?)` | groupes → texte `'3-1-7'` / `'1,2-3'` |
| `identiteDepuisContenu(String)` | `contenu` → `IdentiteCoursePmu` |
| `enum StatutRaccordement` (7 états) | `rattache`, `dejaRattache`, `aucunPronostic`, `identiteIndeterminable`, `resultatNonEtabli`, `depotIndisponible`, `erreur` |
| `class PronosticConserve` / `class RapportRaccordement` | transports |
| `const int kMaxPronosticsAgeJours = 90` | borne existante, non modifiée |

### §8.3 — Les quatre décisions structurantes d'É1-B

**D1 — L'empreinte n'est JAMAIS recalculée.**
`chargerPronosticsParDate` ne projette que `contenu` : l'empreinte était
invisible. Un lecteur dédié projette la **colonne stockée**.
*Refusé :* recalculer depuis le `contenu` relu — une resérialisation, même
fidèle, peut différer d'un octet et désigner **une autre ligne**.
*Preuve :* cas 14 — une empreinte inventée touche **0** ligne.

**D2 — Le rapprochement ne convertit JAMAIS une clé en l'autre.**
`pronostics.cle_course` = `'co_' + sha256[0:16]` → **irréversible**
(`identifiants.dart:177-190`). Résultat = `'R{n}C{n}_{ddmmyyyy}'` → **réversible**
(`resultat_officiel_repository.dart:115-119`). Deux espaces de clés.
*Solution :* décoder `contenu` → `IdentiteCoursePmu.construire` — mécanisme
**existant**, non réimplémenté. Comparaison sur le **triplet**
(date, réunion, course), égalité **exacte**, aucune tolérance.

**D3 — La décision sur le caractère définitif est écrite `!= true`, jamais `!estProvisoire`.**
`estProvisoire == (arriveeDefinitive == false)` renvoie `false` pour `null`.
« Non provisoire » **n'est pas** « définitif ».
```dart
if (entree.arriveeDefinitive != true) return null;  // établi = true SEULEMENT
```
*Preuve :* cas 17 vérifie **trois faits simultanément** — `estProvisoire == false`,
`estDefinitiveInconnue == true`, `resultatOfficielEtabli(…) == null` — puis que
**0 ligne** n'est marquée. Un test qui ne vérifierait que `estProvisoire`
passerait à tort.

**D4 — La signature prend une identité ou une liste de numéros, jamais une date nue.**
Il est **structurellement impossible** d'écrire le résultat d'une course sur les
pronostics d'une autre course de la même journée.
*Preuves :* cas 11, 12, 13, 19.

### §8.4 — Deux anomalies réelles trouvées ET corrigées `[MESURÉ]`

**A1 — Contenu vide rendu invisible.**
Une ligne à `contenu` vide était **filtrée à la lecture**, donc invisible pour
toute purge future. Corrigé : rendue `contenu: ''` pour que l'appelant la
déclare `identiteIndeterminable` → **conservée**.

**A2 — Normalisation de date Dart.**
`DateTime(2026, 2, 31)` se normalise en **2026-03-03 dès la construction**. Le
garde-fou d'aller-retour de `IdentiteCoursePmu.construire` compare donc une
valeur déjà corrigée à elle-même : il est **structurellement inopérant** pour
les dates d'origine textuelle. `'2026-02-31'` produisait silencieusement une
identité au **3 mars**.
Corrigé par un **contrôle calendaire explicite AVANT construction**, dans
`identiteDepuisContenu` — **sans toucher au fichier protégé**.

### §8.5 — Trois erreurs de protocole — assumées, non masquées

**P1 — Fuite d'état entre tests.** `ResultatOfficielRepository` est un
**singleton** avec un drapeau `_charge`. Sans isolation : **10 échecs**.
Résolu par le mécanisme **préexistant** `oublierChargementPourTest()` (`:1034`).
**Aucune porte dérobée de test ajoutée dans le code de production.**

**P2 — Test 20 mal ordonné.** J'attendais `depotIndisponible` **avant** que le
résultat existe. Le code vérifie délibérément le résultat **d'abord** (ouvrir
une base pour ne rien écrire est inutile). **C'est le test qui était faux, pas
le code.** Test réordonné — ni supprimé, ni affaibli.

**P3 — Décompte S5 et volumétrie d'É0 erronés.** `grep` rend 5 lignes / **4 sites
de code** (le getter s'étend sur `:47`–`:48`). Tailles É0 corrigées :
plan 1160 → **1297**, rapport 717 → **722**, total **3119**.

### §8.6 — Cinq limites déclarées, aucune masquée

| # | Limite | Nature |
|---|---|---|
| **L1** | **Aucun exécuteur de purge SQLite** | Réel. É1-C en propose la conception, **non implémentée** |
| **L2** | **Irréversibilité non traitée** | Un résultat publié après suppression = perte définitive. **Décision utilisateur requise** |
| **L3** | **Volume de `pronostics` `[NON MESURÉ]`** | Toute estimation de coût serait inventée |
| **L4** | `identiteDepuisContenu` ne lit que le format de `DepotPronosticsExternes` | Un autre format ⇒ `identiteIndeterminable` ⇒ **conservé** (sûr, mais couverture non exhaustive) |
| **L5** | **Raccordement sans déclencheur de production** | Disponible, pas actif. Volontaire (périmètre É1-B) |

### §8.7 — Résultats mesurés

| Contrôle | Résultat |
|---|---|
| Tests É1 | **25/25 verts** |
| Non-régression ciblée (4 suites) | **+34, All tests passed!** |
| Suite complète | **`+4472 ~1: All tests passed!`** — 12 min 30 s |
| `grep -ac "[E]"` sur le log | **0** |
| `flutter analyze lib` | **No issues found!** |
| `flutter analyze` projet | **69 infos, 0 erreur, 0 warning**, dont **0 dans `lib/`** |
| `PRAGMA integrity_check` | **ok** |
| `PRAGMA foreign_key_check` | **aucune anomalie** |
| Tables `c56_*` créées | **aucune** |
| `kVersionSchema` | **inchangé (4)** |
| Fichiers d'étude | **46** (45 + 1 log) — aucune suppression |
| Branche | **`main`** seule |
| Push au moment d'É1 | **aucun** |

---

## §9 — POINT EXACT DE REPRISE — les 11 sujets en attente

**Aucune de ces décisions ne doit être prise automatiquement.**

| # | Sujet à traiter | Nature |
|---|---|---|
| **1** | **Raccordement effectif des résultats officiels à un déclencheur de production** | Lève L5. Transforme « disponible » en « actif » |
| **2** | **Rapprochement des pronostics historiques**, y compris ceux **âgés de plus de 90 jours encore présents dans SQLite** | Le cas 22 prouve qu'ils sont rattachables ; reste à décider **quand** le faire |
| **3** | **Validation du déclencheur de purge SQLite** | Déclencheur proposé : démarrage, ≤ 1/24 h, **après** raccordement réussi. **À valider** |
| **4** | **Fréquence maximale d'exécution proposée** | ≤ 1 / 24 h (proposition, non validée) |
| **5** | **Risque de perte irréversible** d'un pronostic dont le résultat officiel serait reçu **après** suppression | L2. Décision utilisateur |
| **6** | **Nécessité éventuelle d'un mécanisme d'archivage avant suppression** | Si oui, **change le périmètre d'É1-C** et exige une autorisation explicite |
| **7** | **Seuil de protection P6 contre une suppression anormale** | Aucun chiffre ne peut être posé sans mesure de L3 |
| **8** | **Mesure réelle du volume de la table `pronostics`** | L3. À faire avant toute activation |
| **9** | **Distinction entre absence de résultat effectivement vérifiée et impossibilité temporaire de déterminer son existence** | Cœur du principe « le doute conserve » |
| **10** | **Conditions exactes permettant d'autoriser une suppression** | Les 4 conditions d'É1-C, **à valider** |
| **11** | **Tests de production et de non-régression restant nécessaires** | À définir avant activation |

### §9.1 — Les trois questions posées à l'utilisateur, restées sans réponse

1. **Le déclencheur** — démarrage (proposé) ou autre moment ?
2. **L'irréversibilité** — acceptez-vous qu'un résultat officiel publié **après**
   la purge entraîne la perte **définitive** du pronostic ? Si non, il faut un
   **archivage avant suppression**, ce qui **change le périmètre** et exige une
   autorisation explicite.
3. **Les bornes P6** — quel seuil de suppression anormale doit bloquer l'opération ?

**Aucun code ne sera écrit avant réponse sur ces trois points.**

---

## §10 — PRINCIPE DIRECTEUR D'É1-C : « LE DOUTE CONSERVE »

Document : `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` (256 lignes).

**Un seul chemin supprime. Tous les autres conservent.**

Sont **conservés** sans exception :
- identité **indéterminable** ;
- résultat **absent** ;
- résultat **provisoire** ;
- caractère définitif **inconnu** (`arriveeDefinitive == null`) ;
- **toute erreur** (lecture, transaction, base indisponible, incohérence).

**Aucune suppression ne peut être fondée sur la seule absence de renseignement
du champ `resultat_officiel`** — c'est une clause explicite de l'utilisateur.

Éléments de conception, **non implémentés** : service `PurgePronosticsSqlite`,
4 conditions de suppression, déclencheur au démarrage ≤ 1/24 h après
raccordement, transactions par lots de 100, protections **P1 à P8**, 16 tests
proposés, estimation de performance `[NON MESURÉ]`.

**Ni écrit, ni activé.**

---

## §11 — FEUILLE DE ROUTE GÉNÉRALE — rappel des engagements futurs

Ces éléments **ne sont pas du chantier 56** mais **ne doivent pas être perdus**.

| # | Engagement futur | Position |
|---|---|---|
| 1 | **Audit total de l'application** à la fin des chantiers concernés | après la série |
| 2 | **Tests sur 10 jours** | après implémentation |
| 3 | **Comparaisons avec le laboratoire IA** | après collecte |
| 4 | **Vérification complète** des mécanismes d'apprentissage et d'évaluation | obligatoire |
| 5 | **Futur chantier de l'agent IA indépendant local** | chantier dédié |
| 6 | **Affichage adaptatif et zoom tactile global** | chantier dédié |
| 7 | **Compatibilité smartphones et tablettes** | chantier dédié |
| 8 | **Compte utilisateur et synchronisation multi-appareils** | **DERNIER chantier**, conformément à la décision `[DÉCLARÉ]` |

**Aucun chantier terminé n'est rouvert. Aucun ordre validé n'est modifié sans autorisation.**

---

## §12 — RÉSERVES TRANSMISES, NON REFERMÉES

| # | Réserve | État |
|---|---|---|
| **R-M1** | Divergence des deux formules de confiance : **caractérisée, non corrigée**, rattachée au chantier 56 | ouverte |
| **R21** | Réserves R21 déclarées, non refermées (feuille de route §7.5) | ouvertes |
| **W7** | Instabilité connue sous la graine 77314429, **passe en isolation**. Son fichier n'ayant pas été modifié **ne démontre pas** sa préexistence ⇒ **instabilité non élucidée**, sans revendication de cause | consignée |
| **`zt_models.dart`** | Deux anomalies **documentaires** (commentaire d'en-tête `:828-830` contredit par le code ; bornes de commentaire `:846-849` ≠ seuils du code `:850-855`). **Non fonctionnelles.** | conservées |
| **Poids** | Les poids **ne sont pas versionnés** (`ia_poids_v3`) | constat |
| **`participations`** | Table **vide** | constat |
| **Validation Android réelle** | **Non faite**, hors périmètre revendiqué | à faire |
| **Refonte architecturale** | **Non engagée, non nécessaire** | — |

---

## §13 — INTERDICTIONS EN VIGUEUR AU 3 DÉCEMBRE 2026

**Aucune de ces actions n'est autorisée sans décision écrite et explicite :**

| # | Interdiction |
|---|---|
| I1 | Modifier un élément du §2 (protection absolue de l'IA) |
| I2 | Migrer le schéma SQLite |
| I3 | Implémenter É1-C |
| I4 | Activer une purge SQLite |
| I5 | Passer à É4 |
| I6 | Fusionner M1 (SharedPreferences) et M2 (SQLite) |
| I7 | Créer une branche secondaire |
| I8 | Forcer un push ou réécrire l'historique |
| I9 | Pousser sur GitHub sans validation |
| I10 | Rouvrir É0, la phase mathématique ou une décision fonctionnelle validée |
| I11 | Rouvrir un chantier terminé |
| I12 | Supprimer ou affaiblir un test |
| I13 | Supprimer une étude antérieure |
| I14 | Modifier l'ordre des étapes |
| I15 | Déclarer une protection acquise sur une hypothèse structurelle |

---

## §14 — CHECKLIST DE REPRISE — à exécuter en début de prochaine session

1. Lire ce document **en entier**.
2. Lire `docs/RAPPORT_E1_RACCORDEMENT_CHANTIER56.md`.
3. Lire `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` §12 (les trois décisions).
4. Lire `docs/FEUILLE_DE_ROUTE_GENERALE.md` §0 (règles de lecture) et §3 (domaines protégés).
5. Vérifier `git branch --show-current` = `main`, et `git status` propre.
6. **Ne rien ré-étudier.** La phase mathématique est close.
7. **Ne rouvrir aucun chantier terminé.**
8. **Attendre les réponses aux trois questions du §9.1** avant d'écrire une ligne d'É1-C.

### ⚠️ MISE À JOUR DU 3 DÉCEMBRE 2026 — É1-B EST TERMINÉE

`[MESURÉ]` É1-B est close : suite complète **4 577 réussis / 1 skip historique /
0 échec**, `flutter analyze lib` = `No issues found!`, schéma v4 inchangé,
aucune suppression, aucun fichier IA protégé modifié, 46 fichiers d'étude
conservés. Détail complet dans `docs/RAPPORT_E1B_CHEMIN_C_ET_B1T12_CHANTIER56.md`
et `docs/FEUILLE_DE_ROUTE_GENERALE.md` §23.

**Ce qui a été livré depuis ce document :**

1. Couverture historique **complète par lots** — curseur durable dans `meta`,
   +90 jours par lot réussi, recouvrement et trou nuls, jusqu'à la plus ancienne
   ligne réellement présente. Le défaut « chemin C figé sur 90 jours » est
   corrigé ; les 90 jours sont une durée de conservation, jamais une limite de
   recherche.
2. `plusAncienneDatePronostic()` — lecture seule, `MIN()` **avec** filtre de
   forme **et** de calendrier dans la requête (mesuré : `MIN()` est
   lexicographique, et `DateTime.tryParse` **normalise** `2026-02-31` en
   `2026-03-03`).
3. Trois points d'injection minimaux (chargeur de résultat, fournisseur de
   dépôt, horloge), sans effet en production (T1, T2).
4. Les trois situations **B1-T12 sur le chemin réel** (U1–U7) et l'**absence
   d'apprentissage supplémentaire** mesurée par empreinte avec contrôle positif
   (V1–V3).
5. Un **défaut réel reproduit puis corrigé** en clôture : une base dont aucune
   date n'est exploitable faisait dériver le curseur sans borne
   (`90→180→270→360→450`). Correction minimale « le doute conserve » : retour au
   présent quand le fond est indéterminable. Groupe **W** (6 tests).

**Le premier sujet de la reprise n'est donc plus le déclencheur de production,
mais la CONCEPTION D'É1-C** (purge SQLite), qui reste entièrement à définir et
ne doit pas être implémentée sans décision écrite.

---

## §15 — CE QUE CE DOCUMENT NE PROUVE PAS

Par honnêteté et conformément à `RA13` :

- Il **ne prouve pas** que la protection des pronostics SQLite est active. **Elle ne l'est pas** (É1-C non implémentée).
- Il **ne prouve pas** que le volume de la table `pronostics` est acceptable. **Il n'est pas mesuré sur données réelles.** `[MESURÉ]` La table est **sans borne de volume** : `_maxPronostics = 600` ne concerne que la mémoire IA active. 700 lignes ont été insérées et comptées. Les mesures de coût (122 ms pour un lot de 90 jours sur 300 lignes) sont **synthétiques** et ne constituent pas une garantie de performance maximale sur les futures archives.
- Il **ne prouve pas** que le raccordement fonctionnera en production réelle : il n'a été exercé que sur `sqfliteFfi` et des données synthétiques `[MESURÉ]`.
- Il **ne prouve pas** que les 18 coefficients sont nuls — **il dit l'inverse** : ils sont non démontrés et non mesurables.
- Il **ne prouve pas** que l'ordre `É0 → É1 → É4 → É2 …` est optimal ; il **atteste** qu'il est **validé**.

---

*Fin du document de reprise — chantier 56 — arrêt du 3 décembre 2026.*

---

## §16 — AJOUT DU 3 DÉCEMBRE 2026 (RÉVISION R6) — EXIGENCES VALIDÉES ET RÉFLEXIONS OUVERTES

Cette section **s'ajoute** au document. Elle **ne modifie aucun** des §1 à §15.
Elle enregistre les décisions prises après l'arrêt d'É1-B.

`[DÉCLARÉ]` **Aucune ligne de `lib/` n'a été modifiée.** `git diff --stat lib/` est vide.

### §16.1 — Ce qui est DÉCIDÉ (validé, à conserver)

| # | Décision | Portée |
|---|---|---|
| **X1** | **Adapter tous les outils d'analyse pertinents aux deux pronostics** (IA et IA + PMU) | décision de principe ; liste **non limitative** |
| **X2** | **Évaluer chaque mécanisme indépendamment** | Modes 1 et 2 |
| **X3** | **Comparer les performances des deux mécanismes** | Mode 3 |
| **X4** | **Analyser leur complémentarité** | Mode 3 |
| **X5** | **Exploitation future par l'agent IA indépendant** | chantier dédié |
| **X6** | **Extension du Bloc 1** : intégrité IA, séparation des deux mécanismes, exactitude du pronostic actualisé, absence d'apprentissage sur le second, pertinence des mises à jour, qualité des évaluations, fiabilité des indicateurs, absence de dérive, reproductibilité | audit total |
| **X7** | **Extension du Bloc 3** : cohérence écrans / onglets / menus / fenêtres / profil / historiques / imports / exports / sauvegardes / restaurations / statistiques / navigation / affichage des résultats | audit total |
| **X8** | **Aucune modification automatique de paramètre** ; toute amélioration doit être **démontrée** puis **soumise à validation** | permanent |

`[DÉCLARÉ]` Les outils **exclusivement dédiés à l'apprentissage** **ne sont pas adaptés** :
ils conservent leur responsabilité d'origine.

`[DÉCLARÉ]` **Le Mode 3 est un mode d'évaluation, pas un troisième moteur de pronostic.**

### §16.2 — Ce qui reste RÉFLEXION OUVERTE (aucune décision)

| # | Réflexion | Statut |
|---|---|---|
| **R-A** | **Référence « PMU seule »** comme troisième point de comparaison | **non arbitrée** |
| **R-B** | Sa **définition mathématique** exacte | **non arbitrée** |
| **R-C** | Ses **conditions d'évaluation** exactes (dont t₀ / T−10) | **non arbitrée** |
| **R-D** | Son éventuel **affichage dans l'application** | **non arbitrée**, défavorable en l'état |
| **R-E** | Sémantique de `nombreIndicateurTendance` | **non arbitrée** |
| **R-F** | Objet exact de l'expression « IA interactive » (absente du code) | **à préciser** |

`[DÉCLARÉ]` **Aucune de ces réflexions ne doit être présentée comme une fonctionnalité
autorisée.**

### §16.3 — Mesures nouvelles versées au dossier

Toutes `[MESURÉ]` sur le corpus du dépôt. Étude complète :
`docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md`.

| # | Mesure | Valeur |
|---|---|---|
| N-1 | Poids bruts des 19 critères | **Σ = 1,26** |
| N-2 | Part de poids **certainement** issue du marché | **11,11 %** (`cote` 0,08 + `mouvCote` 0,06 = 0,14 / 1,26) |
| N-3 | Idem, `divergence` incluse | **14,29 %** |
| N-4 | Monotonie de `_scoreCote` | **0 violation / 2 988 points** |
| N-5 | Cotes écrasées au plancher (score 10,0 pour c ≥ 20,82) | **156 / 451 = 34,6 %** |
| N-6 | Overround Σ(1/cote) par course | médiane **1,1533** (min 1,0969 · max 1,1803 · 44 courses) |
| N-7 | Cotes — champ présent | 463 / 471 (98,3 %) direct · 462 / 471 (98,1 %) référence |
| N-8 | Cotes — **valeur réellement exploitable** | **451 / 471 (95,8 %)** · **450 / 471 (95,5 %)** |
| N-9 | Écart `direct − référence` | médiane **31,17 min** · **462 / 462** dans le même sens |
| N-10 | **Cote directe vs départ** | **249 / 249 APRÈS le départ** (médiane −1,0 min) |
| N-11 | **Cote de référence vs départ** | médiane **30,0 min AVANT** (n = 249) |
| N-12 | `nombreIndicateurTendance` | **0 lecture dans `lib/`** · 88 / 450 à 0,0 |
| N-13 | `coteDirect` (`pmu_models`) | consommé **uniquement** par `coteAffichee` (affichage) |

`[DÉRIVÉ]` **Trois conséquences qui touchent directement ce contexte de reprise :**

1. **La cote consommée par l'IA est post-départ** (N-10). Le pronostic IA enregistré
   aujourd'hui incorpore une information postérieure au départ.
2. **Le pronostic IA initial figé n'existe toujours pas** : `insererPronostic` n'a qu'un
   appelant (`depot_pronostics_externes.dart:385`), le pronostic externe. **M1 / M2 / M3
   restent non calculables** — ce que le §3 confirmait déjà, et qui est **reconfirmé** ici
   par une mesure indépendante.
3. **Une référence PMU ne serait pas indépendante de l'IA** (N-2, N-3). Toute comparaison
   présentée comme « valeur ajoutée de l'IA » serait arithmétiquement fausse.

### §16.4 — Documents créés ou actualisés par cette révision

| Document | Nature |
|---|---|
| `docs/FEUILLE_DE_ROUTE_GENERALE.md` | **nouveau §24** ajouté (R6) |
| `docs/CONTEXTE_REPRISE_CHANTIER56_20261203.md` | **nouveau §16** (le présent ajout) |
| `docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` | **CRÉÉ** — étude de la référence PMU seule |
| `docs/PREPARATION_AGENT_IA_INDEPENDANT.md` | **CRÉÉ** — préparation du futur agent |
| `docs/PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` | **nouvelle partie IX** ajoutée |

### §16.5 — Ce que cette révision NE change PAS

- L'**ordre figé** du §5 : `É0 → É1 → É4 → É2 → É3 → É5 → É6 → É7 → É8 → É9 → É10 → É11
  → É12` reste **intact**.
- Le **périmètre d'É1-C** reste **intact**. Aucune modification n'y est apportée.
- Les **décisions mathématiques** du §3 restent **intactes** : β = 1 **définitif**, λ = 0
  **provisoire**, 18 coefficients **non démontrés**, paramètres figés à t₀, absence
  d'apprentissage supplémentaire.
- Les **interdictions** du §13 restent **toutes en vigueur**.
- Les **engagements du §11** restent **dans le même ordre**, avec le compte utilisateur et
  la synchronisation multi-appareils toujours **en dernier**.

### §16.6 — Point d'arrêt de cette révision

**Aucun développement fonctionnel. Aucune interruption ni modification du périmètre
d'É1-C. Aucune modification des formules validées. Une seule branche : `main`. Aucun push
GitHub supplémentaire sans autorisation.**

**Fin §16.**

---

## §17 — MISE À JOUR DU 5 DÉCEMBRE 2026 : F-1 ET F-2 LIVRÉS, É1-C VERROUILLÉE

> **Tout ce qui précède reste valide.** Cette section **ajoute** l'état postérieur.
> Les décisions des §1 à §16 sont conservées sans exception.

### §17.1 — Ce qui est périmé dans ce document

| Réf. | Affirmation du 3 décembre | Statut au 5 décembre 2026 |
|---|---|---|
| §7.5 | « 67 tests (44 + 23) » | **PÉRIMÉ** — **161** tests É1-C |
| §7.5 | « Non fait : la branche `ADMISSIBLE` (R8) n'est pas protégée contre un écrasement de statut » | **TOUJOURS VRAI** — limite Z1/R-5 non levée |
| §7.5 | « `kPurgeE1CActivatee = false` » | **TOUJOURS VRAI** — inchangé |
| §7.4 | « la protection par archivage n'est pas encore déclenchable » (R-4) | **TOUJOURS VRAI** |
| §9 | 11 sujets en attente | **TOUJOURS OUVERTS** — aucun n'est refermé par F-1/F-2 |

### §17.2 — Ce qui a changé, et seulement cela

| Correctif | Défaut démontré | Commit |
|---|---|---|
| **F-1** | Quatre `continue` silencieux dans `_decoderShard` ⇒ `parfaite` mentait ⇒ S4 « lue et vide » à tort | `9a934b8` |
| **F-2** | `kMetaCurseur` inexistant ⇒ reprise au début à chaque passage | `6bfa568` |
| **F-2 (option B)** | Aucun plafond **cumulé** ⇒ 100 par passage, donc 100 × N | `6bfa568` |
| **E** | Quota autorisé depuis un instantané de début de passage, obsolète entre-temps | `4e8acca` |
| **E (bis)** | `lireMeta` hors transaction ⇒ interblocage / lecture non atomique | `4e8acca` |

### §17.3 — État exact du chantier au 5 décembre 2026 — ne pas arrondir

**`[MESURÉ]`**

- **É1-C : implémentée, testée, non activée.** `kPurgeE1CActivatee = false`.
  Aucun pronostic réel n'a jamais été supprimé.
- **156 tests É1-C verts à cette date** — **161 depuis les correctifs L-F2-a/b**,
  0 échec (`e1c_purge_pronostics`, `…sources_reelles`,
  `…chaine_reelle_pmu` (8), `…curseur_progression` (8), `…cloture_verifications`,
  `…f1_rejets_l0` (14), `…f2_fenetre_atomicite` (**42**)).
- **`flutter analyze lib` : No issues found!**
- **SQLite : v4** (`kVersionSchema = 4`), `integrity_check = ok`,
  `foreign_key_check` vide, `foreign_keys = 1`, **aucune table `c56_*`**.
- **Une seule branche : `main`.** Aucun push.

**Ce qui reste NON fait, et qu'il ne faut pas laisser croire fait :**

1. **La purge n'est pas activée.** Un passage réel supprimerait des lignes.
2. **Le volume réel de `pronostics` n'est pas mesuré** (limite R-1).
3. **`archive = 1` n'est jamais produit** (R-4).
4. **Le multi-processus applicatif n'est pas instrumenté** (limite L-F2-d).
5. **La disparition SIMULTANÉE du registre et du marqueur reste indiscernable
   d'une première utilisation** (limite **L-F2-a′**, test `D6d`). Ce n'est plus
   le défaut L-F2-a, qui est corrigé : la disparition **du registre seul** est
   désormais détectée et ne restitue aucun quota.
6. **Un saut d'horloge vers l'avant est indiscernable d'une attente réelle**
   (limite **L-F2-b′**, test `B4c`). Ce n'est plus le défaut L-F2-b, qui est
   corrigé : un recul d'horloge ne restitue plus de quota.
7. **Un registre corrompu suspend la progression** (limite **L-F2-c**, quota 0,
   comportement conservateur assumé).

⚠️ **Ne pas confondre les deux niveaux** : L-F2-a et L-F2-b sont des **défauts
corrigés** ; L-F2-a′, L-F2-b′, L-F2-c et L-F2-d sont des **limites résiduelles**
qui subsistent après correction. Les points 5 et 6 ci-dessus décrivaient les
défauts *avant* correction : ils ont été réécrits pour ne plus les présenter
comme des états courants.

**Conséquence honnête `[DÉRIVÉ]` :** « É1-C est implémentée, testée sur 161 cas,
durcie contre six défauts démontrés, et **toujours désactivée** » est **exact**.
« Les pronostics sont purgés » serait **faux**. « Le plafond cumulé est
inviolable en toutes circonstances » serait **faux** : il l'est sous les quatre
limites résiduelles nommées ci-dessus (multi-processus, disparition simultanée,
saut d'horloge avant, registre corrompu).

### §17.4 — Point d'arrêt de cette révision

Inchangé : `kPurgeE1CActivee = false`, 90 jours inchangés, conservation illimitée
avec résultat officiel, conservation au doute, SQLite v4, aucune migration,
aucune table `c56_*`, branche `main` seule, aucun push, aucun passage à É4.

**Fin §17.**

---

## §18 — CORRECTIFS L-F2-a ET L-F2-b (5 décembre 2026, révision R7)

> **Ajout.** Les deux limites nommées en §17.3 (points 5 et 6) sont **levées**.

### §18.1 — Ce qui est périmé en §17

| Réf. §17 | Affirmation | Statut |
|---|---|---|
| §17.3 pt 5 | « La disparition de la méta restaure un quota de 100 (L-F2-a) » | **CORRIGÉ** |
| §17.3 pt 6 | « Le recul d'horloge rend le quota (L-F2-b) » | **CORRIGÉ** |
| §17.3 | « 156 tests É1-C » | **PÉRIMÉ — 161** |

Les points 1 à 4 et les limites R-1, R-4, R-5/Z1 **restent inchangés**.

### §18.2 — L-F2-a : preuve de vie du registre

Méta ajoutée dans la table `meta` **existante** : `e1c_purge_derniere_suppression`
= horodatage ms de la dernière suppression **validée**, écrite dans la **même
transaction** que la comptabilisation.

Règle : registre vide + marqueur de **moins de 24 h** ⇒ **disparition
démontrable** ⇒ conservation. Registre vide + marqueur de 24 h ou plus ⇒
**expiration légitime** ⇒ quota plein. Registre non vide sans marqueur ⇒
**incohérence** ⇒ conservation.

**Mesure `[MESURÉ]`** :
```
[D6-MESURE]  registre vidé + marqueur récent ⇒ quota=0   corrompu=true
[D6b-MESURE] registre vidé + marqueur 25 h   ⇒ quota=100 corrompu=false
```

### §18.3 — L-F2-b : recul de l'horloge

La borne haute de la fenêtre est **supprimée** : `]maintenant − 24 h, +∞[`.
Un horodatage futur est **compté**, pas ignoré.

**Mesure `[MESURÉ]`** :
```
[B4-MESURE] après recul de 2 h : dansFenetre=100   (était 0 AVANT le correctif)
```

Aucun horodatage n'est détruit ⇒ l'historique de consommation est préservé.
La frontière des 24 h reste exacte (borne basse **exclusive**, test `B2`).

### §18.4 — Limites résiduelles réelles après correction

| Réf. | Limite | Statut |
|---|---|---|
| **L-F2-a′** | Disparition **simultanée** du registre ET du marqueur ⇒ indiscernable d'une première utilisation | **DÉCLARÉE** — `D6d`. Aucun mécanisme existant ne permet de la détecter sans table ni migration |
| **L-F2-b′** | **Saut avant** de l'horloge ⇒ indiscernable d'une attente réelle | **DÉCLARÉE** — `B4c`, borné mais non empêché |
| **L-F2-c** | Registre corrompu ⇒ progression suspendue | inchangée, assumée |
| **L-F2-d** | Multi-processus applicatif non instrumenté | **inchangée** |
| **R-1**, **R-4**, **R-5/Z1** | inchangées | inchangées |

### §18.5 — État exact au 5 décembre 2026

**`[MESURÉ]`**

- **161 tests É1-C verts**, 0 échec (dont **42** F-2).
- **Suite intégrale achevée par découpage en 8 lots** : **4 738 réussis, 1 skip,
  0 échec**, 8/8 lots `EXIT=0`. 324 fichiers de test, 0 doublon, 0 omission.
- `flutter analyze lib` : **No issues found!**
- SQLite : `integrity_check = ok`, `foreign_key_check = []`, `foreign_keys = 1`,
  `user_version = 4`, `kVersionSchema = 4`, **18 tables**, **`c56_*` = 0**.
- Fichiers protégés : **1 seul modifié pendant la seule phase É1-C**
  (`arrivee_officielle_service.dart`, F-1 autorisé, +91/−9). Les **6 autres
  identiques** (`git diff` vide). ⚠️ **Précision R8** : mesuré depuis
  `origin/main`, le diff comprend **aussi** `main.dart` (+14) et
  `chaine_financiere_officielle.dart` (+829/−2), issus des commits **É1-B
  antérieurs** (`6246456`) et de l'accroche É1-C (`5dd9f61`), **autorisés au
  titre du jalon É1**. Ce ne sont pas des modifications de la phase É1-C.
- Branche `main`, **aucun push**.

**Toujours NON fait :**
1. Purge non activée (`kPurgeE1CActivatee = false`), aucune suppression réelle.
2. Volume réel de `pronostics` non mesuré (R-1).
3. `archive = 1` jamais produit (R-4).
4. Multi-processus applicatif non instrumenté (L-F2-d).

**Fin §18.**

---

## §19 — STATUT DÉFINITIF DU JALON É1 (révision R8)

> Point d'entrée pour toute reprise après la sauvegarde du jalon. **Lire avant
> d'agir.** Aucune étude validée n'est rouverte ici.

### §19.1 — Statut

| Élément | Statut |
|---|---|
| **É1-A** — étude de conservation | **TERMINÉ** |
| **É1-B** — raccordement des résultats officiels | **TERMINÉ** |
| **É1-C** — implémentation et vérification technique | **TECHNIQUEMENT TERMINÉ ET VALIDÉ** |
| **Activation réelle de la purge** | **NON AUTORISÉE** — condition §19.2 |
| **Prochaine étape technique** | **É4** — non engagée |

### §19.2 — Condition préalable d'activation — **à ne pas oublier**

L'activation de la purge exige une **validation écrite explicite** après :

1. **vérification du comportement représentatif sur l'appareil** (les mesures
   existantes viennent d'un bac à sable FFI, **pas** d'Android) ;
2. **examen des résultats de simulation sur les données réelles** (volume de
   production **inconnu**, limite **R-1**).

**Aucune suppression réelle sans cette validation.** Politique métier inchangée :
conservation illimitée avec résultat officiel, suppression à 90 jours seulement
si l'absence de résultat est établie de manière fiable, conservation au doute.

Inscrit aussi dans `FEUILLE_DE_ROUTE_GENERALE.md` §27.2 et
`PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §XIII.2.

### §19.3 — Blocs futurs à ne pas perdre

Blocs d'**audit** · **laboratoire IA** · **évaluation des deux pronostics** ·
**référence comparative PMU seule** · **quatre repères temporels** (T1 t₀,
T2 T−10, T3 cote directe, T4 post-départ — `ETUDE_REFERENCE_PMU_SEULE` §17.2) ·
**Conseil IA** · **agent IA indépendant** · **affichage adaptatif et zoom
tactile** · **synchronisation multi-appareils**, cette dernière restant
explicitement **la dernière**.

É4 ne démarre **pas** avant validation de la sauvegarde et du ZIP.

**Fin §19.**

---

## §20 — ÉTAT DE REPRISE APRÈS SAUVEGARDE (révision R9)

> **Point d'entrée unique.** Une session neuve doit pouvoir reprendre à partir de
> ce seul paragraphe et des documents cités. Aucun historique de conversation
> n'est requis.

### §20.1 — Le chantier 56 n'est PAS terminé — 2 étapes sur 13

**Terminées** : **É0**, **É1-A**, **É1-B**, **É1-C** (techniquement — activation
différée).

**Restantes, dans l'ordre validé** :
**1. É4** (migration additive v4 → v5 — **prochaine**) · 2. É2 · 3. É3 · 4. É5 ·
5. É6 · 6. É7 · 7. É8 · 8. É9 · 9. É10 · 10. É11 · 11. É12.

**Prochain point de reprise : É4.** Non engagé. Ne démarre pas sans validation
explicite de la sauvegarde et du ZIP.

**Le deuxième pronostic IA + PMU n'est pas opérationnel.**

### §20.2 — Où lire quoi

| Besoin | Document |
|---|---|
| Ordre des étapes, statut, blocs d'audit, sauvegardes JSON | `FEUILLE_DE_ROUTE_GENERALE.md` §22.3.1, §24.4, §24.11, §27, §28 |
| Exigences d'É4 et décisions à préserver | `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md` §XIV |
| Résultats É1-C, correctifs, limites | `RAPPORT_CLOTURE_E1C_CHANTIER56.md` |
| Conception de la purge | `CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` |
| Études brutes (46 fichiers) | `docs/etudes/chantier56_confrontation/` |

### §20.3 — Décisions verrouillées

19 critères · formules · poids **Σ = 1,26** · seuils · descente de gradient ·
TOP3 learning · ELO · calibration · normalisation · mémoire IA ·
`_maxPronostics = 600` · purge SharedPreferences · historiques d'apprentissage ·
règles PMU · calculs de gains · B1-T12 · Conseil IA · notifications validées.
**Aucune modification sans validation.**

**L'IA actuelle reste la seule IA hippique qui apprend.** IA + PMU réutilise ses
mécanismes de calcul mais **ne participe jamais** à son apprentissage.

### §20.4 — Activation de la purge — rappel des 6 conditions

`kPurgeE1CActivee = false`. Avant activation : (1) vérification sur **appareil
Android**, (2) simulation sur **données réelles**, (3) **mesure des volumes
réels**, (4) vérification des **performances**, (5) vérification des **motifs de
conservation/suppression**, (6) **validation explicite**.

Politique : conservation **illimitée** avec résultat officiel ; suppression à
**90 jours** seulement si l'absence de résultat est **fiable** ; **conservation
au doute**.

### §20.5 — Interdits en vigueur au point de reprise

Activer la purge · migrer le schéma · créer une table `c56_*` · modifier un
mécanisme IA · modifier un mécanisme financier · engager É4 sans validation ·
branche secondaire · force-push · réécriture d'historique · rouvrir un chantier
validé sans **défaut démontré**.

**Fin §20.**

---

## §21 — PRÉPARATION DOCUMENTAIRE DU FUTUR AGENT IA (R11)

> **Priorité inchangée : le chantier 56 reste prioritaire.** Ce paragraphe existe
> pour qu'une session future retrouve la préparation de l'agent **sans la
> confondre avec un chantier ouvert**. **Aucun développement. Aucun code.**

### §21.1 — Où lire quoi

| Besoin | Document |
|---|---|
| Exigences de compatibilité matérielle, 3 niveaux de configuration | `PREPARATION_AGENT_IA_INDEPENDANT.md` **§11**, **§12** |
| Architecture en 7 couches, apprentissage réel, mesure, portabilité, rubrique | `PREPARATION_AGENT_IA_INDEPENDANT.md` **§13** à **§19** |
| Synthèse par statut — **à lire en premier** | `PREPARATION_AGENT_IA_INDEPENDANT.md` **§19** |
| Inscription dans la feuille de route | `FEUILLE_DE_ROUTE_GENERALE.md` **§24.6.1**, **§24.6.2**, **§24.6.3** |

### §21.2 — Les cinq statuts à ne pas confondre

`PREPARATION_AGENT_IA_INDEPENDANT.md` **§19** tient la table de répartition :
**exigences validées** · **architectures envisagées** · **hypothèses à instruire**
· **points restant à étudier** · **décisions non prises**.

⚠️ **Aucune ligne de ces documents n'est une décision d'implémentation.** Lire un
élément hors de son statut conduirait à croire décidé ce qui n'est qu'envisagé.

### §21.3 — Points durs à ne pas perdre

1. **Un petit modèle peut moins bien raisonner avec les mêmes acquis.** La
   séparation modèle / acquis préserve les acquis, **pas la qualité du
   raisonnement** — l'écart devra être **mesuré**.
2. **Les poids ne sont pas portables** entre architectures ni quantifications.
   Seuls les acquis stockés **hors des poids** le sont.
3. **Les tests doivent porter sur des situations nouvelles.** Sinon la mesure
   démontre la mémoire, **pas l'intelligence**.
4. **Significativité** : corpus appariable **22 courses / 249 participants** —
   aucun écart modéré n'y est significatif (§IX.6 du plan technique).
5. **Aucune configuration minimale chiffrée** : aucune mesure sur appareil
   Android n'a été effectuée.
6. **L'application hippique doit rester pleinement opérationnelle** sur un
   appareil incapable d'exécuter l'agent.

### §21.4 — Point d'arrêt

Aucun développement de l'agent. Aucune architecture définitive. Aucune
modification de `lib/` ni de `test/`. Aucune modification de l'IA hippique
actuelle. Le chantier 56 reste prioritaire ; prochain chantier **É4**, non
engagé.

### §21.5 — Clôture provisoire (R12)

`[DÉCLARÉ]` **La préparation documentaire de l'agent IA est close
provisoirement.** Elle sera reprise **lors de l'ouverture réelle du chantier**.

Conservé : les **quatre mécanismes M-A à M-D retenus pour étude** (aucun adopté,
M-C piste principale partagée) · l'**exigence de renouvellement des évaluations**
(le gel seul est contournable) · l'**organisation fusionnée en 11 espaces**
(proposition, non imposée) · l'impératif **« Agent IA » après « Accueil »** · les
**cinq recommandations** (arrêt accessible, limites visibles, échecs montrés,
ouverture rapide, aucun impact si désactivé ou incompatible) · les exigences
matérielles complètes, dont **fonctionnement local sans API externe ni
abonnement**.

**Les deux avis sont conservés distinctement** — ChatGPT (Tableau de bord,
Analyses hippiques, Contrôle et diagnostic) et Genspark (7 couches, M-A à M-D,
E5–E7, significativité, O-A/O-B, cinq recommandations, gel + renouvellement).
**Aucune position effacée ; divergences non arbitrées.**

⚠️ **Lecture obligatoire** : la table des statuts en
`PREPARATION_AGENT_IA_INDEPENDANT.md` **§19** est la **version de référence**
après R12. Aucun élément qui y figure ne peut être cité comme **décidé**.

**Fin §21.**

---

## §22 — MÉTHODE EN QUATRE LOTS ET ENGAGEMENT DU LOT 1 (révision R13, 5 décembre 2026)

### §22.1 — Où en est réellement le chantier

`[MESURÉ]` **2 étapes sur 13** sont closes : **É0** et **É1** (A, B, C).
**É4-B1 est validé** (commit `864244c`) : 4 755 tests, 0 échec, 1 skip
historique, analyse statique sans anomalie.

**É4 n'est PAS close.** Restent **É4-B2, É4-B3, É4-B4, É4-C, É4-D**, regroupées
dans le **LOT 1**.

### §22.2 — Ce que change la méthode en quatre lots

`[DÉCIDÉ]` Les treize étapes sont regroupées en quatre lots (voir
`FEUILLE_DE_ROUTE_GENERALE.md` §29). **Un seul rapport par lot.** Aucune
validation systématique entre étapes d'un même lot. **Commits locaux distincts
conservés** à l'intérieur du lot. **Arrêt obligatoire à la clôture d'É4**, avant
tout engagement du LOT 2.

`[DÉCIDÉ]` **Aucune décision fonctionnelle ou technique antérieure n'est
modifiée.** Les protections absolues restent en vigueur **sans dérogation**.

### §22.3 — Registre des arbitrages — lecture obligatoire

`[DÉCIDÉ]` Le document **`docs/REGISTRE_ARBITRAGES_CHANTIER56.md`** (R13)
devient le **registre de référence** des décisions du chantier 56. Il porte
`ARB-17` à `ARB-23`, désormais **inscrits** (ils étaient absents des documents).

**Statuts à ne pas confondre** : `[DÉCIDÉ]` · `[PROPOSÉ]` · `[À ÉTUDIER]` ·
`[RÉFUTÉ]` · `[SUSPENDU]`. **Aucun élément `[PROPOSÉ]` ou `[À ÉTUDIER]` ne peut
être cité comme décidé** — règle héritée de §21.2, maintenue intégralement.

### §22.4 — Anomalie documentaire A-1 — **close par arbitrage (R14)**

`[MESURÉ]` Les identifiants **`ARB-1` à `ARB-16`** et **`R-A1` à `R-A4`**
n'apparaissent dans **aucun** document du dépôt :

```
grep -rn "ARB-[1-9]\b" docs/*.md     → 0 occurrence
grep -rn "R-A[1-4]"   docs/*.md      → 0 occurrence de décision
git log --all -S"ARB-1" -- docs/    → commit 76e11f3 seulement
```

`[DÉCIDÉ]` **Arbitrage de l'utilisateur (R14) :** l'obligation de retrouver ces
libellés est **explicitement levée**. Il est **interdit** de les inventer et
**interdit** de les faire correspondre artificiellement aux décisions
vérifiables (`Q1`-`Q5`, `S1`-`S4`, `§2`-`§12`), qui gardent leur identité
propre et sont transcrites séparément au registre §1.1-§1.2 bis.

`[DÉCLARÉ]` **Une lacune de traçabilité n'est pas une absence de décision.**
Les décisions fonctionnelles et techniques correspondantes existent dans le
plan technique, le plan fonctionnel, la présente feuille de route, les
documents d'étude et le registre ; elles **restent applicables**, de même que
les arbitrages **ARB-17 à ARB-23** et les consignes du **LOT 1**. Cette
difficulté **n'est plus un motif d'arrêt**.

### §22.5 — Ce qui est périmé dans ce document après R13

`[DÉCLARÉ]` Les énoncés suivants ne sont **plus exacts** :

- §20.1 « prochain chantier É4, non engagé » → **É4 est engagée**, É4-B1 close ;
- §21.4 « prochain chantier É4, non engagé » → idem ;
- `FEUILLE_DE_ROUTE_GENERALE.md` §28.5 « prochain chantier : É4 … Non
  engagé » → **périmé**, remplacé par §29.6.

**Ce qui n'est PAS périmé** : les protections de l'IA (§20.3), les six
conditions d'activation de la purge (§20.4), les interdits (§20.5), la
préparation documentaire de l'agent IA (§21) — **tous restent en vigueur**.

### §22.6 — Point d'arrêt de cette révision

`[DÉCLARÉ]` **LOT 1 en cours.** Aucune branche secondaire. **Aucun push GitHub**
avant validation finale du LOT 1. `kPurgeE1CActivee = false`. Aucun engagement
du LOT 2.

**Fin §22.**

---

## §23 — SAUVEGARDE INTERMÉDIAIRE POUR AUDIT INDÉPENDANT (révision R15, 5 décembre 2026)

> **Nature de cette section.** Elle est une **sauvegarde intermédiaire**, pas une
> clôture. Elle **ne remplace pas** la sauvegarde définitive prévue à la clôture
> du LOT 1. Elle **ne déclare É4 ni terminée, ni stable.**

### §23.1 — Où en est réellement le chantier, sans arrondir

`[MESURÉ]` **2 étapes sur 13** closes : **É0** et **É1** (A, B, C).

`[MESURÉ]` Dans **É4** (LOT 1) :
**É4-B1 close** (`864244c`) · **É4-B2 close** (`d41983f`, `1027a7f`) ·
**É4-B3 EN COURS, NON CLOSE** (`fcef168`, `9261758`, `8a20320`, `53d04b2`) ·
**É4-B4 partielle** (mécanismes écrits, **non branchés** sur `main.dart`) ·
**É4-C NON ENGAGÉE** (engagement suspendu par l'utilisateur) ·
**É4-D NON ENGAGÉE**.

`[DÉCLARÉ]` **É4-B3 n'est pas close.** L'état actuel est un **point
intermédiaire**, commité pour permettre un audit indépendant.

### §23.2 — Ce qui est TERMINÉ et vérifié

| Élément | Preuve | Étiquette |
|---|---|---|
| Ordre d'insertion topologique par le graphe FK réel | `8e56d91`, `10` tests | `[MESURÉ]` |
| Refus non destructif des dépendances hors périmètre, sur **références actives** réelles | `d41983f`, `1027a7f` | `[MESURÉ]` |
| Politique `meta` décidée **par clé** (16 clés, lecteurs/écrivains réels) | `9261758`, `20` tests | `[MESURÉ]` |
| Curseurs remis dans leur **format natif** (JSON pour `e1c`, entier pour `e1b`) | `9261758`, `E4-B3` | `[MESURÉ]` |
| Compatibilité de versions : **3 refus non destructifs avant la première écriture** | `fcef168` | `[MESURÉ]` |
| Vérification de la **structure réelle** de l'instantané (colonnes, types, `NOT NULL`, PK), **limitée au périmètre restauré** | `8a20320` | `[MESURÉ]` |
| Diagnostic **tri-origine** des incohérences, mesures **avant** écriture | `8a20320` | `[MESURÉ]` |
| **Politique ELO décidée sur l'INSTANTANÉ**, plus sur la base locale d'avant remplacement | `53d04b2` | `[MESURÉ]` |
| **Cas C structurellement impossible** (`_politiqueElo` ne retourne jamais `'C'` + `assert`) | `53d04b2` | `[MESURÉ]` |
| **23 tests ciblés É4-B3 verts** | `flutter test test/data/connaissances/e4_b3_metadonnees_test.dart` → `+23` | `[MESURÉ]` |
| **Non-régression large sur `test/data/connaissances/`** | `+406: All tests passed`, `EXIT=0`, `0` ligne `[E]` | `[MESURÉ]` |
| Analyse statique des 2 fichiers modifiés | `No issues found!` | `[MESURÉ]` |

### §23.3 — Ce qui est INTERMÉDIAIRE — et ne doit PAS être lu comme terminé

`[MESURÉ]` **`ARB-27` n'est PAS appliqué.** La distinction restauration
volontaire / retour arrière technique n'existe aujourd'hui que comme
**étiquette de diagnostic** (`rollbackTechnique`, `nature_operation`). Les
**deux** chemins traversent la **même** `_politiqueElo`. Le retour arrière
technique **n'a pas** encore sa politique propre de restitution fidèle.

`[MESURÉ]` **`ARB-26` n'est que partiellement appliqué.** Le diagnostic
tri-origine existe, mais **la classification d'origine n'est pas garantie sur
tous les chemins** : après écriture, un contrôle `foreign_key_check` non vide
**lève** et publie les comptes bruts **sans classer l'origine**. C'est déclaré
comme tel dans le code.

`[MESURÉ]` **`motifRestauration` reste du CODE MORT en production** :
`grep` sur `lib/` et `test/` ne retourne que la documentation
(`bascule_elo.dart` l.267), la valeur par défaut (l.272), le `if` (l.292) et
deux occurrences de test (`bascule_elo_test.dart` l.294, l.301). **Aucun appel
de production ne passe `true`.** Décision R15 : **ne pas l'activer** (§8.5 du
registre).

`[MESURÉ]` **É4-B4 n'est pas démontré.** Les mécanismes (propriété des
connexions par chemin, `etatRestaurationSuspendu`, `exigerEtatSain`) sont
**écrits et testés isolément**, mais `exigerEtatSain` **n'est branché sur aucun
chemin de démarrage**. **Une protection non appelée sur les chemins réels n'est
pas une protection démontrée.**

### §23.4 — Vérifications RESTANT à effectuer (aucune n'est facultative)

1. Rédiger la **matrice de comportement** concise issue du code (§5 du mandat) :
   états légitimes vs incohérences démontrées ; restauration volontaire /
   retour arrière / reprise après interruption.
2. Trancher l'**intégration de `motifRestauration`** : pourquoi il existe, s'il
   doit un jour servir, **sans l'activer aveuglément**.
3. **Appliquer ARB-27** : politique propre au retour arrière technique.
4. Écrire et exécuter les **12 tests indispensables** (§6 du mandat), en
   vérifiant les **décisions réellement prises par `BasculeElo`**, pas seulement
   la conservation d'une chaîne JSON dans `meta`.
5. Compléter les **tests manquants d'É4-B3 §4** (registre vide, registre
   corrompu, frontière 24 h, restauration répétée, retour arrière, reprise).
6. Compléter les **contrôles structurels §6** (FK, UNIQUE, `DEFAULT`, triggers)
   avec compatibilité **démontrée**, pas supposée.
7. **Brancher É4-B4** sur les chemins réels (ARB-19, ordre `main.dart`).
8. **É4-C** — migration additive v4→v5, 8 tables `c56_*` (ARB-25 autorise
   `kVersionSchema` 4→5 ; **engagement suspendu** jusqu'à stabilité démontrée
   du contrat de restauration et du retour arrière).
9. **É4-D** — vérifications §10 + suite complète.
10. Inscrire **ARB-27** et la clarification **ARB-24** au registre — `[FAIT en R15]`.
11. Rapport unique de clôture du LOT 1, avec inventaire des commits depuis
    `9c1929f`.

### §23.5 — État de la suite de tests — ne pas confondre

`[MESURÉ]` **Suite complète : NON EXÉCUTÉE dans cet état.** La référence
historique de **4 755 tests passés / 0 échec / 1 skip historique** date d'É4-B1
(`864244c`) ; elle **n'est pas** reproduite ici et **ne doit pas** être citée
comme valant pour l'état actuel.

`[MESURÉ]` Seules deux exécutions ont été faites sur l'état actuel :
`test/data/connaissances/e4_b3_metadonnees_test.dart` → **23 verts** ;
`test/data/connaissances/` → **406 verts, 0 échec, `EXIT=0`**.

`[DÉCLARÉ]` **La stabilité du périmètre n'est PAS déclarée.** Une
non-régression partielle n'est pas une non-régression générale.

### §23.6 — Ce que cette sauvegarde NE prouve PAS

`[DÉCLARÉ]` Elle ne prouve **ni** la stabilité du contrat de restauration,
**ni** la correction d'ARB-27, **ni** la complétude d'ARB-26, **ni** la
non-régression générale, **ni** la conformité d'É4-B4. Elle est un
**instantané de travail destiné à l'audit**, pas un certificat.

`[DÉCLARÉ]` Les **protections absolues restent en vigueur sans exception** :
`kPurgeE1CActivee = false` ; aucune purge réelle activée ; aucun engagement du
LOT 2 ; aucune modification non autorisée de l'IA, de l'ELO, des règles
financières ou des mécanismes de réinitialisation ; **une seule branche
`main`** ; **aucun push GitHub** ; **aucun force-push** ; **aucune réécriture
d'historique**.

### §23.7 — Point d'arrêt de cette révision

`[DÉCLARÉ]` **Nouvelles modifications SUSPENDUES jusqu'au retour de l'audit
indépendant.** Aucun push GitHub. `main` unique. **É4 non close.**

**Fin §23.**
