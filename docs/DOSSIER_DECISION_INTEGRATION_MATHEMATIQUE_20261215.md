# DOSSIER DE DÉCISION ET D'INTÉGRATION MATHÉMATIQUE — 15/12/2026

**DOCUMENT PRINCIPAL.** C'est le document que le modèle économique doit suivre. Il remplace, pour tout ce qu'il
contredit, `docs/V6_MESURES_ET_RESULTAT_NEGATIF_20261214.md` (voir §2) et la valeur β = 0,0620 de
`docs/ARB_A11_PROBABILITES_CALIBREES_20261214.md` (voir D2).

**Rien n'est activé.** Aucune ligne du moteur, de l'apprentissage, des seuils ou des paris n'a été modifiée. Toutes les
recommandations touchent des éléments protégés (poids IA, descente de gradient, seuils) : leur intégration demande votre
décision explicite.

Étiquettes : `[MESURÉ]` chiffre lu dans un journal cité · `[DÉRIVÉ]` calculé à partir de chiffres mesurés ·
`[LECTURE DE CODE]` · `[HYPOTHÈSE]` · `[NON MESURABLE]` avec les données disponibles.
`*` = intervalle de confiance à 95 % (rééchantillonnage des journées) excluant zéro.

---

## 0. Ce qu'il faut savoir avant de lire

### 0.1 Les cinq conclusions

1. **Remplacer la descente de gradient par V6 (logit conditionnel) est justifié.** Trois épreuves indépendantes donnent le
   même résultat : TOP1 +2,5 à +3,6 points, TOP3 +5,6 à +6,6 points, log-loss −0,09 à −0,12, intervalles excluant zéro.
2. **Ce gain vient presque entièrement d'un repondérage vers le marché.** V6 porte la cote de 7 % à 35 % du score. Sans
   les critères `cote` et `divergence`, le même modèle tombe à 20,2 % de TOP1, sous les poids par défaut actuels.
3. **L'IA ne bat pas le marché PMU à T−30 et ne lui ajoute rien de démontrable.** Dans les trois épreuves, le marché seul
   fait aussi bien ou mieux en log-loss.
4. **Aucune sélection de paris n'a un rendement officiel positif démontré.** Tous les ROI mesurés aux dividendes
   officiels sont négatifs ou ont un intervalle qui contient zéro.
5. **Les seuils actuels décident sur une grandeur qui ne prédit pas la réussite.** Le « score affiché » du premier est
   presque sans lien avec le taux de réussite ; la probabilité calibrée l'est nettement.

### 0.2 Réserve sur la provenance des résultats

Deux exécutions ont écrit en parallèle dans `outils/finalisation_fable_20261215/` pendant cette mission. L'exécution
qui rédige ce rapport (identifiant `b1c2bd0e1108`) a écrit les scripts `g40` à `g44` et `g50`. Elle n'a **pas** écrit
`f40_criteres_externes.py`, les compléments de `f20` et `f30` (sections « COMPLÉMENT 1 à 4 » et « 6 à 11 ») ni trois
fichiers JSON de `resultats/`. Pour `f_lib.py` (version actuelle), `f10_matrice_v6.py`, `f30_calibration_seuils.py` et
la partie initiale de `f20`, l'attribution à l'une ou l'autre exécution n'est pas établie.

**Limite des contrôles.** Les scripts `g4x` recalculent les chiffres par un code distinct, mais avec la même
bibliothèque (`g_lib.py`, copie de `f_lib.py`). La fidélité de cette bibliothèque repose sur un seul fait : `f10` §0
retrouve les trois chiffres publiés de la recherche d'origine (TOP1 20,43 % / 23,49 % / 26,33 %). Une erreur commune à
la bibliothèque ne serait pas détectée par ces contrôles.

| Résultat de l'autre exécution | Contrôle fait ici | Statut |
|---|---|---|
| f20 complément 3 (sens inverse X0 → X1) | recalculé par `g40` §A : chiffres identiques | vérifié |
| f20 complément 4 (paramètres réunis) | recalculé par `g41` §C : identiques | vérifié |
| f30 §7 (variable de décision) | recalculé par `g41` §B : 29,6 / 33,0 / 39,9 / 49,8 % contre 29,6 / 32,9 / 39,9 / 49,8 % | vérifié |
| f30 §2 (recalage SP, CG, CP, par simulation) | recalculé par énumération exacte (`g41`, `g42`) : écarts ≤ 0,035 sur a et b | vérifié |
| f40 poids porté (2 chiffres) | recalculé par `g40` §G : identiques | vérifié sur 2 chiffres |
| f40 champs externes, discipline | code lu en entier, non recalculé | **lu, non recalculé** |
| f20 complément 1 (règle actuelle partant des poids V6) | code lu, non recalculé | **lu, non recalculé** |
| f30 §4, §6, §9, §10 (objectifs, cascade, espérance) et recalages Tiercé / Quarté+ | code lu, non recalculé | **lu, non recalculé** |
| `f_lib.py` modifié à 14:54 (paramètre `w0` ajouté) | différence lue : 2 lignes, comportement par défaut inchangé | fidélité conservée |

Chaque chiffre « lu, non recalculé » est signalé comme tel là où il est employé.

### 0.3 Corpus

| | X1 (estimation) | X0 (confirmation) |
|---|---|---|
| Période | 01/10 → 14/12/2026 | 01/08 → 30/09/2026 |
| Courses / partants / journées | 2 746 / 33 216 / 75 | 2 044 / 23 165 / 61 |
| Courses à cote de référence admissible | 2 585 | 1 999 |
| Dividendes officiels Simple Gagnant / Placé | 2 746 / 2 746 | 2 044 / 2 042 |

- Inventaire et empreintes : `outils/finalisation_fable_20261215/INVENTAIRE_CORPUS_X0_X1.txt` `[MESURÉ]`.
- Données : archive privée hors dépôt `CORPUS_X0_X1_ET_RESULTATS_finalisation_20261215.tar.gz`
  (74 680 348 octets, sha256 `1ac9ca4191ab3d20332f73125aa8a95359f73d1aedfc9eb8d10702f7de523eab`).
- **X0 est rétrospectif.** Il précède X1 dans le temps et n'avait jamais servi. Une estimation sur X1 appliquée figée à
  X0 est une épreuve indépendante des paramètres, pas une confirmation prospective. La méthode a été choisie avant
  d'ouvrir X0 ; le test en sens inverse (X0 → X1) a été ajouté ensuite.
- **Admissibilité de la note `cote`.** Dans le rejeu, elle est construite sur la cote de référence T−30 : 0 paire
  ordonnée à l'envers sur 38 355 (X1) et 25 391 (X0) ; corrélation de rang 0,96 avec la cote T−30 contre 0,82 avec la
  cote finale `[MESURÉ, contrôle du 15/12]`.

### 0.4 Limites qui s'appliquent à tout le dossier

- **Instant de la cote.** Toutes les mesures emploient la cote à T−30 (médiane 30 minutes avant le départ). Le pronostic
  de production est gelé à T₀. Si T₀ est antérieur à T−30, la cote y est moins informative et les performances seront
  plus faibles. L'écart est `[NON MESURABLE]` : les corpus n'ont qu'un relevé de cote avant course.
- **ELO.** Dans le rejeu, l'ELO est reconstruit à l'intérieur de chaque corpus. Sa note est très resserrée
  (écart-type 2,5 à 2,7 points sur 100) et son coefficient varie de +0,16 à +0,45 selon la moitié de corpus `[MESURÉ]`.
- **Historique.** `perfdet` ne conserve que 5 courses passées par cheval.
- **Deux critères sont constants dans le rejeu** (`entraineur`, `mouvCote` : 50 pour 100 % des partants). Leur poids
  n'est pas estimable ici.
- **`constance` ne lit pas la musique par V-M3** : `_scoreConstance` passe par `_extrairePositions` (ancienne lecture).
  Le commit `1cba7aa` annonce une lecture unique ; ce n'est pas le cas pour ce critère `[LECTURE DE CODE]`. Non corrigé.

---

## 1. Configuration complète recommandée pour l'IA de production

