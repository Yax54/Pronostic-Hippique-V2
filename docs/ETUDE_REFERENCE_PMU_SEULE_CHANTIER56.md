# ÉTUDE — RÉFÉRENCE « PMU SEULE » — CHANTIER 56

**Statut : PRINCIPE ARBITRÉ LE 4 DÉCEMBRE 2026 — voir §17.**
Ce document autorise un **instrument d'évaluation interne**. Il n'autorise
**aucune fonctionnalité visible par l'utilisateur**, aucun troisième moteur,
aucun apprentissage.

**Date de rédaction :** 3 décembre 2026.
**Dernière mise à jour :** 4 décembre 2026 (§17 — arbitrages B1 à B5).
**Branche :** `main` uniquement.
**Portée :** documentaire et métrologique. **Aucune ligne de `lib/` modifiée.**

---

## §0 — RÈGLES DE LECTURE

Tags employés dans tout le document :

| Tag | Sens exact |
|---|---|
| `[MESURÉ]` | Valeur obtenue par exécution d'un calcul sur des fichiers réellement présents dans le dépôt, ou par lecture directe du code. Reproductible par la commande citée. |
| `[DÉRIVÉ]` | Conséquence logique ou arithmétique d'une valeur `[MESURÉ]`. Le calcul est montré. |
| `[DÉCLARÉ]` | Affirmation issue d'une décision utilisateur antérieure, non re-mesurée ici. |
| `[HYPOTHÈSE]` | Proposition non prouvée. Ne doit jamais être citée comme un fait. |
| `[NON MESURABLE]` | Aucune donnée du dépôt ne permet de trancher, ni aujourd'hui ni par recalcul. |

**Une mesure porte sur un corpus fini.** Chaque chiffre ci-dessous est accompagné de son
`n` effectif. Aucun chiffre n'est extrapolé au-delà de son corpus.

---

## §1 — OBJET

La question posée est la suivante : **faut-il construire une troisième référence
« PMU seule »**, à comparer à (1) le pronostic IA initial et (2) le pronostic IA + PMU ?

Ce document ne répond pas « oui » ou « non ». Il établit **ce qui est mesuré**, **ce qui
est dérivé**, **ce qui reste hypothétique**, et **ce qui ne peut pas être mesuré
aujourd'hui**. La décision reste ouverte.

---

## §2 — LE FAIT QUI COMMANDE TOUT : LES TROIS RÉFÉRENCES NE SONT PAS INDÉPENDANTES

### §2.1 — Poids bruts des 19 critères `[MESURÉ]`

Relevé par lecture directe du constructeur `IaPoidsAdaptatifs()` et de la table statique
`IaPoidsAdaptatifs.defauts` (`lib/services/ia_memory_models.dart`). Les deux sources
portent **les mêmes 19 valeurs** ; la somme est la même.

| Critère | Poids brut | Origine de la donnée |
|---|---|---|
| forme | 0,25 | performances passées (PMU) |
| gains | 0,13 | `gainsParticipant` (PMU) |
| record | 0,10 | `recordAbsolu` (PMU) |
| **cote** | **0,08** | **`dernierRapportDirect.rapport` — signal de marché** |
| constance | 0,09 | musique (PMU) |
| victoires | 0,04 | `nombreVictoires` (PMU) |
| discipline | 0,02 | course (PMU) |
| distSpec | 0,08 | performances par distance (PMU) |
| jockey | 0,07 | statistiques jockey (PMU) |
| repos | 0,03 | `nbJoursAbsence` (PMU) |
| hippo | 0,04 | statistiques hippodrome (PMU) |
| entraineur | 0,04 | statistiques entraîneur (PMU) |
| elo | 0,05 | ELO interne (calcul propre) |
| terrain | 0,05 | performances par terrain (PMU) |
| **divergence** | **0,04** | **forme vs cote — signal dérivé du marché** |
| poidsRel | 0,03 | `handicapPoids` (PMU) |
| progression | 0,03 | performances (PMU) |
| **mouvCote** | **0,06** | **mouvement de cote — signal de marché** |
| placeDepart | 0,03 | `placeCorde` (PMU) |
| **TOTAL** | **1,26** | |

`[MESURÉ]` La somme des 19 valeurs littérales vaut **exactement 1,26**, et non 1,00.
Elle ne devient 1,00000000 qu'après `clamp()` puis `normaliser()`. Ce n'est pas un
défaut de calcul : c'est un commentaire ancien qui était faux et qui a été corrigé
(BL1-A19). **Aucun poids n'a été modifié.**

### §2.2 — Part réellement issue du marché `[DÉRIVÉ]`

Le calcul est explicite :

