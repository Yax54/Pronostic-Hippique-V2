# RM-05 — ADMISSIBILITÉ TEMPORELLE DES COTES PMU

**Date** : 14 décembre 2026
**État testé avant correction** : `50cff50`
**Nature** : correction d'un défaut de la chaîne de production
**Fichier de production modifié** : `lib/services/zone_turf_service.dart` (seul)
**Fichier de production ajouté** : `lib/services/admissibilite_cote_pmu.dart`

---

## 1. Le défaut

`lib/services/zone_turf_service.dart`, dans `_chargerPartants`, lisait la cote
d'un partant ainsi :

```dart
double coteVal = 0.0;
final rapportRef = pm['dernierRapportReference'];
final rapportDirect = pm['dernierRapportDirect'];
if (rapportDirect is Map) {
  coteVal = (rapportDirect['rapport'] as num?)?.toDouble() ?? 0.0;
}
if (coteVal <= 0 && rapportRef is Map) {
  coteVal = (rapportRef['rapport'] as num?)?.toDouble() ?? 0.0;
}
```

Deux propriétés du code d'origine :

1. **le rapport DIRECT est lu en premier** ;
2. **aucun des deux rapports n'est contrôlé en date**, alors que les deux
   portent `dateRapport` (epoch ms).

## 2. Le défaut démontré — et ce qu'il n'était pas

Une première lecture des mesures du corpus brut suggérait que
`dernierRapportDirect` était *par nature* une donnée d'après-course. **C'est
faux**, et la mesure du corpus témoin le démontre.

| Corpus | Nature des captures | `dernierRapportDirect` présent | Postérieur au départ |
|---|---|---|---|
| **témoin** (58 fichiers, 741 partants) | authenticament **avant-course** | **689 / 741** | **0 / 689 (0,00 %)** |
| **brut** (5 336 fichiers, 31 453 partants) | **après-course** | 31 453 / 31 453 | 31 389 / 31 453 (99,80 %) |

`dernierRapportDirect` dans le témoin : médiane **−244,4 min** avant le départ,
minimum −513,1, maximum −25,0. `numPmu1 == numPmu` sur **741 / 741** partants.
`typePari == E_SIMPLE_GAGNANT` sur **100 %** des deux champs (9 686/9 686 en
Référence, 9 711/9 711 en Direct, échantillon de 1 200 fichiers).

⇒ **Le défaut n'est pas la provenance du champ : c'est l'absence de contrôle
temporel.** Une cote directe est parfaitement exploitable si elle était
disponible avant le départ. C'est exactement l'arbitrage retenu.

## 3. La conséquence sur les travaux de recherche

Les recherches (Fable 5.2) n'ont **jamais** consommé la cote que la production
lisait :

| | Source de la cote |
|---|---|
| **Production** (avant correction) | `dernierRapportDirect` d'abord, puis `dernierRapportReference` |
| **Recherche** (`06_jeu_analyse.py:31`) | `dernierRapportReference` uniquement (`coteRef`) |

Écart mesuré sur le **témoin authentique**, même cheval, les deux rapports
présents (**676 couples comparables**) :

- identiques : **61 / 676 (9,02 %)** ;
- directe **plus grande** (plus cher) : 445 / 676 (65,83 %) ;
- directe **plus petite** : 170 / 676 (25,15 %) ;
- ratio directe/référence : médiane **1,056**, quartiles 0,985 / 1,100,
  extrêmes 0,170 / 1,364 ;
- **délai** entre les deux horodatages : médiane **15,5 min** (min 0,4, max 64,7).

⇒ Toute conclusion de recherche portant sur **la cote** décrit la cote de
**référence**. Elle ne décrivait pas la cote effectivement consommée par
l'application, qui était la directe dans 91 % des cas et 15,5 min plus tardive.
Ce constat **n'invalide pas** les conclusions : il précise à quelle donnée elles
s'appliquent. Aucune mesure de recherche n'est reprise ni refaite ici.

## 4. La correction

