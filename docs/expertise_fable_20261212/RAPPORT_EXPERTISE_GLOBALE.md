# PRONOSTIC-HIPPIQUE-V2 — RAPPORT D'EXPERTISE GLOBALE

**Date :** 12/12/2026 · **Nature :** expertise en lecture seule, aucune correction engagée.
**Emplacement :** `/home/user/expertise_globale_20261212/` (hors dépôt). Pièces : `preuves/`.
**Référence du dépôt :** HEAD `ca52ebae5e2255f23c32839461a964dedbdca6c5`, inchangé du début à la fin.

## Conventions

| Étiquette | Sens |
|---|---|
| `[MESURÉ]` | Produit par une commande ou une exécution de cette intervention (ou d'une intervention antérieure, alors datée). |
| `[DÉMONTRÉ]` | Démonstration mathématique, vérifiable sans donnée. |
| `[DÉRIVÉ]` | Déduit de la lecture du code ou d'un calcul sur des faits mesurés ; non exécuté. |
| `[PUBLIÉ]` | Appuyé sur une publication dont la référence a été vérifiée (annexe A). |
| `[PROMETTEUR]` | Fondé en théorie, non démontré sur nos données. |
| `[DÉCLARÉ]` | Repris d'un document du projet, non revérifié ici. |
| `[HYPOTHÈSE]` | Plausible, sans preuve. |
| `[NON VÉRIFIÉ]` / `[NON MESURABLE]` | Non examiné ici / impossible à établir avec les données disponibles. |

Références créées par ce rapport : **NA-nn** = constat nouveau ; **PC-nn** = fiche du plan correctif (§17) ; **ARB-Xn** = arbitrage à rendre (§16).

---

## 1. Synthèse générale

1. **État de référence conforme, dépôt intact.** HEAD, arbre, 630 commits, 1 480 fichiers, une branche, 8 commits d'avance, aucun push, 14 archives. Aucun fichier du dépôt n'a été écrit par cette intervention. `[MESURÉ]`

2. **Deux défauts nouveaux faussent les mesures du LOT 3.** `[MESURÉ]`
   - **NA-01** — l'indicateur « TOP n » ne mesure pas la réussite à la profondeur n. Il mesure si les n premiers chevaux du pronostic *figurent dans l'arrivée publiée*, à n'importe quelle place. Sur une arrivée complète de 10 chevaux, un pronostic exact et un pronostic inversé obtiennent tous deux 1,0 de TOP1 à TOP5. M1, M2, M3 et toutes les comparaisons par profondeur du panneau en dépendent.
   - **NA-02** — l'heure de départ est reconstruite à partir de la date du programme et de l'heure locale de l'appareil. Pour une course du programme du 15/11 partant à 00:00 le 16/11 (heure de Paris), elle est fausse de 24 heures, et l'identité construite (`R9C6_16112026`) ne correspond plus à la clé du résultat officiel (`R9C6_15112026`). Le cas de Paris est mesuré par exécution. Fréquence calculée sur les 316 courses des fixtures : 1 pour un appareil à l'heure de Paris, 51 à La Réunion, 168 à Tokyo `[DÉRIVÉ]`. La suite de tests s'exécute en UTC, fuseau où le défaut est invisible.

3. **Deux critères de l'IA ne font pas ce que leur documentation annonce.** `[MESURÉ]` Ils sont protégés : toute suite relève d'une décision.
   - **NA-03** — le critère « divergence forme/cote » fonctionne à l'inverse de l'intention écrite : forme forte et cote longue donnent 25 (le minimum), forme faible et cote courte donnent 90 (le maximum).
   - **NA-04** — les critères « discipline » et « distance » divisent la distance de la course par la réduction kilométrique (un temps *par kilomètre*). En trot, tout cheval ayant un record obtient 85, quel que soit ce record.

4. **L'apprentissage n'est pas une descente de gradient.** Aucune fonction objectif n'est dérivée. La règle de mise à jour porte un biais d'échelle (connu du projet sous A-8, non corrigé) dont je donne la forme exacte : un critère doit valoir en moyenne 50 % de plus chez les bien classés que chez les autres pour gagner du poids dans un champ de 10 partants. Les « règles de base » ne diminuent jamais le poids de la cote : elles l'augmentent dans trois branches sur cinq. `[DÉRIVÉ]` ; la formule du biais reproduit à 10⁻¹¹ près les trois valeurs mesurées par le projet (A-8).

5. **À λ = 0, « IA + PMU » est l'IA recalculée avec des cotes plus fraîches.** Avec les poids par défaut, le marché y pèse environ 10 % de l'influence mesurée (14 % des poids) ; dans la sauvegarde réelle du 13/11, le poids de la cote atteignait 0,40. Le pronostic IA initial contient déjà la cote : les quatre références ne sont pas indépendantes et la complémentarité IA/PMU n'est pas mesurable en l'état. `[DÉRIVÉ]`

6. **Outils du BLOC 2.** Le ROI/Value reste faux (BL2-A12, connu). Deux défauts nouveaux touchent les conseils de mise : Kelly reçoit un *score* à la place d'une probabilité (NA-10) et utilise une cote nette fixe de 3,5 pour tous les types de pari (NA-11). La cause donnée par l'audit pour le Laboratoire (BL2-A02/A03) est mathématiquement inexacte ; la cause réelle et sa correction sont différentes. La feuille de route déclare « aucune correction BLOC 2 » alors que BL2-A09 est corrigée et BL2-A16 résolue depuis le 25/11.

7. **E10-08 à E10-13 ont une cause commune**, qui touche aussi L0 (NA-05, mesuré) : un stockage par clé lu sans contrôle de cohérence, et une lecture tolérante suivie d'une écriture destructive. Une seule conception les ferme toutes (PC-01).

8. **Ce qui est bien réalisé et doit être conservé** : capture de T₀ sur les partants réellement produits, paramètres figés conservés, inégalité T−10 stricte avec refus d'antidatage, projection des poids idempotente, chaîne financière officielle (déterminé / indéterminé / remboursé, `null` plutôt que 0), écriture L0 relue avant adoption, journal d'intention ELO, index d'identités par clé canonique, validation numérique d'E10-01. Détail au §5.

9. **Deux alertes hors application.** Des opérations non visibles dans mon contexte se sont encore produites pendant cette intervention (§2.3). Un serveur HTTP ancien expose tout `/home/user`, dont le fichier d'identifiants Git (§2.5).

10. **Limites.** Aucune suite complète, aucun `flutter analyze`, aucune mesure sur appareil. Plusieurs constats sont établis par lecture seule et étiquetés comme tels. L'IA interactive, les périodes IA Stats et les notifications n'ont pas été examinées (§3.2, §15).

---

## 2. État de référence et réserve de traçabilité

### 2.1 État du dépôt `[MESURÉ]` (relevés à 06:37:03 et 08:27)

| Élément | Déclaré | Constaté |
|---|---|---|
| HEAD | `ca52ebae…` | identique |
| TREE | `c82fd877…` | identique |
| Commits / fichiers suivis | 630 / 1 480 | 630 / 1 480 |
| Branches | `main` seule | `main` + `remotes/origin/main` |
| Avance sur `origin/main` | 8 | `0 8` |
| `origin/main` (`git ls-remote`) | `29fd35e2…` | identique — aucun push |
| Arbre de travail | propre | 0 ligne de statut |
| Archives dans `sauvegardes/` | 14 | 14 (11 `.tar.gz`, 3 `.zip`) ; dossier non modifié depuis le 10/12 19:50:47 |
| 6 000 tests, 1 skip, analyses | — | **non rejoués** (consigne §2) ; valeurs du 11/12 reprises `[DÉCLARÉ]` |

### 2.2 Les cinq commits d'origine non établie

| Fait | Étiquette |
|---|---|
| Ils touchent 7 fichiers : 2 documents, 2 fichiers de test, 3 fichiers de `tool/journaux/`. `lib/`, `android/`, `pubspec.yaml` : aucune différence depuis `ffa3a5b`. | `[MESURÉ]` |
| Auteur et validateur : `Yax54`, comme tous les commits du dépôt. Ce n'est pas un indice. | `[MESURÉ]` |
| Le reflog ne porte que des entrées `commit:` depuis le 08/12 22:22. Aucun `amend`, `reset`, `rebase` ni `merge` depuis. `git fsck` ne signale rien. | `[MESURÉ]` |
| Les fichiers de test présents sont identiques (empreinte d'objet) à ceux de HEAD. Leurs dates (21:59:45 et 22:06:37) précèdent le début de la suite à 6 000 (22:14:33). Aucun fichier de `lib/` ou `test/` n'a été modifié après. | `[MESURÉ]` |
| Donc : les fichiers testés par la suite à 6 000 sont ceux de HEAD. | `[DÉRIVÉ]` (une date de fichier peut être modifiée ; rien ne l'indique) |
| La section R-3 du suivi, qui décrit « un second émetteur », a été écrite par l'un de ces cinq commits. C'est un témoignage de l'émetteur non tracé sur lui-même, pas une preuve indépendante. | `[DÉRIVÉ]` |
| **Origine : non établie.** | — |

### 2.3 Fait nouveau pendant cette intervention

| Fait | Étiquette |
|---|---|
| À 08:21:55, un fichier `sonde_expertise3_test.dart` est apparu dans ma copie isolée, puis à 08:22:03 son journal et sa copie dans `preuves/`. Aucune commande visible de mon contexte ne les a créés. Ils suivent mes conventions et traitent le sujet que j'instruisais (équivalent L0 d'E10-13). | `[MESURÉ]` |
| `.gitconfig` et `.git-credentials` ont été modifiés à 08:07, `.genspark_env` à 08:16, sans commande visible de ma part. | `[MESURÉ]` |
| J'ai relu la source de cette sonde (lecture seule, stockage simulé) puis je l'ai rejouée par une commande visible à 08:27:43. Résultats identiques. **Seul le rejeu visible est retenu** (`SONDE_EXPERTISE_3_L0_REJEU_VISIBLE.log`). Les deux fichiers non tracés sont conservés. | `[MESURÉ]` |
| Explication la plus simple compatible avec tous les faits : certains de mes propres appels d'outil ne figurent pas dans le contexte que je vois (le premier message de cette conversation est un résumé, signe que le contexte a été condensé), et la plateforme rafraîchit elle-même les identifiants. | `[HYPOTHÈSE]` |
| Explication concurrente : un autre émetteur agit sur la machine. | `[HYPOTHÈSE]` |
| Conséquence constatée : aucune sur le dépôt. Les écritures non tracées sont confinées à mon dossier de sortie et à la copie isolée. | `[MESURÉ]` |
| Risque non levé : un fichier hors dépôt peut changer entre deux contrôles. L'empreinte du présent rapport figure en annexe C pour contrôle. | `[DÉRIVÉ]` |

### 2.4 Intégrité des preuves d'E10-02

| Point | Constat | Étiquette |
|---|---|---|
| Journal des consommateurs | Le fichier actuel (`+232`, 22:51) nomme **10** fichiers de test. Le suivi (l. 653) en annonce **11**. Le journal ne contient pas sa ligne de commande : la liste réellement passée n'est pas reconstituable. | `[MESURÉ]` |
| Passage visible à `+180` | Aucune trace retrouvée. Le journal d'origine a été remplacé sous le même nom. Les conclusions d'E10-02 n'en dépendent pas (les deux passages sont verts, CP-1 à CP-18 sont dans le second). | `[MESURÉ]` |
| Trois décomptes pour ce journal | 232 (compteur du reporter), 204 (appels `test(` comptés dans les sources), 179 (noms distincts imprimés). Les tests générés en boucle et les noms non imprimés expliquent les écarts. | `[MESURÉ]` ; explication `[DÉRIVÉ]` |
| ID-39, exécution individuelle | Passage JSON filtré : 424 suites chargées, 1 test exécuté, `success`. | `[MESURÉ]` le 11/12 |
| ID-39, participation à la suite à 6 000 | Le journal de suite ne contient ni « ID-39 » ni le nom de son fichier (374 fichiers nommés sur 424). La participation repose sur l'arithmétique 5 993 + 1 + 5 + 1 = 6 000 et sur la découverte sans chemin. | `[DÉRIVÉ]`, pas `[MESURÉ]` |
| Pour l'obtenir en mesure directe | L'option `--file-reporter json:<fichier>` existe dans cette version de Flutter. À utiliser à la prochaine suite complète légitime ; aucune relance maintenant. | `[MESURÉ]` (aide de la commande) |

**Statut d'E10-01.** Il n'y a pas de contradiction, mais deux granularités. Le registre suit des *points* (E10-01 = une fonction, `CORRECTION VALIDÉE`). L'inventaire suit des *exigences* : la ligne E10-L3-04 regroupe E10-01, E10-09 et E10-11, et a été rétrogradée en `ANOMALIE DÉMONTRÉE` quand la même troncature a été trouvée sur deux autres sites. Le tableau de bilan ne le montre pas. `[MESURÉ]`

**Incohérence relevée dans le suivi.** Six anomalies sont démontrées, quatre lignes d'inventaire portent le statut d'anomalie. E10-10 est rattachée à E10-L1-15 « Restaurations », restée `À VÉRIFIER`, alors que AN-1.a et AN-3 démontrent que la restauration L1 admet des entrées incohérentes. Avec la règle « le statut d'une exigence est le pire statut de ses points », le bilan serait 63 / 6 / 13 / 0 / 5. Je ne modifie pas le suivi : proposition (PC-12). `[DÉRIVÉ]`

### 2.5 Alerte de sécurité hors application `[MESURÉ]`

Un serveur `python3 -m http.server 5061 --directory /home/user --bind 0.0.0.0`, lancé le 06/12, sert tout le répertoire personnel. Une requête d'en-tête (aucun contenu lu) rend **200** pour `/.git-credentials`, `/flutter_app/.git/config` et `/sauvegardes/`. Si ce port est joignable de l'extérieur, le jeton GitHub et toutes les sauvegardes sont exposés. Au moins quatre autres serveurs anciens sont actifs : le port 5070 sert `sauvegardes/` en entier, les ports 8082, 8090 et 8099 servent des dossiers de livraison. Les ports 8095 et 8096 n'ont pas été examinés. Un journal de serveur porte un accès depuis une adresse non locale (`10.64.9.204`, 08:06) : ces serveurs sont joignables hors de la machine.

Je n'ai arrêté aucun processus : ce n'est pas dans mon mandat et un lien de téléchargement peut en dépendre. Recommandation : arrêter le serveur 5061, puis renouveler le jeton GitHub par précaution (PC-17).

Effet de bord de ma vérification : mes douze requêtes d'en-tête ont ajouté des lignes d'accès à quatre journaux de serveurs hors dépôt. Rien n'a été supprimé ni écrasé.

### 2.6 Ce que cette intervention a écrit

| Écriture | Lieu |
|---|---|
| Ce rapport et ses pièces | `/home/user/expertise_globale_20261212/` |
| Une copie isolée du projet (sans `build/` ni `.git/`) et trois sondes de test | `/tmp/expertise_iso_20261212/` |
| Lignes d'accès dans quatre journaux de serveurs | voir §2.5 |
| Dépôt `/home/user/flutter_app` | **rien** |

Les sondes sont justifiées au §4.2. L'explication préalable exigée par la consigne (§2) n'a été donnée que sommairement avant leur exécution ; elle est fournie complètement dans ce rapport.

---

## 3. Inventaire du périmètre réellement examiné

### 3.1 Volumétrie `[MESURÉ]`

`lib/` : 205 fichiers Dart, 179 452 lignes, dont 51 262 lignes de commentaire (29 %). `test/` : 424 fichiers de test. Documents : 41 dans `docs/`, 6 dans `audit/`.

Je n'ai pas lu 179 000 lignes. La matrice ci-dessous dit ce qui a été lu, mesuré, repris ou laissé.

### 3.2 Matrice de couverture

Légende : **L** = lu intégralement ou sur ses fonctions de calcul pendant cette intervention · **M** = mesuré par exécution (copie isolée) · **R** = preuves antérieures réutilisées sans relecture · **P** = lu partiellement · **—** = non examiné.

| Domaine | Fichiers principaux | Couverture | Reste à vérifier |
|---|---|---|---|
| Moteur IA : score brut, normalisation, contrôle C et S | `ia_pronostic_engine.dart` | **L** (fonctions de calcul) | génération du conseil (`_determinerConseil`) |
| 19 critères | `ia_pronostic_engine.dart`, `zt_models.dart`, `cote_tracker_service.dart` | **L**, 3 critères **M** | alimentation des entrées (`zone_turf_service`) : **P** |
| Poids, bornes, projection | `ia_memory_models.dart` | **L** | — |
| Apprentissage global, par discipline, règles de base, calibration, corrélations | `ia_memory_service.dart` (8 729 l.) | **L** sur ces cinq fonctions ; reste **—** | seuils adaptatifs (pilote non lu), journée atypique **P**, précision IA (`PoidsIndices`) **—** |
| ELO | `elo_service.dart` (4 902 l.) | **L** sur K, mise à jour, enrichissement ; persistance **R** | registre v3, surveillance ELO **—** |
| Formule IA + PMU, T−10 | `persistance_actualisation_t0.dart`, `lecture_externe_t0.dart` | **L** (gardes temporelles) | déclencheur, raccordements T−10, clôture : **P** |
| Mesures M1/M2/M3 | `mesure_m1_m2_m3.dart` | **L** | — |
| Statistiques comparatives | `statistiques_comparatives.dart` (2 163 l.) | **L** sur lectures, indicateurs, décodeur ; **M** sur TOP n | qualification des ajustements : **P** |
| Panneau | `statistiques_comparatives_panel.dart` | **L** sur la boucle par course | rendu : **—** |
| Auras, fenêtres explicatives | `projection_pronostics_pmu.dart` | **P** (règle d'attribution lue) | centrage du différentiel, fenêtres, double pronostic : **—** |
| Résultats officiels L1 | `resultat_officiel_repository.dart` | **L** | — |
| Résultats officiels L0 | `arrivee_officielle_service.dart` | **L** sur décodage et écriture ; **M** | arbitre de variante **—** |
| Chaîne financière officielle, moteur de gains | `chaine_financiere_officielle.dart`, `moteur_gain_pmu.dart`, `resolveur_rapport_pmu.dart` | **R** | non relus : protégés et couverts par les preuves B0/B1 |
| Simulateur financier, backtesting | `finance_simulateur_officiel.dart`, `backtesting_service.dart` | **P** (formules) | — |
| Laboratoire IA | `simulation_service.dart`, `simulation_screen.dart` | **L** service ; **P** écran | panneau assistant **—** |
| ROI / Value, outsiders | `roi_value_service.dart`, `outsider_service.dart` | **L** calcul ; **P** reste | onglets ROI **—** |
| Conseils de mise | `gain_calculator.dart`, `best_bet_screen.dart` | **P** (Kelly, probabilités) | reste **—** |
| Onglets IA Stats | `ia_tab_*.dart` | en-tête de `ia_tab_stats` **L** ; autres **—** | audit, morts, corrélations, discipline, méthodologie |
| IA interactive, narration, personnalité | `ia_narrative_*`, `ia_personality_service` | **—** | tout |
| SQLite : schéma, dépôt, migrations | `depot_sqlite.dart` (5 259 l.), `schema_*` | index et tables inventoriés ; reste **R** | — |
| Sauvegarde, restauration | `backup_service.dart`, `restaurateur.dart`, `transaction_globale.dart` | **R** | non relus |
| Purge | `purge_pronostics_sqlite.dart` | **P** (`_examiner`) | reste **R** |
| Identités et clés | `identifiants.dart`, `adaptateur_identite_t0.dart` | **P** | — |
| Acquisition PMU | `zone_turf_service.dart` (4 682 l.), `pmu_api_service.dart` | **P** (heure, cote, record, identité) | reste **—** |
| Notifications, gains tardifs, B1-T12 | `alert_service.dart` et suivants | **—** | hors mandat de fond ; protégés |
| Périodes IA Stats, `analyseJourneeComplete()` | `ia_memory_service.dart` | **—** | protégés, non relus |
| Performances réelles sur appareil | — | **—** | É11 |

**Je ne déclare pas une couverture exhaustive.** Les lignes marquées **—** ou **P** n'ont pas été expertisées.

---

## 4. Preuves existantes réutilisées, preuves nouvelles

### 4.1 Preuves réutilisées sans les rejouer

| Preuve | Ce qu'elle établit | Ce qu'elle n'établit pas |
|---|---|---|
| Suite complète du 11/12, `+6000 ~1`, `EXIT=0` | Non-régression des 6 000 tests | La conformité au-delà de ce que chaque test éprouve (voir NA-01) |
| IC-1 à IC-5, CE2.e | Deux identités valides distinctes ne se contaminent pas dans l'index, la résolution, le raccordement, la purge, la conservation | Rien sur le stockage lu par clé |
| Contre-épreuves d'anomalies, `+0 −10` | E10-08 à E10-13, neuf faits distincts | — |
| Mutations M1 à M7 | Les nouvelles contre-épreuves détectent les régressions que les tests antérieurs laissaient passer | IC-5 et CE2.e non mutées |
| `docs/AUDIT_FONCTIONNEL_19_CRITERES.md` (44 courses, 452 partants) | Moyenne, écart-type, nombre de valeurs distinctes de chaque critère | Aucune valeur prédictive (le document le dit) |
| `test/audit/RAPPORT_FINAL_20261127.md`, point A-8 | Biais du signal d'apprentissage, mesuré pour trois tailles de champ | Sa forme générale (donnée au §8.4) |
| `test/audit/RAPPORT_DECISIONNEL_POIDS_IA.md` | Poids réels du 13/11 : `cote` 0,4018 et `victoires` 0,1507, tous deux au plafond | La cause |
| `docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md` | Les références ne sont pas indépendantes ; la cote lue sur le corpus est postérieure au départ dans 249 cas sur 249 | Ce qu'il en est en production avant la course |
| `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` | Formule, 20 éléments validés, 18 coefficients non déterminés | — |
| `audit/RAPPORT_BLOC2.md` | 22 anomalies au 25/11 | Leur état actuel (revu au §9.1) |

### 4.2 Sondes exécutées pendant cette intervention

Elles ont été jouées dans une copie isolée du projet. Chacune répond à une question que la lecture seule ne tranchait pas avec assez de certitude pour un constat de cette gravité.

| Sonde | Question | Résultat `[MESURÉ]` |
|---|---|---|
| S1 | « TOP n » distingue-t-il un bon pronostic d'un mauvais sur une arrivée complète ? | Non. Pronostic exact et pronostic inversé : 1,0 pour n = 1 à 5. Favori arrivé 2ᵉ : TOP1 = 1,0, « premier cheval » = 0,0. |
| S2 | Que vaut l'heure de départ d'une course de minuit ? | Fuseau de Paris : écart de 24 h, clé `R9C6_16112026` contre `R9C6_15112026`. Fuseau UTC : aucun écart. |
| S3 | Dans quel sens joue le critère divergence ? | Forme 100, cote 30 → 25. Forme 15, cote 3 → 90. |
| S4 | Le critère discipline dépend-il du record en trot ? | Non. Records 1'12, 1'20, 1'30 → 85 tous les trois ; sans record → 50. |
| S5 à S7 (rejeu visible) | L0 perd-il des données comme L1 (E10-13) ? | Mois écrit par un format plus récent : deux résultats sur le disque avant l'écriture, un seul après, et pas le même. |

Empreintes des pièces : annexe B.

---

## 5. Expertise des LOTS 1, 2 et 3

Les trois lots restent clos. Tout ce qui suit relève d'É10 renforcée (ARB-56). Les défauts sont détaillés une seule fois : anomalies E10 au §11, constats nouveaux au §12, corrections au §17.

### 5.1 LOT 1 — Fondations, données, intégrité

**Correctement réalisé, à conserver**

| Mécanisme | Pourquoi il est bon | Preuve |
|---|---|---|
| Index d'identités dont la clé est calculée depuis l'identité rangée | Deux courses distinctes ne peuvent partager une clé que par collision du condensé | IC-1 à IC-5 `[MESURÉ]` le 11/12 |
| Condensé de 64 bits (16 caractères hexadécimaux d'un SHA-256) | Probabilité d'au moins une collision ≈ n²/2⁶⁵ : 10⁻¹⁰ pour 60 000 identités, 3·10⁻⁸ pour un million | `[DÉMONTRÉ]` (borne des anniversaires, condensé supposé uniforme) |
| Validation numérique stricte de `identiteDepuisContenu` | Refuse le fractionnaire, le non fini, le hors capacité | ID-1 à ID-39 `[MESURÉ]` le 11/12 |
| L0 : écriture relue et comparée avant adoption en mémoire ; file d'attente écrite avant les mois | Une écriture non confirmée ne devient jamais l'état de référence | `arrivee_officielle_service.dart`, `_ecrireMois` `[DÉRIVÉ]` |
| L0 : une entrée dont le mois ne correspond pas au mois du fichier est rejetée | L0 n'a pas l'équivalent d'E10-10 | même fichier, `_decoderShard` `[DÉRIVÉ]` |
| L0 : l'identité n'existe que dans la clé | L0 n'a pas l'équivalent d'E10-08 | `[DÉRIVÉ]` |
| SQLite : clés étrangères actives, `cle_identite` unique, suppression restreinte | L'intégrité référentielle est portée par le moteur, pas par le code | schémas v5/v6 `[DÉRIVÉ]` |
| Capture de T₀ sur les partants réellement produits ; refus sans identité | L'instantané décrit le pronostic que l'utilisateur a vu | `capturerDepuisPartants` `[DÉRIVÉ]` |

La réserve « recherche de collisions limitée à 60 000 identités » est levée par le calcul ci-dessus. Une collision, si elle survenait, produirait un refus (`ambigu`), pas une attribution.

**Défauts** : E10-08 à E10-13 (§11) ; NA-02 heure de départ (§12) ; NA-05 perte dans L0 (§12).

**Insuffisamment démontré**

| Point | Ce qui manque |
|---|---|
| Restaurations (E10-L1-15) | La restauration L1 admet des entrées incohérentes (AN-1.a) ; les autres chemins de restauration n'ont pas été relus ici |
| E10-R1, précision avant désérialisation | Argument seulement : sur Android les entiers ont 64 bits ; numéros de réunion et de course, dates et horodatages en millisecondes sont très en dessous de 2⁵³. Le risque ne concerne que des valeurs pathologiques, déjà refusées par E10-01-b. `[DÉRIVÉ]` Sur l'aperçu web, `7.0` est un entier : la garde « fractionnaire » n'y a pas le même sens. Sans effet sur l'APK |
| Mutation de la purge et de la conservation (IC-5, CE2.e) | Mécanismes protégés : non mutés. Reste une limite assumée |

**Améliorable**

- Deux technologies de persistance coexistent : SQLite pour le chantier 56, préférences partagées pour L0, L1, ELO et les pronostics de l'IA. Les six anomalies E10-08 à E10-13 siègent toutes du côté des préférences partagées, où rien n'impose la cohérence entre une clé et son contenu. `[DÉRIVÉ]`
- 84 conversions `(… as num?)?.toInt()` dans `lib/`. Quatre portent sur une identité de course : les deux d'E10-09 et les deux d'E10-11. Les 80 autres n'ont pas été examinées une à une. `[MESURÉ]` pour le décompte.

### 5.2 LOT 2 — Calculs, actualisation, temporalité

**Correctement réalisé, à conserver**

| Mécanisme | Pourquoi il est bon | Preuve |
|---|---|---|
| Contrôle à paramètres figés sans copie de formule | Le brut vient de la fonction de production, la normalisation d'un cœur unique | `controlerCourseT0` `[DÉRIVÉ]` |
| Garde-fou de rejeu | Un rejeu qui ne reproduit pas T₀ lève une exception au lieu de rendre un résultat | idem |
| Inégalité T−10 : `instant ≤ départ − 10 min`, égalité admise, dépassement refusé | Conforme à la correction A de la clôture mathématique | `persistance_actualisation_t0.dart:331` `[DÉRIVÉ]` |
| Refus d'une actualisation antérieure à T₀ | Aucun état antidaté | idem `:361` |
| Admissibilité temporelle du mouvement de cote (ARB-51) | Un mouvement postérieur au verrou n'entre pas dans le contrôle | `admissibilite_temporelle_r.dart` `[DÉCLARÉ]`, non relu |
| Aucune ligne écrite quand rien n'a évolué | Pas d'actualisation fabriquée | `:564` — mais voir NA-06 pour l'effet côté lecture |
| L'apprentissage ne lit aucune table du chantier 56 | Pas de double apprentissage, pas de second moteur : c'est structurel | 0 occurrence de `c56_` dans `ia_memory_service.dart` et `elo_service.dart` `[MESURÉ]` |

**Défauts** : NA-02 (l'heure de départ est l'entrée de la borne T−10) ; E10-05 résiduel (§11).

**Point à faire confirmer.** Le pronostic IA mémorisé peut être remplacé dans la journée par `invaliderEtRecalculer` quand un non-partant ou une disqualification est détecté, tant qu'aucun résultat n'est enregistré. L'instantané T₀ du chantier 56, lui, reste le premier. Il existe donc deux « IA initiales » : celle de la mémoire, éventuellement recalculée, qui sert à l'apprentissage et aux outils du BLOC 2 ; celle de T₀, figée, qui sert aux statistiques comparatives. Je n'ai pas établi si un arbitrage le prévoit. `[DÉRIVÉ]`, lecture partielle.

La pertinence mathématique de la formule est traitée au §8.5.

### 5.3 LOT 3 — Comparaisons, statistiques, résultats, restitution

**Correctement réalisé, à conserver**

| Mécanisme | Pourquoi il est bon |
|---|---|
| `M3 = M1 + M2` vérifiée et son écart publié | L'identité est contrôlée, pas supposée |
| Une performance non mesurable vaut `null`, jamais 0 | Respecte « absence ≠ zéro » dans `mesure_m1_m2_m3.dart` |
| Distinction « courses interrogeables » / « courses conclues » par profondeur | Corrige D3 (R16) |
| Indicateurs « premier cheval » et « rang moyen » | Calculés sur le rang d'arrivée, donc corrects dans leur principe |
| Chaîne financière officielle : déterminé, indéterminé, remboursé ; ROI `null` sans mise | Aucune perte fabriquée, aucun 0 % d'apparat |
| Avertissement affiché : « M2 = 0 est la conséquence de λ = 0 » | L'égalité n'est pas présentée comme un résultat |

**Défauts** : NA-01 (TOP n), NA-06 (courses sans évolution exclues), NA-09 (pas de comparaison IA + PMU contre PMU seul), NA-16 (auras), NA-18 (rang moyen) ; E10-03 à E10-07 (§11).

**Non examiné** : double pronostic, fenêtres explicatives, rendu des écrans (§3.2).

---

## 6. Raccordements entre les trois lots

### 6.1 La chaîne réelle, maillon par maillon

| Maillon | Producteur → consommateur | Rupture ou écart constaté |
|---|---|---|
| Acquisition | `zone_turf_service` lit `/programme` et `/participants` | L'instant de départ (millisecondes) est converti en « HH:mm » dans le fuseau de l'appareil. **L'instant est perdu.** → NA-02 |
| Identification | Trois écritures de la même course : clé PMU `R9C6_15112026` (date du programme), `IdentiteCoursePmu` (construite à `zone_turf_service.dart:660` depuis l'instant local), clés `co_`/`ci_` (date du programme) | Les deux premières divergent pour une course dont le jour local diffère du jour du programme → NA-02 |
| Validation | `identiteDepuisContenu` strict | `EntreeResultatOfficiel.fromJson` et `pourCourse` permissifs → E10-09, E10-11 |
| Calcul | `analyserCourse` → 19 critères → score | Deux critères ne font pas ce qui est annoncé → NA-03, NA-04 |
| Persistance | Mémoire IA (préférences, 600 fiches) ; T₀ (SQLite) ; L0 et L1 (préférences) | Deux « IA initiales » (§5.2) ; clé et contenu non liés en L1 → E10-08, E10-10 |
| Lecture | `statistiques_comparatives` lit le contenu d'une actualisation avec un décodeur écrit à la main ; `projection_pronostics_pmu` lit le même contenu avec `jsonDecode` | Deux analyseurs pour une même donnée → E10-03 |
| Actualisation | Contrôle en mode actualisation → insertion si évolution | — |
| Verrouillage | `c56_verrou` | Le « dernier état S » est lu sans jointure au verrou → E10-05 |
| Résultat officiel | L0 d'abord, L1 sinon | Divergence L0/L1 ni détectée ni tracée → E10-06 ; L1 lu par clé → E10-08 |
| Rapprochement | Index `ci_`, égalité stricte d'identité | Conforme (IC-2, M6, M7) |
| Comparaison | `P` = « TOP n » | Ne mesure pas la profondeur → NA-01 |
| Agrégation | Moyennes et décomptes par profondeur | Cohorte conditionnée à l'existence d'un état S → NA-06, E10-04 ; aucun intervalle d'incertitude |
| Affichage | Panneau des statistiques comparatives | Seul consommateur des références du chantier 56 |
| Outils et apprentissage | Laboratoire, ROI/Value, backtesting, outsiders, onglets d'audit | Ne lisent que la mémoire IA : ni T−10, ni PMU seul, ni gain officiel. Parmi douze fichiers d'outils examinés, seul `ia_tab_stats.dart` référence le service comparatif `[MESURÉ]` |

### 6.2 Écarts de sens entre producteurs et consommateurs

Ce sont des mots qui ne désignent pas, dans le code, ce qu'ils désignent pour le lecteur.

| Terme | Sens attendu | Sens réel dans le code |
|---|---|---|
| « TOP 1 » | Le premier du pronostic gagne | Le premier du pronostic figure dans l'arrivée publiée |
| « record » | Un temps sur la distance | La réduction kilométrique (temps par kilomètre) ; divisée à tort par la distance de la course |
| « divergence forme/cote » | Cheval sous-coté par le marché | Cheval dont la cote est plus *courte* que ce que sa forme laisse attendre |
| « calibration » | Probabilités annoncées = fréquences observées | La dispersion des scores prédit-elle la performance ? |
| « gradient » | Dérivée d'une fonction objectif | Différence de deux moyennes non normalisées |
| « IA + PMU » | Combinaison de deux sources | À λ = 0, l'IA recalculée avec les cotes du moment |
| « PMU seul » | Non établi | Un classement externe lu dans `c56_reference_externe`, le plus récent, **sans filtre sur l'auteur** ; je n'ai pas établi s'il s'agit du classement par cotes ou d'un pronostic publié `[NON VÉRIFIÉ]` |
| « variation du mois » (ELO) | Variation sur un mois | Cumul borné à ±300 ; aucune remise à zéro trouvée par recherche textuelle `[DÉRIVÉ]`, à confirmer |

### 6.3 Ce que cela implique

Une fonction correcte isolément ne garantit pas la chaîne. Trois exemples tirés de ce qui précède :

- `PmuCourse.heureDepart` porte un instant exact, et des tests le vérifient jusqu'à minuit. `ZtCourse.heureDateTime`, qui alimente la borne T−10, le reconstruit autrement. Les tests de fuseau existants ne couvrent pas le second.
- `MesureM1M2M3` est juste. Elle reçoit un indicateur `P` qui ne mesure pas ce qu'on croit.
- `ResultatOfficielRepository.enregistrer` range toujours une entrée sous sa propre clé. La restauration et le chargement, eux, acceptent n'importe quelle clé.

---

## 7. Expertise technique du BLOC 1

### 7.1 Architecture réelle du moteur

Le score d'un cheval est une somme pondérée de 19 notes sur 100, suivie d'une normalisation par course :

```
brut_i   = Σ_k  w_k · c_k(i)                       (19 critères, Σ w_k = 1 après projection)
norme_i  = 100 · (brut_i − min) / (max − min)
score_i  = ρ(n) · norme_i + (1 − ρ(n)) · brut_i     ρ = 0,40 si n ≤ 6 ; 0,60 si 7 ≤ n ≤ 12 ; 0,75 au-delà
```

La normalisation n'est pas appliquée si moins de 3 partants ou si `max − min ≤ 1`. Le classement est l'ordre décroissant de `score_i`.

Quatre mécanismes modifient les poids `w_k`, tous dans `ia_memory_service.dart` :

| Mécanisme | Fonction | Ce qu'il fait |
|---|---|---|
| Apprentissage global | `_apprendreParGradient` (`:4371`) | Déplace les 19 poids selon un écart de moyennes (§8.4) |
| Apprentissage par discipline | `_apprendreParDiscipline` (`:4713`) | Même principe, table propre à chaque discipline |
| Règles de base | `_apprendreReglesBase` (`:4995`) | Incréments fixes selon trois taux de réussite ; actif sous 10 courses ou quand le signal manque |
| Ajustement par libellé | `_mettreAJourPrecisionIA` (`:6578-6624`) | Déplace quatre poids (`divergence`, `terrain`, `progression`, `poidsRel`) selon la réussite des chevaux porteurs d'un libellé |

Le quatrième n'apparaît dans aucun des documents d'audit que j'ai consultés (recherche textuelle sur `docs/`, `audit/`, `test/audit/` : une seule mention, celle d'une clé de stockage). `[MESURÉ]` pour la recherche. C'est sans doute ce que le projet appelle « TOP3 learning » : le terme n'a aucune occurrence dans `lib/`. `[HYPOTHÈSE]`

### 7.2 Correctement réalisé, à conserver

| Mécanisme | Pourquoi |
|---|---|
| Projection des poids (`projeter`, `_remplirGroupe`) | Projection par dichotomie sur un facteur d'échelle, bornes individuelles et budget de groupe respectés ensemble, idempotente. Les valeurs non finies ou négatives sont ramenées au plancher et signalées. Mathématiquement saine. |
| Fonction de calcul unique | `_calculerScoreBrutEtCriteres` est appelée par la production, la capture T₀ et le contrôle. Aucune copie des 19 formules. |
| Note ELO neutre pour un cheval inconnu | Un cheval sans historique reçoit 50, et non 37,5 comme avant correction. |
| Non-partants de la musique ignorés | Ni pénalité ni point. |
| Journal d'intention ELO, refus d'une course déjà journalisée | Pas de double mise à jour ELO pour une même course. |
| Gel d'un critère corrélé à plus de 0,85 avec un autre | Bonne intention (éviter de compter deux fois la même information) ; l'exécution a une faiblesse : la valeur absolue de la corrélation est utilisée, le signe est perdu (point 3 du rapport du 27/11, clos par décision). |

### 7.3 Défauts structurels

| Réf. | Constat | Détail |
|---|---|---|
| NA-03 | Critère divergence inversé par rapport à son intention | §8.2 O, §12 |
| NA-04 | Critères discipline et distance : confusion d'unités | §8.2 G-H, §12 |
| NA-07 | Signal d'apprentissage biaisé par l'échelle des notes | §8.4 |
| NA-08 | Règles de base : la cote ne peut que monter | §8.4 |
| NA-14 | ELO : mise à jour non symétrique, partants hors arrivée ignorés | §8.3 |
| NA-13 | Seuils absolus appliqués à un score qui dépend de la taille du champ | §8.1 |
| — | Aucune fonction objectif, aucune probabilité, aucune séparation apprentissage / évaluation | §8.4, §13 |

### 7.4 Ce que l'IA ne produit pas

Le moteur produit un classement et un score. Il ne produit **pas de probabilité**. Les seules probabilités du code viennent de la cote (`_coteToProbabilite`, `gain_calculator.dart:300`), sans retrait de la marge de l'opérateur. Conséquence : rien de ce qui exige une probabilité (espérance de gain, mise de Kelly, calibration au sens statistique, détection d'un cheval sous-coté) ne peut être calculé correctement aujourd'hui. Les outils qui s'y essaient utilisent le score à la place (NA-10). `[MESURÉ]` pour l'absence (recherche textuelle), `[DÉRIVÉ]` pour la conséquence.

---

## 8. Inventaire et expertise des formules du BLOC 1

Rappel : aucune de ces formules n'est modifiée. Les alternatives sont des propositions à valider (§13, §17).

### 8.1 Score, normalisation, confiance, libellés

**F-01 — Score brut.** `ia_pronostic_engine.dart:1392`.
- *Formule* : `brut = Σ w_k · c_k`, `c_k ∈ [0, 100]`, `w_k ≥ 0`, `Σ w_k = 1` après projection (1,26 avant : état vierge uniquement).
- *Évaluation* : modèle additif linéaire. Simple, lisible, stable. Sa limite est connue : il suppose que les critères s'ajoutent sans interaction et sont sur une échelle commune. Or les 19 notes n'ont pas la même dispersion (écarts-types mesurés de 3,2 à 34,6). **L'influence réelle d'un critère est `w_k × σ_k`, pas `w_k`.**

Influence effective avec les poids par défaut projetés et les écarts-types mesurés sur 452 partants (`[DÉRIVÉ]` de mesures `[DÉCLARÉ]`) :

| Critère | Poids effectif | σ mesuré | Part d'influence |
|---|---|---|---|
| forme | 21,1 % | 26,4 | **28,2 %** |
| gains | 11,0 % | 34,6 | **19,3 %** |
| constance | 7,6 % | 29,6 | 11,4 % |
| record | 8,5 % | 21,5 | 9,2 % |
| distSpec | 5,8 % | 23,6 | 7,0 % |
| cote | 6,8 % | 19,4 | 6,6 % |
| jockey, victoires, divergence, repos, hippo, discipline | 18,2 % au total | — | 16,2 % au total |
| poidsRel, progression, placeDepart | 6,6 % au total | 3,2 à 9,9 | **2,2 % au total** |
| entraineur, elo, terrain, mouvCote | **14,5 % au total** | 0 | **0 %** |

Lecture : forme, gains et constance portent 59 % de la décision. Les quatre critères constants du corpus occupent 14,5 % du poids pour une influence nulle. Trois critères à faible amplitude en occupent 6,6 % pour 2,2 %. Ces chiffres valent pour le corpus de rejeu (44 courses) : en production, `elo` et `mouvCote` sont alimentés. `[DÉRIVÉ]`

- *Alternative* : standardiser chaque critère dans la course avant pondération, `z_k(i) = (c_k(i) − moyenne_course) / écart-type_course`, avec `z = 0` si l'écart-type est nul. Le poids devient alors l'influence. Avantage : un critère peu dispersé n'est plus écrasé, un critère constant ne coûte rien. Inconvénient : change tous les scores ; exige un réapprentissage complet des poids. `[PROMETTEUR]` — relève du §13, pas d'une correction.

**F-02 — Normalisation.** `ia_pronostic_engine.dart:1170-1229`.
- *Évaluation* : transformation affine croissante dans une course donnée. **Elle ne change jamais le classement** `[DÉMONTRÉ]` (coefficient `ρ·100/(max−min) + (1−ρ) > 0`). Elle change l'échelle.
- *Défaut (NA-13)* : le score affiché du premier vaut `100ρ + (1−ρ)·brut`. Pour un même brut de 60, il vaut 76,0 dans un champ de 6, 84,0 dans un champ de 10, 90,0 dans un champ de 14. Or ce score est comparé à des seuils absolus : libellé « FAVORI IA » à 75, `seuilSimpleGagnant` à 80. **La recommandation de pari dépend donc mécaniquement du nombre de partants**, sens inverse de la difficulté réelle (plus il y a de partants, plus gagner est difficile, plus le seuil est franchi aisément). `[DÉMONTRÉ]` pour la dépendance ; la conséquence sur les conseils est `[DÉRIVÉ]`.
- Les trois paliers de `ρ` créent des discontinuités à 6→7 et 12→13 partants.
- *Alternative* : décider sur une grandeur comparable d'une course à l'autre — une probabilité (§13.1) ou un écart standardisé entre le premier et le deuxième.

**F-03 — Confiance.** `ia_pronostic_engine.dart:1821`.
- *Formule* : `40 + 0,55 × (0,40·s₁ + 40·min(s₁−s₂, 50)/50 + 0,20·(s₂+s₃)/2)`, multipliée par un facteur de variance borné à [0,70 ; 1,05] puis par `calibration/50` borné à [0,85 ; 1,10], le tout borné à [40 ; 95].
- *Évaluation* : indice composite. Il hérite de la dépendance à la taille du champ de F-02 (ses entrées sont des scores normalisés). Ce n'est pas une probabilité et il n'a pas été confronté aux fréquences observées. La réserve R-M1 (deux formules de confiance divergentes) reste ouverte `[DÉCLARÉ]`.
- *Alternative* : la probabilité du favori issue d'un modèle calibré (§13.1), ou l'entropie de la distribution des probabilités de la course.

**F-04 — Libellés.** Deux fonctions aux seuils différents : `_determinerLabel` (75 / 52, `ia_pronostic_engine.dart:1639`) pour l'affichage, `_labelPourRangScore` (70 / 50, `ia_memory_service.dart:6235`) pour les statistiques par libellé. Un même cheval peut donc être « SÉLECTION » à l'écran et « FAVORI » dans les statistiques. `[MESURÉ]` par lecture. Incohérence mineure (NA-20).

### 8.2 Les 19 critères

Pour chacun : formule réelle, verdict, remarque. Les verdicts « neutre fréquent » renvoient au problème des données manquantes (§13.5).

| # | Critère | Formule réelle (résumé) | Valeur si donnée absente | Verdict |
|---|---|---|---|---|
| A | forme | Moyenne pondérée des 12 dernières sorties (poids 1,0 à 0,06), barème de points par place (100, 78, 60, 46, 35, 26, 18, 11, 6, 2), pénalité `15 × poids` par incident, ± tendance, + bonus de continuité | 25 ou 28 | **Pertinent, à conserver.** Deux remarques : le barème ignore le nombre de partants de la course passée (5ᵉ sur 6 = 5ᵉ sur 18) ; la valeur par défaut (25) pénalise un cheval inédit |
| B | gains | `100 × gains / gains_max_de_la_course` | 50 | Très dominé par un seul cheval riche (une valeur extrême écrase toutes les autres vers 0). Mélange gains de carrière d'un vétéran et d'un jeune. Échelle logarithmique ou rang préférable |
| C | record | `100 × (pire − mien) / (pire − meilleur)` dans la course | 50 | Sensible à une seule valeur extrême ; en trot seulement (couverture 31 %) |
| D | cote | `95 − 28·ln(c)`, borné [10 ; 95] | 50 | **Bonne forme** (le logarithme de la cote est l'échelle naturelle d'une probabilité). Sature à 10 dès c ≈ 21 : tous les outsiders reçoivent la même note. Un cheval sans cote reçoit 50, soit l'équivalent d'une cote de 5 |
| E | constance | `60·part(top 5) + 40·part(top 3) − 30·part(incidents)` sur 6 sorties | 25 | Redondant avec A (même source, la musique) |
| F | victoires | `22 × nombre de victoires sur 6 sorties` | 0 | Redondant avec A ; 5 paliers |
| G | discipline | Vitesse = distance / record, paliers 85 / 70 / 55 / 40, modulée par la catégorie | 50 | **Défaut d'unité — NA-04** |
| H | distSpec | Forme sur distance proche ; à défaut `forme × 1,15` si vitesse ≥ seuil, sinon `× 0,90` | — | **Même défaut d'unité — NA-04** dans la branche de repli |
| I | jockey | Paliers sur taux de victoire (14 à 60) + taux de place (12 à 40) | 50 | Paliers ; couverture 16,6 % |
| J | repos | Interpolation linéaire entre ancres : 7 j → 18, 21 j → 96, 90 j → 22 | 50 | Forme raisonnable. L'ancre « 7 jours = 18 » pénalise fortement une rentrée rapide, usuelle en trot : à vérifier par discipline |
| K | hippo | `0,6·min(200·taux_victoire, 100) + 0,4·min(125·taux_top3, 100)` + bonus de volume | 50 ; 55 sous 3 courses | Taux bruts sur petits effectifs : 1 victoire sur 3 courses = 33 % = note maximale partielle. Lissage nécessaire (§13.5) |
| L | entraineur | Paliers taux de victoire + taux de place + activité + forme sur 7 jours | 50 | Idem ; constant dans le corpus |
| M | elo | `(rating − 1200) / 8`, borné | 50 | **Incohérence d'échelle** : un cheval inconnu reçoit 50 ; un cheval connu au niveau de départ (1500) reçoit 37,5. Il faut 1600 pour retrouver 50. Avoir couru et rester moyen est donc pénalisé par rapport à n'avoir jamais couru |
| N | terrain | Taux de victoire et de top 3 sur le terrain du jour | 50 | Vocabulaires disjoints (surface contre état), critère constant : connu, décision métier en attente `[DÉCLARÉ]` |
| O | divergence | Voir ci-dessous | 50 | **Inversé — NA-03** |
| P | poidsRel | Paliers sur l'écart au poids moyen du champ | 50 | Galop seulement. Raisonnable. En handicap, le poids porté reflète la valeur attribuée au cheval : un cheval léger est un cheval jugé plus faible. Le signe n'est donc pas garanti `[HYPOTHÈSE]` |
| Q | progression | 50 ± âge ± part des gains récents ± tendance | — | Faible amplitude (38 à 68) |
| R | mouvCote | Paliers sur la variation relative de cote dans les 30 dernières minutes | 50 | Bonne idée, exécution fragile : la référence est la première cote *observée par l'appareil* dans la fenêtre, pas une cote de référence fixe. Deux utilisateurs voient deux valeurs. Paliers à ±10 %, ±20 %, ±40 % |
| S | placeDepart | Paliers selon le numéro de place | 50 | Amplitude 38 à 65, influence 0,4 % |

**Critère O, détail.** `zt_models.dart:831-857`. La cote « attendue » vaut `100 / (forme/10)`, soit 10 pour une forme de 100 et 50 pour une forme de 20. Le rapport `attendue / réelle` est ensuite transformé en note : grand rapport → 90, petit rapport → 25.

Le rapport est grand quand la cote réelle est **courte**. Le critère récompense donc les chevaux plus favoris que leur forme ne le justifie, et pénalise les chevaux délaissés par le marché malgré une bonne forme. Le commentaire du code et le libellé « ⚡ Coup préparé possible » (attribué à partir de 80) annoncent l'inverse.

| Forme (score long) | Cote 3 | Cote 8 | Cote 12 | Cote 20 | Cote 40 |
|---|---|---|---|---|---|
| 30 | 90 | 90 | 90 | 68 | 50 |
| 50 | 90 | 90 | 68 | 50 | 25 |
| 70 | 90 | 68 | 50 | 38 | 25 |
| 85 | 90 | 58 | 50 | 25 | 25 |

`[DÉRIVÉ]` par réplique arithmétique ; les quatre coins sont `[MESURÉ]` par la sonde S3.

Deuxième lecture du tableau : sur toute la colonne « cote 3 », la note vaut 90 quelle que soit la forme. Entre les cotes 2,5 et 4 environ, le critère est une fonction de la cote seule. C'est un second critère de cote, de même signe que D.

**Redondances.** Le projet les a déjà relevées (étude PMU seule, §2) : forme, constance, victoires et progression lisent la même musique ; cote, divergence et mouvCote lisent le marché. Avec NA-03, cote et divergence vont dans le même sens. Poids brut du marché : 0,08 + 0,04 + 0,06 = 0,18 sur 1,26.

### 8.3 ELO

`elo_service.dart:3338-3365`.

- *Formule* : pour chaque couple (i, j) de l'arrivée avec `j − i ≤ 3`, probabilité attendue `E = 1 / (1 + 10^((R_j − R_i)/400))`, gain `K_i·(1 − E)·0,7^(j−i−1)` pour le mieux classé, perte symétrique pour l'autre. `K` dépend de la discipline (24 à 36) et de l'expérience (40 à 52 sous 20 courses). Note de départ 1500, bornes [800 ; 2500].
- *Ce qui est bon* : formule d'Elo classique par paires, pondération décroissante avec l'écart de places, K plus élevé pour les débutants.
- *Défauts (NA-14)* :
  1. **Non symétrique.** Les 3 premiers ne sont comparés qu'à des chevaux classés derrière eux, les derniers classés qu'à des chevaux devant eux. Le vainqueur ne peut que gagner des points, le dernier classé ne peut qu'en perdre. La somme n'est pas nulle dès que les K diffèrent (débutant contre confirmé).
  2. **Les partants absents de l'arrivée publiée ne sont pas comparés.** L'arrivée officielle ne contient que 89 % des partants en médiane (minimum 19 %) `[MESURÉ]` sur 309 courses des fixtures. Les chevaux non classés ne perdent rien : un cheval battu loin est mieux traité qu'un cheval classé dernier.
  3. **Aucune notion d'incertitude ni d'ancienneté.** Une note acquise il y a un an vaut une note de la semaine dernière.
  4. **Identité par nom normalisé et discipline.** Deux chevaux homonymes partagent une note `[DÉRIVÉ]`, non mesuré.
- *Alternative* : Glicko (Glickman, 1999 `[PUBLIÉ]`) ajoute à chaque note un écart-type qui grandit avec l'inactivité et fixe l'ampleur de la mise à jour. Pour des courses à plusieurs concurrents, le modèle de Plackett-Luce (§13.1) traite l'arrivée entière en une fois et supprime l'asymétrie. `[PROMETTEUR]`

### 8.4 Apprentissage

**F-10 — Apprentissage global.** `ia_memory_service.dart:4371-4700`.

*Formule réelle.* Sur les 50 dernières courses (fenêtre de 45 jours, 90 à défaut), chaque cheval de chaque course reçoit deux coefficients selon sa place réelle :

| Place réelle | « bon » | « mauvais » |
|---|---|---|
| 1 | 1,0 | 0 |
| 2 | 0,6 | 0,4 |
| 3 | 0,5 | 0,5 |
| 4 – 5 | 0,3 | 0,7 |
| 6 et au-delà, ou non classé | 0 | 1,0 |

Pour chaque critère, on forme deux listes : `note × poids_course × bon` et `note × poids_course × mauvais`, où `poids_course = exp(−1,2·rang_d'ancienneté/nb) × clamp(log₁₀(nb_partants), 0,5, 1,4)`. Puis :

```
discrimination_k = [ moyenne(liste_bons) − moyenne(liste_mauvais) ] / 100
w_k ← w_k + f_k · ( lr · discrimination_k + 0,3 · mise_à_jour_précédente_k )
```

avec `lr = 0,08 × min(1, nb/20) × (0,3 si moins de 30 courses) × facteur_atypique`, et `f_k` un facteur fixe par critère (1,0 pour les 7 critères de base, 0,3 à 0,5 pour les 12 autres). Les poids sont ensuite projetés.

*Évaluation.*

1. **Ce n'est pas une descente de gradient.** Aucune fonction de perte n'est écrite, donc aucune dérivée n'est calculée. C'est une règle de mise à jour heuristique à deux moyennes. Conséquence : il n'existe pas de quantité dont on puisse dire qu'elle diminue, pas de critère de convergence, pas de mesure de surapprentissage.

2. **Biais d'échelle (NA-07).** Les deux moyennes sont des moyennes de produits « note × coefficient », divisées par le nombre d'entrées et non par la somme des coefficients. Pour un critère sans aucun pouvoir prédictif, de note moyenne `v`, dans un champ de `N ≥ 6` partants :

   ```
   discrimination = (v/100) · facteur_champ · [ 0,54 − (N − 2,7)/(N − 1) ]
   ```

   `[DÉMONTRÉ]` : la moyenne des coefficients « bon » sur leurs 5 entrées vaut 2,7/5 = 0,54 ; celle des coefficients « mauvais » sur leurs N − 1 entrées vaut (N − 2,7)/(N − 1). La formule redonne les trois valeurs mesurées par le projet (A-8) : −0,0175 pour N = 5, −0,10857 pour N = 8, −0,17333 pour N = 16, à 10⁻¹¹ près.

   Trois conséquences :
   - Un critère sans valeur est poussé vers le bas, d'autant plus fort que sa note moyenne est élevée. Avec les moyennes mesurées et N = 10 : victoires (moyenne 12) −0,033 ; cote (28) −0,077 ; forme (38) −0,103 ; repos (74) −0,200.
   - Pour qu'un critère **gagne** du poids, sa note moyenne chez les bien classés doit dépasser celle des autres d'un rapport de 1,40 à N = 8, 1,50 à N = 10, 1,64 à N = 16. Un critère dont l'échelle va de 38 à 68 (progression) ou de 38 à 65 (placeDepart) ne peut presque jamais y parvenir : rapport maximal 1,79 et 1,71.
   - Après projection, ce sont les différences entre critères qui comptent. Les critères à note moyenne basse sont donc **relativement favorisés**, indépendamment de leur valeur prédictive. Les deux poids trouvés au plafond dans la sauvegarde réelle du 13/11 sont `cote` (0,4018) et `victoires` (0,1507), c'est-à-dire les deux critères à la note moyenne la plus basse. C'est cohérent avec ce mécanisme ; ce n'est pas une preuve qu'il en soit la cause. `[HYPOTHÈSE]`

3. **Le signal mélange les courses.** La moyenne est prise sur tous les chevaux de toutes les courses. Un critère qui distingue les *courses* (par exemple une note de gains élevée dans les grandes épreuves) est confondu avec un critère qui distingue les *chevaux d'une même course*. Seul le second sert à pronostiquer.

4. **Les non-classés sont traités comme battus.** Un cheval absent de l'arrivée publiée reçoit « mauvais = 1 », qu'il soit arrivé 6ᵉ ou qu'il ne figure pas dans la liste publiée.

5. **Évaluation sur les données d'apprentissage.** Les pronostics qui servent à mesurer la réussite ont été produits par des poids appris sur ces mêmes courses ou leurs voisines. Aucun jeu de validation.

*Mesure du projet à retenir* : le mécanisme départage tout de même les critères entre eux — 12 critères sur 12 correctement ordonnés par rapport à la référence neutre dans le test S10-2 `[DÉCLARÉ]`. Le biais est un décalage commun, pas un brouillage. C'est ce qui explique que l'application fonctionne malgré lui.

**F-11 — Apprentissage par discipline.** `:4713`. Même structure, coefficients binaires (top 3 = bon ; places 4-5 = moitié-moitié ; reste = mauvais), 20 dernières courses, seuil de 5 courses. Même biais : pour un critère sans valeur, `discrimination = (v/100)·[0,8 − (N − 4)/(N − 3)]`, nul à N = 8, positif en dessous, négatif au-dessus `[DÉMONTRÉ]`. Les poids par discipline dérivent donc selon la taille habituelle des champs de la discipline.

**F-12 — Règles de base.** `:4995`. Cinq branches, pas fixe 0,06 :

| Condition | cote | forme | autres |
|---|---|---|---|
| Favori gagnant > 38 % | **+0,018** | +0,024 | jockey +0,009 |
| Mauvais classements > 35 % | **+0,024** | −0,018 | gains +0,012, distSpec +0,009 |
| Bon top 3 > 55 % | — | — | constance, record, repos en hausse |
| Bon top 3 < 20 % | **+0,012** | −0,015 | record, distSpec en hausse |
| Favori top 3 > 70 % | — | +0,006 | — |

**NA-08** : aucune branche ne diminue le poids de la cote. Que l'IA réussisse ou échoue, la cote monte. Ce mécanisme agit seul tant qu'il y a moins de 10 courses avec résultat, puis en repli. `[MESURÉ]` par lecture.

**F-13 — Ajustement par libellé.** `:6578-6624`. Pour chaque libellé fiable (5 attributions au moins), `delta = (0,5·taux_top1 + 0,3·taux_top3 + 0,2·taux_top5 − 40) / 1000`, ajouté au poids du critère associé, puis projection. Les taux sont **cumulés depuis l'origine** : tant que le cumul reste du même côté de 40, le poids avance du même pas à chaque passage, sans pas décroissant ni borne autre que le plafond du critère. Les bornes écrites en dur (0,08 ; 0,10 ; 0,08 ; 0,07) dupliquent celles de la projection. `[MESURÉ]` par lecture. Avec NA-03, le libellé « Coup préparé possible » désigne en réalité des chevaux à cote courte ; s'ils se placent souvent, le poids de `divergence` monte : nouveau renforcement du marché. `[DÉRIVÉ]`

**F-14 — Seuils adaptatifs.** `:6622-6691`. `seuil ← seuil + 0,015 × (taux_cible − taux_observé)`, cibles fixes (Simple Gagnant 30 %, Simple Placé 50 %, Tiercé 40 %…), 3 observations au minimum, pas borné à ±2. Régulateur proportionnel simple. Sens correct (réussite insuffisante → seuil plus exigeant). Deux réserves : les cibles ne sont pas justifiées par un calcul de rentabilité ; le seuil porte sur un score qui dépend de la taille du champ (NA-13). `[DÉRIVÉ]`

**F-15 — « Calibration ».** `:4899`. On coupe les courses en deux à la médiane de la variance des scores ; `calibration = 50 + (performance moyenne des courses à forte variance − performance moyenne des autres)`, borné [10 ; 90]. Ce n'est pas une calibration : aucune probabilité n'est comparée à une fréquence. C'est un test « quand l'IA est tranchée, réussit-elle mieux ? ». Utile, mais le nom induit en erreur, et la grandeur « performance » est elle-même un composite. Alternative au §13.2.

**F-16 — Score de performance d'un pronostic.** `:3992`. `40 si le favori gagne (20 s'il est dans les 3, 10 dans les 5) + 15 × nb de communs top 3 + 5 × nb de communs top 5`, multiplié par un bonus de peloton (1,03 à 1,15), borné à 100. Indice composite sans unité. Il sert à la calibration et au journal. À ne pas présenter comme une mesure de justesse.

**F-17 — Corrélations.** Pearson sur les 80 dernières courses, tous chevaux confondus, valeur absolue, seuil 0,65 pour l'affichage et 0,85 pour le gel. Même confusion entre variation d'une course à l'autre et variation dans la course qu'au point 3 de F-10. La corrélation devrait être calculée sur des notes centrées par course.

### 8.5 Formule IA + PMU du chantier 56

`S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)`, avec `B_i = C_i(t₀)`, `β = 1`, `λ = 0`.

**Ce qui est démontré et que je confirme.**

- `S_i(t) = C_i(t) + λ·E_i(t)` `[DÉMONTRÉ]`. La forme avec `B` et le crochet est une réécriture : elle n'ajoute aucune information.
- À `λ = 0`, `S = C` exactement, donc `M2 = 0` et `M3 = M1` **à condition que P(S) et P(C) soient calculés sur le même objet**. Dans le code, c'est vrai par construction : `mesurerPourCourse` passe le même classement pour C et pour S (`statistiques_comparatives.dart:1385-1386`). **M2 n'est donc pas mesuré, il est posé à zéro.** Le jour où λ ≠ 0, il faudra conserver C et S séparément ; aujourd'hui le contenu d'une actualisation conserve bien `brut_t` et `score_s`, mais la lecture ne les distingue pas. `[MESURÉ]` par lecture.
- `M1` est libre : il mesure l'effet de l'actualisation des faits entre t₀ et t.
- Ces égalités ne disent rien de la valeur prédictive de `E`. Le panneau le dit à l'écran.

**β = 1 : conserver.** Avec `β ≠ 1`, `S = (1−β)·B + β·C`. Pour `β < 1`, c'est un lissage entre l'ancien et le nouveau score. Ce serait défendable si les données tardives étaient plus bruitées que les données initiales. Rien ne le montre, et un paramètre de plus ne serait pas identifiable avec les volumes disponibles. La décision actuelle est la bonne. `[DÉRIVÉ]`

**λ = 0 : conserver, pour une raison supplémentaire.** Le projet a établi que les 18 coefficients ne sont pas démontrés. J'ajoute : tant que l'indicateur P est celui de NA-01, **aucune** estimation de λ ou des `a_k` ne peut être valide, puisque la mesure de performance qui servirait à les juger ne mesure pas la performance. NA-01 est un préalable à toute campagne.

**Ce que « IA + PMU » contient réellement à λ = 0.** `C(t)` diffère de `C(t₀)` par : les cotes plus récentes (critères cote et divergence), le mouvement de cote s'il est admissible, les non-partants, et l'ELO du moment. Ce sont presque toutes des informations de marché. Mais leur poids dans `C` est celui que l'apprentissage historique leur a donné — environ 10 % de l'influence avec les poids par défaut. **Le marché n'est donc pas combiné à l'IA : il y est dilué.** Et il était déjà présent dans `B`, par la cote du moment de T₀.

**Double comptage.** Si un jour `E` contient une information dérivée des cotes (enjeux, masses), elle s'ajoutera à trois critères qui la portent déjà. La condition V5 de la clôture mathématique (« non-redondance avec C mesurée ») couvre ce risque ; je la confirme comme indispensable.

**Échelle de E.** `|E| ≤ 1` et `λ` en points de score brut : cohérent. Mais l'écart médian entre deux rangs voisins vaut 0,50 point `[DÉCLARÉ]`. Un `λ` de 1 point suffit donc à inverser deux rangs voisins dans la moitié des cas. La sensibilité du classement à λ est forte dès les petites valeurs ; toute estimation devra rapporter la proportion de classements modifiés, pas seulement un gain moyen.

**Somme brute 1,26.** Sans effet tant que les poids sont projetés (Σ = 1). Elle n'agit que sur une installation vierge, où les scores sont plus élevés d'environ 7 points et les seuils absolus plus faciles à franchir `[DÉCLARÉ]` (mesure du projet). Décision D-1 en attente ; je n'ai rien à y ajouter.

**Pas R = 30 minutes.** Il coïncide avec l'instant de la cote de référence publiée (médiane 30,0 min avant le départ `[DÉCLARÉ]`). Choix cohérent. Sa justification reste empirique : aucune étude ne compare 30 à 20 ou 45 minutes, et elle n'est pas faisable sans historique de cotes horodatées.

**Cote consommée par l'IA.** L'étude du projet a mesuré que, sur le corpus, la cote directe est postérieure au départ dans 249 cas sur 249. Ce corpus a été collecté après les courses. En production, avant la course, la même lecture rend la cote du moment ; la mesure ne dit donc rien de la production. En revanche, elle interdit d'utiliser ce corpus pour évaluer le critère cote ou le pronostic « IA initial » : ce serait une fuite d'information future. `[DÉRIVÉ]`

**Formulations alternatives** : §13.3.