- `cote` = 0,08 → **100 % signal de marché** ;
- `mouvCote` = 0,06 → **100 % signal de marché** (dérivé de l'évolution des cotes) ;
- sous-total certain = 0,08 + 0,06 = **0,14**.
- `divergence` = 0,04 → **partiellement** marché : la formule compare `scoreFormeLong`
  à `coteDecimale` ; sans cote elle rend 50,0 (neutre).

Rapporté à la somme brute :

```
0,14 / 1,26 = 11,11 %      (part certaine)
0,18 / 1,26 = 14,29 %      (part certaine + divergence entière)
```

`[DÉRIVÉ]` **Entre 11,1 % et 14,3 % du poids brut de l'IA est déjà un signal de marché.**
Ce n'est pas un ordre de grandeur abstrait : c'est la mesure exacte du recouvrement entre
« l'IA » et « le PMU seul ».

### §2.3 — Conséquence, énoncée sans détour `[DÉRIVÉ]`

Une référence « PMU seule » construite sur les cotes **n'est pas une référence
indépendante de l'IA**. Elle est, au mieux, une **reformulation appauvrie** de ce que
l'IA consomme déjà. Toute comparaison « IA vs PMU seul » qui présenterait l'écart comme
« la valeur ajoutée de l'IA » serait **arithmétiquement fausse**, puisque 11 à 14 % du
score de l'IA *est* le PMU.

Ce point est le plus important du document. Il est mesuré, pas supposé.

---

## §3 — LE CLASSEMENT PAR COTES EXISTE-T-IL DÉJÀ DANS L'IA ?

### §3.1 — Monotonie du critère `cote` `[MESURÉ]`

`lib/services/ia_pronostic_engine.dart:604` :

```dart
static double _scoreCote(String cote) {
  if (cote.isEmpty) return 50.0;
  final c = double.tryParse(cote.replaceAll(',', '.')) ?? 99.0;
  if (c <= 0) return 50.0;
  return (95.0 - 28.0 * math.log(c.clamp(1.0, 999.0))).clamp(10.0, 95.0);
}
```

`[MESURÉ]` Balayage exhaustif de 1,2 à 299,9 par pas de 0,1 : **2 988 points, 0 violation**
de décroissance. La fonction est **strictement décroissante** en cote sur la plage
discriminante.

`[DÉRIVÉ]` **Classer par cote croissante et classer par `_scoreCote` produisent le même
ordre**, à une exception près — les saturations (voir §3.2). Un « classement PMU par
cotes » est donc, pour l'essentiel, **déjà présent** à l'intérieur de l'IA.

### §3.2 — Mais le critère sature, massivement `[MESURÉ]`

Le plancher `10,0` est atteint dès que `95 − 28·ln(c) ≤ 10`, soit `c ≥ 20,82`.

Mesuré sur les **451 cotes directes exploitables** du corpus :

| Zone | Effectif | Part |
|---|---|---|
| au plancher (`c ≥ 20,82`) → score identique **10,0** | 156 | **34,6 %** |
| zone discriminante (`1,00 < c < 20,82`) | 295 | 65,4 % |
| au plafond (`c ≤ 1,00`) | 0 | 0 % |

`[MESURÉ]` Distribution des cotes directes : min **1,2** · p25 **6,6** · médiane **13,0**
· p75 **29,0** · max **394,0** (n = 451).

`[DÉRIVÉ]` **Nuance décisive, et elle corrige une affirmation trop forte.** Le classement
par `_scoreCote` n'est *pas* identique au classement par cote : **plus d'un tiers du champ
(34,6 %) est écrasé sur une valeur unique de 10,0**, donc indiscernable par ce critère.
Un classement « PMU par cotes » **n'est donc pas réductible** au critère de l'IA sur cette
fraction. Il apporte une information que l'IA, telle qu'elle est codée, **jette**.

C'est le seul argument solide en faveur d'une référence PMU distincte — et il ne vient pas
d'une intuition, il vient de la saturation mesurée.

---

## §4 — LA COTE UTILISÉE PAR L'IA EST POST-DÉPART

### §4.1 — Quelle cote entre dans le moteur `[MESURÉ]`

Chaîne complète, vérifiée maillon par maillon :

1. `lib/services/zone_turf_service.dart:1572-1580` — `coteVal` prend
   `dernierRapportDirect.rapport`, et ne se replie sur `dernierRapportReference` **que si
   la valeur directe est ≤ 0** ;
2. `lib/services/zone_turf_service.dart:2226` — `cote: coteVal > 0 ? coteVal.toStringAsFixed(1) : ''`
   alimente `ZtPartant.cote` ;
3. `lib/services/ia_pronostic_engine.dart:282` — `final scoreCote = _scoreCote(p.cote);`
4. `lib/models/zt_models.dart:438` — `coteDecimale => double.tryParse(cote...)`.

`[MESURÉ]` `ZtPartant` **ne possède pas** de champ `coteDirect` (0 occurrence dans
`zt_models.dart`). La distinction `cote` / `coteDirect` n'existe que dans
`lib/models/pmu_models.dart:445-446`, où `coteDirect` n'est lu que par la seule getter
`coteAffichee` (`:464`) — donc **pour l'affichage**, pas pour le pronostic.

`[DÉRIVÉ]` **L'IA pronostique avec la cote directe**, c'est-à-dire la dernière cote
publiée.

### §4.2 — Position temporelle des deux instants `[MESURÉ]`

Appariement des 44 fichiers `_participants.json` aux horaires `heureDepart` des
programmes : **22 courses appariées**, 22 non appariées (dates du 21/11/2026 absentes des
programmes disponibles). Effectif utile : **n = 249 participants**.

| Instant | Médiane (min avant le départ) | p25 | p75 | min | max | Mesures **après** le départ |
|---|---|---|---|---|---|---|
| `dernierRapportReference` | **30,0** | 30,0 | 30,0 | −2,2 | 34,0 | 8 / 249 |
| `dernierRapportDirect` | **−1,0** (soit 1,0 min **après**) | −1,3 | −0,5 | −6,5 | −0,5 | **249 / 249** |

`[MESURÉ]` Écart `direct − référence` : n = 462 · min 0,77 · p25 30,50 · médiane **31,17**
· p75 32,50 · max 51,00 min. Direction **unanime** : 462 « référence avant direct »,
**0** « après », **0** égal.

`[MESURÉ]` Fenêtre du critère R (`lib/services/cote_tracker_service.dart:355-358`) :
`diff >= 0 && diff <= 30` — soit **de 30 minutes avant le départ jusqu'au départ**.

### §4.3 — Ce que cela implique, et c'est grave `[DÉRIVÉ]`

1. La cote consommée par l'IA est **postérieure au départ de la course** dans
   **249 cas sur 249**. Une cote post-départ n'est plus une prévision : c'est un **reflet
   du résultat en cours de formation**.
2. Il n'existe donc **aucun instant pré-départ auquel l'IA produise un pronostic à partir
   d'une cote**. L'« IA initiale à t₀ » dont parle la feuille de route ne peut pas être
   reconstruite depuis les données actuelles.
3. Une référence « PMU seule » définie à **t₀** serait, elle, réellement pré-départ — donc
   **structurellement avantagée ou désavantagée** selon ce que l'on mesure. Comparer
   naïvement « IA à cote directe » et « PMU à t₀ » ne mesurerait pas la qualité des deux
   mécanismes : cela mesurerait **l'écart d'information entre deux instants**.

Ce point rejoint exactement la préoccupation exprimée : ne pas attribuer artificiellement
à l'IA un avantage provenant d'informations disponibles plus tard.

**Point d'honnêteté :** l'affirmation « l'IA utilise la cote directe » est `[MESURÉ]` sur
le chemin `ZoneTurfService → ZtPartant → _scoreCote`. D'autres chemins d'appel existent
(`ia_performance_screen`, `simulation_service`) ; ils n'ont pas été vérifiés un par un
dans cette étude. **La généralisation n'est donc pas revendiquée.**

---

## §5 — DISPONIBILITÉ ET EXPLOITABILITÉ RÉELLES DES COTES

Distinction stricte, parce qu'elle a été confondue une fois :

| Mesure | Direct | Référence |
|---|---|---|
| champ présent (non nul) | **463 / 471** = 98,3 % | **462 / 471** = 98,1 % |
| **valeur numérique > 0** | **451 / 471 = 95,8 %** | **450 / 471 = 95,5 %** |
| sans aucune cote exploitable | — | **20 / 471 = 4,2 %** |

`[MESURÉ]` **12 participants ont le champ présent mais aucune valeur de rapport** — l'objet
existe et ne porte que `typePari`, `typeRapport`, `dateRapport`, `favoris`, `numPmu1`,
`grossePrise`. Exemples relevés : `20112026_R1C5` n° 13, `20112026_R2C5` n° 1.

`[DÉRIVÉ]` **Présence du champ ≠ exploitabilité.** Toute référence bâtie sur « le champ
existe » serait fausse sur 12 cas. La seule base honnête est **valeur > 0**, soit 95,8 %.

`[DÉRIVÉ]` Une référence PMU seule doit donc comporter une **règle explicite** pour
4,2 % de participants sans cote. Cette règle n'est pas neutre : elle décide de ce qu'on
fait d'un cheval dont le marché ne s'est pas exprimé. **Elle n'est pas tranchée ici.**

---

## §6 — PROBABILITÉS IMPLICITES : POURQUOI `1/cote` NE SUFFIT PAS

### §6.1 — Marge mesurée `[MESURÉ]`

Somme des `1/cote` par course, sur les **44 courses** du corpus (cotes directes) :

| Statistique | Valeur |
|---|---|
| minimum | **1,0969** |
| médiane | **1,1533** |
| maximum | **1,1803** |
| moyenne | **1,1525** |

`[DÉRIVÉ]` La somme des inverses de cotes vaut en moyenne **1,1525**, jamais 1. Il y a donc
une **marge de 9,7 % à 18,0 %** (médiane 15,3 %). `1/cote` **n'est pas une probabilité** :
c'est une probabilité **surdimensionnée d'un facteur commun**.

`[DÉRIVÉ]` Deux conséquences opposées, à ne pas confondre :

- pour **classer**, la normalisation est **inutile** : diviser par une constante ne change
  aucun ordre ;
- pour **agréger** (espérance, ROI théorique, probabilité de combinaison), elle est
  **obligatoire**, sinon toute espérance calculée est sous-estimée d'un facteur ~1,15.

C'est le second piège classique de ce type de comparaison, et il est chiffré ici.

### §6.2 — Le piège de la probabilité implicite naïve `[DÉRIVÉ]`

La probabilité implicite normalisée `(1/cᵢ) / Σ(1/cⱼ)` reproduit **exactement** le
classement par cote. Elle n'ajoute **aucune information de rang**. Elle n'ajoute que
l'**échelle**, laquelle n'a d'utilité que pour l'agrégation et le ROI.

`[HYPOTHÈSE]` Une probabilité implicite réellement informative exigerait de **corriger le
biais favori-outsider** (les paris mutuels surchargent les outsiders). Aucune correction de
ce type n'existe dans le dépôt. Elle nécessiterait des données que l'on n'a pas mesurées.
**Statut : à étudier, non disponible.**

---

## §7 — L'ÉVOLUTION DES COTES : LE SEUL GISEMENT RÉELLEMENT NON EXPLOITÉ

### §7.1 — Ce qui est mesuré `[MESURÉ]`

- `nombreIndicateurTendance` est **publié** par le PMU dans les deux rapports.
- Il est **lu 0 fois dans `lib/`** (grep : 0 occurrence). C'est un signal **totalement
  inexploité**.
- Il n'est **pas toujours renseigné** : sur les rapports de référence, **88 / 450 valent
  0,0** (19,6 %) — le champ existe mais ne porte aucune information. Sur les rapports
  directs, 137 / 451 valent 0,0.

`[DÉRIVÉ]` Un signal présent sur ~80 % des partants et jamais consommé est le candidat le
plus sérieux à une référence PMU **authentiquement distincte** de l'IA. C'est le seul
endroit où « PMU seul » pourrait dire quelque chose que l'IA ne dit pas déjà.

`[HYPOTHÈSE]` Sa sémantique exacte n'est **pas documentée dans le dépôt**. La valeur
semble être un pourcentage de variation, mais rien ne le prouve. **Statut : à documenter
avant tout usage.**

### §7.2 — Ce qui existe déjà : le suivi à 3 minutes `[MESURÉ]`

- Cadence : **toutes les 3 minutes**.
- Premier instantané de la fenêtre = `coteDebut` (`cote_tracker_service.dart:581`),
  **persisté** en `SharedPreferences` (`:303-321`), rechargé au démarrage (`:235`).
- Mouvements supprimés au-delà de **6 h** (`nettoyerDonneesPerimees`).
- Fenêtre du critère R : **30 min avant le départ → départ**.

`[DÉRIVÉ]` **Un ancrage pré-départ existe donc déjà** — mais c'est `coteDebut`, la première
cote observée dans la fenêtre de 30 min, **pas** un ancrage à t₀ au sens de la feuille de
route. L'écart entre les deux est de l'ordre de 30 minutes, et il n'est pas comblé.

`[MESURÉ]` Quatre défauts de la chaîne R sont déjà documentés ailleurs (ancre BL3-A22,
consommateur jamais appelé, producteur qui n'écrit rien, donnée absente dans l'isolate
`compute()` — `cote_tracker_service.dart:369-395`). Le critère `mouvCote` pèse 0,06.

`[DÉRIVÉ]` **Il serait malhonnête de proposer une référence « évolution des cotes » sans
dire que le critère existant qui fait déjà cela est partiellement neutralisé.** Construire
une référence sur un mécanisme défaillant reproduirait le défaut.

---

## §8 — CE QUE « PMU SEUL » POURRAIT ÊTRE : TROIS DÉFINITIONS CANDIDATES

Aucune n'est validée. Elles sont proposées pour être **critiquées**, pas adoptées.

### §8.1 — Définition A — « Marché pur, à un instant donné »

Classement des partants par **cote croissante** à un instant unique.

- **Avantage :** zéro paramètre, zéro seuil, entièrement reproductible, aucun risque de
  sur-apprentissage.
- **Défaut majeur :** c'est **déjà** ce que fait le critère `cote` de l'IA (§3.1), à la
  saturation près (§3.2).
- **Verdict :** `[DÉRIVÉ]` **redondant à ~65 %**, informatif sur les 34,6 % écrasés au
  plancher. Faible valeur ajoutée, mais coût nul.

### §8.2 — Définition B — « Marché pur, probabilités implicites normalisées »

`pᵢ = (1/cᵢ) / Σⱼ(1/cⱼ)`, puis classement par `pᵢ` décroissante.

- **Avantage :** fournit une **échelle** utilisable pour l'espérance et le ROI théorique ;
  indispensable si l'on veut comparer des rentabilités.
- **Défaut :** le **rang est identique** à la définition A (§6.2). L'échelle est
  surcote-correctrice uniquement au sens de la marge, pas du biais favori-outsider.
- **Verdict :** `[DÉRIVÉ]` **A et B donnent le même classement.** Choisir B ne se justifie
  que si l'on calcule des espérances.

### §8.3 — Définition C — « Marché enrichi de sa dynamique »

Combinaison, à définir, de : cote de référence (≈ 30 min avant), cote directe, variation,
et éventuellement `nombreIndicateurTendance`.

- **Avantage :** c'est la **seule** définition qui apporte de l'information que l'IA ne
  consomme pas déjà (§7.1).
- **Défaut rédhibitoire actuel :** elle **mélange deux instants** (§4.2). La cote directe
  est post-départ dans 249 cas sur 249. Une telle référence **incorporerait le résultat en
  formation**, ce que la feuille de route interdit explicitement.
- **Verdict :** `[DÉRIVÉ]` **inutilisable en l'état** pour une évaluation honnête. Elle ne
  devient utilisable qu'en **figeant l'instant** — d'où la nécessité des variantes t₀ et
  T−10 (§9).

---

## §9 — LA QUESTION t₀ / T−10 N'EST PAS UN RAFFINEMENT, C'EST UNE NÉCESSITÉ

`[MESURÉ]` Les deux cotes disponibles ne sont **pas au même instant** : médiane 31,17 min
d'écart, direction unanime (462/462).

`[DÉRIVÉ]` Si l'on ne dispose que d'**une** référence PMU, elle sera forcément prise à un
instant, et cet instant sera **soit** comparable à l'IA **soit** non. Il n'y a pas de
troisième possibilité.

Trois configurations, et leurs conséquences :

| Configuration | Ce que la comparaison mesure réellement | Honnêteté |
|---|---|---|
| PMU à **t₀** vs IA à **cote directe** | l'écart de **qualité** + l'écart d'**information** (≈ 30 min de marché) | **FAUSSE** — mélange deux causes |
| PMU à **T−10** vs IA à **cote directe** | idem, écart réduit mais non nul (la directe est post-départ) | **FAUSSE**, moins grossièrement |
| PMU à **t₀** vs IA **à t₀** | la qualité des deux mécanismes, à information comparable | **la seule comparaison valide** |

`[DÉRIVÉ]` **Conclusion : on ne peut pas se contenter d'une seule référence PMU.** Il en
faut **deux** si l'on veut une comparaison honnête : une à t₀ (comparée au pronostic IA
initial) et une à T−10 (comparée au pronostic actualisé). Et il faut que **les deux
pronostics IA soient eux aussi figés à ces deux instants**.

