# PRONOSTIC-HIPPIQUE-V2 — RAPPORT D'EXPERTISE GLOBALE (version complète)

**Date :** 12/12/2026. **Nature :** expertise en lecture seule. Aucune correction engagée, aucun commit, aucun push.
**Emplacement :** `/home/user/expertise_globale_20261212/` (hors dépôt). Pièces : `preuves/`.
**Dépôt :** HEAD `ca52ebae5e2255f23c32839461a964dedbdca6c5`, inchangé du début à la fin de l'intervention.
**Autre fichier du même dossier :** `RAPPORT_EXPERTISE_GLOBALE.md` (13 793 o) n'a pas été écrit par un appel visible de mon contexte. Voir §2.3. Je ne l'ai pas modifié.

## Conventions

| Étiquette | Sens |
|---|---|
| `[MESURÉ]` | Produit par une commande ou une exécution de cette intervention, ou d'une intervention antérieure alors datée. |
| `[DÉMONTRÉ]` | Démonstration arithmétique ou mathématique, vérifiable sans donnée. |
| `[DÉRIVÉ]` | Déduit de la lecture du code ou d'un calcul sur des faits mesurés ; non exécuté. |
| `[PUBLIÉ]` | Appuyé sur une publication dont titre, revue et année ont été retrouvés par recherche (annexe A). Je n'ai pas relu les articles. |
| `[PROMETTEUR]` | Fondé en théorie, non démontré sur nos données. |
| `[DÉCLARÉ]` | Repris d'un document du projet, non revérifié ici. |
| `[HYPOTHÈSE]` | Plausible, sans preuve. |
| `[NON VÉRIFIÉ]` / `[NON MESURABLE]` | Non examiné ici / impossible à établir avec les données disponibles. |

Références créées ici : **NA-nn** = constat nouveau ; **PC-nn** = fiche du plan correctif (§17) ; **ARB-Xn** = arbitrage à rendre (§16).

---

## 1. Synthèse générale

1. **État de référence conforme, dépôt intact.** `[MESURÉ]` Aucun fichier du dépôt n'a été écrit.

2. **Deux défauts nouveaux faussent les mesures du LOT 3.** `[MESURÉ]`
   - **NA-01.** L'indicateur « TOP n » compte les chevaux du pronostic qui figurent dans l'arrivée publiée, à n'importe quelle place. Sur une arrivée de 10 chevaux, un pronostic exact et un pronostic inversé obtiennent tous deux 1,0 de TOP1 à TOP5. M1, M2, M3 et les comparaisons par profondeur en dépendent.
   - **NA-02.** L'heure de départ est reconstruite avec la date du programme et l'heure locale de l'appareil. Pour une course du programme du 15/11 partant le 16/11 à 00:00 (heure de Paris), elle est fausse de 24 heures et l'identité construite (`R9C6_16112026`) ne correspond plus à la clé du résultat (`R9C6_15112026`). Les tests s'exécutent en UTC, où le défaut est invisible.

3. **Trois défauts touchent des critères protégés de l'IA.** Toute suite relève de votre décision.
   - **NA-03** `[MESURÉ]`. Le critère « divergence forme/cote » agit à l'inverse de l'intention écrite : forme forte et cote longue donnent 25, forme faible et cote courte donnent 90.
   - **NA-04** `[MESURÉ]`. Le critère « discipline » divise la distance de la course par la réduction kilométrique. En trot, tout cheval ayant un record obtient 85, quel que soit ce record.
   - **NA-07** `[DÉRIVÉ]`. L'analyseur de musique ne reconnaît pas les lettres `s` (steeple) et `c` (cross) : 504 performances sur 3 320 du corpus sont ignorées.

4. **L'apprentissage n'est pas une descente de gradient.** Aucune fonction objectif n'est dérivée. La règle porte un biais d'échelle (connu du projet sous A-8) dont je donne la forme exacte : dans un champ de 10 partants, un critère doit valoir en moyenne 50 % de plus chez les bien classés que chez les autres pour gagner du poids. `[DÉMONTRÉ]`, vérifié à 3·10⁻¹¹ près sur les trois valeurs mesurées par le projet.

5. **À λ = 0, « IA + PMU » est l'IA recalculée avec des données plus fraîches.** Le marché n'y entre que par trois critères (14 % des poids effectifs par défaut), dont un inversé. Le pronostic initial contient déjà la cote. La complémentarité IA/PMU n'est donc pas mesurable en l'état. `[DÉRIVÉ]`

6. **BLOC 2.** Le ROI/Value reste faux (BL2-A12, connu). Deux défauts nouveaux sur les conseils de mise : Kelly reçoit un score à la place d'une probabilité (NA-10) et une cote nette fixe de 3,5 pour tous les paris (NA-11). La cause donnée par l'audit pour le Laboratoire (BL2-A02/A03) est mathématiquement inexacte. La feuille de route déclare « aucune correction BLOC 2 » alors que BL2-A09 est corrigée et BL2-A16 résolue depuis le 25/11.

7. **E10-08 à E10-13 ont trois causes racines**, dont une touche aussi L0 (NA-05, mesuré). Une seule conception les ferme (PC-01).

8. **Deux alertes hors application.** Un second contexte d'exécution agit sur cette machine sans que je voie ses appels (§2.3). Un serveur HTTP ancien expose tout `/home/user`, dont le fichier d'identifiants Git (§2.5).

9. **Limites fortes.** Aucune suite complète, aucun `flutter analyze`, aucune mesure sur appareil. La sauvegarde et la restauration, les interruptions et reprises, le moteur de gains, les notifications, l'IA interactive et onze anomalies BL2 n'ont pas été examinés (§3, §15). Cette expertise n'est pas exhaustive.

---

## 2. État de référence et réserve de traçabilité

### 2.1 État du dépôt `[MESURÉ]` (06:37, recontrôlé jusqu'à 09:19)

| Élément | Déclaré | Constaté |
|---|---|---|
| HEAD / TREE | `ca52ebae…` / `c82fd877…` | identiques |
| Commits / fichiers suivis | 630 / 1 480 | 630 / 1 480 |
| Branche | `main` | `main` seule |
| Avance sur `origin/main` | 8 | 8 ; `git ls-remote` rend `29fd35e2…` : aucun push |
| Arbre de travail | propre | 0 ligne de statut, 0 remise |
| Archives | 14 | 14 (11 `.tar.gz`, 3 `.zip`) ; dossier inchangé depuis le 10/12 à 19:50 |
| 6 000 tests, analyses | — | **non rejoués** (consigne §2). Valeurs du 11/12 `[DÉCLARÉ]` |

### 2.2 Les cinq commits d'origine non établie

- Ils touchent 7 fichiers : 2 documents, 2 fichiers de test, 3 fichiers de `tool/journaux/`. `lib/`, `android/` et `pubspec.yaml` sont inchangés depuis `ffa3a5b`. `[MESURÉ]`
- Le reflog ne porte que des commits depuis le 08/12 ; aucun `reset`, `amend` ni `rebase` depuis. `[MESURÉ]`
- Les fichiers de test présents sont identiques à ceux de HEAD. Leurs dates (21:59 et 22:06) précèdent le début de la suite à 6 000 (22:14:33), et aucun fichier de `lib/` ou `test/` n'a été modifié après. Les fichiers testés sont donc ceux de HEAD. `[DÉRIVÉ]` (une date de fichier peut être modifiée ; rien ne l'indique)
- L'auteur git (`Yax54`) est celui de tous les commits : ce n'est pas un indice.
- **Origine : voir §2.3.**

### 2.3 Fait nouveau : deux contextes d'exécution, chacun aveugle à l'autre

| Fait | Étiquette |
|---|---|
| À 08:21:55, par un appel visible, j'ai créé et exécuté la sonde n° 3 (L0). | `[MESURÉ]` |
| À 08:27:43, la même sonde a été rejouée et son journal `…_REJEU_VISIBLE.log` écrit dans mon dossier. Aucun appel de mon contexte ne l'a fait. | `[MESURÉ]` |
| De 08:39 à 08:51, `RAPPORT_EXPERTISE_GLOBALE.md` (125 lignes, sections 1 et 2) a été écrit dans le même dossier, sans appel de ma part. | `[MESURÉ]` |
| Ce rapport, rédigé à la première personne, affirme l'inverse de ce que je vois : la sonde n° 3 y est décrite comme « apparue sans commande visible » et le rejeu de 08:27 comme « ma commande visible ». | `[MESURÉ]` (lecture intégrale) |
| Donc deux contextes du même assistant travaillent sur cette machine, avec les mêmes conventions, chacun ne voyant que ses propres appels. | `[DÉRIVÉ]` |
| Cela explique la réserve R-3 d'E10-02 et l'origine probable des cinq commits. | `[HYPOTHÈSE]` forte |
| Pourquoi la plateforme exécute deux contextes : non établi. | — |
| Les relevés chiffrés du rapport partiel concordent avec les miens. | `[MESURÉ]` |
| Effet sur le dépôt pendant cette intervention : aucun. | `[MESURÉ]` |

**Conséquences pratiques.** Tant que cette situation dure, deux séries d'écritures peuvent se croiser. Je n'ai écrit que des fichiers nouveaux, à nom unique, hors dépôt. Pour une intervention corrective, il faudra s'assurer qu'une seule session est active, sinon un commit peut embarquer des fichiers modifiés par l'autre.

### 2.4 Intégrité des preuves d'E10-02

| Point | Constat | Étiquette |
|---|---|---|
| Journal des consommateurs | Le fichier actuel (`+232`, 22:51) nomme 10 fichiers de test ; le suivi (l. 653) en annonce 11. Le journal ne contient pas sa ligne de commande. | `[MESURÉ]` |
| Passage à `+180` | Aucune trace retrouvée : remplacé sous le même nom. Les conclusions d'E10-02 n'en dépendent pas. | `[MESURÉ]` |
| Trois décomptes du même journal | 232 (compteur), 204 (`test(` dans les sources), 179 (noms distincts imprimés). | `[MESURÉ]` |
| ID-39, exécution individuelle | Passage JSON : 424 suites chargées, 1 test, `success`. | `[MESURÉ]` le 11/12 |
| ID-39, participation à la suite à 6 000 | Le journal de suite ne contient ni « ID-39 » ni le nom de son fichier (374 fichiers nommés sur 424). Elle repose sur l'arithmétique 5 993 + 1 + 5 + 1. | `[DÉRIVÉ]`, pas `[MESURÉ]` |
| Remède | L'option `--file-reporter json:<fichier>` existe dans cette version de Flutter. À utiliser à la prochaine suite légitime. | `[MESURÉ]` |

Mon rapport E10-02 présentait le passage JSON comme une « preuve directe » de participation. C'était trop fort : il prouve l'exécution individuelle et la découverte sans chemin, pas la présence dans le passage à 6 000.

**Statut d'E10-01.** Deux granularités, pas une contradiction. Le registre suit des points (E10-01 = une fonction, `CORRECTION VALIDÉE`). L'inventaire suit des exigences : la ligne E10-L3-04 regroupe E10-01, E10-09 et E10-11 et a été rétrogradée quand la même troncature a été trouvée ailleurs. Le tableau de bilan ne le montre pas.

**Autre écart du suivi.** Six anomalies démontrées, quatre lignes d'inventaire au statut d'anomalie. E10-L1-15 « Restaurations » reste `À VÉRIFIER` alors que AN-1.a et AN-3 démontrent que la restauration L1 admet des entrées incohérentes. `[MESURÉ]` Proposition en PC-12.

### 2.5 Alerte de sécurité hors application `[MESURÉ]`

- Un serveur `python3 -m http.server 5061 --directory /home/user`, lancé le 06/12, sert tout le répertoire personnel.
- Une requête d'en-tête (aucun contenu lu) rend 200 pour `/.git-credentials`, `/flutter_app/.git/config` et `/sauvegardes/`.
- Un journal de serveur voisin porte un accès depuis une adresse non locale : ces serveurs sont joignables hors de la machine.
- Le port 5070 sert `sauvegardes/` en entier ; les ports 8082, 8090 et 8099 servent des dossiers de livraison. Les ports 8081, 8095 et 8096 n'ont pas été examinés.
- Je n'ai arrêté aucun processus. Recommandation : arrêter le serveur 5061 et renouveler le jeton GitHub (PC-17).
- Effet de bord : mes douze requêtes d'en-tête ont ajouté des lignes à quatre journaux de serveurs hors dépôt.

### 2.6 Ce que cette intervention a écrit

| Écriture | Lieu |
|---|---|
| Ce rapport, trois sources de sondes, quatre journaux de sondes | `/home/user/expertise_globale_20261212/` |
| Une copie isolée du projet (sans `build/` ni `.git/`) | `/tmp/expertise_iso_20261212/` |
| Dépôt `/home/user/flutter_app` | **rien** |

---

## 3. Périmètre réellement examiné — matrice de couverture

`lib/` compte 205 fichiers et 179 452 lignes. J'en ai lu une fraction. La matrice dit ce qui a été fait, pas ce qui est conforme.

Légende : **L** = lu ; **M** = mesuré par sonde ; **R** = preuve antérieure réutilisée ; **P** = lu partiellement ; **—** = non examiné.