| Élément | Recommandation | Catégorie |
|---|---|---|
| Formule de score | `S_i = Σ_k w_k · x_ik` (19 critères, notes 0-100), inchangée | CONSERVER |
| Apprentissage | V6 : logit conditionnel pénalisé, a priori gaussien livré, mise à jour hebdomadaire séquentielle | RETENIR |
| Descente de gradient actuelle, apprentissage par discipline, gel par corrélation | à retirer au profit de V6 | REJETER |
| Poids initiaux | tableau D1 « réunis » (4 790 courses) | RETENIR |
| Bornes des poids (`projeter`) | inchangées | CONSERVER |
| Élargissement des bornes, coefficients négatifs | non | CONFIRMATION NÉCESSAIRE / REJETER |
| Probabilité de victoire | `p_i = softmax(β · S_i)`, β = 0,0871 | RETENIR |
| β = 0,0620 | valable pour les seuls poids par défaut ; caduc avec V6 | REJETER |
| β variable selon le nombre de partants | non confirmé sur X0 | REJETER |
| Probabilités des paris | Harville, puis recalage logistique à 2 paramètres par type de pari (D3) | RETENIR |
| Harville sans recalage | surestime de 8 à 11 points | REJETER |
| Variable de décision des paris | probabilité recalée du pari, à la place du score affiché | RETENIR |
| Valeur des seuils | seuil = cible de réussite déjà fixée par l'application (30 / 35 / 50 / 35 / 45 / 40 %) | RETENIR |
| Ajustement adaptatif ±2 des seuils | devient sans objet | REJETER |
| Poids porté | formule conservée ; poids au plancher par V6 ; ni inversion ni règle par discipline | CONSERVER |
| Critère « discipline » | conservé, libellé corrigé (ARB-A5) | CONSERVER |
| Formule S, β = 1, λ = 0, gel T₀ | inchangés | CONSERVER |
| 18 coefficients externes | restent désactivés | CONSERVER |
| Mouvement de cote à T−30 | aucun apport démontré | REJETER |
| Gain entre T₀ et T−10 | non mesurable ; protocole en D8 | CONFIRMATION NÉCESSAIRE |

---

## 2. Corrections des conclusions antérieures

Document concerné : `docs/V6_MESURES_ET_RESULTAT_NEGATIF_20261214.md`. Scripts : `outils/75_v6_ablation_cote.py`,
`outils/76_v6_au_dela_du_marche.py`.

| Erreur | Cause | Ancien chiffre | Chiffre corrigé |
|---|---|---|---|
| Marché trop fort | `coteDir` (cote finale, postérieure au départ) lue à la place de `coteRef` pour 30 378 / 30 378 partants | log-loss 1,96141 ; TOP1 29,67 % (846 courses) | log-loss 2,0872 ; TOP1 27,45 % (787 courses admissibles, même épreuve) `[MESURÉ f10]` |
| ROI faux | `gain += cote − 1` puis `net = gain − mise` : mise des gagnants déduite deux fois ; calcul sur la cote, pas sur le dividende | — | ROI officiels : tableaux D1 |
| Critères périmés | six critères modifiés depuis le 13/12 : forme (47,3 % des partants), elo (44,1 %), distSpec (28,2 %), progression (18,7 %), divergence (16,2 %), victoires (2,3 %) | — | matrice refaite sur critères corrigés (f10) |

Conséquences sur le document du 14/12 :