`[MESURÉ]` **Or ce n'est pas le cas aujourd'hui.** `insererPronostic` n'a **qu'un seul
appelant** — `depot_pronostics_externes.dart:385` — et c'est le pronostic **externe**. Le
pronostic IA initial figé **n'existe pas** en base. `M1`, `M2` et `M3` **ne sont donc pas
calculables aujourd'hui**, quelle que soit la référence PMU retenue.

`[DÉRIVÉ]` **Une référence PMU seule ne peut pas être évaluée avant que le verrou du
pronostic initial ne soit levé.** Construire la référence d'abord serait construire un
instrument de mesure pour une grandeur qui n'est pas encore enregistrée.

---

## §10 — RISQUES DE REDONDANCE, CHIFFRÉS

| Risque | Mesure | Verdict |
|---|---|---|
| R1 — le critère `cote` de l'IA est déjà un classement de marché | poids 0,08 + 0,06 + 0,04 = **jusqu'à 14,3 %** du poids brut | **avéré, chiffré** |
| R2 — classement par cote ≡ classement par `_scoreCote` | 0 violation de monotonie sur 2 988 points | **avéré**, atténué par la saturation |
| R3 — la probabilité implicite normalisée n'ajoute aucun rang | identité algébrique | **avéré** |
| R4 — `1/cote` n'est pas une probabilité | overround médian **1,1533** | **avéré** |
| R5 — `coteDirect` est post-départ | **249 / 249** mesures après le départ | **avéré** |
| R6 — la référence PMU mélangerait deux instants | écart médian **31,17 min** | **avéré** |
| R7 — l'IA ne discrimine pas 34,6 % du champ sur la cote | plancher à `c ≥ 20,82` | **avéré — plaidoyer *pour* la référence** |