| Domaine | Élément | Couverture | Résultat |
|---|---|---|---|
| LOT 1 | Clés et identités (`identifiants.dart`, `IdentiteCoursePmu`) | L, R (IC-1 à IC-5) | conforme sur données cohérentes |
| LOT 1 | Stockage L1 (`resultat_officiel_repository`) | L, R (AN-1 à AN-6) | E10-08, 09, 10, 13 |
| LOT 1 | Stockage L0 (`arrivee_officielle_service`) | P, M (S5 à S7) | NA-05 |
| LOT 1 | Heure de départ, fuseau, changement de journée | L, M (S2) | NA-02 |
| LOT 1 | Purge | P (site d'E10-12) | E10-12 ; reste non examiné |
| LOT 1 | Conversions numériques | L (recherche sur `lib/`) | 84 occurrences de `(… as num?)?.toInt()` dans 23 fichiers ; 4 sur des champs d'identité |
| LOT 1 | Schéma SQLite, index | P (liste des index) | rien relevé |
| LOT 1 | Sauvegarde, export, import, restauration | **—** | non examiné |
| LOT 1 | Interruptions, reprises, redémarrages | **—** | non examiné |
| LOT 1 | Déduplication, migrations V5/V6 | **—** | non examiné |
| LOT 2 | Capture T₀ (`capturerDepuisPartants`) | L | conforme par lecture |
| LOT 2 | Contrôle C et score S (`controlerCourseT0`) | L | conforme ; remarques §8.9 |
| LOT 2 | Persistance des actualisations, verrou T−10 | P | NA-02, NA-08, E10-05 |
| LOT 2 | Déclencheur T−10, clôture temporelle | P (constantes) | dépend de NA-02 |
| LOT 2 | Lecture externe, pronostics externes | P | E10-11 |
| LOT 3 | Indicateurs, M1/M2/M3 | L, M (S1) | NA-01, NA-09, NA-17 |
| LOT 3 | Panneau des statistiques comparatives | P | NA-08, PC-09 |
| LOT 3 | Auras (`_attribuer`) | L | §8.11 |
| LOT 3 | Fenêtres explicatives, double pronostic, affichages | **—** | non examiné |
| LOT 3 | Conservation nominative | R (CE2.e) | non relue |
| LOT 3 | Moteur de gains, résolveur de rapports, verdicts B0/B1 | **—** | non examiné (protégé) |
| LOT 3 | Simulateur financier officiel | P (structure) | conception saine |
| BLOC 1 | 19 critères | L (les 19 formules), M (S3, S4) | §8 |
| BLOC 1 | Poids, projection | L, R | §8.3 |
| BLOC 1 | Normalisation, étiquettes, confiance | L | NA-13 |
| BLOC 1 | Apprentissage global, par discipline, règles de base | L, R (A-8) | NA-06, NA-18 |
| BLOC 1 | ELO | P (formules) | NA-12 |
| BLOC 1 | Calibration, corrélations | L | §8.7 |
| BLOC 1 | Seuils adaptatifs, cascade de recommandation | P | non conclu |
| BLOC 1 | « TOP3 Learning » | **—** | je n'ai pas identifié de mécanisme distinct sous ce nom |
| BLOC 1 | Journée atypique, tendance de forme | P | non conclu |
| BLOC 2 | Laboratoire IA | L | NA-14, NA-15 |
| BLOC 2 | ROI/Value | L | BL2-A12 confirmé |
| BLOC 2 | Onglet Statistiques IA | P | BL2-A09 corrigé |
| BLOC 2 | Backtesting, Kelly | P | NA-10, NA-11 |
| BLOC 2 | Outsiders, mise suggérée, probabilités de gain | P | NA-19 |
| BLOC 2 | IA interactive, narration, personnalité | **—** | non examiné |
| BLOC 2 | Outils d'audit et de diagnostic, cache d'audit | **—** | non examiné |
| BLOC 2 | BL2-A04, A06, A07, A08, A11, A14, A15, A17, A18, A21, A22 | **—** | statut réel non revérifié |
| BLOC 3 | Points associés au BLOC 2 | **—** | non examiné |
| Documents | Feuille de route, suivi E10, clôture mathématique, audit des 19 critères, rapport BLOC 2 | P | exploités |
| Documents | Registre des arbitrages (237 Ko), rapport BLOC 3, listes de contrôle des lots | **—** | consultés par recherche de mots seulement |
| Technique | Performances | L seulement | aucune mesure |

---

## 4. Preuves réutilisées et sondes nouvelles

### 4.1 Preuves existantes réutilisées, sans rejeu

- Suite du 11/12 : `+6000 ~1`, journal `SUITE_E10_02_20261211_221433.log`.
- IC-1 à IC-5, CE2.e, ID-1 à ID-39, CP-1 à CP-18 : journaux d'E10-01 et d'E10-02.
- AN-1 à AN-6 : `tool/journaux/e10_02_ce_anomalies_*` (`+0 −10`, attendu).
- Sept mutations M1 à M7 d'E10-02.
- `docs/AUDIT_FONCTIONNEL_19_CRITERES.md` : distribution des 19 scores sur 44 courses et 452 partants.
- `test/audit/RAPPORT_FINAL_20261127.md` (A-8, A-9) et `RAPPORT_DECISIONNEL_POIDS_IA.md` (poids de la sauvegarde du 13/11).
- `docs/CLOTURE_PHASE_MATHEMATIQUE_CHANTIER56.md` et `ETUDE_FINALE_E_ET_LAMBDA_CHANTIER56.md`.
- Fixtures réelles du programme PMU (5 journées, 316 courses) et du corpus (44 courses).

### 4.2 Sondes nouvelles (copie isolée, aucune écriture dans le dépôt)

Chaque sonde répond à une question que la lecture seule laissait ouverte.

| Sonde | Question | Résultat | Journal |
|---|---|---|---|
| S1 | Le TOP n distingue-t-il un bon pronostic d'un mauvais sur une arrivée complète ? | Non : 1,0 dans les deux cas, pour n = 1 à 5 | `SONDE_EXPERTISE_TZ_*.log` |
| S2 | Que vaut `heureDateTime` pour une course réelle partant à 00:00 le lendemain ? | Paris : écart de 24 h, clés différentes. UTC : aucun écart | idem |
| S3 | Dans quel sens agit la divergence ? | Inverse de l'intention écrite | `SONDE_EXPERTISE_2.log` |
| S4 | Le critère discipline dépend-il du record ? | Non : 85 pour 1'12, 1'20 et 1'30 | idem |
| S5 à S7 | L0 perd-il des données comme L1 (E10-13) ? | Oui si le mois est indécodable (S6) | `SONDE_EXPERTISE_3_L0.log` |

Les sept tests passent (`EXIT=0`) : ce sont des mesures, pas des assertions. La consigne demandait d'expliquer chaque test avant de l'exécuter ; je ne l'ai fait que sommairement.

---

## 5. Expertise des LOTS 1, 2 et 3

Les trois lots restent clos. Tout ce qui suit relève d'É10 renforcée (ARB-56).

### 5.1 LOT 1 — ce qui est bien fait et doit être conservé

- **Clé `ci_`** : SHA-256 de `date|R|C`, 16 chiffres hexadécimaux (64 bits). Pour un million de courses, la probabilité d'une collision est d'environ 3·10⁻⁸ (n²/2⁶⁵). `[DÉMONTRÉ]` Cette borne remplace avantageusement la recherche empirique sur 60 000 identités : la limite résiduelle d'E10-02 sur ce point peut être levée.
- **`IdentiteCoursePmu.construire`** refuse une date non réelle, un numéro absent ou non positif. `[DÉRIVÉ]`
- **L0** relit ce qu'il vient d'écrire avant de l'adopter en mémoire, et rejette à la lecture une entrée rangée dans le mauvais mois. Son identité ne vient que de la clé. L0 n'a donc pas d'équivalent d'E10-08 ni d'E10-10. `[DÉRIVÉ]`
- **Validation numérique d'E10-01** (finitude, intégralité, capacité) : à généraliser, pas à refaire.

### 5.2 LOT 1 — défauts

**Trois causes racines pour E10-08 à E10-13 et NA-05.**

| Cause racine | Anomalies | Mécanisme |
|---|---|---|
| RC-A : une identité portée deux fois, jamais confrontée | E10-08 (clé / champs), E10-10 (mois du shard / entrée), E10-12 (colonne / contenu) | Deux sources disent quelle est la course ; le code en lit une pour ranger et l'autre pour servir. |
| RC-B : conversion tolérante d'un champ d'identité | E10-09, E10-11 (et E10-01, corrigée) | `(x as num?)?.toInt()` tronque et sature. |
| RC-C : lecture tolérante suivie d'une réécriture intégrale | E10-13, NA-05 | Ce qui n'a pas été compris à la lecture est absent de la mémoire, donc effacé à l'écriture suivante. |

**NA-05 — L0 efface un mois qu'il n'a pas su décoder.** `[MESURÉ]` S6, stockage simulé.
- Un mois écrit par un format plus récent (`v = 2`) est refusé à la lecture. L'écriture suivante réécrit le mois avec la seule entrée nouvelle : deux résultats disparaissent (144 → 120 octets), et l'écriture annonce un succès.
- Une entrée illisible parmi des saines est supprimée du disque à l'écriture suivante (S7).
- Le commentaire du code (« conservés intacts ») n'est vrai que jusqu'à la prochaine écriture.
- Défaut latent : la version de format vaut 1 partout aujourd'hui. Il surviendrait après un retour à une version antérieure de l'application, ou sur un contenu altéré.

**NA-02 — l'heure de départ mélange deux calendriers.** `[MESURÉ]` S2 ; conséquences `[DÉRIVÉ]`.
- `zone_turf_service.dart:630-635` convertit l'instant du départ en heure locale de l'appareil et n'en garde que `HH:mm`.
- `ZtCourse.heureDateTime` (`zt_models.dart:1337`) recolle cette heure sur la date du programme.
- La ligne 649 construit la clé L0 avec la date du programme ; la ligne 660 construit l'identité avec la date locale du départ.
- Cas réel des fixtures : R9C6 (Maroñas) du programme du 15/11 part le 16/11 à 00:00 à Paris. Heure reconstruite : 15/11 à 00:00, soit 24 heures trop tôt. Clé L0 `R9C6_15112026`, identité `R9C6_16112026`.
- Conséquences pour cette course : verrou T−10 calculé la veille, donc toute actualisation refusée comme postérieure au verrou ; fenêtre du critère R jamais ouverte ; raccordement du résultat officiel manqué (la clé cherchée n'existe pas).
- Fréquence, calculée sur les 316 courses des fixtures : 1 course pour un appareil à l'heure de Paris, 51 à La Réunion, 168 à Tokyo ; 0 en UTC, à Londres, à New York. `[DÉRIVÉ]` (logique reproduite en Python)
- Les 33 fichiers de test qui touchent `heureDateTime` s'exécutent en UTC.
- Les tests de fuseau existants (`fuseau_chaine_heure_depart_test.dart`) portent sur `PmuCourse.heureDepart`, qui est un instant correct. Le défaut est en aval, dans `ZtCourse`.

**Conversions numériques.** 84 occurrences de `(… as num?)?.toInt()` dans 23 fichiers ; 4 portent sur une réunion ou une course, sur les deux sites déjà connus. `[MESURÉ]` par expression régulière : d'autres formes de conversion ont pu m'échapper.

**Non examiné** : sauvegarde, export, import, restauration, interruptions et reprises, déduplication, migrations.

### 5.3 LOT 2 — ce qui est bien fait

- La capture de T₀ part des partants réellement produits : une seule analyse, un seul instantané.
- Les poids effectifs, la calibration et les paramètres de normalisation sont figés dans l'instantané.
- L'inégalité T−10 admet l'égalité et refuse le dépassement ; une actualisation antérieure à T₀ est refusée.
- Aucune ligne n'est écrite quand rien n'a changé ; aucun écrasement.
- Le critère R est soumis à une admissibilité temporelle évaluée à l'instant de référence.
- La normalisation n'a qu'une implémentation, partagée par la production et le contrôle.
- Les scores bruts `brut_t0`, `brut_t` et le différentiel sont conservés dans chaque actualisation : c'est ce qui rend possibles les estimations hors production du §13.

### 5.4 LOT 2 — défauts et réserves

- **NA-02** fausse le verrou pour les courses dont le jour local diffère du jour du programme.
- **E10-05** `[DÉRIVÉ]` : le chemin d'écriture refuse un instant postérieur au verrou ; un état tardif ne peut donc pas être écrit par ce chemin. Restent non couverts : un changement d'horaire après écriture, et l'effet de NA-02. Non exécuté.
- **NA-16** `[MESURÉ]` : `S = B + (C − B)` est calculé en virgule flottante. Sur 100 000 tirages, `a + (b − a) ≠ b` dans 14,9 % des cas, avec un écart maximal de 1,4·10⁻¹⁴. Sans effet sur un classement hors égalité stricte, mais « S = C » est vrai à 10⁻¹⁴ près, pas au bit près. Remède : quand λ = 0, affecter `S = C` directement.

### 5.5 LOT 3 — défauts

**NA-01 — le TOP n ne mesure pas la réussite à la profondeur n.** `[MESURÉ]` S1.
- `indicateurTopN` (`statistiques_comparatives.dart:1223`) compte, parmi les n premiers du pronostic, ceux qui figurent dans l'arrivée à n'importe quelle place.
- L0 conserve l'ordre d'arrivée complet. Sur les 309 arrivées des fixtures, 92 publient 12 places ou plus ; la médiane du rapport chevaux classés / partants est 0,89. `[MESURÉ]`
- Mesure : arrivée de 10 chevaux, pronostic exact puis pronostic inversé : 1,0 dans les deux cas pour n = 1 à 5. Favori arrivé 2ᵉ : TOP1 = 1,0, « premier cheval » = 0,0.
- Le test existant T1 affirme que TOP1 égale l'indicateur du premier cheval. Il le vérifie sur une arrivée de trois chevaux, où le défaut ne se voit pas.
- Le code est conforme à son commentaire ; c'est la définition qui ne mesure pas ce qu'on cherche.
- Touchés : P(B), P(S), M1, M3 par profondeur, compteurs « mieux / moins bien classé », comparaison PMU T₀ / T−10, ajustements qualifiés TOP1, TOP3, TOP5.
- Ces valeurs sont calculées à l'affichage : aucune donnée conservée n'est fausse. `[DÉRIVÉ]`

**NA-09 — rang moyen avec la valeur 99 pour un non-classé.** `[DÉMONTRÉ]` Sélection classée 1ᵉʳ, 2ᵉ et non classé : (1 + 2 + 99) / 3 = 34. Un seul non-classé domine la moyenne.

**NA-08 — les courses sans évolution sont exclues de M1.** `[DÉRIVÉ]`
- Quand le contrôle ne change rien, aucune ligne d'actualisation n'est écrite (`persistance_actualisation_t0.dart:564-585`).
- `lireDernierEtatS` rend alors `null`, et le panneau exclut la course (« aucune actualisation conservée »).
- Or pour ces courses M1 vaut 0 par définition. La moyenne de M1 ne porte donc que sur les courses qui ont changé : c'est un biais de sélection.

**NA-17 — un décodeur JSON maison.** `[DÉRIVÉ]`
- `_Decoder` (`statistiques_comparatives.dart:1986`) relit le contenu des actualisations. `projection_pronostics_pmu.dart:1079` relit le même contenu avec `jsonDecode`. Deux lecteurs pour un même contenu.
- Le décodeur maison ne signale aucune erreur : nombre illisible → `0.0` (E10-03), contenu tronqué → objet partiel, tout ce qui ne commence pas par `true` → `false`.
- L'écrivain de production ne peut pas produire un nombre illisible. Le repli d'E10-03 n'est donc atteignable que sur un contenu altéré.
- Le défaut corrigé en R16 (un rang `1` relu `1.0`) venait de ce décodeur. `jsonDecode` rend un entier pour un littéral entier.

**E10-04** `[DÉRIVÉ]` : la comparaison PMU T₀ / T−10 (`panel:762-778`) se trouve après le `continue` qui écarte les courses sans B ou sans S (`:661-668`). Elle exige donc deux états qu'elle n'utilise pas.

**E10-06** : lecture seule, rien de nouveau. L0 l'emporte ; une divergence avec L1 n'est ni comptée ni affichée.

**E10-07** : non instruit.

**Agrégation** `[DÉRIVÉ]` : le panneau affiche des moyennes et des compteurs, sans intervalle ni test apparié. Il examine au plus les 200 courses les plus récentes et l'indique (« 200 max »).

---

## 6. Raccordements entre les lots

| Maillon | Rupture ou écart de sens | Référence |
|---|---|---|
| Acquisition → identification | Date du programme d'un côté, date locale du départ de l'autre | NA-02 |
| Identification | Trois conventions de clé (`R…C…_date`, `ci_`, `co_`) et une quatrième dans la mémoire IA, avec repli de l'une sur l'autre (`ia_memory_service.dart:1943-1947`) | `[DÉRIVÉ]` |
| Calcul → décision | Les seuils de pari comparent un score affiché dont le niveau dépend de la taille du champ | NA-13 |
| Résultat → apprentissage | Un cheval devenu non-partant après le pronostic est absent de l'arrivée et compté comme perdant | NA-20, à confirmer |
| Résultat → apprentissage | L'arrivée par groupes est aplatie en liste ; traitement des ex æquo non relu | `[NON VÉRIFIÉ]` |
| Résultat → statistiques | TOP n sur l'arrivée entière | NA-01 |
| Persistance → lecture | Deux décodeurs pour le même contenu | NA-17 |
| Stockage L1 → tous consommateurs | Entrée servie sous une identité qu'elle ne porte pas | E10-08 |
| L1 → apprentissage | `ia_memory_service.dart` ne référence pas le dépôt L1 ; l'apprentissage est alimenté par L0. Une entrée L1 mal rangée ne l'atteint donc pas directement. | `[DÉRIVÉ]` (recherche sur un fichier ; ELO non vérifié) |
| Calcul → outils du BLOC 2 | Laboratoire, ROI/Value, backtesting et outsiders ne lisent que les pronostics IA initiaux. Seul l'onglet Statistiques lit les tables du chantier 56. Ces outils ne sont pas adaptés aux modes 2 et 3. | `[MESURÉ]` (recherche sur 8 fichiers) |
| Outils financiers | La cote du favori sert de dividende | BL2-A12, NA-15 |

---

## 7. Expertise technique du BLOC 1

- Le moteur (`ia_pronostic_engine.dart`, 2 276 lignes) a trois producteurs qui passent tous les poids effectifs ; les replis de poids codés en dur ne sont pas atteints. `[DÉCLARÉ]`, cohérent avec ma lecture.
- La mémoire IA (`ia_memory_service.dart`, 8 729 lignes) conserve jusqu'à 600 pronostics dans les préférences partagées, compressés. `_save()` a 19 sites d'appel et resérialise l'ensemble à chaque fois. `[MESURÉ]` pour le décompte ; coût non mesuré.
- Deux fonctions d'étiquette portent des seuils différents : 75 / 52 dans le moteur (`:1641`), 70 / 50 dans la mémoire (`:6236`). `[MESURÉ]`
- Les commentaires représentent 33 à 48 % des quatre plus gros fichiers lus. Ils portent l'historique des corrections, utile mais coûteux à relire. `[MESURÉ]`
- Le journal d'intention de l'ELO et la file sérialisée d'écriture n'ont été que parcourus.

---

## 8. Formules du BLOC 1

**Limite de format.** La consigne demande une fiche complète par formule. Je la fournis pour les formules qui posent problème. Les autres sont dans le tableau d'inventaire avec un verdict court.

### 8.1 Inventaire des 19 critères

Toutes les notes sont sur 0 à 100 ; 50 est la valeur neutre en l'absence de donnée, sauf mention. Références : `ia_pronostic_engine.dart` (E) et `zt_models.dart` (Z).

| Critère | Formule lue | Verdict |
|---|---|---|
| A forme (Z:1037) | 12 dernières sorties, poids 1,0 à 0,06, points par place (100, 78, 60, 46, 35, 26, 18, 11, 6, 2), pénalité de disqualification, bonus de tendance | Cohérent. Touché par NA-07. |
| B gains (E:1550) | gains / gains maximaux du champ × 100 | Linéaire sur une grandeur très dissymétrique : un cheval riche écrase le champ. Alternative : `100·ln(1+g)/ln(1+g_max)` ou rang. `[PROMETTEUR]` |
| C record (E:1565) | (pire − mien) / (pire − meilleur) × 100 | Sensible à une valeur extrême ; compare des réductions obtenues à des distances différentes. Couverture 31 %. |
| D cote (E:1589) | 95 − 28·ln(cote), borné à [10 ; 95] | Monotone, correct. Une cote absente vaut 50, soit l'équivalent d'une cote de 5,0. |
| E constance (E:1596) | 6 dernières : 60 × part dans les 5 premiers + 40 × part dans les 3 premiers − 30 × part d'arrêts | Redondant avec A (même source). |
| F victoires | 22 × victoires sur 6 sorties | 5 à 6 paliers ; sous-ensemble de A. |
| G discipline (E:1438) | paliers sur distance / record | **NA-04**. |
| H distance (E:1480) | forme à ±100 m, sinon forme × 1,15 ou × 0,90 selon distance / record | **NA-04** : devient une copie de A. |
| I jockey (E:1508) | paliers sur taux de victoire et de place | Couverture 16,6 %. Pas de correction des petits effectifs. |
| J repos (Z:627) | interpolation linéaire entre 10 points, maximum à 21 jours | Identique pour toutes les disciplines. `[HYPOTHÈSE]` d'inadaptation au trot. |
| K hippodrome (Z:608) | 0,6 × (taux de victoire × 200) + 0,4 × (taux de place × 125) + bonus | Aucun lissage des petits effectifs : 1 victoire sur 3 courses pèse comme 10 sur 30. |
| L entraîneur (Z:676) | paliers | Constant à 50 aujourd'hui (historique absent à la source). Connu. |
| M ELO (Z:757) | (note − 1200) / 8 | **NA-12**. |
| N terrain (Z:766) | taux par état du terrain | Constant à 50 (vocabulaires disjoints). Connu. |
| O divergence (Z:831) | paliers sur cote attendue / cote | **NA-03**. |
| P poids (Z:863) | paliers sur l'écart au poids moyen, galop seulement | Cohérent. |
| Q progression (Z:906) | 50 + âge + part des gains récents + tendance | Amplitude 38 à 68. |
| R mouvement de cote | paliers sur la variation relative depuis le premier relevé | **NA-23**. |
| S place au départ (E:2158) | paliers | Amplitude 38 à 65 ; influence quasi nulle. |

**Influence réelle = poids effectif × écart-type.** Écarts-types mesurés par le projet sur 452 partants ; poids par défaut après projection. `[DÉRIVÉ]`

| Critère | Poids effectif | Part de l'influence |
|---|---|---|
| forme | 21,1 % | 28,2 % |
| gains | 11,0 % | 19,3 % |
| constance | 7,6 % | 11,4 % |
| record | 8,5 % | 9,2 % |
| distance | 5,8 % | 7,0 % |
| cote | 6,8 % | 6,6 % |
| les neuf suivants | 24,7 % | 18,3 % |
| entraîneur, ELO, terrain, mouvement de cote | 14,5 % | 0 % (constants dans le corpus rejoué) |

Forme, constance, victoires et distance viennent toutes de la musique : 50 % de l'influence repose sur une seule source. L'ELO et le mouvement de cote sont constants dans le rejeu, pas forcément en production.

### 8.2 Fiches des critères en défaut

**NA-03 — Divergence forme/cote (Z:831-857).** `[MESURÉ]` S3 ; mécanisme `[DÉMONTRÉ]`.
- Formule : `cote attendue = 1000 / forme`, bornée à [1,5 ; 50], avec la forme bornée à [10 ; 90]. `ratio = cote attendue / cote`. Note 90 si ratio ≥ 2,5 … 25 si ratio < 0,6. Neutre sous une cote de 2,5.
- Ce qui ne va pas : un ratio élevé signifie que la cote réelle est plus **basse** qu'attendu. Le commentaire lit le ratio à l'envers.
- La cote attendue vaut au moins 11,1 quelle que soit la forme. Toute cote entre 2,5 et 4,4 reçoit donc 90.
- Mesures : forme forte et cote 30 → 25 ; forme forte et cote 3 → 90 ; forme faible et cote 3 → 90 ; forme faible et cote 30 → 68.
- Effet réel : le critère est une fonction décroissante de la cote, donc un doublon du critère D, avec une modulation par la forme dans le mauvais sens.
- Consommateur exposé : le ROI/Value retient les chevaux de divergence ≥ 60 comme « paris de valeur » (`roi_value_service.dart:257`). Il sélectionne donc des cotes courtes.
- Le projet avait relevé deux écarts entre commentaires et seuils et conclu qu'ils n'étaient pas fonctionnels. Le sens du critère n'avait pas été examiné.
- Solution possible : comparer la probabilité du modèle à la probabilité implicite de la cote, `ln(p_modèle / p_marché)`. Elle suppose la couche de probabilités du §13.
- Critère protégé : décision en ARB-A4.

**NA-04 — Discipline et distance (E:1438, E:1480).** `[MESURÉ]` S4.
- Formule : `vitesse = distance de la course / record en secondes`, paliers à 12, 10,5 et 9.
- En trot, le record est une réduction kilométrique (1'12 = 72 secondes par kilomètre). 2 700 / 72 = 37,5 : le palier maximal est toujours atteint.
- Mesure : 85 pour 1'12, 1'20 et 1'30 ; 50 sans record. Les modulations de catégorie (× 0,92, × 0,88, × 1,06) expliquent les six valeurs distinctes relevées par l'audit du projet (50 à 90,1).
- Le critère H subit la même erreur : 95,1 avec record, 74,4 sans, pour la même musique.
- Effet réel : ces deux critères notent la présence d'un record, pas sa valeur.
- Correction d'unité : `vitesse = 1000 / réduction`. Pour le galop, la nature du record lu n'a pas été vérifiée.
- Critères protégés : ARB-A5.

**NA-07 — Musique : steeple et cross ignorés (Z:342, E:1616).** `[DÉRIVÉ]`, à confirmer par un test ciblé.
- L'expression régulière n'accepte que les suffixes `a`, `m`, `h`, `p`.
- Dans les 453 musiques du corpus, environ 504 performances sur 3 320 portent `s` ou `c` (décompte par expression approchée).
- Effet : pour un cheval d'obstacle, la forme, la constance et les victoires sont calculées sans ses courses de steeple et de cross.

**NA-12 — ELO : le premier résultat fait baisser la note (Z:757).** `[DÉMONTRÉ]`
- Cheval inconnu : 50. Cheval à 1 500 (valeur initiale) : 37,5. Le point neutre de la formule est 1 600.
- Un cheval perd donc environ 12,5 points sur ce critère dès sa première course enregistrée, même s'il la gagne.
- Autres limites lues : mise à jour par paires limitée aux trois suivants, aucune décroissance en cas d'inactivité, clé par nom normalisé (homonymes).
- Alternative : note avec incertitude, type Glicko `[PUBLIÉ]`, où l'absence d'historique se traduit par une incertitude large et non par une note.

**NA-23 — Mouvement de cote : la référence est le premier relevé observé.** `[DÉRIVÉ]`
- `variation = (cote courante − premier relevé de la fenêtre) / premier relevé` (`cote_tracker_service.dart:581-583`).
- Si l'application commence à observer à T−12, la variation est presque nulle. Le critère mesure le mouvement depuis le début de l'observation, pas depuis une référence fixe.
- Une variation relative traite de la même façon 2,0 → 1,6 et 20 → 16, alors que le déplacement de probabilité est très différent.
- Alternative : écart de `ln(cote)` par rapport à la cote de T₀, déjà capturée.

### 8.3 Poids et projection

- Somme brute 1,26 ; la projection ramène la base (0,71) à 0,60 et les enrichis (0,55) à 0,40. `[DÉCLARÉ]`, recalculé.
- La projection est idempotente et respecte les bornes. À conserver.
- Elle peut inverser le signe d'un déplacement voulu par l'apprentissage (A-9, connu).

### 8.4 Normalisation, étiquettes et seuils — NA-13

- Formule : `affiché = r × normé + (1 − r) × brut`, avec r = 0,40 (6 partants ou moins), 0,60 (7 à 12), 0,75 (13 et plus). Aucune normalisation sous 3 partants ou si l'amplitude est ≤ 1.
- La transformation est affine et croissante dans une course : le classement est inchangé. `[DÉMONTRÉ]`
- Le premier a un score normé de 100. Son score affiché vaut donc 75 + 0,25 × brut dans un champ de 13 partants ou plus, et 40 + 0,60 × brut dans un champ de 6. `[DÉMONTRÉ]`
- Conséquence : dans un grand champ, le premier est toujours « FAVORI IA » (seuil 75) et atteint le seuil Simple Gagnant de 80 dès un brut de 20. Dans un petit champ, il faut un brut de 66,7.
- Les seuils de pari sont comparés à ce score (`ia_pronostic_engine.dart:2088`). Ils dépendent donc d'abord de la taille du champ.
- Seuils protégés : aucune modification proposée sans arbitrage. Une probabilité (§13) supprimerait le problème à la source.

### 8.5 Confiance

- Formule : 40 + 0,55 × (0,40·s₁ + 40·min(s₁ − s₂, 50)/50 + 0,20·(s₂ + s₃)/2), multipliée par un facteur de variance borné à [0,70 ; 1,05] et un facteur de calibration borné à [0,85 ; 1,10], le tout borné à [40 ; 95].
- Ce n'est pas une probabilité et elle n'est comparée à aucune fréquence observée.
- La réserve R-M1 du projet (deux formules de confiance divergentes) reste ouverte. Rien à ajouter.

### 8.6 Apprentissage — NA-06, NA-18, NA-20

**Formule actuelle** (`ia_memory_service.dart:4371`).
- Fenêtre : 50 pronostics au plus, de 45 jours au plus.
- Pour chaque cheval, la note de chaque critère, multipliée par un poids de récence et un facteur de champ, est versée dans une liste « bons » (coefficient 1,0 / 0,6 / 0,5 / 0,3 / 0,3 pour les rangs 1 à 5) et une liste « mauvais » (0,4 / 0,5 / 0,7 / 0,7 pour les rangs 2 à 5, 1,0 au-delà).
- `discrimination = (moyenne des bons − moyenne des mauvais) / 100`. Chaque moyenne divise par le nombre d'entrées de sa liste.
- `poids += pas × discrimination + 0,3 × mise à jour précédente`, puis projection.

**Ce qui ne va pas.**
1. Ce n'est pas un gradient : aucune fonction de coût n'est définie ni dérivée. Rien ne garantit une convergence vers de meilleurs pronostics.
2. **Biais d'échelle (NA-06).** Pour un critère constant de valeur v dans une course de N ≥ 5 partants : `discrimination = v × [0,54 − (N − 2,7)/(N − 1)] / 100`, toujours négative. `[DÉMONTRÉ]` Elle reproduit les trois valeurs mesurées par le projet (N = 5, 8, 16) à 3·10⁻¹¹ près.
3. Seuil qui en découle : un critère ne gagne du poids que si sa moyenne pondérée chez les bons dépasse celle des mauvais d'un facteur 1,07 (N = 5), 1,50 (N = 10), 1,64 (N = 16). `[DÉMONTRÉ]`
4. Le biais est proportionnel au niveau moyen du critère. Après projection, les critères de moyenne basse (victoires 12, cote 28, forme 38) gagnent du poids par rapport à ceux de moyenne haute (repos 74, divergence 69), sans rapport avec leur valeur prédictive. `[DÉMONTRÉ]` pour la composante constante ; effet net sur données réelles `[NON MESURÉ]`.
5. Indice concordant : dans la sauvegarde du 13/11, les deux poids au-dessus de leur plafond étaient ceux de la cote (0,4018) et des victoires (0,1507), les deux critères de moyenne la plus basse. Lien de cause `[HYPOTHÈSE]`.
6. Chaque résultat nouveau relance l'apprentissage sur toute la fenêtre : une même course est réutilisée jusqu'à 50 fois. Le pas effectif est bien supérieur au pas nominal. `[DÉRIVÉ]`
7. **NA-18.** Les règles de base (`:4995`) augmentent le poids de la cote dans trois branches (succès, échec, mauvais tiercé) et ne le diminuent dans aucune. `[MESURÉ]` par lecture.
8. **NA-20.** Un non-partant déclaré après le pronostic est absent de l'arrivée, donc rangé parmi les « mauvais » avec le coefficient 1,0. Je n'ai trouvé aucun retrait. `[DÉRIVÉ]`, à confirmer.

L'apprentissage par discipline (`:4713`) suit le même schéma avec un biais plus faible.

**Tout ce mécanisme est protégé.** Aucune modification n'est proposée ici. L'alternative et son protocole sont au §13 ; la décision est en ARB-A6.

### 8.7 Calibration et corrélations

- Le « score de calibration » vaut 50 + (performance moyenne des courses à forte variance de scores − celle des courses à faible variance). Ce n'est pas une calibration au sens statistique : aucune probabilité annoncée n'est comparée à une fréquence.
- Les corrélations entre critères sont calculées tous chevaux confondus, pas à l'intérieur de chaque course. Deux critères qui varient surtout d'une course à l'autre paraissent corrélés sans l'être pour le classement. `[DÉRIVÉ]`

### 8.8 ELO

- Probabilité attendue : `1 / (1 + 10^((R_B − R_A)/400))`. Formule standard.
- Coefficient K par discipline (24 à 36, 40 à 52 pour un débutant), comparaison de chaque cheval avec les trois suivants, facteur 0,7 par rang d'écart.
- Voir NA-12 pour la conversion en note.

### 8.9 Formule IA + PMU

`S_i(t) = B_i + [C_i(t) − C_i(t₀)] + λ·E_i(t)`, avec `B_i = C_i(t₀)`, β = 1, λ = 0.

- **Algèbre** : à λ = 0, S = C. Exact à 10⁻¹⁴ près (NA-16).
- **Ce que C(t) contient de plus que B.** Les seules entrées qui changent entre t₀ et t sont : la cote (critères D et O), le mouvement de cote (R, dans les 30 dernières minutes), le champ des partants (critères relatifs au champ : gains, record, poids, place), et l'ELO si d'autres courses ont été enregistrées. `[DÉRIVÉ]`
- **Conséquence.** M1 mesure l'effet d'une cote plus fraîche et d'un champ modifié, avec les poids figés. Par défaut, D, O et R pèsent 14 % des poids effectifs, et O agit à l'envers (NA-03).
- **Double comptage.** Le pronostic initial contient déjà la cote. Les quatre références (IA T₀, PMU T₀, IA+PMU T−10, PMU T−10) ne sont pas indépendantes. On ne peut pas en déduire ce que l'IA apporte au-delà du marché.
- **β = 1.** C'est l'hypothèse « l'information tardive mérite un poids entier ». Elle est testable sans toucher à la production : `brut_t0` et `brut_t` sont conservés, donc on peut estimer hors ligne le coefficient de `(C − B)` dans un modèle de choix. Si l'estimation est proche de 1, la décision est confirmée. `[PROMETTEUR]`
- **λ et les 18 coefficients.** Les conditions V1 à V5 du projet sont saines. J'ajoute une condition : les informations de E (déferrage, œillères, changement de driver) sont publiques, donc déjà dans la cote à T−10. Un coefficient externe doit être estimé à cote donnée, sinon on lui attribue ce que le marché sait déjà. `[PROMETTEUR]`
- **M2 = 0** à λ = 0 est une identité. Elle ne dit rien de la valeur des données externes. Le panneau l'affiche correctement.

### 8.10 R = 30 minutes

La fenêtre `0 ≤ départ − maintenant ≤ 30 min` utilise `heureDateTime` : elle hérite de NA-02. La valeur 30 n'a pas été confrontée à des données. Voir aussi NA-23.

### 8.11 Auras

- Règle (`projection_pronostics_pmu.dart:690`) : jaune si le différentiel brut est positif (au-delà de 10⁻¹⁰) et si le rang progresse ; rouge dans le cas symétrique ; rien si les sens se contredisent, si le champ change ou si le rang ne bouge pas.
- La règle est prudente et bien documentée. À conserver.
- Elle ne fixe aucune amplitude minimale : un différentiel infime suffit si le rang bouge pour une autre raison. La clôture mathématique mentionne un seuil de 0,5 point, puis le déclare non validé (§16.5 de ce document). Le code suit la seconde position. Décision en ARB-A14.

---

## 9. Expertise du BLOC 2 — état réel des outils

Portée : lecture du code, sans exécution. Onze anomalies BL2 n'ont pas été revérifiées (§3).

### 9.1 Outils existants

| Outil | Fichiers lus | Ce qu'il calcule | Constat |
|---|---|---|---|
| Laboratoire IA | `simulation_service.dart`, `simulation_screen.dart` | Rejoue les courses mémorisées avec des multiplicateurs de poids, compare un classement « simulé » au classement « réel » | NA-14, NA-15, BL2-A05, A07, A20 |
| ROI / Value | `roi_value_service.dart` | Mises, retours, ROI par type de pari ; paris de valeur | BL2-A12 présent ; dépend de NA-03 |
| Statistiques IA | `ia_tab_stats.dart` | Taux de réussite ; lit les tables du chantier 56 | BL2-A09 corrigé ; aucune incertitude affichée |
| Backtesting | `backtesting_service.dart`, `ia_tab_backtesting.dart` | Rejeu historique, fraction de Kelly | NA-11 |
| Meilleur pari | `best_bet_screen.dart`, `gain_calculator.dart` | Mise conseillée par Kelly | NA-10 |
| Outsiders | `outsider_service.dart` | Sélection par seuils (ELO ≥ 1600, cote ≥ 8, taux Top3 ≥ 45 %) | NA-19 |
| Mise suggérée | `ia_user_prefs_service.dart:182` | Paliers sur le score | NA-19 |
| Simulateur financier officiel | `finance_simulateur_officiel.dart` | ROI sur rapports officiels | conception saine |

### 9.2 Statut vérifié des anomalies BL2

| Réf. | Statut constaté | Preuve | Étiquette |
|---|---|---|---|
| A01 | **Constat d'origine erroné** : le `clamp(0.50, 2.00)` existait déjà à la date de l'audit | commit `3dfa8dd`, ligne 946 | `[MESURÉ]` |
| A02, A03 | Présents, mais la cause annoncée n'est pas la bonne | voir NA-14 | `[DÉRIVÉ]` |
| A05 | Présent | `labo_ia_etat_v1` absent de `backup_service.dart` | `[MESURÉ]` |
| A07 | Présent | `_critersInactifs` écrit en dur, `simulation_screen.dart:68` | `[MESURÉ]` |
| A08 | Non conclu | une seule `_scoreConfiance` trouvée (`simulation_assistant_panel.dart:89`) | `[NON VÉRIFIÉ]` |
| A09 | **Corrigé** | commit `289d82b` (25/11) | `[MESURÉ]` |
| A10 | Partiel | `unused_field` encore aux lignes 123 et 129 de `ia_performance_screen.dart` | `[MESURÉ]` |
| A12 | Présent | `roi_value_service.dart:136-180` | `[MESURÉ]` |
| A16 | **Résolu par suppression** | commits `bde24a1`, `6cab04b` (25/11) | `[MESURÉ]` |
| A19 | Présent | `test/v41_a44_abstention_stats_test.dart:446` | `[MESURÉ]` |
| A20 | Présent | `SimulationParams.reset()` n'est jamais appelé | `[MESURÉ]` |
| A04, A06, A11, A13, A14, A15, A17, A18, A21, A22 | Non revérifiés | — | `[NON VÉRIFIÉ]` |

La feuille de route (§6.2 et §11.2) affirme « aucune correction BLOC 2 » et « 0 terminé ». C'est périmé : A09 et A16 sont traités, A01 n'était pas une anomalie. Correction documentaire en PC-12.

### 9.3 Les trois modes et les quatre références ne sont pas couverts

- Seul `ia_tab_stats.dart` lit les tables du chantier 56. `[MESURÉ]` par recherche dans `lib/`.
- Le Laboratoire, le ROI, le backtesting et les outsiders ne voient que le pronostic IA initial. Les pronostics C et S, et les références PMU T₀ et PMU T−10, leur sont invisibles. `[DÉRIVÉ]`
- Conséquence : aucun outil du BLOC 2 ne peut dire si l'actualisation à T−10 rapporte quelque chose en argent. Seul le panneau du LOT 3 le mesure, et il le fait avec un indicateur défectueux (NA-01).
- Solution : PC-19, après PC-03.

### 9.4 Indice de fuite temporelle dans le corpus de test `[MESURÉ]`, non conclu

- 43 fichiers `participants` sur 44 portent déjà `ordreArrivee` : ils ont été capturés après la course.
- La musique commence par la place obtenue dans 23 % des cas pour les gagnants, 13 % pour les 2ᵉ-3ᵉ, 9 % au-delà.
- Lecture possible : la musique de certains fichiers inclut déjà la course à pronostiquer. Lecture alternative : les gagnants ont plus souvent gagné leur course précédente. Je n'ai pas tranché.
- Si la fuite est réelle, toute évaluation faite sur ce corpus surestime l'IA. À lever avant toute étude (PC-14, étape 0).

---

## 10. Méthodes mathématiques et statistiques du BLOC 2

Format : identification, évaluation, meilleure solution, mise en œuvre, niveau de preuve.

### 10.1 Taux de réussite

- **Identification.** `réussites / courses`, affiché en pourcentage dans les statistiques, le ROI et le backtesting.
- **Évaluation.** Le calcul est juste. Il est affiché sans effectif visible à côté ni marge d'incertitude. Avec 44 courses, 12 réussites donnent 27 %, et l'intervalle de Wilson à 95 % va de 16,3 % à 41,8 %. `[DÉMONTRÉ]`
- **Conséquence.** Deux réglages séparés de 5 points ne sont pas distinguables à cet effectif. L'utilisateur peut croire à un progrès qui n'est que du bruit.
- **Meilleure solution.** Afficher l'effectif et l'intervalle de Wilson (Wilson 1927, `[PUBLIÉ]`). Pour comparer deux pronostics sur les mêmes courses, un test apparié (§13.5).
- **Mise en œuvre.** Une fonction pure, appelée par les écrans. Aucun calcul protégé touché.
- **Preuve.** Formule fermée, vérifiable à la main.

### 10.2 « TOP3 » et « TOP5 » du Laboratoire — NA-15 `[DÉMONTRÉ]`

- **Identification.** `simulation_service.dart` : `sim3.intersection(top3Real).isNotEmpty`. Le succès est « au moins un cheval commun » entre les trois premiers simulés et les trois premiers arrivés.
- **Évaluation.** Ce critère est presque toujours vrai par hasard. Probabilité pour trois chevaux tirés au sort : `1 − C(N−3,3)/C(N,3)`.

| Partants | 6 | 8 | 10 | 12 | 14 | 16 | 18 |
|---|---|---|---|---|---|---|---|
| « TOP3 » par hasard | 95,0 % | 82,1 % | 70,8 % | 61,8 % | 54,7 % | 48,9 % | 44,2 % |
| « TOP5 » par hasard | — | — | 99,6 % | 97,3 % | 93,7 % | 89,4 % | 85,0 % |

- **Conséquence.** Un Laboratoire qui affiche 75 % de « TOP3 » sur des courses de 10 partants montre un résultat à 4 points du hasard. L'indicateur ne peut presque pas distinguer un bon réglage d'un mauvais.
- **Meilleure solution.** Les indicateurs du §13.4 : gagnant trouvé, nombre de chevaux du TOP 3 simulé arrivés dans les trois premiers (0 à 3), toujours présentés avec la valeur attendue par hasard (`n/N` par cheval).
- **Lien.** Même famille de défaut que NA-01 (LOT 3). Une seule définition doit servir aux deux (ARB-A2).

### 10.3 Le Laboratoire comme instrument — NA-14 `[DÉRIVÉ]`

- **Identification.** `_classerReel` trie les `scoresIA` enregistrés. `_classerSimule` calcule `Σ(note × poids actuel × mult) / Σ(poids × mult)`.
- **Évaluation.** BL2-A02 et A03 attribuaient l'écart « simulé ≠ réel à multiplicateurs neutres » à la normalisation. Ce n'est pas la cause : la normalisation `r·normé + (1−r)·brut` et la division par la somme des poids sont des transformations affines croissantes, elles ne changent pas l'ordre. `[DÉMONTRÉ]` L'écart vient d'ailleurs : les notes enregistrées ont été produites avec les poids de l'époque, et la simulation leur applique les poids d'aujourd'hui. S'y ajoutent le bornage 0-100 et le repli à 50.
- **Conséquence.** La colonne « réel » et la colonne « simulé » ne diffèrent pas seulement par les multiplicateurs. L'effet d'un curseur est mélangé à l'effet de l'apprentissage survenu depuis.
- **Meilleure solution.** Comparer simulation(mult) à simulation(mult = 1), avec le même code et les mêmes poids. L'écart mesure alors uniquement le curseur.
- **Autres faiblesses.**
  - Aucune séparation entre courses d'apprentissage et courses d'évaluation : on règle les curseurs sur les courses qui servent ensuite à juger le réglage. Le résultat est optimiste par construction. `[DÉMONTRÉ]` en principe, ampleur `[NON MESURABLE]` ici.
  - Le ROI utilise la cote du favori comme dividende (BL2-A12).
  - `_seuilSigma = 2.0` et les préréglages 1,40 / 1,30 / 0,0 (`simulation_screen.dart:59-64`) sont des constantes choisies, sans justification trouvée. Simple lecture.
  - L'état n'est pas sauvegardé (A05), les critères inactifs sont en dur (A07), la remise à zéro n'est pas branchée (A20).

### 10.4 ROI — BL2-A12 `[MESURÉ]`

- **Identification.** `roi_value_service.dart:136-180` : `mises += 1 ; if (_estBon) retours += cote`, pour tous les types de pari.
- **Évaluation.** La cote du Simple Gagnant sert de rapport pour le Placé et pour les paris combinés. Un Placé rapporte nettement moins que le Gagnant ; un combiné ne se déduit pas d'une seule cote. Le ROI affiché hors Simple Gagnant n'a pas de sens financier. Pour le Simple Gagnant, la cote relevée avant la course n'est pas le rapport définitif.
- **Paris de valeur.** `scoreIa ≥ 70` et `divergence ≥ 60` (`:257`). La divergence étant inversée (NA-03), la sélection retient en partie les mauvais chevaux.
- **Meilleure solution.** Brancher le ROI sur les rapports officiels, comme le fait déjà `finance_simulateur_officiel.dart`, qui distingue déterminé, indéterminé et remboursé, et rend `null` sans mise. Tant que ce n'est pas fait, étiqueter le chiffre « estimation sur cote, Simple Gagnant seulement ».

### 10.5 Kelly — NA-10 et NA-11 `[DÉMONTRÉ]`

- **Identification.** `gain_calculator.dart:318-334` : `f = (b·p − q)/b`, avec `b = cote − 1`, divisé par 4, plafonné à 25 %. Formule conforme à Kelly (1956) `[PUBLIÉ]`.
- **NA-10.** `best_bet_screen.dart:804-807` passe `probabiliteIA: opps.first.scoreConfiance`. C'est un score sur 100, pas une probabilité.

| Score | Cote | Mise conseillée | Probabilité implicite du marché |
|---|---|---|---|
| 80 | 4,5 | 18,6 % de la bankroll | 22 % |
| 90 | 8 | 22,1 % | 12,5 % |
| 60 | 3 | 10,0 % | 33 % |
| 75 | 2 | 12,5 % | 50 % |

  À la probabilité implicite `p = 1/cote`, Kelly vaut exactement zéro. Toute la mise conseillée vient donc de l'écart entre le score et la cote, écart qui n'a jamais été étalonné. **Conséquence : l'application conseille de fortes mises sans fondement probabiliste.** C'est le défaut le plus sérieux du BLOC 2 pour l'utilisateur.
- **NA-11.** `backtesting_service.dart:241` : `coteNetteMoyenne = 3.5` par défaut, affiché « Kelly : x % bankroll » (`ia_tab_backtesting.dart:2821`). À p = 0,30 : 10 % avec b = 3,5 ; 2 % avec b = 2,5 ; 0 % avec b = 1,5. Le résultat dépend d'une constante, pas des cotes réellement jouées.
- **Meilleure solution.** Kelly n'a de sens qu'avec une probabilité étalonnée (§13.1 à §13.3). D'ici là : retirer le pourcentage ou le remplacer par une mise fixe, et le dire. Décision en ARB-A9.

### 10.6 Probabilités de gain, outsiders, mise suggérée — NA-19

- **`_coteToProbabilite = 1/cote`** (`gain_calculator.dart:300`). La somme des `1/cote` d'une course dépasse 1 du montant du prélèvement. Sans renormalisation, toutes les probabilités sont surestimées. `[DÉMONTRÉ]` Correction minimale : diviser par la somme. Le biais favori/outsider (Thaler et Ziemba 1988, `[PUBLIÉ]`) n'est pas corrigé par cette division.
- **`_probaTierce = p1 × 0,75·p2 × 0,55·p3`.** Les facteurs 0,75 et 0,55 n'ont pas de source. Le modèle de Harville (1973, `[PUBLIÉ]`) donne `p1 × p2/(1−p1) × p3/(1−p1−p2)` : les facteurs y sont supérieurs à 1, puisque le gagnant est retiré du champ. Le code corrige dans le sens inverse. `[DÉMONTRÉ]`
- **Outsiders.** Seuils ELO ≥ 1600, cote ≥ 8, taux Top3 ≥ 45 %. Le commentaire « statistiquement les plus rentables » ne s'appuie sur aucune mesure trouvée. `[NON VÉRIFIÉ]`
- **Mise suggérée.** Paliers sur le score (×2 à 88, ×1,5 à 75, ×0,5 sous 60). Même défaut que NA-10 : un score traité comme une probabilité de gain.
- **Meilleure solution.** Renormaliser les probabilités de marché ; remplacer les facteurs par Harville, en signalant que ce modèle est une approximation ; valider ou retirer la mention de rentabilité.

### 10.7 Ce qui manque à tous les outils

1. Une probabilité par cheval. Tout le BLOC 2 raisonne sur des scores.
2. L'incertitude : aucun intervalle, aucun effectif minimal.
3. La séparation chronologique entre réglage et évaluation.
4. Une référence « marché » : battre le hasard ne suffit pas, il faut battre le favori des parieurs.
5. La correction des comparaisons multiples : 19 curseurs essayés sur les mêmes courses produisent des « meilleurs réglages » par hasard (Benjamini et Hochberg 1995, `[PUBLIÉ]`).

---

## 11. Anomalies d'E10-02 et investigations restantes

### 11.1 Trois causes racines pour six anomalies

| Cause racine | Mécanisme | Anomalies |
|---|---|---|
| **RC-A — identité portée deux fois** | Une entrée est rangée sous une clé et porte aussi son identité dans son contenu. Rien n'impose que les deux concordent. | E10-08, E10-10, E10-12 |
| **RC-B — conversion tolérante** | `(… as num?)?.toInt()` et équivalents acceptent un nombre non entier ou hors domaine et le transforment en silence. | E10-09, E10-11 |
| **RC-C — lecture tolérante puis réécriture intégrale** | Ce qui n'est pas décodé est ignoré ; l'écriture suivante réécrit le lot entier sans lui. | E10-13, NA-05 |

- **Consommateurs.** Toute lecture d'un résultat officiel passe par L1 ou L0 : apprentissage, statistiques comparatives, verdicts de gain, panneau. Une entrée incohérente peut donc attribuer à une course l'arrivée d'une autre. `[DÉRIVÉ]`
- **Mécanismes équivalents.** 84 occurrences de la conversion tolérante dans 23 fichiers, dont 4 sur des champs d'identité `[MESURÉ]`. L0 reproduit RC-C (sondes S6 et S7) : un mois au format inconnu est remplacé par le seul contenu nouveau, et l'écriture rend « succès ». `[MESURÉ]`
- **Portée réelle.** Toutes ces anomalies exigent un contenu déjà altéré ou d'un format inattendu (restauration d'une sauvegarde modifiée, version future, corruption). Aucune n'a été observée sur des données produites par l'application elle-même. `[DÉRIVÉ]` La gravité tient à la conséquence — perte ou attribution erronée, sans message — pas à la fréquence, que je ne peux pas estimer. `[NON MESURABLE]`

### 11.2 E10-08 — expertise des trois options, sans choix

Situation : une entrée dont la clé de rangement et l'identité portée par le contenu désignent deux courses différentes.

| Option | Ce qu'elle fait | Avantages | Risques |
|---|---|---|---|
| **a — réindexer** | Range l'entrée sous la clé déduite de son contenu | Aucune donnée perdue ; l'état redevient cohérent | Suppose que le contenu a raison et la clé tort, ce que rien ne prouve. Peut écraser une entrée saine déjà présente sous la clé cible. Modifie des données sans décision de l'utilisateur. |
| **b — écarter** | Retire l'entrée du lot | État propre, simple à tester | Perte définitive d'un résultat officiel, contraire à la règle de conservation illimitée. Reproduit RC-C si c'est fait en silence. |
| **c — refuser de servir** | Laisse l'entrée sur disque, ne la rend à aucun consommateur | Aucune perte, aucune attribution erronée, réversible | L'incohérence demeure ; il faut la signaler, sinon la course paraît seulement « sans résultat ». Chaque lecture doit faire le contrôle. |

**Solution que je juge meilleure, à valider : c d'abord, puis a ou b sur décision.**

1. Un contrôle unique de cohérence (clé = clé recalculée du contenu, identité valide), appelé à la lecture, à l'écriture et à la restauration.
2. Une entrée qui échoue n'est jamais servie (option c) et n'est jamais supprimée par une réécriture : elle est conservée telle quelle dans une zone de quarantaine, avec le motif.
3. Le nombre d'entrées en quarantaine est visible dans l'écran de diagnostic.
4. La récupération (réindexer) ou l'abandon (écarter) est un geste explicite, entrée par entrée, jamais automatique. Réindexer est refusé si la clé cible est déjà occupée par une entrée différente.

Pourquoi : c'est la seule combinaison qui respecte à la fois « aucune suppression de résultat officiel », « aucune décision métier automatique » et « aucune attribution erronée ». Son coût : une zone de stockage et un écran de plus. **Le choix reste le vôtre (ARB-A1).**

### 11.3 Données historiques

- Ne rien réécrire en masse.
- Passer d'abord un contrôle en lecture seule sur les données réelles de l'appareil, qui compte les entrées incohérentes sans rien modifier. Tant que ce compte n'est pas connu, la gravité pratique d'E10-08 à E10-13 reste `[NON MESURABLE]`.
- Si le compte est nul, la correction est purement préventive. S'il ne l'est pas, appliquer la quarantaine du §11.2.

### 11.4 E10-03 à E10-07 et E10-R1

Ces points restent ouverts dans le suivi. Je ne les clôture pas. Voici ce que la lecture apporte.

| Réf. | Objet | Ce que j'ai établi | Statut proposé |
|---|---|---|---|
| E10-03 | Repli numérique `0.0` du décodeur | Le repli n'est atteignable que sur un contenu altéré : l'écriture de l'application ne produit pas la forme qui le déclenche. Il n'en reste pas moins qu'un `0.0` fabriqué est indiscernable d'un vrai zéro. `[DÉRIVÉ]` | À instruire ; se traite avec NA-17 (PC-13) |
| E10-04 | Comparaison PMU seul sans état S | La comparaison PMU est placée après le filtre qui exige B et S. Une course sans S sort donc aussi de la mesure PMU, alors qu'elle n'en a pas besoin. `[DÉRIVÉ]` | À instruire ; lié à NA-08 (PC-09) |
| E10-05 | Dernier état S et verrou T−10 | Le verrou repose sur `heureDateTime`, donc hérite de NA-02. Je n'ai pas instruit le reste. | `[NON VÉRIFIÉ]` ; dépend de PC-02 |
| E10-06 | Contradictions L0 / L1 | Non instruit. NA-05 et E10-13 montrent que chaque couche peut perdre des entrées séparément, ce qui rend une divergence possible. | `[NON VÉRIFIÉ]` ; dépend de PC-01 |
| E10-07 | Profondeurs entièrement non mesurables | Non instruit. | `[NON VÉRIFIÉ]` |
| E10-R1 | Précision du décodage JSON | Deux décodeurs lisent le même contenu (NA-17). L'écart observé sur les flottants est de l'ordre de 10⁻¹⁴ (NA-16), sous la tolérance de rejeu de 10⁻⁹. | Réserve à maintenir jusqu'à PC-13 |

### 11.5 Limites résiduelles d'E10-02

- Collision de clé `ci_` (64 bits) : probabilité bornée par environ 3·10⁻⁸ pour un million de courses. `[DÉMONTRÉ]` Négligeable, mais aucune détection n'existe si elle survenait.
- IC-3 n'est démontré que hors production.
- IC-5 et CE2.e n'ont pas de test par mutation : on sait qu'ils passent, pas qu'ils échoueraient si le code était faux.
- Le panneau multi-courses n'a pas été éprouvé sur un jeu contenant des entrées incohérentes.
- La participation d'ID-39 à la suite de 6 000 tests est `[DÉRIVÉ]`, pas `[MESURÉ]`.
- Le statut d'E10-01 est incohérent entre deux endroits du suivi (PC-12).

---

## 12. Nouvelles anomalies — tableau récapitulatif

Gravité : **1** = résultat faux ou perte de donnée ; **2** = mesure ou conseil trompeur ; **3** = fragilité ou dette. Les numéros NA-21 et NA-22 ne sont pas attribués.

| Réf. | Objet | Gravité | Preuve | Section | Fiche |
|---|---|---|---|---|---|
| NA-01 | L'indicateur TOP n vaut 1 pour un pronostic exact comme pour un pronostic inversé | 1 | `[MESURÉ]` S1 | §5.5 | PC-03 |
| NA-02 | Heure de départ décalée de 24 h pour une course après minuit, selon le fuseau | 1 | `[MESURÉ]` S2 | §5.2 | PC-02 |
| NA-03 | Critère de divergence inversé : forme faible et cote 30 notée 68, forme forte et cote 30 notée 25 | 1 | `[MESURÉ]` S3 | §8.2 | PC-04 |
| NA-04 | Discipline et distance : la réduction kilométrique note un cheval contre lui-même | 2 | `[MESURÉ]` S4 | §8.2 | PC-05 |
| NA-05 | L0 remplace un mois indécodable par le seul contenu nouveau, et annonce un succès | 1 | `[MESURÉ]` S6, S7 | §5.2 | PC-01 |
| NA-06 | Biais d'échelle de l'apprentissage par gradient | 2 | `[DÉRIVÉ]` | §8.6 | PC-07 |
| NA-07 | Musique : les lettres `s` et `c` sont ignorées | 2 | `[DÉRIVÉ]` | §8.2 | PC-06 |
| NA-08 | Les courses sans évolution sont exclues de M1 | 2 | `[DÉRIVÉ]` | §5.5 | PC-09 |
| NA-09 | Rang moyen : un non-classé compte 99 | 2 | `[DÉRIVÉ]` | §5.5 | PC-03 |
| NA-10 | Kelly reçoit un score au lieu d'une probabilité | 1 | `[DÉMONTRÉ]` | §10.5 | PC-08 |
| NA-11 | Kelly du backtesting : cote nette fixée à 3,5 | 2 | `[DÉMONTRÉ]` | §10.5 | PC-08 |
| NA-12 | ELO : un cheval inconnu vaut 50, un cheval au rating par défaut 1500 vaut 37,5 | 2 | `[DÉMONTRÉ]` | §8.8 | PC-06 |
| NA-13 | Le score affiché dépend de la taille du champ ; les seuils fixes ne signifient pas la même chose d'une course à l'autre | 2 | `[DÉRIVÉ]` | §8.4 | PC-20 |
| NA-14 | Laboratoire : l'écart réel/simulé vient des poids actuels, pas de la normalisation | 2 | `[DÉRIVÉ]` | §10.3 | PC-11 |
| NA-15 | Laboratoire : « TOP3 » vrai par hasard dans 71 % des courses de 10 partants | 2 | `[DÉMONTRÉ]` | §10.2 | PC-03 |
| NA-16 | `a + (b − a)` ne redonne pas exactement `b` en flottants | 3 | `[DÉMONTRÉ]` | §8.9 | PC-13 |
| NA-17 | Décodeur JSON maison, en double du décodeur standard | 3 | `[DÉRIVÉ]` | §5.5 | PC-13 |
| NA-18 | Les règles de base apprennent sur un signal qui contient la cote | 2 | `[DÉRIVÉ]` | §8.6 | PC-07 |
| NA-19 | Probabilités de gain sans retrait du prélèvement ; facteurs du tiercé de sens inverse à Harville ; outsiders « rentables » non démontrés | 2 | `[DÉMONTRÉ]` / `[NON VÉRIFIÉ]` | §10.6 | PC-08 |
| NA-20 | Un non-partant tardif est appris comme un perdant | 2 | `[DÉRIVÉ]`, à confirmer | §8.6 | PC-07 |
| NA-23 | Mouvement de cote mesuré depuis le premier relevé observé, qui dépend de l'heure d'ouverture de l'application | 2 | `[DÉRIVÉ]` | §8.2 | PC-06 |

Lecture d'ensemble : quatre constats de gravité 1 sont mesurés par exécution (NA-01, 02, 03, 05) et un est démontré par calcul (NA-10). NA-03, NA-04, NA-07, NA-12 et NA-23 touchent des critères protégés : je les établis, je ne les corrige pas.

---

## 13. Meilleures méthodes disponibles

Aucune de ces méthodes n'a été essayée sur nos données. Toutes sont `[PROMETTEUR]`, sauf mention. Elles se calculent hors production, à partir de ce qui est déjà conservé (`brut_t0`, `brut_t`, cotes, arrivées). Elles ne créent pas de second moteur : elles lisent les scores de l'IA existante.

### 13.1 Une couche de probabilités

- **Problème.** L'application produit des scores. Kelly, le ROI attendu et la valeur d'un pari demandent des probabilités.
- **Méthode.** `p_i = exp(s_i/τ) / Σ_j exp(s_j/τ)`, calculée par course. Un seul paramètre τ, estimé par maximum de vraisemblance sur les gagnants. C'est le logit conditionnel de Bolton et Chapman (1986) `[PUBLIÉ]`, réduit à une variable.
- **Illustration.** Avec τ = 0,10 sur des scores ramenés à l'unité, 62 / 58 / 51 / 47 donnent 0,449 / 0,301 / 0,150 / 0,100. Les valeurs dépendent entièrement de τ, qui est ici arbitraire.
- **Pourquoi mieux.** La somme vaut 1 par construction ; la taille du champ est prise en compte, ce qui règle NA-13 pour cet usage ; τ se vérifie par une courbe de calibration.
- **Validation.** LogLoss et score de Brier (Brier 1950, `[PUBLIÉ]`) sur des courses postérieures à l'estimation, comparés à la probabilité de marché renormalisée.

### 13.2 Combinaison avec le marché

- **Méthode.** `p_i ∝ exp(α·s_i + γ·ln(π_i))`, où π est la probabilité de marché renormalisée. C'est la seconde étape de Benter (1994) `[PUBLIÉ]`.
- **Ce qu'elle apprend.** Si α est indiscernable de zéro, l'IA n'apporte rien que la cote ne contienne déjà. C'est la réponse directe à la question du double comptage (§8.9). Ce résultat, même négatif, vaut d'être connu avant d'investir dans de nouveaux critères.
- **Extension.** Le même modèle avec `(C − B)` en troisième variable donne une estimation de β (§8.9).

### 13.3 Probabilités d'ordre

- **Méthode.** Harville (1973) `[PUBLIÉ]` pour le placé et les combinés ; Chapman et Staelin (1982) `[PUBLIÉ]` pour exploiter l'ordre complet à l'estimation.
- **Limite connue.** Harville surestime les favoris aux places 2 et 3. C'est une approximation, à présenter comme telle.

### 13.4 Indicateurs de classement

| Indicateur | Définition | Valeur par hasard |
|---|---|---|
| Gagnant trouvé | le premier du pronostic gagne | 1/N |
| TOP n strict, par cheval | part des n premiers du pronostic arrivés dans les n premiers | n/N |
| Rang du gagnant | position du gagnant réel dans le pronostic | (N+1)/2 |
| Rang moyen censuré | un non-classé reçoit le rang moyen des places non attribuées, pas 99 | — |

Chaque indicateur est affiché avec sa valeur attendue par hasard et celle du favori du marché. Le choix de la définition du TOP n relève d'ARB-A2.

### 13.5 Comparer deux pronostics sur les mêmes courses

- **Méthode.** Test apparié de McNemar sur les courses où un seul des deux pronostics réussit. Référence non vérifiée par recherche dans cette intervention : méthode classique, `[NON VÉRIFIÉ]` quant à la citation.
- **Effectifs, à titre illustratif seulement.** Pour distinguer 25 % de 30 % : environ 1 251 courses par groupe en échantillons indépendants ; en apparié, environ 314, 628 ou 942 courses selon que 10, 20 ou 30 % des courses sont discordantes. Ces chiffres dépendent d'hypothèses (puissance 80 %, seuil 5 %) et du taux de discordance, inconnu chez nous. **Il n'existe pas d'effectif universel.**
- **Repères.** Intervalle de Wilson à 95 % : 12/44 → [0,163 ; 0,418] ; 60/200 → [0,241 ; 0,367] ; 300/1000 → [0,272 ; 0,329].

### 13.6 Protocole de validation chronologique

1. Étape 0 : lever le doute sur la fuite temporelle (§9.4).
2. Ordonner les courses par date. Estimer sur une fenêtre passée, évaluer sur la période suivante, avancer, recommencer. Jamais de tirage aléatoire entre passé et futur.
3. Fixer les indicateurs et les seuils de décision avant de regarder les résultats.
4. Toujours trois références : hasard, favori du marché, IA actuelle.
5. Corriger les comparaisons multiples (Benjamini et Hochberg 1995, `[PUBLIÉ]`) dès qu'on essaie plusieurs réglages.
6. Rapporter l'effectif et l'intervalle à côté de chaque chiffre.

### 13.7 Autres pistes

- **Petits effectifs** (hippodrome, jockey, entraîneur) : tirer le taux observé vers la moyenne générale tant que l'effectif est faible, `(réussites + k·moyenne)/(courses + k)`. Méthode classique ; k à estimer.
- **ELO** : Glicko (Glickman 1999, `[PUBLIÉ]`) ajoute une incertitude par cheval, ce qui traite proprement le cheval inconnu (NA-12). ELO est protégé : étude seulement.
- **Apprentissage** : estimer les poids par maximum de vraisemblance du modèle du §13.1 réglerait NA-06 à la source. C'est un changement de méthode d'un mécanisme protégé : étude hors production, puis ARB-A6.

---

## 14. Optimisations techniques

Tout ce qui suit vient de la lecture du code. **Aucune durée, aucune consommation n'a été mesurée.** Je n'avance donc aucun gain chiffré. Chaque point est à mesurer sur l'appareil cible (Samsung S24 Ultra, une seule APK) avant décision, en É11.

| Réf. | Constat par lecture | Piste | Risque | À mesurer |
|---|---|---|---|---|
| OPT-1 | `mesurerPourCourse` relit B et S pour chacune des 5 profondeurs, puis `qualifierAjustementPourCourse` les relit 5 fois : environ 22 requêtes SQL par course là où 2 suffiraient. Le panneau traite jusqu'à 200 courses. `[DÉRIVÉ]` | Lire B et S une fois par course, passer les données aux calculs | Faible : calculs inchangés, résultat comparable bit à bit | Temps d'ouverture du panneau, avant et après |
| OPT-2 | `_save()` de la mémoire IA a 19 sites d'appel ; chaque appel resérialise et compresse jusqu'à 600 pronostics. `[DÉRIVÉ]` | Regrouper les écritures rapprochées en une seule, avec écriture garantie à la mise en arrière-plan | Moyen : une écriture différée peut être perdue si l'application est tuée. À ne faire qu'avec une preuve de non-perte | Nombre d'écritures par session, durée de chacune |
| OPT-3 | L'apprentissage rejoue toute la fenêtre à chaque résultat enregistré. `[DÉRIVÉ]` | Aucune sans toucher un mécanisme protégé | Élevé | Durée d'un apprentissage ; ne rien changer si elle est imperceptible |
| OPT-4 | Deux décodeurs JSON pour le même contenu (NA-17). | Un seul décodeur (PC-13) | Faible, si le rejeu reste identique | Sans objet : c'est d'abord une question de justesse |
| OPT-5 | L1 et L0 réécrivent un mois entier pour une entrée ajoutée. | À revoir dans PC-01, pas séparément | — | Taille d'un mois réel |

Ordre conseillé : OPT-1 seul présente un gain probable pour un risque faible. Les autres ne méritent une action que si la mesure montre une gêne réelle.

---

## 15. Limites de cette expertise

1. **Couverture partielle.** J'ai lu une fraction des 205 fichiers de `lib/`. La matrice du §3 dit ce qui a été examiné. Ce rapport n'est pas exhaustif.
2. **Non examinés** : sauvegarde, export, import, restauration ; interruptions et reprises ; déduplication et migrations ; moteur de gains, résolveur de rapports, verdicts B0/B1 ; fenêtres explicatives et affichages du LOT 3 ; notifications ; IA interactive ; outils d'audit ; rapport BLOC 3 ; registre des arbitrages (recherche de mots seulement).
3. **Dix anomalies BL2 non revérifiées** : A04, A06, A11, A13, A14, A15, A17, A18, A21, A22. A08 est non conclu.
4. **« TOP3 Learning »** : je n'ai pas identifié de mécanisme distinct sous ce nom. Je ne peux donc rien en dire.
5. **Aucune mesure de performance prédictive.** Je n'ai pas mesuré si l'IA bat le hasard ou le marché. Les défauts relevés sont des défauts de formule ou de mesure ; leur effet sur le taux de réussite réel est `[NON MESURABLE]` ici.
6. **Aucune mesure de performance technique** (§14).
7. **Sondes.** Sept mesures en copie isolée, sur des cas construits. Elles prouvent qu'un comportement existe, pas sa fréquence sur données réelles.
8. **Suite complète non rejouée**, conformément à la consigne. Dernier état connu : 11/12, `+6000 ~1`, sortie 0.
9. **Références.** Dix publications retrouvées par recherche (titre, revue, année, pages). Je n'ai pas relu les articles ; ce que j'en dis est leur contenu notoire.
10. **Méthodes proposées** (§13) : aucune n'a été essayée sur nos données.
11. **Entorse à la consigne §2.** Les sondes n'ont été expliquées que sommairement avant exécution.
12. **Effets de bord de cette intervention.** Mes requêtes d'en-tête ont ajouté des lignes d'accès à quatre journaux de serveurs (§2.6). Rien d'autre hors du dossier du rapport et de `/tmp`.
13. **Second contexte d'exécution.** Il a continué d'écrire pendant la rédaction : `RAPPORT_EXPERTISE_GLOBALE.md` est passé de 13 793 à 21 134 octets (dernière modification 09:20:43). Je ne l'ai ni modifié ni relu après ce changement. Deux rapports coexistent donc dans le même dossier ; celui-ci (`…_COMPLET.md`) est le seul que je garantis. La cause côté plateforme n'est pas établie.
14. **Corrections de mes propres affirmations** faites en cours de route : « aucun processus concurrent actif » ne valait que pour l'instant du relevé ; la « preuve directe » pour ID-39 était en réalité une déduction.

---

## 16. Arbitrages à rendre

Je ne tranche aucun de ces points. Pour chacun : la question, les options, ce que je recommande et pourquoi.

| Réf. | Question | Options | Recommandation | Touche un élément protégé |
|---|---|---|---|---|
| **ARB-A1** | E10-08 : que faire d'une entrée dont la clé et le contenu se contredisent ? | a réindexer ; b écarter ; c refuser de servir ; d = c + quarantaine + geste explicite | d (§11.2) | Non |
| **ARB-A2** | Définition du TOP n (NA-01, NA-15) | garder ; TOP n strict par cheval ; ordre exact | TOP n strict, affiché avec le hasard et le marché. L'ancien indicateur peut rester, renommé « au moins un cheval commun » | Non (mesure, pas moteur) |
| **ARB-A3** | Heure de départ (NA-02) : quelle référence ? | garder ; instant absolu fourni par la source ; date du programme + règle « après minuit » | instant absolu si la source le donne ; sinon règle explicite et testée dans les deux fuseaux | R = 30 min et T−10 en dépendent ; leurs valeurs ne changent pas |
| **ARB-A4** | Critère de divergence (NA-03) | garder ; corriger le sens ; neutraliser ; étude d'abord | étude hors production, puis décision. Le sens actuel est contraire à l'intention écrite dans le code | **Oui** (critère, formule) |
| **ARB-A5** | Discipline et distance (NA-04) | garder ; comparer au champ ; étude d'abord | étude d'abord | **Oui** |
| **ARB-A6** | Apprentissage (NA-06, NA-18, NA-20) | garder ; corriger l'échelle ; exclure les non-partants ; changer de méthode | confirmer NA-20 d'abord (c'est une erreur de donnée, pas de méthode) ; le reste en étude | **Oui** (gradient) |
| **ARB-A7** | Musique : lettres `s` et `c` (NA-07) | garder ; les lire | décision après mesure de leur fréquence | **Oui** |
| **ARB-A8** | ELO : note du cheval inconnu (NA-12) | garder ; aligner 50 et 37,5 ; Glicko en étude | aligner est le plus petit changement ; il reste un changement d'ELO | **Oui** |
| **ARB-A9** | Kelly (NA-10, NA-11) | garder ; retirer le pourcentage ; mise fixe ; attendre une probabilité étalonnée | retirer ou neutraliser l'affichage maintenant ; Kelly seulement après §13.1 | Non (outil BLOC 2) — à confirmer : vérifier que cela ne touche pas les mises Simple Gagnant/Placé protégées |
| **ARB-A10** | ROI (BL2-A12) | garder ; étiqueter « estimation » ; brancher sur les rapports officiels | étiqueter tout de suite, brancher ensuite | Non |
| **ARB-A11** | Seuils fixes sur un score qui dépend du champ (NA-13) | garder ; seuils par taille de champ ; probabilité | garder en production ; mesurer en étude | **Oui** (normalisation, seuils) |
| **ARB-A12** | BL2-A19 (test d'abstention) | garder ; corriger le test | à instruire avant décision ; non revu en détail | À vérifier |
| **ARB-A13** | Mouvement de cote : référence (NA-23) | garder ; cote d'ouverture si disponible ; cote à T₀ | étude d'abord | **Oui** |
| **ARB-A14** | Seuil d'amplitude des auras | aucun (état actuel) ; 0,5 point ; seuil mesuré | garder l'état actuel tant qu'aucune donnée ne justifie un seuil | Non |
| **ARB-A15** | Serveur du port 5061 et jeton exposé (§2.5) | laisser ; arrêter le serveur ; arrêter et renouveler le jeton | arrêter et renouveler le jeton. C'est le seul point urgent de ce rapport | Non (hors application) |
| **ARB-A16** | Les cinq commits d'origine non établie et le journal remplacé | accepter en l'état avec réserve écrite ; revue ligne à ligne avant tout push | revue avant push ; aucune réécriture d'historique | Non |
| **ARB-A17** | Lancer l'étude hors production (§13) ? | non ; oui, sur les données conservées | oui, après levée du doute sur la fuite temporelle. Sans elle, ARB-A4 à A8, A11 et A13 se décident sans mesure | Non (lecture seule) |

---

## 17. Plan correctif consolidé

**Rien de ce plan n'est appliqué.** Il sert à préparer une consigne de correction unique, une fois les arbitrages rendus. Les fiches sont regroupées par cause racine et rangées par ordre de dépendance.

### 17.1 Ordre et catégories

| Ordre | Fiche | Catégorie | Dépend de | Arbitrage |
|---|---|---|---|---|
| 0 | PC-17 Serveur 5061 et jeton | Sécurité, hors application | — | ARB-A15 |
| 0 | PC-18 Traçabilité des cinq commits | Intégrité du dépôt | — | ARB-A16 |
| 1 | PC-01 Intégrité L0 / L1 | Intégrité des données | — | ARB-A1 |
| 2 | PC-02 Heure de départ | Fonctionnel | — | ARB-A3 |
| 3 | PC-03 Indicateurs de classement | Erreur mathématique certaine | — | ARB-A2 |
| 4 | PC-09 Panneau des statistiques comparatives | Fonctionnel | PC-03 | — |
| 5 | PC-08 Kelly et probabilités de gain | Erreur mathématique certaine | — (provisoire) ; PC-14 (définitif) | ARB-A9 |
| 6 | PC-10 ROI | Erreur mathématique certaine | — | ARB-A10 |
| 7 | PC-11 Laboratoire | Insuffisance statistique | PC-03 | — |
| 8 | PC-13 Décodeur unique | Amélioration | PC-01 | — |
| 9 | PC-12 Cohérence des documents de suivi | Documentaire | PC-18 | — |
| 10 | PC-15 Anomalies BL2 restantes | Fonctionnel | — | ARB-A12 |
| 11 | PC-14 Étude hors production | Expérimentation préalable | PC-02, PC-03 | ARB-A17 |
| 12 | PC-04 Divergence | Arbitrage, protégé | PC-14 | ARB-A4 |
| 12 | PC-05 Discipline et distance | Arbitrage, protégé | PC-14 | ARB-A5 |
| 12 | PC-06 Musique, ELO inconnu, mouvement de cote | Arbitrage, protégé | PC-14 | ARB-A7, A8, A13 |
| 12 | PC-07 Apprentissage | Arbitrage, protégé | PC-14 | ARB-A6 |
| 12 | PC-20 Seuils et taille du champ | Arbitrage, protégé | PC-14 | ARB-A11 |
| 13 | PC-19 Trois modes dans les outils du BLOC 2 | Amélioration | PC-03, PC-10 | — |
| 14 | PC-16 Lectures SQL du panneau | Optimisation | PC-09, mesure É11 | — |

### 17.2 Fiches

**PC-17 — Serveur du port 5061 et jeton exposé**
- Constat : `python3 -m http.server 5061 --directory /home/user` rend 200 pour `/.git-credentials`. `[MESURÉ]`
- Cause : serveur de fichiers lancé le 06/12 sur le répertoire personnel entier.
- Gravité : 1, hors application.
- Solution : arrêter le serveur ; renouveler le jeton GitHub.
- Justification : un jeton servi par HTTP doit être tenu pour compromis.
- Mise en œuvre : arrêt du processus ; révocation côté GitHub par vous.
- Dépendances : aucune. Périmètre : bac à sable, pas l'application.
- Préservation : aucun fichier supprimé, aucun journal effacé.
- Validation : la même requête ne rend plus 200.
- Bénéfice : fin de l'exposition. Risque : un téléchargement en cours par ce port est interrompu.
- Arbitrage : ARB-A15.

**PC-18 — Traçabilité des cinq commits et du journal remplacé**
- Constat : `723e95d`, `9019115`, `4dedf6b`, `5ee42be`, `ca52eba` et le remplacement du journal +180 par +232 ne proviennent d'aucun appel visible de ce contexte. `[MESURÉ]`
- Cause : un second contexte d'exécution agit sur la même machine `[HYPOTHÈSE]` forte ; origine côté plateforme non établie.
- Gravité : 2 (confiance dans l'historique).
- Solution : revue ligne à ligne des cinq commits avant tout push ; réserve écrite dans le suivi.
- Justification : on ne pousse pas ce qu'on ne peut pas attribuer.
- Mise en œuvre : `git show` de chaque commit, comparaison aux preuves ; aucune réécriture.
- Dépendances : aucune. Périmètre : dépôt local, 8 commits d'avance.
- Préservation : historique intact.
- Validation : chaque ligne modifiée rattachée à une preuve ou signalée.
- Bénéfice : historique défendable. Risque : aucun, c'est de la lecture.
- Arbitrage : ARB-A16.

**PC-01 — Intégrité des résultats officiels (L0 et L1)**
- Constat : E10-08 à E10-13 et NA-05.
- Cause : RC-A, RC-B, RC-C (§11.1).
- Preuve : journaux E10-02 `[MESURÉ]` ; sondes S5 à S7 `[MESURÉ]`.
- Gravité : 1.
- Solution : un contrôle de cohérence unique ; conversions strictes sur les champs d'identité ; lecture qui conserve ce qu'elle ne comprend pas ; écriture qui refuse d'écraser un lot non décodé et rend un échec ; quarantaine (§11.2).
- Justification : une seule conception ferme les trois causes dans les deux couches, au lieu de six rustines.
- Mise en œuvre : (1) contrôle en lecture seule sur les données réelles (§11.3) ; (2) fonction de contrôle ; (3) L1 ; (4) L0 ; (5) restauration ; (6) affichage du compte en diagnostic.
- Dépendances : ARB-A1. Périmètre : `resultat_officiel_repository`, `arrivee_officielle_service`, purge (site d'E10-12), 4 conversions d'identité.
- Préservation : conservation illimitée des résultats officiels ; format des lots existants ; `kPurgeE1CActivee = false`.
- Validation : chaque anomalie reçoit un test qui échoue avant et passe après ; S6 et S7 deviennent des assertions ; rejeu des tests IC et AN existants.
- Bénéfice : plus de perte ni d'attribution erronée silencieuse. Risque : une entrée auparavant servie à tort cesse de l'être, donc une course peut apparaître « sans résultat ».
- Arbitrage : ARB-A1.

**PC-02 — Heure de départ**
- Constat : NA-02. Cause : `heureDateTime` assemble la date du programme et une heure locale.
- Preuve : S2 `[MESURÉ]`. Gravité : 1 pour les courses concernées ; leur fréquence est `[NON MESURABLE]` ici.
- Solution : selon ARB-A3, instant absolu de la source, ou règle explicite du passage de minuit.
- Justification : R, le verrou T−10 et la clôture en dépendent tous.
- Mise en œuvre : une seule fonction de calcul de l'instant de départ ; tous les consommateurs passent par elle.
- Dépendances : ARB-A3. Périmètre : `zt_models.dart`, consommateurs de `heureDateTime`.
- Préservation : R = 30 min et fenêtre de 10 min inchangées ; clés inchangées.
- Validation : S2 en assertion sous deux fuseaux ; cas du changement d'heure.
- Bénéfice : fenêtres justes après minuit ; ouvre E10-05. Risque : une course déjà enregistrée peut changer de fenêtre ; aucun recalcul rétroactif.
- Arbitrage : ARB-A3.

**PC-03 — Indicateurs de classement**
- Constat : NA-01, NA-09, NA-15. Cause : le succès est défini par une intersection non vide ; un non-classé vaut 99.
- Preuve : S1 `[MESURÉ]` ; table du §10.2 `[DÉMONTRÉ]`. Gravité : 1 pour la mesure.
- Solution : indicateurs du §13.4, communs au LOT 3 et au Laboratoire, avec les valeurs de référence.
- Justification : M1, M2, M3 valent ce que vaut l'indicateur qui les nourrit.
- Mise en œuvre : nouvelles fonctions pures à côté des anciennes ; les anciennes sont renommées, pas supprimées.
- Dépendances : ARB-A2. Périmètre : `mesure_m1_m2_m3.dart`, `statistiques_comparatives.dart`, `simulation_service.dart`.
- Préservation : aucun effet sur le moteur, l'apprentissage ou les données stockées.
- Validation : S1 en assertion (exact ≠ inversé) ; valeurs par hasard vérifiées sur des cas calculables à la main.
- Bénéfice : des mesures qui distinguent un bon pronostic d'un mauvais. Risque : les chiffres affichés baissent ; il faut l'expliquer à l'écran.
- Arbitrage : ARB-A2.

**PC-09 — Panneau des statistiques comparatives**
- Constat : NA-08, E10-04. Cause : filtres placés avant des mesures qui n'en ont pas besoin.
- Preuve : lecture `[DÉRIVÉ]`. Gravité : 2.
- Solution : compter les courses sans évolution comme « écart nul » et les afficher ; sortir la comparaison PMU du filtre B/S ; afficher effectif et intervalle.
- Justification : exclure les courses sans changement gonfle l'effet apparent de l'actualisation.
- Mise en œuvre : après PC-03. Périmètre : service et panneau.
- Préservation : définitions de M1, M2, M3.
- Validation : jeu construit avec courses sans évolution et courses sans S.
- Bénéfice : effectifs honnêtes. Risque : faible.
- Arbitrage : aucun.

**PC-08 — Kelly et probabilités de gain**
- Constat : NA-10, NA-11, NA-19. Cause : un score est passé là où une probabilité est attendue ; constantes sans source.
- Preuve : tables du §10.5 `[DÉMONTRÉ]`. Gravité : 1 (conseil de mise).
- Solution : provisoire, neutraliser l'affichage du pourcentage, renormaliser `1/cote`, remplacer les facteurs du tiercé par Harville ; définitive, Kelly sur probabilité étalonnée (PC-14).
- Justification : un conseil de mise de 18 à 22 % de la bankroll ne peut pas reposer sur un score non étalonné.
- Mise en œuvre : `gain_calculator.dart`, `best_bet_screen.dart`, `backtesting_service.dart`, `ia_tab_backtesting.dart`.
- Dépendances : ARB-A9. Vérifier d'abord que les mises Simple Gagnant/Placé protégées n'appellent pas ces fonctions.
- Préservation : mises protégées, « Gain gagné », VerdictGain.
- Validation : cas à la main ; `p = 1/cote` donne zéro ; somme des probabilités de marché égale à 1.
- Bénéfice : fin d'un conseil infondé. Risque : une fonction visible disparaît ou change.
- Arbitrage : ARB-A9.

**PC-10 — ROI**
- Constat : BL2-A12. Cause : la cote du gagnant sert de rapport à tous les paris.
- Preuve : `roi_value_service.dart:136-180` `[MESURÉ]`. Gravité : 2.
- Solution : étiqueter tout de suite ; brancher ensuite sur les rapports officiels.
- Justification : le simulateur officiel fait déjà le calcul correct.
- Mise en œuvre : réutiliser `finance_simulateur_officiel.dart`. Périmètre : service ROI et ses écrans.
- Préservation : moteur de gains et résolveur de rapports, non modifiés.
- Validation : course à rapports connus, comparaison au calcul manuel.
- Bénéfice : un ROI qui a un sens. Risque : moins de courses évaluables (rapports absents).
- Arbitrage : ARB-A10.

**PC-11 — Laboratoire**
- Constat : NA-14, BL2-A02, A03, A05, A07, A20. Cause : comparaison entre deux calculs qui n'ont pas les mêmes poids ; pas de séparation réglage/évaluation.
- Preuve : lecture `[DÉRIVÉ]` ; invariance de l'ordre `[DÉMONTRÉ]`. Gravité : 2.
- Solution : référence = simulation à multiplicateurs neutres ; évaluation sur des courses postérieures au réglage ; indicateurs de PC-03 ; sauvegarde de l'état ; critères inactifs lus depuis la configuration ; remise à zéro branchée.
- Justification : l'outil doit mesurer l'effet du curseur et rien d'autre.
- Mise en œuvre : `simulation_service.dart`, `simulation_screen.dart`, `backup_service.dart`.
- Dépendances : PC-03. Préservation : le Laboratoire ne modifie jamais les poids de production.
- Validation : multiplicateurs neutres ⇒ écart nul, par construction et par test.
- Bénéfice : un instrument fiable. Risque : les résultats antérieurs du Laboratoire ne sont plus comparables.
- Arbitrage : aucun.

**PC-13 — Décodeur unique**
- Constat : NA-16, NA-17, E10-03, E10-R1. Cause : deux décodeurs pour le même contenu ; repli `0.0`.
- Preuve : lecture `[DÉRIVÉ]`. Gravité : 3.
- Solution : un seul décodeur ; un nombre illisible devient une erreur signalée, jamais `0.0`.
- Justification : un zéro fabriqué est indiscernable d'un vrai.
- Mise en œuvre : après PC-01. Périmètre : lecture des actualisations et des mesures.
- Préservation : tolérance de rejeu 10⁻⁹ ; contenu stocké inchangé.
- Validation : rejeu identique sur les données existantes ; cas altérés rejetés.
- Bénéfice : lève E10-R1. Risque : une donnée altérée auparavant lue devient non évaluable.
- Arbitrage : aucun.

**PC-12 — Cohérence des documents de suivi**
- Constat : statut d'E10-01 incohérent ; feuille de route §6.2 et §11.2 périmée ; BL2-A01 erroné ; A09 et A16 traités.
- Preuve : §9.2 `[MESURÉ]`. Gravité : 3.
- Solution : mise à jour datée, sans effacer les mentions antérieures.
- Mise en œuvre : `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md`, `docs/FEUILLE_DE_ROUTE_GENERALE.md`.
- Dépendances : PC-18. Préservation : aucune suppression d'historique documentaire.
- Validation : relecture croisée avec les commits cités.
- Bénéfice : un suivi qui dit vrai. Risque : aucun.
- Arbitrage : aucun.

**PC-15 — Anomalies BL2 restantes**
- Constat : A10 partiel, A19 présent ; dix anomalies non revérifiées, A08 non conclu.
- Solution : revérifier chacune avant de décider ; ne rien corriger sur la foi du rapport d'origine, qui s'est trompé sur A01.
- Mise en œuvre : une vérification par anomalie, avec preuve datée.
- Validation : statut justifié pour chacune.
- Arbitrage : ARB-A12 pour A19.

**PC-14 — Étude hors production**
- Constat : aucune mesure ne dit si l'IA bat le marché, ni si β = 1 est le bon choix.
- Solution : protocole du §13.6 ; modèles des §13.1 et §13.2 ; mesure de NA-03, NA-04, NA-07, NA-12, NA-13, NA-23 comme variantes, sans toucher la production.
- Justification : six arbitrages sur des mécanismes protégés se décideraient sinon sans donnée.
- Mise en œuvre : outil en lecture seule sur une copie des données ; étape 0 = fuite temporelle (§9.4).
- Dépendances : PC-02, PC-03. Préservation : aucun second moteur, aucun apprentissage, aucun recalcul rétroactif, aucune écriture en production.
- Validation : résultats reproductibles ; effectifs et intervalles fournis ; seuils fixés à l'avance.
- Bénéfice : des décisions fondées. Risque : l'effectif disponible peut être insuffisant pour conclure ; il faudra alors le dire.
- Arbitrage : ARB-A17.

**PC-04, PC-05, PC-06, PC-07, PC-20 — Mécanismes protégés**
- Constats : NA-03 (divergence) ; NA-04 (discipline, distance) ; NA-07, NA-12, NA-23 (musique, ELO inconnu, mouvement de cote) ; NA-06, NA-18, NA-20 (apprentissage) ; NA-13 (seuils).
- Preuve : S3, S4 `[MESURÉ]` ; le reste `[DÉRIVÉ]` ou `[DÉMONTRÉ]`.
- Solution : **aucune tant que l'arbitrage n'est pas rendu.** Pour chacun, la variante est d'abord mesurée dans PC-14.
- Exception proposée : NA-20, s'il est confirmé, est une erreur de donnée (un cheval qui n'a pas couru n'est pas un perdant) ; elle peut être décidée sans étude.
- Préservation : 19 critères, formules, poids, gradient, seuils, ELO, calibration, normalisation ; aucun recalcul rétroactif.
- Validation : écart mesuré hors échantillon, avec intervalle, avant toute modification.
- Risque : toute modification change les pronostics ; les statistiques d'avant et d'après ne sont plus comparables, il faut dater la rupture.
- Arbitrages : ARB-A4, A5, A6, A7, A8, A11, A13.

**PC-19 — Trois modes dans les outils du BLOC 2**
- Constat : §9.3. Solution : faire lire aux outils les pronostics C et S et les références PMU, avec les indicateurs de PC-03 et le ROI de PC-10.
- Dépendances : PC-03, PC-10. Préservation : tables du chantier 56 en lecture seule.
- Validation : un même jeu donne les mêmes chiffres dans le panneau et dans les outils.

**PC-16 — Lectures SQL du panneau**
- Constat : OPT-1. Solution : une lecture de B et S par course.
- Dépendances : PC-09 ; mesure en É11. Validation : résultats identiques bit à bit ; durée mesurée avant et après.

### 17.3 Ce que ce plan ne contient pas

- Aucune correction des domaines non examinés (§15, points 2 à 4).
- Aucune clôture d'É10, É11 ou É12.
- Aucun chiffre de gain attendu : je n'en ai pas.

---

## Annexe A — Références

Titre, revue, année et pages retrouvés par recherche. Articles non relus.

1. Bolton, R. N., Chapman, R. G. (1986). Searching for positive returns at the track: a multinomial logit model for handicapping horse races. *Management Science* 32(8), 1040-1060.
2. Benter, W. (1994). Computer based horse race handicapping and wagering systems: a report. Dans *Efficiency of Racetrack Betting Markets*, p. 183-198.
3. Harville, D. A. (1973). Assigning probabilities to the outcomes of multi-entry competitions. *Journal of the American Statistical Association* 68(342), 312-316.
4. Chapman, R. G., Staelin, R. (1982). Exploiting rank ordered choice set data within the stochastic utility model. *Journal of Marketing Research* 19(3), 288-301.
5. Thaler, R. H., Ziemba, W. T. (1988). Anomalies: parimutuel betting markets: racetracks and lotteries. *Journal of Economic Perspectives* 2(2), 161-174.
6. Glickman, M. E. (1999). Parameter estimation in large dynamic paired comparison experiments. *Applied Statistics* 48(3), 377-394.
7. Kelly, J. L. (1956). A new interpretation of information rate. *Bell System Technical Journal* 35(4), 917-926.
8. Brier, G. W. (1950). Verification of forecasts expressed in terms of probability. *Monthly Weather Review* 78(1), 1-3.
9. Wilson, E. B. (1927). Probable inference, the law of succession, and statistical inference. *Journal of the American Statistical Association* 22(158), 209-212.
10. Benjamini, Y., Hochberg, Y. (1995). Controlling the false discovery rate: a practical and powerful approach to multiple testing. *Journal of the Royal Statistical Society B* 57(1), 289-300.

Le test de McNemar (§13.5) est cité sans référence vérifiée.

## Annexe C — Pièces et empreintes SHA-256

Relevé du 12/12/2026. Il n'y a pas d'annexe B.

```
da224fd89330e6f7a7d832e7c6efca1d9211b8cebd3298156abeaad282127716  SONDE_EXPERTISE_2.log
047af0bf0835aecfed96f8b1cc75a058c48ceb557c16bc8a872c9ba1b53f4fba  SONDE_EXPERTISE_3_L0.log
e0087a0d1e9b6605e876d9545d345ac3a75d15018f5d28dc6dd380bed0c0a270  SONDE_EXPERTISE_3_L0_REJEU_VISIBLE.log
44d81bf3c86b9a0612c170f47a3f014551a73cda248302e6ced701d96f6ead23  SONDE_EXPERTISE_TZ_Europe_Paris.log
294fda99dd54fc2b7d0b1e546667e0c43f64cb847820aa59825e7e8758a59e81  SONDE_EXPERTISE_TZ_UTC.log
3e7c0774d9cefecd67fac54befaec407ef86e5daa4b687bcb72360c2c42551ef  sonde_expertise2_test.dart.txt
c4d3305cf4c3d07d4aa5f199b056989aa48e85622c30d2b3052ba324ce82ab95  sonde_expertise3_test.dart.txt
12ee57aeacc32abe9d57d8a4379519a5ad0306bc5e84ea1a48ade20588662679  sonde_expertise_test.dart.txt
```

Fichier non produit par ce contexte, non modifié par lui, relevé à 09:40 :

```
b3fc072065374e68100389b8758840421a8569ae176c9092e54f5fa70e18cbc2  RAPPORT_EXPERTISE_GLOBALE.md
32261 octets, modifié 2026-12-12 09:36:10.350495570 +0000
```

État du dépôt au moment de la remise : HEAD `ca52ebae5e2255f23c32839461a964dedbdca6c5`, 630 commits, 0 fichier modifié, `origin/main` `29fd35e281827781d7668dae8edde7bda9ba9ec1`. Aucun commit, aucun push.

## Errata et relevé final (09:40)

1. **Fichier de l'autre contexte.** `RAPPORT_EXPERTISE_GLOBALE.md` a changé trois fois pendant cette intervention, sans appel de ma part : 13 793 octets (empreinte `29fd153e…`), puis 21 134 octets à 09:20 (`d23d3352…`), puis 32 261 octets à 09:36 (`b3fc0720…`). Le point 13 du §15 ne décrit que le deuxième état. Je n'ai lu que le premier. Le second contexte était donc encore actif à 09:36. `[MESURÉ]`
2. **Décompte des anomalies BL2 non revérifiées.** La matrice du §3 et l'en-tête du §9 disent « onze » et citent A07 et A08. Le décompte exact est celui du §9.2 : A07 est vérifié (présent), A08 est non conclu, et dix anomalies ne sont pas revérifiées (A04, A06, A11, A13, A14, A15, A17, A18, A21, A22).
3. **Sections 1 à 8** : écrites avant les sections 9 à 17 et non relues après. La synthèse du §1 peut ne pas citer tous les numéros de fiche attribués ensuite ; les tableaux des §12, §16 et §17 font foi.

*Fin du rapport.*