- **§3.2 « le marché seul bat V6 »** : reste vrai avec la cote admissible, mais l'écart est plus petit. Log-loss
  V6 projeté − marché : +0,036* (épreuve d'origine), +0,024* (X0), +0,017* (X1 en sens inverse).
- **§3.4 « nos critères n'ajoutent rien au marché »** : la conclusion subsiste. Sur X0, marché + score V6 :
  Δlog-loss −0,003 [−0,007 ; +0,001] ; marché + 15 critères : −0,005 [−0,012 ; +0,002] `[MESURÉ f20]`.
- **§5 redondance `divergence` ↔ `cote`** : la corrélation intra-course vaut +0,55, mais `divergence` garde un
  coefficient net à cote donnée (z = 9,0 sur X1, 8,6 sur X0) et son retrait coûte +0,021* de log-loss sur X0
  `[MESURÉ g40 §F]`. Elle n'est pas redondante.
- **§6 résultats financiers** : chiffres à ne plus citer. La conclusion « aucun modèle n'est rentable » subsiste.
- Effet des six critères corrigés, à apprentissage égal : log-loss −0,010* sans apprentissage ; −0,000 sous
  l'apprentissage actuel ; −0,005 [−0,011 ; +0,001] sous V6 `[MESURÉ f10]`. L'effet est faible.

---

## 3. Décisions

Chaque fiche suit les 15 rubriques demandées.

### D1 — Moteur et apprentissage · **RETENIR V6**

1. **Fonctionnement actuel.** `_apprendreParGradient` (`ia_memory_service.dart` l. 4628) déplace les poids selon la
   discrimination `(moyenne des bons − moyenne des mauvais)/100` ; `_apprendreParDiscipline` (l. 4970) fait de même par
   discipline ; `_detecterCorrelationsCriteres` (l. 5192) gèle les critères corrélés à 0,85 ou plus ; `projeter`
   (`ia_memory_models.dart` l. 1128) ramène les poids dans leurs bornes.
2. **Défaut démontré.** La règle actuelle converge vers `cote` 40 %, `forme` 30 %, `distSpec` 12 %, le reste au plancher.
   Partie des poids V6, elle les dégrade : déplacement de 53 points de poids en 5 jours, TOP3 −4,9* points et log-loss
   +0,088* par rapport aux mêmes poids laissés figés `[lu, non recalculé — f20 complément 1]`.
3. **Solutions comparées** (mêmes courses, mêmes critères) :

   | Épreuve | Courses | Écart V6 projeté − apprentissage actuel |
   |---|---|---|
   | Épreuve d'origine, préquentiel | 847 | TOP1 +3,54 [+0,65 ; +6,22]* ; TOP3 +5,55* ; TOP5 +3,31* ; log-loss −0,092 [−0,115 ; −0,067]* |
   | X1 → X0, paramètres figés | 2 044 | TOP1 +2,50 [+1,26 ; +3,79]* ; TOP3 +6,61* ; TOP5 +6,26* ; log-loss −0,117 [−0,130 ; −0,102]* |
   | X0 → X1, paramètres figés | 2 746 | TOP1 +3,64 [+2,20 ; +5,12]* ; TOP3 +5,94* ; TOP5 +5,17* ; log-loss −0,110 [−0,128 ; −0,093]* |

   Niveaux absolus `[MESURÉ f20, g40]` :

   | | TOP1 | TOP3 | TOP5 | Concordance | Log-loss | ROI SG | ROI SP |
   |---|---|---|---|---|---|---|---|
   | **X0** — poids par défaut | 22,16 | 51,22 | 68,59 | 0,6734 | 2,2087 | −17,1 % | −12,6 % |
   | X0 — apprentissage actuel | 23,87 | 54,99 | 73,39 | 0,7049 | 2,1410 | −17,8 % | −10,3 % |
   | X0 — **V6 projeté (poids de X1)** | 26,37 | 61,59 | 79,65 | 0,7487 | 2,0241 | −20,7 % | −7,5 % |
   | X0 — V6 coefficients libres | 27,84 | 62,33 | 80,19 | 0,7539 | 2,0032 | −14,3 % | −7,1 % |
   | X0 — marché T−30 (1 999 courses) | 28,41 | 62,43 | 80,24 | 0,7549 | 1,9995 | −12,7 % | −5,3 % |
   | **X1** — poids par défaut | 22,32 | 47,20 | 67,37 | 0,6727 | 2,2777 | −12,3 % | −14,1 % |
   | X1 — apprentissage actuel | 24,51 | 52,40 | 71,63 | 0,7057 | 2,2062 | −12,9 % | −10,2 % |
   | X1 — **V6 projeté (poids de X0)** | 28,15 | 58,34 | 76,80 | 0,7434 | 2,0960 | −8,5 % | −6,6 % |
   | X1 — V6 coefficients libres | 27,28 | 59,21 | 77,06 | 0,7463 | 2,0824 | −12,7 % | −5,6 % |
   | X1 — marché T−30 (2 585 courses) | 27,85 | 59,57 | 76,98 | 0,7480 | 2,0788 | −11,5 % | −7,7 % |

   ROI aux dividendes officiels, 1 € sur le premier du classement. L'écart de ROI SG entre V6 et l'apprentissage actuel
   n'est significatif dans aucune épreuve (−3,0 [−10,9 ; +4,5] ; +4,45 [−2,7 ; +11,4]).

4. **Formule recommandée.**
   - Estimation : `θ̂ = argmax_θ Σ_courses [ θ·x_g − ln Σ_j exp(θ·x_j) ] − ½ (θ−θ₀)ᵀ (P₀ + ρI) (θ−θ₀)`, avec
     `x = notes/10`, `g` le gagnant, somme sur les partants `j` de la course.
   - Résolution : Newton. Gradient `Σ (y−p)·x − (P₀+ρI)(θ−θ₀)` ; hessienne `Σ_courses Var_p(x) + P₀ + ρI`. La fonction
     est concave : l'optimum est unique.
   - Poids : `w = projeter( θ⁺ / Σθ⁺ )`, `θ⁺ = max(θ, 0)`.
   - Mise à jour séquentielle (chaque semaine, sur les seules courses de la semaine) : `θ₀ ← θ̂`,
     `P₀ ← P₀ + Σ_courses de la semaine Var_p(x)`.
5. **Paramètres numériques** (`resultats/g_parametres_finaux.json`, bloc `reunis`, 4 790 courses) :

   | Critère | θ₀ (par 10 points) | z | Poids initial | Poids par défaut actuel | Bornes |
   |---|---|---|---|---|---|
   | forme | +0,01328 | +0,9 | 6,19 % | 21,13 % | [5 ; 55] |
   | gains | +0,01515 | +2,3 | 4,95 % | 10,99 % | [4 ; 40] |
   | record | +0,03091 | +4,3 | 3,72 % | 8,45 % | [3 ; 35] |
   | cote | +0,33824 | +35,4 | 35,53 % | 6,76 % | [5 ; 40] |
   | constance | +0,00967 | +0,9 | 3,72 % | 7,61 % | [3 ; 25] |
   | victoires | +0,04426 | +4,2 | 4,65 % | 3,38 % | [1 ; 15] |
   | discipline | −0,00772 | −0,6 | 1,24 % | 1,69 % | [1 ; 10] |
   | distSpec | −0,00332 | −0,3 | 0,54 % | 5,82 % | [0,5 ; 18] |
   | jockey | +0,01749 | +1,6 | 1,59 % | 5,09 % | [0,5 ; 15] |
   | repos | +0,02396 | +3,5 | 2,18 % | 2,18 % | [0,5 ; 8] |
   | hippo | −0,00556 | −0,3 | 0,54 % | 2,91 % | [0,5 ; 10] |
   | entraineur | 0 | — | 0,54 % | 2,91 % | [0,5 ; 8] |
   | elo | +0,25166 | +4,0 | 10,00 % (plafond) | 3,64 % | [0,5 ; 10] |
   | terrain | +0,00551 | +0,5 | 0,54 % | 3,64 % | [0,5 ; 10] |
   | divergence | +0,14005 | +13,3 | 8,00 % (plafond) | 2,91 % | [0,5 ; 8] |
   | poidsRel | −0,01781 | −1,0 | 0,54 % | 2,18 % | [0,5 ; 7] |
   | progression | +0,18427 | +4,0 | 8,00 % (plafond) | 2,18 % | [0,5 ; 8] |
   | mouvCote | 0 | — | 0,54 % | 4,36 % | [0,5 ; 12] |
   | placeDepart | +0,10452 | +2,6 | 7,00 % (plafond) | 2,18 % | [0,5 ; 7] |

   - ρ = 0,01. Les résultats sont identiques à 4 décimales pour ρ entre 0,0001 et 1 ; la plus petite valeur propre de
     l'information vaut 149,6 `[MESURÉ g40 §C]`. ρ ne sert qu'à rendre le système inversible pour les critères constants.
   - `P₀` : matrice 19 × 19, clé `reunis.information` du même fichier.
   - Convergence : arrêt quand le plus grand pas est inférieur à 10⁻⁹ ; plafond de 100 itérations ; 6
     itérations observées sur X1 en partant de θ = 0 `[MESURÉ, contrôle du 15/12]`.
   - Fréquence : hebdomadaire. Sur X0, par rapport aux poids figés, Δlog-loss −0,0016* (quotidienne), −0,0014*
     (hebdomadaire), −0,0011* (mensuelle) ; ΔTOP1 non significatif `[MESURÉ g40 §D]`. Le rythme compte peu.
   - La mise à jour séquentielle donne les mêmes poids que la relecture de tout l'historique (écart 0,000 point)
     `[MESURÉ g42 §B]`. Elle ne demande de conserver que θ₀ (19 nombres) et P₀ (361 nombres) : elle est compatible avec
     `_maxPronostics = 600`.
6. **Avant / après.** Voir rubrique 3.
7. **Effectifs.** 847, 2 044 et 2 746 courses ; estimation finale sur 4 790 courses et 56 381 partants.
8. **Incertitudes.** Intervalles ci-dessus. Écart moyen entre les poids projetés estimés sur X1 et sur X0 : 0,85 point ;
   maximal : 3,65 points (`jockey`). Corrélation des θ entre X1 et X0 : 0,898.
9. **Niveau de preuve.** Élevé pour TOP1, TOP3, TOP5, log-loss et Brier (trois épreuves concordantes, deux périodes).
   Nul pour le rendement financier.
10. **Limites et risques.** Celles du §0.4. Le modèle devient dépendant du marché : cote et divergence pèsent 43,5 % du
    score. Sans elles, V6 libre tombe à TOP1 20,16 % et log-loss 2,2355 sur X0 `[MESURÉ g40 §F]`.
11. **Recommandation.** Remplacer les trois mécanismes actuels par V6. Livrer θ₀ et P₀ comme état initial de toute
    installation neuve : ce sont des paramètres estimés sur des données publiques, pas un apprentissage personnel migré.
    Sans paramètres livrés, V6 démarre moins bien (log-loss 2,064 sur X0 contre 2,024) `[MESURÉ g40 §D]`.
12. **Fichiers et fonctions.** `lib/services/ia_memory_service.dart` : `_apprendreParGradient`,
    `_apprendreParDiscipline`, `_detecterCorrelationsCriteres`. `lib/services/ia_memory_models.dart` : valeurs par défaut
    de `IaPoidsAdaptatifs`, `projeter`. `lib/services/recherche/variantes_mathematiques.dart` :
    `estimerCoefficientsParVraisemblance` (l. 164), `poidsPositifsNormalises` (l. 221).
13. **Instructions.**
    a. Étendre `estimerCoefficientsParVraisemblance` : paramètres `theta0` et `p0` (matrice), retour de θ et de
       l'information `Σ Var_p(x)`.
    b. Créer un état persistant unique { θ₀, P₀, date de dernière mise à jour, nombre de courses intégrées }.
    c. Remplacer l'appel de la descente de gradient par : une fois par semaine, estimer sur les courses terminées de la
       semaine, mettre à jour θ₀ et P₀, puis `poids = projeter(θ⁺/Σθ⁺)`.
    d. Supprimer les poids par discipline et le gel par corrélation : un seul jeu de poids.
    e. Lever la garde VM-18 pour ce seul consommateur de production.
    f. Ne pas toucher aux bornes de `projeter`.
14. **Tests indispensables.** (i) Sur un jeu fixe de courses, l'estimateur Dart rend θ à 10⁻⁶ près du script
    `g41_placement_et_parametres.py`. (ii) `projeter(θ⁺/Σθ⁺)` appliqué au θ₀ du tableau rend les poids du tableau à
    10⁻⁴ près, de somme 1. (iii) Deux mises à jour séquentielles successives égalent une estimation unique sur les deux
    semaines réunies, à 10⁻³ près. (iv) Un critère constant reçoit θ = 0 sans division par zéro. (v) Une semaine sans
    course terminée laisse l'état inchangé.
15. **Conséquences.** β passe de 0,0620 à 0,0871 (D2). Les seuils sur le score affiché perdent leur sens (D4). Les écrans
    qui montrent l'évolution des poids, le diagnostic de convergence et les poids par discipline doivent être adaptés.
    Les protections « poids IA », « descente de gradient » et « Σ poids bruts = 1,26 » sont à lever explicitement.

**Sous-décision D1-b — coefficients libres ou poids sans bornes · CONFIRMATION NÉCESSAIRE.**
Retirer les bornes améliore la log-loss dans les deux sens : −0,021* (X1 → X0) et −0,014* (X0 → X1) `[MESURÉ g42 §A]`.
Mais TOP1 se contredit (+1,27* puis −0,73, non significatif), le ROI SG aussi (+5,5* puis −4,1), et l'épreuve d'origine
donnait TOP1 −1,65*. Sans bornes, `elo` monterait à 20-24 % du score alors que son coefficient est instable (§0.4).
Les signes négatifs, eux, n'apportent rien : « libre − sans bornes » vaut 0,000 de log-loss dans les deux sens → **REJETER**
les coefficients négatifs. Preuve manquante pour élargir les bornes : un troisième corpus postérieur au 14/12, d'au moins
1 800 courses, où l'écart de TOP1 aurait le même signe que l'écart de log-loss `[DÉRIVÉ : écart-type apparié ≈ 0,30 par
course ; 1 764 courses pour détecter 0,02 de log-loss à 80 % de puissance]`.

### D2 — Probabilité de victoire (ARB-A11) · **RETENIR β = 0,0871**

1. **Actuel.** `kBetaSoftmaxRecherche20261213 = 0,0620` (`variantes_mathematiques.dart` l. 18), préparé, non branché.
2. **Défaut.** Cette valeur a été estimée pour les poids par défaut. Avec les poids V6, la valeur optimale est 0,0871.
3. **Comparées.** β unique ; β fonction du nombre de partants ; β par tranche de champ.
4. **Formule.** `p_i = exp(β·S_i) / Σ_j exp(β·S_j)` sur les partants de la course, `S` = score brut aux poids V6.
5. **Paramètres.** β = 0,0871 (X1 hors échantillon, 5 blocs de journées) ; 0,0865 (X0 seul) ; 0,0871 (réunis) `[MESURÉ]`.
   β dépend du jeu de poids : 0,0601 pour les poids par défaut, 0,0515 pour l'état de l'apprentissage actuel.
6. **Avant / après.** Sur X0, log-loss 2,0241 ; ECE 1,06 point. β(N) − β unique : +0,000 [−0,002 ; +0,003] → non confirmé.
7. **Effectifs.** 2 746 courses (estimation), 2 044 (confirmation).
8. **Incertitude.** β varie de 0,0865 à 0,0871 entre les deux périodes.
9. **Preuve.** Élevée pour la valeur de β. Voir limite ci-dessous pour le favori.
10. **Limite.** **La probabilité du premier est trop optimiste.** Prévu − observé : +1,8* point (X1 hors échantillon),
    +4,5* (X0), +2,3* (X1 en sens inverse). Le marché normalisé présente le même défaut (+1,7* et +3,1*)
    `[MESURÉ g40 §B]`. Un β unique ne corrige pas cela ; le recalage de D3 le réduit sans l'annuler.
11. **Recommandation.** β = 0,0871 pour toute probabilité de victoire. Pour décider d'un pari, employer la probabilité
    recalée de D3, jamais `p` brute.
12. **Fichiers.** `variantes_mathematiques.dart` (`probabilitesVictoire`, l. 25) ; `diagnostic_probabilites_ia.dart` ;
    `panneau_diagnostic_probabilites.dart`.
13. **Instructions.** Remplacer la constante ; la lier au jeu de poids (β est invalide si les poids changent de
    nature). **Recalibrer** β et les (a, b) de D3 sur une fenêtre d'au moins 2 000 courses terminées : c'est l'ordre de
    grandeur des échantillons sur lesquels ces paramètres ont été trouvés stables (2 044 et 2 746) ; une fenêtre plus
    courte n'a pas été étudiée. Déclencheur : l'écart prévu − observé du premier dépasse deux erreurs-types
    (`0,9/√n` : 3,7 points pour 600 courses) `[DÉRIVÉ]`. Le rythme (mensuel, proposé) n'a pas été étudié.
14. **Tests.** Somme des `p` d'une course = 1 ; course à un partant → 1 ; valeurs de référence sur 3 courses fixes.
15. **Conséquences.** Tout écran qui affiche une probabilité ou une espérance. Ne jamais confondre ce β avec le β = 1 du
    chantier 56 (formule S).

### D3 — Probabilités des paris, Harville · **RETENIR Harville + recalage ; REJETER Harville brut**

1. **Actuel.** `probabilitesPaiementPlace` (`variantes_mathematiques.dart` l. 46) applique le modèle de Harville
   (Plackett-Luce) : après le premier, les chevaux restants gardent leurs probabilités relatives. Usage : diagnostic du
   Laboratoire seulement.
2. **Défaut démontré.** Harville brut surestime fortement les paris à plusieurs places. Sur X0, premier IA payé au
   Placé : prévu 67,9 %, observé 56,5 % ; deux premiers IA dans les trois premiers : prévu 35,4 %, observé 27,6 %
   `[MESURÉ g41, énumération exacte]`.
3. **Solutions comparées** (X0, 2 042 à 2 044 courses, paramètres figés de X1) :

   | Événement | Observé | Harville brut | Harville atténué | Harville + recalage |
   |---|---|---|---|---|
   | 1er IA payé au Simple Placé | 56,5 % | 67,9 % · ECE 11,42 · LL 0,7037 | 61,4 % · ECE 5,42 · LL 0,6692 | 56,7 % · ECE 2,06 · LL 0,6614 |
   | 2 premiers IA aux 2 premières places | 13,6 % | 15,7 % · ECE 3,45 · LL 0,3780 | 13,4 % · ECE 1,91 · LL 0,3764 | 12,3 % · ECE 2,81 · LL 0,3765 |
   | 2 premiers IA dans les 3 premiers | 27,6 % | 35,4 % · ECE 7,88 · LL 0,5698 | 28,3 % · ECE 2,73 · LL 0,5505 | 25,9 % · ECE 3,19 · LL 0,5529 |

   ECE en points ; LL = log-loss binaire. « Atténué » : au rang k, probabilités ∝ `p^λk` parmi les chevaux restants,
   λ₂ = 0,81, λ₃ = 0,66 (estimés sur X1 ; valeurs optimales a posteriori sur X0 : 0,84 et 0,65).
4. **Formule.** `P_B = σ( a_B + b_B · logit(H_B) )`, où `H_B` est la probabilité de Harville exacte de l'événement B
   calculée à partir de `p = softmax(β·S)`, et `σ` la fonction logistique.
5. **Paramètres** (X1 hors échantillon ; `H_B` borné à [10⁻⁴ ; 1 − 10⁻⁴]) :

   | Événement B | a | b | Source |
   |---|---|---|---|
   | SG : le 1er IA gagne | −0,2673 | 0,7851 | g42, exact |
   | SP et G+P : le 1er IA est payé au Placé (3 places si ≥ 8 inscrits, 2 si 4 à 7) | −0,2214 | 0,5898 | g42, exact |
   | CG : les 2 premiers IA aux 2 premières places | −0,5130 | 0,8600 | g42, exact |
   | CP : les 2 premiers IA dans les 3 premiers | −0,6801 | 0,6508 | g42, exact |
   | Tiercé, critère de l'application : ≥ 2 des 3 premiers IA dans les 3 premiers | −0,3182 | 0,7657 | f30, simulation, non recalculé |
   | Trio réel : les 3 premiers IA dans les 3 premiers | −0,9219 | 0,7639 | f30, simulation, non recalculé |
   | Quarté+, critère de l'application : ≥ 3 des 4 premiers IA dans les 4 premiers | −0,5743 | 0,7663 | f30, simulation, non recalculé |

6. **Avant / après.** Tableau de la rubrique 3.
7. **Effectifs.** Estimation : 2 746 courses. Confirmation : 2 044.
8. **Incertitudes.** Après recalage, le quintile le plus élevé reste sous-prévu pour les couplés (CP : prévu 42,0 %,
   observé 48,0 %).
9. **Preuve.** Élevée pour le rejet de Harville brut. Moyenne pour le choix entre recalage et atténuation : le recalage
   est meilleur pour le Placé, l'atténuation légèrement meilleure pour le Couplé Placé ; aucun ne domine.
10. **Limites.** Les trois dernières lignes viennent d'une simulation à 3 000 tirages (écart moyen avec l'énumération
    exacte : 0,4 à 0,7 point, lu dans f30 §11). À ré-estimer par énumération exacte avant intégration.