`[DÉRIVÉ]` **Bilan : six risques de redondance avérés contre un seul argument favorable.**
Cet unique argument (R7) est néanmoins réel et mesuré.

---

## §11 — RISQUES DE BIAIS

| # | Biais | Nature | Statut |
|---|---|---|---|
| B1 | **Non-indépendance** : l'IA contient déjà du marché (11,1–14,3 % du poids) | structurel | `[MESURÉ]` |
| B2 | **Fuite temporelle** : la cote directe est post-départ | structurel | `[MESURÉ]` |
| B3 | **Biais de sélection** : 4,2 % des partants sans cote, dont le traitement n'est pas défini | méthodologique | `[MESURÉ]`, règle non tranchée |
| B4 | **Biais favori-outsider** : les probabilités implicites brutes surchargent les outsiders | statistique | `[HYPOTHÈSE]` — non mesuré dans ce dépôt |
| B5 | **Biais de petite population** : 44 courses, 22 appariables à un horaire | statistique | `[MESURÉ]` |
| B6 | **Non-stationnarité** : un seul meeting (20–21/11/2026), une seule discipline dominante | statistique | `[MESURÉ]` |
| B7 | **Biais d'arrondi** : cotes publiées à une décimale | mesure | `[MESURÉ]` |
| B8 | **Biais de survie** : les courses annulées (7 / 316) sont absentes des participants | structurel | `[MESURÉ]` |