Nouveau module **`lib/services/admissibilite_cote_pmu.dart`** (additif,
`No issues found!`). Contrôles appliqués à **chacun des deux rapports** :

| # | Contrôle | Verdict si violé |
|---|---|---|
| 1 | le rapport existe et est un objet | `indetermine` |
| 2 | `typePari == E_SIMPLE_GAGNANT` | `exclu` |
| 3 | `numPmu1` cohérent avec le partant | `exclu` |
| 4 | montant présent et `> 0` | `indetermine` |
| 5 | `dateRapport` présent, `> 0`, numérique | `indetermine` |
| 6 | **pas postérieure à l'instant de décision** | `exclu` |
| 7 | **pas postérieure au départ** | `exclu` |
| — | heure de départ indéterminée | `indetermine` |

Trois verdicts distincts — `admissible`, `indetermine`, `exclu` — et **jamais**
de défaut à `admissible` : une absence de preuve n'est pas un refus.

**Ordre métier conservé** : la DIRECTE d'abord, la RÉFÉRENCE en repli, chacune
contrôlée pour elle-même. Une directe inadmissible n'empêche pas une référence
admissible de servir.

### Rectification assumée

Une première version appliquait aussi le **verrou T−10**
(`heureDepart − 10 min`), par analogie avec `admissibilite_temporelle_r.dart`.
**C'était trop strict et cela dégradait le comportement réel** : pour une course
chargée moins de 10 minutes avant son départ — cas courant — toutes les cotes
auraient été écartées, y compris une cote disponible à l'instant du calcul.
Le verrou T−10 est le contrat du pronostic **verrouillé** (ARB-51) ; il n'a pas
à être dupliqué ici. L'arbitrage énonce deux interdits : pas postérieure à
l'instant du calcul, pas postérieure au départ. La borne a été ramenée à cela.

### Aucune cote de substitution

Si aucune des deux n'est admissible, `coteVal` reste **0** et la cote est écrite
**vide** — l'état « donnée indisponible » que `_scoreCote`
(`ia_pronostic_engine.dart:1848`) traite déjà par sa neutralité documentée
(50,0). Aucune moyenne, aucune dernière valeur connue, aucun zéro déguisé.

### Propagation de l'instant réel de départ

`_chargerPartants` recevait `heureDt`, qui vaut **`DateTime.now()`** quand
`heurDepart` est absent (`ts == 0`). L'utiliser comme départ aurait rendu toute
cote de plus de 10 minutes postérieure au « départ ». Un paramètre nominal
`instantDepartReel` porte désormais l'instant **réellement publié**
(`ts > 0 ? ts : null`) ; `null` ⇒ verdict `indetermine`, jamais `exclu`.

## 5. Ce qui n'est pas touché — vérifié

| Élément | État |
|---|---|
| Acquisition réseau (`chargerProgramme`, `_chargerPartants`) | inchangée |
| `PmuParticipant.cote` / `coteDirect` / `coteAffichee` (affichage temps réel) | **inchangé** — test RM05-10 |
| Suivi des cotes toutes les 3 minutes (`CoteTrackerService`) | inchangé — `z63` 21/21 |
| Instantanés T0, `InstantaneT0.cotesT0` (PC-21) | inchangé — test RM05-NR3 |
| Formule `S`, β = 1, λ = 0, 18 coefficients externes | inchangés |
| 19 critères et leurs poids | inchangés |
| Pronostics historiques, apprentissage | aucun recalcul rétroactif |

### Frontière du contrôle : acquisition et relecture

Trois sites construisent un `ZtPartant` :

| Site | Rôle | Contrôle requis |
|---|---|---|
| `zone_turf_service.dart:2366` | **acquisition** (réponse PMU) | **oui — corrigé** |
| `zt_models.dart:235` `fromJson` | **relecture** d'un état persisté | **non** |
| `bet_bottom_sheet.dart:3192` | repli d'affichage, `cote: ''` | **non** (aucune cote) |