11. **Recommandation.** Harville exact + recalage par type de pari. Deux nombres par pari, estimables par régression
    logistique simple.
12. **Fichiers.** `variantes_mathematiques.dart` ; `diagnostic_probabilites_ia.dart` ;
    `laboratoire/diagnostic_probabilites_cohorte.dart`.
13. **Instructions.** Ajouter `probabiliteRecalee(typePari, h)` ; table des (a, b) à côté de β, dans le même objet de
    calibration daté ; recalibration mensuelle commune (D2 rubrique 13).
14. **Tests.** Monotonie de `P_B` en `H_B` ; valeurs de référence (`resultats/references_plackett_luce.json`, à
    revalider) ; `P_SP = 0` quand moins de 4 inscrits.
15. **Conséquences.** D4 emploie ces probabilités. Le panneau « Espérance de rendement net » (PC-21) doit employer
    `P_B` recalée, pas Harville brut.

**Vocabulaire à ne jamais confondre** (à reprendre tel quel dans l'application) :

| Grandeur | Définition | Unité |
|---|---|---|
| Score IA | `S = Σ w·x` | points (0-100) |
| Probabilité de victoire | `p = softmax(β·S)` | % |
| Probabilité de placement | `H_SP` : le cheval finit dans les places payées | % |
| Probabilité de paiement | `P_B` recalée : le pari B est payé | % |
| Probabilité de bénéfice | probabilité que le dividende dépasse la mise ; égale à la probabilité de paiement sauf dividende ≤ 1 | % |
| Espérance de rendement net | `P_B × dividende attendu − 1` ; **non validée** (voir D4, rubrique 10) | % de la mise |
| Gain officiel | `dividende officiel − mise`, connu après la course | € |

### D4 — Les sept seuils décisionnels (ARB-RM4) · **RETENIR une variable de décision probabiliste, seuil = cible**

1. **Actuel.** `cascadeRecommandation` (`recommandation_pari_service.dart` l. 275) compare le **score affiché** du premier
   à sept seuils (`ia_memory_models.dart`) : SG 80, G+P 50, SP 65, CG 75, CP 60, Tiercé 35, Quarté 80. Ordre : CG → CP →
   SG → G+P → SP → G+P → Tiercé → abstention. `ajusterSeuil` déplace chaque seuil de ±2 pour rapprocher le taux de
   réussite d'une cible (SG 30 %, G+P 35 %, SP 50 %, CG 35 %, CP 45 %, Tiercé 40 %, Quarté+ 35 %).
2. **Défauts démontrés.**
   - Le score affiché ne prédit presque pas la réussite. Sur X0, corrélation de rang avec « le premier gagne » : +0,080
     (apprentissage actuel) et +0,019 (poids V6). La probabilité du premier atteint +0,187 et +0,214
     `[MESURÉ g44 ; identique à f30 §7]`.
   - À poids égaux, retenir les 10 % de courses où la variable est la plus haute donne, en gagnants : 31,6 % (score
     affiché) contre 40,4 % (probabilité) sous l'apprentissage actuel ; 34,5 % contre 49,8 % sous les poids V6
     `[MESURÉ g44]`.
   - Avec les poids V6, le score affiché du premier dépasse 80 dans 95,1 % des courses : les sept seuils cessent de
     trier `[MESURÉ g44]`.
   - La cascade actuelle conseille un Couplé Gagnant dans 52,8 % des courses, pour 9,9 % de réussite et une cible de
     35 % ; elle ne s'abstient jamais `[lu, non recalculé — f30 §9]`.
3. **Solutions comparées.** (a) seuils actuels ; (b) mêmes seuils avec poids V6 ; (c) probabilité recalée avec seuils
   réglés pour retenir la même part de courses ; (d) probabilité recalée avec seuil égal à la cible.
4. **Règle recommandée.** Conseiller le pari B si et seulement si `P_B ≥ c_B`, où `c_B` est la cible de réussite que
   l'application fixe déjà pour B. Ordre de la cascade inchangé. Aucune valeur nouvelle n'est introduite : le seuil est
   la cible.
5. **Valeurs et méthode.**

   | Seuil | Règle actuelle | Règle recommandée | Équivalent en Harville brut |
   |---|---|---|---|
   | Simple Gagnant | score ≥ 80 et cote ≤ 8 | `P_SG ≥ 0,30` et cote ≤ 8 | ≥ 0,323 |
   | Gagnant+Placé | score ≥ 50, cote connue | `P_SG ≥ 0,30` et cote > 8 ; sinon `P_SP ≥ 0,35` | — |
   | Simple Placé | score ≥ 65 | `P_SP ≥ 0,50` | ≥ 0,593 |
   | Couplé Gagnant | équilibre et score ≥ 75 | `P_CG ≥ 0,35` | ≥ 0,469 |
   | Couplé Placé | équilibre et score ≥ 60 | `P_CP ≥ 0,45` | ≥ 0,676 |
   | Tiercé | score ≥ 35 | `P_T3 ≥ 0,40` | à calculer après ré-estimation exacte |
   | Quarté | sans effet décisionnel (BL1-A15) | inchangé, sans effet | — |

6. **Résultats** (X0, poids V6 de X1 figés, dividendes officiels) `[MESURÉ g42 §C]` :

   | Pari | Part des courses retenues | Réussite observée [IC 95 %] | Réussite prévue | ROI officiel [IC 95 %] |
   |---|---|---|---|---|
   | Simple Gagnant, `P ≥ 0,30` | 37,2 % (761) | 34,7 % [31,6 ; 37,6] | 37,9 % | −20,4 % [−28,3 ; −12,3] |
   | Simple Placé, `P ≥ 0,50` | 69,7 % (1 424) | 61,3 % [59,2 ; 63,5] | 61,7 % | −7,5 % [−11,5 ; −3,7] |
   | Couplé Gagnant, `P ≥ 0,35` | 1,3 % (26) | 46,2 % [28,6 ; 65,2] | 42,7 % | 8 paris à dividende connu : non concluant |
   | Couplé Placé, `P ≥ 0,45` | 5,5 % (113) | 63,7 % [53,8 ; 72,5] | 54,1 % | −2,1 % [−34,1 ; +29,0] (38 paris) |

   Pari unique conseillé par course, cascade ordinaire `[MESURÉ g43]` :

   | | Actuelle (f30 §9, non recalculé) | Recommandée |
   |---|---|---|
   | Simple Gagnant | 790 courses · 30,3 % | 649 courses · 33,0 % [30,2 ; 35,8] |
   | Gagnant+Placé | 49 · 34,7 % | 614 · 45,6 % [41,7 ; 49,5] |
   | Simple Placé | 42 · 54,8 % | 665 · 56,5 % [52,6 ; 60,2] |
   | Couplé Gagnant | 1 079 · 9,9 % | 26 · 46,2 % |
   | Couplé Placé | 23 · 30,4 % | 87 · 62,1 % [51,4 ; 71,7] |
   | Abstention | 0 % | 0,1 % |
   | Réussite d'ensemble | 19,7 % | 45,9 % |
   | ROI officiel d'ensemble | non calculé | −15,1 % |

   Chaque type atteint sa cible sur X0. Deux réserves sur ce tableau : la colonne « Actuelle » cumule l'apprentissage
   actuel et les seuils actuels, la colonne « Recommandée » cumule les poids V6 et la nouvelle règle (deux changements
   à la fois) ; et la colonne « Recommandée » ne reprend ni les branches Quinté+/Quarté+, ni le Tiercé, ni la garde
   « équilibre », alors que la colonne « Actuelle » compte 61 courses dans ces branches.
7. **Effectifs.** Recalage : 2 746 courses. Application : 2 044.
8. **Incertitudes.** Intervalles ci-dessus. Les couplés reposent sur 26 et 113 courses.
9. **Preuve.** Élevée pour le défaut de la variable actuelle. Élevée pour SG et SP sous la nouvelle règle. Faible pour
   CG et CP (petits effectifs).
10. **Limites et risques.**
    - **Aucun rendement positif n'est démontré.** Aux sélections les plus strictes (10 % des courses), aucun intervalle
      de ROI officiel n'est au-dessus de zéro `[lu — f30 §6]`.
    - **L'espérance calculée `p × cote − 1` n'indique pas un pari rentable.** Les chevaux d'espérance calculée positive
      ont un rendement officiel de −7 % à −54 % `[lu, non recalculé — f30 §10]`.
    - La règle ôte presque tous les Couplés Gagnants : `P_CG ≥ 0,35` n'est vrai que dans 1,3 % des courses. Avec une
      cible de 35 %, c'est la conséquence arithmétique ; le maximum observé sur 100 courses ou plus est 28,2 %
      `[lu — f30 §4]`.
    - Le repli « Gagnant+Placé si `P_SP ≥ 0,35` » capte 30 % des courses. Sans lui, l'abstention monte à 30,2 % et la
      réussite d'ensemble reste 46,0 % `[MESURÉ g43]`.
11. **Recommandation.** Changer la variable de décision, une seule fois, pour les sept seuils ensemble : ce n'est pas
    sept bascules mais un seul remplacement. Garder les cibles actuelles. Supprimer l'ajustement ±2 : le seuil étant la
    cible, il n'a plus rien à régler ; la justesse est entretenue par la recalibration mensuelle de β et des (a, b).
12. **Fichiers.** `recommandation_pari_service.dart` (`cascadeRecommandation`, `_cascadeBrut`, `ParametresCascade`) ;
    `ia_memory_models.dart` (seuils, `ajusterSeuil`) ; `ia_memory_service.dart` (cibles l. ≈ 7154-7194,
    `_estBonConseilParType`).
13. **Instructions.** Passer à la cascade les probabilités recalées au lieu des scores affichés ; remplacer chaque
    comparaison `score ≥ seuil` par `P_B ≥ cible_B` ; remplacer la garde « équilibre » des couplés par `P_CG` / `P_CP` ;
    garder `coteSimpleGagnantMax = 8` ; retirer l'appel à `ajusterSeuil`.
14. **Tests.** Sur un jeu fixe de courses, la cascade Dart rend le même pari que `g43_cascade_cibles.py` ; une course
    sans cote connue ne reçoit ni SG ni G+P ; `P_B` juste sous la cible → pari suivant de la cascade.
15. **Conséquences.** Le nombre de paris par type change fortement (tableau). Les statistiques « réussite par type » et
    le calendrier IA ne sont comparables avec l'historique qu'en marquant la date de rupture. Les tickets Mes Paris et
    les moteurs financiers officiels ne sont pas touchés.

**Objectifs de réussite réalistes** (X0, part des courses retenues 100 / 75 / 50 / 25 / 10 %) `[lu — f30 §4 ; ligne SG
recalculée par g41 : 29,6 / 33,0 / 39,9 / 49,8]` :

| Pari | 100 % | 75 % | 50 % | 25 % | 10 % |
|---|---|---|---|---|---|
| Simple Gagnant | 26,3 | 29,6 | 33,0 | 39,3 | 49,0 |
| Simple Placé, Gagnant+Placé | 56,5 | 60,7 | 64,0 | 69,2 | 76,1 |
| Couplé Gagnant | 13,6 | 15,5 | 18,4 | 22,4 | 29,1 |
| Couplé Placé | 27,5 | 31,0 | 35,3 | 41,8 | 54,9 |
| Tiercé (≥ 2 sur 3) | 52,0 | 57,6 | 62,9 | 72,2 | 81,4 |
| Quarté+ (≥ 3 sur 4) | 41,2 | 46,5 | 52,8 | 66,3 | 84,7 |

### D5 — Les 19 critères · **CONSERVER les 19 formules ; pondération par V6**

Aucune formule de critère n'est modifiée. Tableau définitif `[MESURÉ g40 §F, g41 §C]` :

| Critère | Concordance X1 / X0 | Part à la valeur la plus fréquente | z seul X1 / X0 | z dans V6 (réunis) | Poids recommandé | Constat |
|---|---|---|---|---|---|---|
| cote | 0,741 / 0,750 | 38,8 % | +43,3 / +37,5 | +35,4 | 35,53 % | porte l'essentiel ; retrait : log-loss +0,120* |
| divergence | 0,634 / 0,641 | 36,4 % | +24,2 / +21,3 | +13,3 | 8,00 % (plafond) | information propre ; retrait : +0,021* |
| elo (V-E1) | 0,572 / 0,563 | 62,2 % | +17,1 / +14,0 | +4,0 | 10,00 % (plafond) | utile mais coefficient instable (§0.4) |
| progression | 0,541 / 0,535 | 18,2 % | +8,1 / +6,2 | +4,0 | 8,00 % (plafond) | z +4,0 sur X1, +1,4 sur X0 |
| placeDepart | 0,519 / 0,510 | 79,3 % | +7,5 / +3,6 | +2,6 | 7,00 % (plafond) | z +3,0 sur X1, +0,5 sur X0 : fragile |
| victoires | 0,587 / 0,596 | 60,0 % | +19,2 / +18,5 | +4,2 | 4,65 % | confirmé dans les deux périodes |
| record | 0,535 / 0,545 | 67,6 % | +8,2 / +8,6 | +4,3 | 3,72 % | confirmé |
| repos | 0,544 / 0,534 | 5,5 % | +8,4 / +5,3 | +3,5 | 2,18 % | z +3,9 sur X1, +0,8 sur X0 |
| gains | 0,594 / 0,592 | 8,3 % | +15,0 / +13,0 | +2,3 | 4,95 % | faible une fois le reste connu |
| forme (V-M3) | 0,617 / 0,612 | 11,8 % | +21,9 / +18,4 | +0,9 | 6,19 % (≈ plancher 5 %) | redondant : retrait sans effet (0,0000) |
| constance | 0,610 / 0,603 | 9,8 % | +19,5 / +16,1 | +0,9 | 3,72 % | corrélé à forme (+0,79) ; hors V-M3 |
| jockey | 0,542 / 0,553 | 77,1 % | +10,9 / +12,1 | +1,6 | 1,59 % | poids 0,54 % sur X1, 4,19 % sur X0 |
| distSpec | 0,604 / 0,604 | 11,6 % | +18,3 / +16,3 | −0,3 | 0,54 % (plancher) | corrélé à forme (+0,62) ; rien de propre |
| discipline (ARB-A5) | 0,515 / 0,516 | 66,4 % | +3,6 / +3,3 | −0,6 | 1,24 % | équivaut à « un record existe » |
| terrain | 0,518 / 0,521 | 73,6 % | +6,0 / +5,4 | +0,5 | 0,54 % (plancher) | rien de propre |
| hippo | 0,511 / 0,509 | 65,2 % | +4,8 / +3,9 | −0,3 | 0,54 % (plancher) | rien de propre |
| poidsRel (ARB-RM1) | 0,471 / 0,473 | 75,4 % | −7,7 / −6,3 | −1,0 | 0,54 % (plancher) | orienté à l'envers ; voir ci-dessous |
| entraineur | 0,500 / 0,500 | 100 % | — | — | 0,54 % (plancher) | constant dans le rejeu : non estimable |
| mouvCote | 0,500 / 0,500 | 100 % | — | — | 0,54 % (plancher) | constant dans le rejeu : non estimable |

- **Normalisation.** Notes sur 0-100, divisées par 10 pour l'estimation ; aucune standardisation par critère.
- **Redondances** (corrélations intra-course, X1) : constance ↔ forme +0,79 ; distSpec ↔ forme +0,62 ;
  divergence ↔ cote +0,55 ; distSpec ↔ constance +0,53.
- **Retrait groupé.** Retirer ensemble les huit critères sans coefficient significatif dans les deux périodes
  (constance, discipline, distSpec, jockey, hippo, terrain, poidsRel, gains) change la log-loss sur X0 de
  +0,0007 [−0,0017 ; +0,0030]. Ils n'apportent rien de mesurable, et leur retrait non plus : **les conserver** évite
  une rupture des scores sans coût.
- **Corrections déjà intégrées (V-M3, V-E1, divergence, forme, distance, progression) : CONSERVER.** Effet à
  apprentissage égal : log-loss −0,010* sans apprentissage, −0,005 [−0,011 ; +0,001] sous V6 `[MESURÉ f10]`.
- **`entraineur` et `mouvCote`** : poids de production non estimables par rejeu → **CONFIRMATION NÉCESSAIRE**. Preuve
  manquante : valeurs réelles de ces notes en production ; les obtenir en journalisant les 19 notes de chaque partant à
  T₀ pendant 1 800 courses, puis ré-estimer.

**Poids porté (ARB-RM1) · CONSERVER la formule ; REJETER l'inversion et le traitement par discipline.**

1. **Actuel.** `scorePoids` (`zt_models.dart` l. 985) : 50 si poids inconnu ; plus de 50 si le cheval porte moins que la
   moyenne du champ. Toujours 50 au trot.
2. **Défaut.** La note est orientée à l'envers : en galop, là où elle varie, la concordance vaut 0,434 sur X1 (1 200
   courses) et 0,434 sur X0 (853 courses). Le cheval le plus chargé gagne plus souvent `[MESURÉ f40, recalculé g40 §G]`.