`[HYPOTHÈSE]` **B4 n'est pas anecdotique : c'est le biais qui rendrait une référence PMU
trompeuse en apparence pertinente.** Un modèle qui suit les cotes brutes hérite de tous
leurs défauts. Rien dans ce dépôt ne permet de le quantifier aujourd'hui.
`[NON MESURABLE]` en l'état.

---

## §12 — CONDITIONS NÉCESSAIRES À UNE COMPARAISON ÉQUITABLE

Ces conditions ne sont pas des souhaits : chacune découle d'une mesure ci-dessus.

| # | Condition | Pourquoi elle est exigée |
|---|---|---|
| C1 | **Mêmes courses** pour les trois références | sinon les écarts mesurent des populations différentes |
| C2 | **Même instant** pour chaque paire comparée (t₀ vs t₀, T−10 vs T−10) | sinon on mesure 31 min de marché (§9) |
| C3 | **Même règle de traitement des 4,2 % sans cote**, appliquée aux trois | sinon le taux de couverture diffère (§5) |
| C4 | **Normalisation identique** de toute probabilité implicite | sinon l'overround 1,1533 pollue l'espérance (§6.1) |
| C5 | **Même mise unitaire** pour tout ROI théorique | sinon les ROI ne sont pas comparables |
| C6 | **Même source de résultat officiel** pour les trois | sinon les cibles diffèrent |
| C7 | **Aucun recalcul rétroactif** | sinon on réécrit l'histoire ; la cadence 3 min ne recalcule jamais (§7.2) |
| C8 | **Aucune information post-course** dans une référence pré-course | sinon fuite (§4.2) |
| C9 | **Séparation stricte apprentissage / évaluation** | sinon l'évaluation est un apprentissage déguisé |
| C10 | **Traçabilité** : instant, version de poids, empreinte | sinon non reproductible |
| C11 | **Reproductibilité** : même corpus, même code, même sortie | sinon invérifiable |
| C12 | **Incertitude statistique déclarée** | sinon un écart sur 22 courses est présenté comme une preuve |