Le contrôle s'applique au moment où une donnée est **acquise**, pas quand une
valeur déjà calculée est **relue**. Une cote conservée dans un instantané T0 ou
dans un pronostic enregistré est un fait historique : la revalider serait
exactement le recalcul rétroactif que l'arbitrage interdit (« une cote valide
pour une actualisation ultérieure ne doit jamais remplacer rétroactivement la
cote authentique utilisée à T0 »).

### Chaîne T0 / actualisation / T−10 — vérifiée

`ia_pronostic_engine.dart:678` construit `cotesT0` depuis **`p.cote`**, c'est-à-dire
la cote **réellement consommée** par le calcul, donc désormais la cote admise.
Aucun second chemin ne réinjecte une cote écartée : `_scoreCote`
(`ia_pronostic_engine.dart:1848`) ne reçoit que `p.cote`, et
`ZtPartant.coteDecimale` (`zt_models.dart:438`) ne lit que le même champ.
Le pronostic T0, les actualisations (mêmes objets `ZtPartant`) et le verrou
T−10 partagent donc une seule source de cote, contrôlée en amont.

## 6. Tests

### Ciblés — `test/admissibilite_cote_pmu_test.dart` — **18 / 18**

Les 11 cas exigés, plus les contrôles de cohérence métier :

| Cas | Verdict attendu | Résultat |
|---|---|---|
| 1. directe admissible | retenue | OK |
| 2. directe inadmissible | écartée, motif « postérieure à la décision » | OK |
| 3. repli sur référence admissible | référence retenue | OK |
| 4. deux cotes inadmissibles | `cote == null`, deux motifs | OK |
| 5a/5b/5c. horodatage absent / `0` / non numérique | `indetermine` | OK |
| 5d. départ indéterminé | `indetermine`, **pas** `exclu` | OK |
| 6. postérieure à T0 mais antérieure au départ | exclue à T0, admise à T−20 | OK |
| 7. postérieure à T−10 | **admise** (la borne est le départ) | OK |
| 8. postérieure au départ | exclue | OK |
| `typePari` inattendu / `numPmu1` incohérent | `exclu` | OK |
| montant nul/absent, rapport non-Map | `indetermine`, sans exception | OK |
| 10. `coteAffichee` conserve la préférence directe | non-régression | OK |

### Non-régression chantier 56 — `test/non_regression_rm05_chantier56_test.dart` — **5 / 5**

- **NR1** : la cote de T0 reste celle de T0 après une actualisation (une cote
  valide pour T1 ne remplace jamais rétroactivement celle de T0) ;
- **NR2** : une cote postérieure à T0 est **indisponible** pour T0 ;
- **NR3** : PC-21 — le module ne peut rien écrire dans l'instantané T0 ;
- **NR4** : le verdict est pur (deux appels identiques ⇒ même verdict) ;
- **NR5** : une seule cote servie, **jamais de moyenne**.

### Non-régression étendue — **110 + 215 + 61 + 22 tests**

`z63_articulation_cotes` 21/21, `z63_fraicheur_cache` + `z63_ordre_publication`
19/19, `z63_coherence_cote_cascade`, `v19_b5b_reset_cote`, `b1_a22`, `b2_c`,
`bl3_a23_a24`, `a4_lot1`, `non_regression_rm02`, `a6_partants`, `b2_a`,
`b2_arrivee_structuree`, `b2bis`, `b4_5`, `b4_8`, `e3_4`, `l1_capture_officielle`,
`r1_persistance`, `v31/v31b/v33/v34/v35`, `a6_2b2`, `a6_2b3`,
`audit/chaine_19_criteres_isolate`, `audit/mecanismes_actualisation_mesure`,
`audit/diagnostic_19_criteres_version_ref`, `services/elo_corpus_reel`,
`audit_corpus_19_criteres` : **tous verts**.

## 7. Régression rencontrée, et sa résolution