3. **Comparées.** Actuel ; neutralisé (50 partout) ; inversé (100 − note) ; inversé en plat seulement ; inversé en
   obstacle seulement.
4. **Formule recommandée.** Inchangée.
5. **Paramètre.** Poids 0,54 % (plancher), fixé par V6.
6. **Avant / après** `[lu — f40 ; deux chiffres recalculés]` :

   | Variante, courses de galop | Sous les poids par défaut (2,18 %) | Sous les poids V6 (plancher) |
   |---|---|---|
   | Neutralisé | Δlog-loss −0,0010 (X1) ; −0,0012* (X0) | +0,0000 ; −0,0001 |
   | Inversé | −0,0017 ; −0,0022* | +0,0000 ; −0,0002 |
   | Inversé en plat, actuel en obstacle | −0,0023* ; −0,0019 | −0,0003 ; −0,0002 |
   | Actuel en plat, inversé en obstacle | +0,0006 ; −0,0003 | +0,0004* ; +0,0000 |

   Aucun écart de TOP1 n'est significatif. Coefficient de la note : seule −0,163 (z −7,7) ; à score V6 donné −0,014
   (z −0,6) sur X1 et −0,026 (z −1,0) sur X0 ; à cote donnée −0,035 (z −1,6) et −0,047 (z −1,8).