`[MESURÉ]` Sur C12 : le corpus appariable compte **22 courses** et **249 participants**.
`[DÉRIVÉ]` À cette taille, **aucun écart de performance modéré ne peut être déclaré
significatif**. Toute conclusion de cette forme serait une affirmation sans preuve.

---

## §13 — INTÉRÊT POUR CHAQUE OUTIL

| Outil | Intérêt d'une référence PMU seule | Réserve |
|---|---|---|
| **Laboratoire IA** (`simulation_screen`, `roi_value_screen`, `ia_performance_screen`) | moyen — fournit un **plancher de comparaison** : « l'IA fait-elle mieux que suivre le marché ? » | n'a de sens qu'après C2 et C12 |
| **Statistiques générales** | faible en l'état — sans règle pour 4,2 % et sans normalisation, les agrégats seraient biaisés | conditions C3, C4 |
| **Outils de diagnostic** | **élevé** — un écart systématique entre IA et marché **localise** un défaut de critère | demande C1, C9 |
| **Analyse d'erreurs** | **élevé** — les courses où le marché a raison et l'IA tort sont les plus instructives | — |
| **Détection de dérive** | moyen — si l'IA s'écarte du marché sans gain, c'est une dérive détectable | — |
| **Simulation / ROI** | **élevé** — le seul usage où la normalisation (C4) est indispensable | C4, C5 |
| **Futur agent IA indépendant** | **élevé** — lui donne un point d'ancrage externe pour juger les deux pronostics | ne doit pas devenir un troisième moteur |
| **Troisième pronostic visible dans l'app** | **faible et risqué** | voir §14 |

---

## §14 — FAUT-IL UN TROISIÈME PRONOSTIC VISIBLE DANS L'APPLICATION ?

`[DÉRIVÉ]` **Non, pas en l'état.** Trois raisons, toutes mesurées :

1. **Il ne serait pas indépendant** (§2) : jusqu'à 14,3 % du poids de l'IA est déjà du
   marché. L'afficher comme un « avis distinct » serait **trompeur pour l'utilisateur**.
2. **Il serait temporellement incohérent** (§4.2) : à cote directe, il est post-départ ;
   à t₀, il n'est pas comparable à l'IA actuelle.