**Mesure de causalité** : avant la correction, `z63_articulation_cotes_test.dart`
rendait **`+21 All tests passed`** ; après la première version, **`+24 -12`**.
Les 12 échecs étaient donc **causés** par la correction, pas préexistants.

**Cause réelle, en deux temps :**

1. le verrou T−10 appliqué par erreur (voir §4, rectification) ;
2. les fixtures de 6 fichiers de test fabriquaient
   `{'rapport': cote}` — **sans `typePari`, sans `typeRapport`, sans
   `dateRapport`**. Or la source publie ces trois champs dans 100 % des cas
   mesurés. L'ancien code, qui ignorait toute date, tolérait silencieusement des
   fixtures infidèles.

**Résolution** : les fixtures ont été complétées pour reproduire la **forme
réelle** d'un rapport PMU. **Aucune assertion n'a été modifiée** et **aucune
valeur de cote n'a changé** — seule la forme est rendue fidèle. Après quoi :
`z63_articulation_cotes` → **`+21 All tests passed`**, `z63_fraicheur_cache` +
`z63_ordre_publication` → **`+19`**.

Fichiers de fixtures complétés : `z63_articulation_cotes_test.dart`,
`z63_fraicheur_cache_test.dart`, `z63_ordre_publication_test.dart`,
`b1_a22_chaine_reelle_producteur_ia_test.dart`,
`bl3_a23_a24_chaine_terrain_categorie_test.dart`.

**Deux tests passaient pour une mauvaise raison** avant complétion : `b1_a22` et
`bl3_a23` obtenaient un score **sans cote** (50,0 neutre) au lieu du score
attendu avec cote. Ils passent désormais avec la cote réellement servie.

## 8. Dénominateurs — précision exigée

Les deux pourcentages souvent cités ne portent pas sur la même population :

| Mesure | Dénominateur | Valeur |
|---|---|---|
| « 1,93 % des relevés » | **relevés par cheval** du corpus brut | 615 / 31 856 |
| « 52 courses sur 2 614 » | **courses** du corpus brut | 52 / 2 614 (1,99 %) |

`dateRapport` est unique par course dans 293 fichiers sur 300 (7 en portent
deux) et `rapport` diffère par cheval : ce sont **deux populations distinctes**,
non interchangeables. Les deux chiffres sont conservés séparément.

## 9. Effet mesuré de la correction

`scripts/70_admissibilite_cote.py` (corpus de recherche, `resultats/70_admissibilite_cote.log`) :

| Corpus | Partants | Cote changée | Cote vide avant → après |
|---|---|---|---|
| **témoin** (avant-course) | 741 | **0 (0,00 %)** | 52 (7,02 %) → 52 (7,02 %) |
| **brut** (après-course, évalué au départ) | 31 682 | 30 751 (97,06 %) | 2 (0,01 %) → 1 870 (5,90 %) |

⇒ Sur les données **authentiquement avant-course**, la correction **ne change
rien** : 0 / 741. C'est la propriété décisive — elle ne modifie aucun
comportement légitime, et elle écarte 1 868 cotes postérieures à la décision sur
le corpus d'après-course.

## 10. Fichiers

**Production**
- `lib/services/admissibilite_cote_pmu.dart` (nouveau, 328 lignes)
- `lib/services/zone_turf_service.dart` (+66 / −13)

**Tests**
- `test/admissibilite_cote_pmu_test.dart` (nouveau, 18 tests)
- `test/non_regression_rm05_chantier56_test.dart` (nouveau, 5 tests)
- 5 fichiers de fixtures complétés (forme PMU réelle, valeurs inchangées)

**Recherche (hors dépôt)**
- `/home/user/recherche_math/scripts/70_admissibilite_cote.py`
- `/home/user/recherche_math/resultats/70_admissibilite_cote.log`

**Scripts d'intervention**
- `rm05_admissibilite_cote_20261214.py`
- `rm05b_propagation_depart_20261214.py`
- `rm05c_fixtures_rapports_20261214.py`
- `zone_turf_service.avant_rm05.dart.bak` (état antérieur conservé)