7. **Effectifs.** 1 282 courses de galop (X1), 910 (X0).
8. **Incertitude.** Par discipline, à score V6 donné : plat −0,050 (z −1,9) puis −0,030 (z −1,0) ; obstacle +0,087
   (z +2,0) puis −0,011 (z −0,2). Les signes ne se confirment pas.
9. **Preuve.** Élevée pour l'orientation inversée de la note brute. Élevée pour l'absence d'information propre une fois
   la cote connue.
10. **Limite.** Le poids porté signale la qualité du cheval (les meilleurs sont chargés), ce que la cote contient déjà
    `[HYPOTHÈSE cohérente avec les coefficients]`.
11. **Recommandation.** Ne rien changer à la formule. Sous V6 le critère pèse 0,54 % et aucune variante ne change le
    pronostic dans plus de 1,2 % des courses. Si V6 n'était pas adopté, la neutralisation rapporterait 0,001 de
    log-loss : négligeable.
12. **Fichiers.** `zt_models.dart` (`scorePoids`).
13. **Instructions.** Aucune modification du moteur. Les quatre variantes n'existent aujourd'hui que dans le script
    `f40_criteres_externes.py` ; elles ne sont pas programmées dans le Laboratoire de l'application `[LECTURE DE CODE]`.
    ARB-RM1 demandait qu'elles y soient exploitables : c'est à faire au BLOC 2, sans effet sur la production.