3. **Il violerait l'interdiction d'un troisième moteur de pronostic** sans décision
   explicite.

`[HYPOTHÈSE]` Une **mention** informative du type « le marché donnait X en favori » est en
revanche sans danger : c'est de l'affichage de donnée, pas un pronostic. **Statut : à
arbitrer, non validé.**

---

## §15 — CE QUE CETTE ÉTUDE NE PROUVE PAS

- Elle **ne prouve pas** que la référence PMU est inutile. Elle prouve qu'elle serait
  **redondante à 65 %** et **informatique sur 34,6 %** (§3.2, §10).
- Elle **ne prouve pas** que l'IA est meilleure ou moins bonne que le marché. La
  comparaison est **impossible aujourd'hui** : `Cᵢ(t₀)` n'existe pas (§9).
- Elle **ne prouve pas** que `nombreIndicateurTendance` est un bon signal. Elle prouve
  qu'il est **inexploité** et **non documenté** (§7.1).
- Elle **ne prouve pas** que le biais favori-outsider existe dans ce corpus. Elle le
  déclare **hypothétique et non mesuré** (§11, B4).
- Elle **ne prouve pas** que le chemin `ZoneTurfService → ZtPartant → _scoreCote` est le
  seul chemin de calcul. **Un seul chemin a été vérifié** (§4.3).
- Elle **ne tranche aucune** des questions qu'elle instruit.

---

## §16 — POINT D'ARRÊT

**Aucune fonctionnalité visible n'est autorisée par ce document.**

Ce qui est **acquis** : les mesures des §2 à §7, reproductibles sur le corpus du dépôt.

Ce qui **reste ouvert au 3 décembre 2026** : la décision d'instruire ou non une
référence PMU seule, sa définition, son instant, sa règle pour les 4,2 % sans cote,
et son éventuel affichage.

> ⚠️ **Ce §16 est conservé tel quel pour mémoire.** Il décrit l'état du 3 décembre.
> Les arbitrages du 4 décembre sont consignés au §17 et **prévalent** sur lui.

---

## §17 — ARBITRAGES RENDUS LE 4 DÉCEMBRE 2026 (B1 À B5)

> Les cinq arbitrages ci-dessous sont des **décisions utilisateur**. Ils sont
> `[DÉCLARÉ]` : ils ne sont ni mesurés ni dérivés ici. Chaque fois que je les
> rattache à une mesure, la mesure est citée avec sa section d'origine.

### §17.1 — B1 : le principe est RETENU, sous quatre bornes

**Décision `[DÉCLARÉ]`** — Une référence « PMU seule » est retenue comme
**instrument d'évaluation interne** du chantier 56. Elle est bornée par quatre
interdictions cumulatives :

| # | Interdiction | Formulation exacte |
|---|---|---|
| 1 | **Ce n'est pas un troisième moteur de pronostic** | elle n'alimente ni `ZoneTurfService`, ni `partantsParRang`, ni aucun `scoreIA`. Elle produit un *classement de contrôle*, jamais un *pronostic*. |
| 2 | **Aucun apprentissage** | elle ne touche ni la descente de gradient, ni les poids (Σ = 1,26), ni l'ELO, ni la mémoire IA, ni aucune des 19 blessures protégées. Elle est **lecture seule** sur les cotes. |
| 3 | **Invisible dans les écrans normaux** | elle ne doit apparaître ni dans la fiche de course, ni dans l'écran de pronostic, ni dans les notifications. Usage confiné aux outils de laboratoire et de diagnostic. |
| 4 | **Aucun mécanisme de fusion nouveau** | on n'ajoute ni pondération, ni moyenne, ni arbitrage entre « IA » et « marché ». Le classement par cotes est calculé, il n'est pas hybridé. |

**Justification de l'utilité, sans la surévaluer** `[DÉRIVÉ]` : le §13 établit que
l'intérêt est **élevé** pour le diagnostic et l'analyse d'erreurs, **moyen** pour la
détection de dérive, et **faible et risqué** pour un affichage utilisateur (§14).
L'instrument est donc retenu **là où il est utile**, et récusé là où il ne l'est pas.

### §17.2 — B2 : quatre repères temporels, pour le futur Bloc 2

**Décision `[DÉCLARÉ]`** — Toute comparaison future devra nommer explicitement son
repère temporel. Quatre repères sont retenus :

| Repère | Instant | Ce qu'il mesure | Disponibilité `[MESURÉ]` |
|---|---|---|---|
| **T1 — t₀** | ouverture / première cote connue | le marché « initial », comparable à l'IA initiale | **inexistant en base** (§9) |
| **T2 — T−10** | 10 minutes avant le départ | le marché « stabilisé » | **inexistant en base** (§9) |
| **T3 — cote directe** | dernier relevé avant départ | le marché « final » | **existant**, c'est la cote utilisée par l'IA (§4.1) |
| **T4 — post-départ** | après le départ | **aucune valeur prédictive** ; sert uniquement au contrôle de conformité temporelle | existant, mais **à ne pas utiliser en évaluation** |