14. **Tests.** Aucun nouveau.
15. **Conséquences.** Aucune.

**Critère « discipline » (ARB-A5) · CONSERVER, libellé corrigé.** La note vaut 50 quand le cheval n'a pas de record
(66,4 % des partants) ; sa concordance (0,515) est celle de l'indicateur « un record existe » (0,515). La neutraliser
change la log-loss de −0,0004 à −0,0002, non significatif `[lu — f40]`. Le libellé corrigé n'est **pas** appliqué sur `main` : il est conservé dans le patch
`outils/arb_a5_patch_20261215/ARB_A5_libelle_discipline.patch` (commit distinct), prêt à être appliqué sur votre décision.
Reste un libellé non corrigé : `lib/screens/ia_perf_secondary_widgets.dart` l. 34 (`'discipline': 'Compatibilité'`).

### D6 — Formule S et gel T₀ · **CONSERVER**

1. **Actuel.** `S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)`, β = 1, λ = 0 (`kLambdaT0`, `ia_pronostic_engine.dart`
   l. 77). `B` est le score gelé à T₀ ; `C` la contribution des critères dépendant de la cote.
2. **Défaut.** Aucun démontré.
3. **Comparées.** λ = 0 contre λ estimé (D7) ; rafraîchissement de la cote.
4. **Formule.** Inchangée.
5. **Paramètres.** β = 1, λ = 0.
6. **Ce qui est mesuré.** L'information qui arrive après T−30 est importante : la cote finale (postérieure au départ,
   **inadmissible pour décider**) donne une log-loss de 1,9603 contre 2,0788 à T−30 sur X1, et 1,9013 contre 1,9995 sur
   X0 ; TOP1 31,3 % contre 27,9 % sur X1 et 31,2 % contre 28,4 % sur X0 `[MESURÉ g40 §E]`. C'est un plafond, pas un gain accessible.
7. **Effectifs.** 2 585 et 1 999 courses.
8. **Incertitude.** Écarts −0,119 [−0,137 ; −0,100] et −0,098 [−0,118 ; −0,080].
9. **Preuve.** Élevée pour l'existence d'information tardive. Nulle pour la part accessible à T−10.
10. **Limite.** Les corpus n'ont qu'un relevé de cote avant course : le gain entre T₀ et T−10 est `[NON MESURABLE]`.
11. **Recommandation.** Garder la formule, le gel et la distinction des références. Avec V6, le terme
    `C(t) − C(t₀)` pèse davantage : la cote passe de 6,76 % à 35,53 % du score (facteur 5,3) `[DÉRIVÉ]`. Le
    rafraîchissement à T−10 devient donc le levier le plus plausible, à mesurer (D8).
12. **Fichiers.** `ia_pronostic_engine.dart` (l. 75-83, 876, 1304-1307) ; `instantane_t0.dart` ;
    `persistance_actualisation_t0.dart`.
13. **Instructions.** Aucune modification.
14. **Tests.** Existants.
15. **Conséquences.** Aucune.

### D7 — 18 coefficients externes et mouvement de cote · **CONSERVER λ = 0 ; REJETER le mouvement de cote à T−30**

1. **Actuel.** 18 coefficients désactivés ; λ = 0 ; critère `mouvCote` neutre faute de série de cotes.
2. **Défaut.** Aucun : la désactivation est justifiée.
3. **Comparées** `[lu, non recalculé — f40]`. Treize indicateurs tirés de huit champs ; trois champs constants
   (`supplement`, `engagement`, `jumentPleine`) non mesurables.

   | Ajout des 13 indicateurs (coefficients de X1 figés, mesure sur X0) | Δlog-loss | ΔTOP1 | ΔROI SG |
   |---|---|---|---|
   | à score V6 donné | −0,008* | −0,54 [−1,22 ; +0,19] | −1,6 [−4,6 ; +1,5] |
   | à score V6 donné, 4 indicateurs significatifs sur X1 seulement | −0,009* | −0,83* | −3,0* |
   | à cote de référence donnée | −0,002 [−0,006 ; +0,002] | −0,65 [−1,47 ; +0,20] | −1,4 [−5,9 ; +3,3] |

   Indicateurs confirmés dans les deux périodes au seuil de Bonferroni (|z| ≥ 2,89), à score V6 donné : déferré des
   quatre pieds (+0,58 puis +0,35), déferré des postérieurs (+0,58 puis +0,45), avis négatif de l'entraîneur (−0,97
   puis −1,75). À cote donnée, aucun n'est confirmé dans les deux périodes.

   Mouvement de cote connu à T−30 (`nombreIndicateurTendance` de la cote de référence, présent pour 99,7 % des
   partants) `[MESURÉ g40 §E]` : coefficient à cote donnée +0,18 (z +1,0) sur X1 et +0,46 (z +2,2) sur X0 ; gain sur
   X0 : Δlog-loss −0,001 [−0,001 ; +0,000] ; corrélation avec le mouvement ultérieur : −0,004 et −0,026.
4. **Formule.** Inchangée (λ = 0).
5. **Paramètres.** Aucun à activer.
6. **Avant / après.** Tableau ci-dessus : la log-loss s'améliore un peu à score donné, mais TOP1 et ROI se dégradent, et
   rien ne subsiste une fois la cote connue.
7. **Effectifs.** 2 746 et 2 044 courses.
8. **Incertitude.** Intervalles ci-dessus.
9. **Preuve.** Moyenne (non recalculée ici) pour les champs externes ; élevée pour le mouvement de cote à T−30.
10. **Limite.** Le déferrage est déjà intégré par les parieurs dans la cote.
11. **Recommandation.** Laisser les 18 coefficients désactivés. Ne pas créer de critère sur la tendance à T−30. La cote
    directe ne doit servir qu'à des mesures a posteriori.
12. **Fichiers.** Aucun à modifier.
13. **Instructions.** Aucune.
14. **Tests.** Aucun.
15. **Conséquences.** Aucune.

### D8 — Gain entre T₀ et T−10 · **CONFIRMATION NÉCESSAIRE** (protocole)

- **Preuve manquante.** Pour chaque course, la cote de chaque partant à T₀ et à T−10, en plus de T−30.
- **Collecte.** Journaliser à T₀ et à T−10 : heure du relevé, heure de départ, cote de chaque partant, 19 notes, score.
  Écarter toute cote dont l'heure dépasse l'heure de départ (règle RM-05).
- **Effectif.** `n = (2,8 · σ / δ)²` (puissance 80 %, risque 5 %), σ = écart-type par course d'un écart apparié de
  log-loss : 0,2 à 0,3 d'après la largeur des intervalles mesurés ici ; 0,30 retenu par prudence. δ = écart à détecter. Pour δ = 0,02 : 1 764 courses, soit environ 50 journées. Pour δ = 0,01 : 7 056 courses
  `[DÉRIVÉ]`.
- **Comparaison.** Sur les mêmes courses : (1) pronostic gelé à T₀ ; (2) formule S à T−10 ; (3) marché à T−10. Mesures :
  TOP1, TOP3, log-loss, ROI officiel ; intervalles par rééchantillonnage des journées.
- **Décision.** Activer le rafraîchissement seulement si (2) − (1) a un intervalle de log-loss entièrement négatif **et**
  si (2) − (3) n'est pas significativement positif.

---

## 4. Instructions pour le BLOC 2 (à ne pas développer maintenant)

**Formules communes à tous les écrans.**

- Probabilité de victoire IA : `p = softmax(β·S)`, β lu dans l'objet de calibration daté (0,0871 au départ).
- Probabilité de victoire PMU : `q_i = (1/cote_i)^γ / Σ_j (1/cote_j)^γ`. γ mesuré : 1,018 (X1), 1,075 (X0). Valeur
  initiale 1,018, ré-estimée avec β.
- Probabilité d'un pari : `P_B = σ(a_B + b_B·logit(H_B))` (D3).
- Rendement officiel : `Σ(dividende officiel − mise) / Σ mises`, sur les seuls paris à dividende connu. **Un calcul fondé
  sur la cote ne doit jamais porter le nom de ROI.**

**Indicateurs à actualiser.** TOP1, TOP3, TOP5 (le gagnant figure parmi les k premiers), concordance, log-loss par
course, Brier, ECE (tranches 0 / 3 / 6 / 10 / 15 / 20 / 30 / 45 / 100 %), écart prévu − observé du premier, ROI officiel
par type de pari.

**Méthode de comparaison.** Toujours appariée, sur les mêmes courses et les mêmes informations d'avant course.
Intervalle à 95 % par rééchantillonnage des journées (2 000 tirages). N'afficher « meilleur » que si l'intervalle exclut
zéro. Toujours afficher l'effectif et l'intervalle.

| Composant | Adaptation |
|---|---|
| Laboratoire IA | variantes à y programmer, sans effet sur la production : V6 sans bornes, quatre variantes du poids porté, Harville atténué (λ₂ = 0,81, λ₃ = 0,66). Neutralité 1,00 et scénarios 1,40 / 1,30 / 0,00 inchangés. |
| Statistiques IA | marquer la date de rupture d'apprentissage ; séparer les périodes avant et après ; ajouter la courbe prévu − observé du premier. |
| Statistiques générales | ROI officiel par type, avec intervalle ; retirer toute estimation fondée sur la cote. |
| IA interactive | afficher `p` et `P_B` en pourcentage, jamais le score comme une probabilité ; employer le vocabulaire du tableau de D3. |
| Vérification, test, diagnostic | tests de référence de D1, D3, D4 ; alerte de recalibration (D2 rubrique 13) ; panneau « Espérance de rendement net » : mention « indicateur non validé » (D4 rubrique 10). |
| Trois modes (`ModePronostic` : ① IA seule à T₀, ② IA à T₀ enrichie du classement PMU, ③ évaluation) | un seul jeu de poids et une seule calibration pour les trois ; le mode ③ emploie les dividendes officiels ; avec V6 la cote pèse déjà 35,5 % du score du mode ①, ce qui réduit l'écart attendu entre ① et ② : à mesurer, non à supposer. |
| Quatre références (IA T₀, PMU T₀, IA+PMU T−10, PMU T−10) | les comparer par les mêmes indicateurs, sur les mêmes courses ; la référence PMU emploie `q` ; c'est le cadre du protocole D8. |

---

## 5. Feuille de route d'intégration, dans l'ordre des dépendances

| Étape | Contenu | Dépend de |
|---|---|---|
| 0 | Votre décision : lever les protections « poids IA », « descente de gradient », « seuils » ; choisir de livrer θ₀ et P₀ | — |
| 1 | Estimateur Dart avec a priori (D1, instruction a) et ses tests (i) à (v) | 0 |
| 2 | État persistant { θ₀, P₀ } ; paramètres initiaux livrés depuis `g_parametres_finaux.json` | 1 |
| 3 | Remplacement de l'apprentissage ; retrait des poids par discipline et du gel par corrélation | 2 |
| 4 | β = 0,0871 ; objet de calibration daté ; recalage (a, b) par pari, ré-estimé par énumération exacte | 3 |
| 5 | Cascade : variable de décision probabiliste, seuil = cible ; retrait de `ajusterSeuil` | 4 |
| 6 | Recalibration mensuelle et alerte | 4 |
| 7 | Écrans du BLOC 2 (§4) | 3 à 6 |
| 8 | Collecte T₀ / T−10 (D8), puis décision sur le rafraîchissement | 3 |
| 9 | Troisième corpus (≥ 1 800 courses après le 14/12) : trancher D1-b, confirmer `placeDepart`, `repos`, `progression` | 3 |

À traiter à part, hors de ce dossier : `_scoreConstance` hors V-M3 (§0.4) ; libellé `Compatibilité` restant (D5) ;
scripts `outils/75` et `76` à ne plus employer tels quels (§2).

---

## 6. Preuves et reproduction

Dossier : `outils/finalisation_fable_20261215/`. Journaux : `resultats/`.

| Script | Objet | Auteur | Journal |
|---|---|---|---|
| `f00_pipeline_corpus.sh`, `f_run.py` | constitution de X1 et X0 | cette session | `f00_*.log` |
| `f_lib.py` / `g_lib.py` | bibliothèque ; `g_lib.py` = copie figée du 15/12 14:28 (sha `900eca36…`) | non établi (§0.2) | — |
| `f10_matrice_v6.py` | matrice A0 → D″, marché, épreuve d'origine | non établi | `f10_matrice_v6.log` |
| `f20_confirmation_independante.py` | X1 → X0 ; compléments 1 à 4 | non établi ; compléments par l'autre exécution | `f20_…_complet_1505.log` |
| `f30_calibration_seuils.py` | calibration, seuils, cascade, espérance | non établi ; §6 à §11 par l'autre exécution | `f30_…_complet_1505.log` |
| `f40_criteres_externes.py` | poids porté, discipline, champs externes | autre exécution | `f40_criteres_externes.log` |
| `g40_complements_moteur.py` | sens inverse, calibration du favori, ρ, fréquence, tendance, 19 critères | cette exécution | `g40_complements_moteur.log` |
| `g41_placement_et_parametres.py` | Harville exact, atténuation, paramètres finaux | cette exécution | `g41_…log` |
| `g42_regles_et_sequentiel.py` | bornes, mise à jour séquentielle, règle « P ≥ cible » | cette exécution | `g42_…log` |
| `g43_cascade_cibles.py` | cascade sous la règle recommandée | cette exécution | `g43_…log` |
| `g44_controle_variable_decision.py` | contrôle indépendant de f30 §7 | cette exécution | `g44_…log` |
| `g50_inventaire_et_archive.sh` | inventaire, empreintes, archive privée | cette exécution | `INVENTAIRE_CORPUS_X0_X1.txt` |

- Tous les journaux cités se terminent par `EXIT=0`.
- Obsolètes, à ne pas relancer : `f10_fidelite.py`, `f20_matrice.py` (interface disparue).
- Paramètres : `resultats/g_parametres_finaux.json` (référence de ce dossier). `resultats/parametres_recommandes.json`
  et `parametres_poids_v6.json` viennent de l'autre exécution ; leurs poids X1 sont identiques à ceux de `g41`
  (écart 0).
- Relancer : placer les corpus de l'archive privée sous `/home/user/recherche_math/`, puis
  `python3 outils/finalisation_fable_20261215/g4x_….py`.

**Non fait dans cette mission.** Ré-estimation exacte des recalages Tiercé et Quarté+ ; recalcul indépendant de
`f40` (champs externes) et de `f30` §4, §6, §9, §10 ; mise à jour de `docs/V6_MESURES_ET_RESULTAT_NEGATIF_20261214.md`
lui-même (ses corrections sont au §2) ; aucune suite globale Flutter, conformément à la consigne.