`[DÉRIVÉ]` Le §4.2 démontre que la cote consommée par l'IA est **post-départ**. Une
comparaison honnête au repère T3 est donc **temporellement cohérente avec l'IA**,
mais **inutilisable comme preuve de compétence prédictive** : l'information du
départ y est déjà contenue. Seuls T1 et T2 autoriseraient une évaluation
prédictive, et **ni l'un ni l'autre n'est stocké** (§9).

> **Ce que cela impose au Bloc 2** : avant toute conclusion de performance, il
> faudra soit **constituer** T1/T2, soit **déclarer** que la comparaison porte sur
> T3 et n'a donc **pas** de valeur prédictive. Il n'y a pas de troisième voie.

### §17.3 — B3 : « PMU seule » = classement par cotes croissantes — et ma thèse de redondance est retirée

**Définition retenue `[DÉCLARÉ]`** — « PMU seule » désigne le **classement des
partants par cote croissante** (favori = cote la plus basse), au repère temporel
choisi selon §17.2. Rien d'autre. Pas de normalisation cachée, pas de score
composite.

**`[RECTIFICATION]` — ma thèse de « redondance à 65 % » est retirée.**
Le §2.2 l'avait dérivée d'une lecture du poids du critère `cote`. Or le §3.2
`[MESURÉ]` établit que **le critère `cote` sature** : 34,6 % des partants
occupent la valeur plancher. Autrement dit, pour plus d'un tiers du corpus,
le critère `cote` **ne discrimine plus rien**.

`[DÉRIVÉ]` Conséquence que j'aurais dû tirer plus tôt : **le classement par
cotes croissantes et le classement induit par `_scoreCote` ne coïncident pas**
sur la zone saturée. Ils peuvent donc produire des ordres différents, et
l'un n'est pas une copie de l'autre. La « redondance » que j'annonçais comme
un fait était au mieux une **hypothèse sur la zone non saturée**, non mesurée.
Elle ne doit plus être citée comme un argument.

**Ce qui subsiste, en revanche** `[MESURÉ]` : le §2.1 montre que les trois
références **partagent une source commune** (les cotes PMU). Ce partage n'est
pas une redondance de classement, c'est une **dépendance de source** : il
interdit de présenter les trois références comme trois avis indépendants
(§14, raison 1). Cette objection-là **reste valable**, et elle suffit à
justifier le maintien de l'instrument **hors de tout écran utilisateur**.

### §17.4 — B4 : cotes post-départ — conformité temporelle, pas diagnostic de dysfonctionnement

**Décision `[DÉCLARÉ]`** — Sur les cotes post-départ, la position est simple et
ne doit pas être durcie : **vérifier la conformité temporelle**, rien de plus.

- On **constate** un fait : le dernier relevé de cote consommé est postérieur au
  départ (§4.2, `[MESURÉ]`).
- On **vérifie** un point unique : que l'instant du relevé est bien celui
  déclaré, et que la chaîne de lecture ne mélange pas des repères.
- On **ne conclut pas** à un dysfonctionnement. Un relevé post-départ n'est pas
  en soi une faute : c'est une **propriété du flux PMU**, pas une erreur de
  conception prouvée.

**Interdit** `[DÉCLARÉ]` : transformer cette observation en « défaut confirmé »,
en régression, ou en argument pour modifier le moteur. Aucune correction n'est
autorisée sur cette base.

### §17.5 — B5 : ce que le §17 change dans le corpus documentaire

| Affirmation antérieure | Statut au 4 décembre 2026 |
|---|---|
| « La référence PMU serait redondante à 65 % » | **RETIRÉE** (§17.3) — fragilisée par la saturation mesurée au §3.2 |
| « Un troisième pronostic visible est dangereux » | **MAINTENUE** (§17.1 borne 3, §17.2, §14) |
| « L'IA et le marché partagent une source » | **MAINTENUE et reformulée** : dépendance de source, pas redondance de classement (§17.3) |
| « La cote utilisée est post-départ » | **MAINTENUE comme fait**, requalifiée en **constat de conformité**, pas en diagnostic (§17.4) |
| « t₀ / T−10 sont nécessaires à une évaluation prédictive » | **MAINTENUE** (§17.2) |
| « Une évaluation par cotes a un intérêt de diagnostic » | **MAINTENUE**, bornée au §13 |

### §17.6 — Ce que le §17 ne prouve pas

- Il **ne prouve pas** que l'instrument PMU seule sera statistiquement
  exploitable : le corpus appariable reste de **22 courses / 249 participants**
  (§12, C12). Aucun écart modéré n'y sera significatif.
- Il **ne prouve pas** que le classement par cotes est « meilleur » que l'IA :
  aucune mesure de performance n'est faite dans ce document.
- Il **ne fournit pas** T1 ni T2 : ils n'existent pas (§9).
- Il **n'autorise aucune** ligne de code. À ce jour, **aucune implémentation**
  de la référence PMU seule n'existe dans `lib/`.

**Fin du document.**
