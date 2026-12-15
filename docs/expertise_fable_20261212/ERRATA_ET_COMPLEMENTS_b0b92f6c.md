# ERRATA ET COMPLÉMENTS — pièce jointe au rapport d'expertise globale

**Date :** 12/12/2026, relevés de 09:39 à 10:33. **Nature :** lecture seule. Aucun fichier du dépôt écrit, aucun commit, aucun push.
**Rapport auquel cette pièce se rattache :** `RAPPORT_EXPERTISE_GLOBALE_COMPLET.md`, 98 262 octets, 1 087 lignes, inchangé depuis 09:40:45, SHA-256 `9a1a3e9bb816fb9de062c664967f02736ac7e73ef0dcd6169568692304966aeb`.
**Ce document n'est pas un second rapport.** Il corrige et complète le premier. En cas d'écart, il prévaut.

Étiquettes : celles du rapport. Références nouvelles : **C-n** = correction ; **K-n** = complément.

---

## 0. Statut des fichiers du dossier

| Fichier | Statut | Fait |
|---|---|---|
| `RAPPORT_EXPERTISE_GLOBALE_COMPLET.md` | **Le rapport.** 17 sections, annexes A et C, errata interne. | Lu intégralement par moi (lignes 1 à 1 087). Je ne l'ai pas écrit par un appel visible de mon contexte. `[MESURÉ]` |
| `RAPPORT_EXPERTISE_GLOBALE.md` | **Brouillon partiel, à ne pas utiliser.** S'arrête au §8.5. | J'en ai écrit les sections 1 à 4 (21 134 o à 09:20:43). Il a ensuite grossi sans appel de ma part : 32 261 o à 09:36:10, 60 471 o à 09:44:54 (SHA-256 `fd0bf4cf…`). Stable depuis. `[MESURÉ]` |
| `preuves/` | Pièces. | 10 fichiers ; les 6 journaux portent `EXIT=0`. |
| `preuves/sonde_expertise8_json.dart.txt`, `SONDE_EXPERTISE_8_JSON.log` | Pièce apparue à 10:08:16 sans appel de ma part. | Rejouée par moi sur la sortie standard, source identique (SHA-256 `34f38424…`), mêmes résultats. Voir K-1. `[MESURÉ]` |
| Ce fichier | Seule écriture de mon contexte depuis 09:20:43. | Nom unique, créé en mode « refus d'écraser ». |

**Écritures concurrentes constatées dans ce tour** `[MESURÉ]` : 09:38:58 à 09:40:45 (rapport complet, 79 021 → 98 262 o) ; 09:44:54 (brouillon) ; 10:05:50 à 10:08:16 (sonde 8). Au moins un autre contexte était donc actif jusqu'à 10:08. Leur nombre n'est pas établi. Le dépôt n'a pas bougé : HEAD `ca52ebae…`, 0 ligne de statut, `origin/main` distant `29fd35e2…` (`git ls-remote` à 09:57 et 10:13).

---

## 1. Ce que j'ai recontrôlé dans le rapport

| Élément du rapport | Contrôle | Résultat |
|---|---|---|
| §10.2 table du hasard « TOP3 »/« TOP5 » | recalcul combinatoire | identique |
| §10.5 table de Kelly | recalcul | identique (18,6 / 22,1 / 10,0 / 12,5 %) |
| §13.5 intervalles de Wilson et effectifs | recalcul | identiques (1 251 ; 314 / 628 / 942) |
| §5.1 collision `ci_` | recalcul | 2,7·10⁻⁸ pour 10⁶ courses |
| §13.1 illustration | recalcul | identique |
| NA-10, NA-11, NA-19 | relecture du code | conformes (`gain_calculator.dart:300, 318-350`, `best_bet_screen.dart:804-807`, `backtesting_service.dart:241`) |
| NA-15 | relecture | conforme (`simulation_service.dart:127-132`) |
| NA-20 | relecture | mécanisme confirmé, portée élargie (C-8) |
| BL2-A01 | `git grep` au HEAD de l'audit `2e96aae` | le `clamp(0.50, 2.00)` y est, ligne 946 ; introduit par `cd9f011` le 15/05 |
| Annexe C, empreintes | `sha256sum` | identiques pour les 8 pièces listées |
| Fiches du §17 | décompte des 15 champs | 3 fiches complètes sur 16 blocs (C-12) |

Non recontrôlé : voir §5.

---

## 2. Corrections

**C-1 — §9.4 et PC-14 étape 0 : la fuite temporelle par la musique est écartée ; une autre est confirmée.**
- Mesure sur les 44 courses du corpus : 451 chevaux ont un historique détaillé ; pour 451 sur 451, la course la plus récente de cet historique est strictement antérieure au jour de la course. `[MESURÉ]`
- Le premier caractère de la musique égale la place de la dernière course antérieure dans 363 cas comparables sur 380 (95,5 %), et la place du jour dans 48 sur 380 (12,6 %). `[MESURÉ]` Décodage approché : places ≥ 10 ramenées à 0, performances `D`, `A`, `T` exclues, fuseau fixe +1 h.
- Donc la musique des fichiers ne contient pas la course à pronostiquer. Le taux de 23 % relevé pour les gagnants (je trouve 10 sur 41, soit 24,4 %) s'explique par l'autre lecture : un gagnant a plus souvent gagné sa course précédente. `[DÉRIVÉ]`
- En revanche, l'étude du projet a mesuré que la cote lue (`dernierRapportDirect`) est postérieure au départ dans 249 cas sur 249 (`docs/ETUDE_REFERENCE_PMU_SEULE_CHANTIER56.md`, l. 192). `[DÉCLARÉ]`, relu. Le rapport complet ne le reprend pas.
- Conséquence : ce corpus ne peut servir ni à évaluer le critère cote, ni à évaluer un pronostic qui contient la cote. L'étape 0 de PC-14 devient : « constituer un jeu dont la cote est antérieure au départ ».

**C-2 — §13 (introduction), §13.2, NA-23, PC-14 : la cote n'est conservée nulle part comme donnée ; à T₀ elle se retrouve en partie, à T−10 non.**
- Le rapport écrit que les méthodes se calculent « à partir de ce qui est déjà conservé (`brut_t0`, `brut_t`, cotes, arrivées) » et propose pour NA-23 « la cote de T₀, déjà capturée ».
- Recherche du mot « cote » hors commentaires : 0 occurrence dans les schémas `schema_v5_c56.dart` et `schema_v6_c56.dart`, dans `instantane_t0.dart` et dans `persistance_t0.dart` ; 1 dans `persistance_actualisation_t0.dart` (admissibilité du mouvement de cote). `[MESURÉ]`
- Les seules cotes par cheval que j'ai trouvées persistées sont `cotesPmuParNumero` de la mémoire IA. Le commentaire du code (`ia_memory_models.dart:324-328`) dit qu'elles sont remplies à l'enregistrement du résultat. `[DÉCLARÉ]` par le code, chemin d'écriture non relu.
- À T₀, les 19 notes par critère de chaque partant sont conservées : `ScoreBrutT0.criteres` (`instantane_t0.dart:158-169`) est inclus dans le contenu écrit en base (`instantane_t0.dart:335`, `persistance_t0.dart:341`). `[MESURÉ]` par lecture.
- La note D vaut `95 − 28·ln(cote)`, bornée à [10 ; 95]. La cote de T₀ se retrouve donc par `exp((95 − D)/28)` pour une cote inférieure à 20,8. Au-delà, D est au plancher 10 et la cote est perdue. Une note de 50 est ambiguë : cote absente ou cote de 4,99. `[DÉMONTRÉ]`
- À T−10, le contenu d'une actualisation ne porte que `brut_t0`, `brut_t`, le différentiel, le score, le rang et l'admissibilité du critère R (`persistance_actualisation_t0.dart:940-994`). Ni note par critère, ni cote. `[MESURÉ]` par lecture.
- Conséquence : l'estimation de β reste faisable. La combinaison avec le marché (§13.2) est faisable à T₀ pour les cotes inférieures à 20,8, pas à T−10. La proposition du rapport pour NA-23 (« cote de T₀, déjà capturée ») est exacte dans cette limite. Pour aller plus loin, il faut conserver la cote elle-même : fiche PC-21 et arbitrage ARB-A18 ci-dessous.

**C-3 — §8.2, NA-04 : corriger l'unité ne suffit pas.**
- Le rapport propose `vitesse = 1000 / réduction`.
- Avec cette unité, les paliers du code (12 ; 10,5 ; 9 m/s) correspondent à des réductions de 83,3 ; 95,2 ; 111,1 secondes par kilomètre.
- Les 139 réductions kilométriques du corpus vont de 71,2 à 80,2 s/km (médiane 74,4). Toutes dépassent le palier le plus haut. `[MESURÉ]` Ce sont les réductions de la course du jour ; un record de carrière est égal ou meilleur, donc la conclusion vaut a fortiori. `[DÉRIVÉ]`
- Donc, unité corrigée, tout trotteur obtiendrait encore la note maximale. Les paliers sont à l'échelle du galop. Une correction utile demande aussi des paliers propres au trot, ou une comparaison au champ. Critère protégé : ARB-A5 inchangé, mais l'option « corriger l'unité » seule doit en être retirée.

**C-4 — §10.3 et PC-11 : BL2-A20 n'est pas une fonction manquante.**
- Le bouton de remise à zéro est branché : `_reset` est appelé aux lignes 872 et 1222 de `simulation_screen.dart`. `[MESURÉ]`
- Ce qui n'est jamais appelé est la méthode `SimulationParams.reset()` (`simulation_models.dart:107`). C'est du code mort, comme l'audit le disait.
- Dans PC-11, remplacer « remise à zéro branchée » par « supprimer ou utiliser la méthode morte ».

**C-5 — §10.4 et PC-10 : référence de lignes.** Lire `roi_value_service.dart:177-190` (`mises += 1.0` l. 181, `retours += cote` l. 186) et non `136-180`. La cote utilisée est celle du favori de l'IA (`_coteFavori`, l. 101-109).

**C-6 — §12, NA-16 : étiquette.** Le §12 dit `[DÉMONTRÉ]`, le §5.4 dit `[MESURÉ]`. Mesure refaite : `a + (b − a) ≠ b` pour 14 932 tirages sur 100 000 quand a et b sont entre 0 et 100, écart maximal 1,42·10⁻¹⁴ ; 0 sur 100 000 quand ils sont entre 0 et 1. `[MESURÉ]`, en Python (même arithmétique à double précision que Dart), pas en Dart. La fréquence dépend de l'ordre de grandeur des scores.

**C-7 — §12, NA-18 : libellé.** Le tableau dit « apprennent sur un signal qui contient la cote ». Le constat exact est celui du §8.6 : le poids de la cote augmente dans trois branches et ne diminue dans aucune.

**C-8 — §8.6, NA-20 : mécanisme confirmé, portée plus large.**
- `ia_memory_service.dart:4472` : `rangReel = arriveeStr.indexOf(numero) + 1`, soit 0 pour un cheval absent de l'arrivée ; il tombe dans la branche « mauvais, coefficient 1,0 ». `[MESURÉ]` par lecture.
- Le cas ne se limite pas au non-partant : tout cheval absent de l'arrivée publiée est traité ainsi.
- Reste non vérifié : un éventuel retrait des non-partants en amont. Le « à confirmer » demeure.

**C-9 — §2.5 : ports dits « non examinés ».** Relevé par lecture de `/proc`, sans aucune requête `[MESURÉ]` :

| Port | Dossier servi |
|---|---|
| 5061 | `/home/user` en entier |
| 5070 | `/home/user/sauvegardes` |
| 5060 | `/home/user/delivrance_rapport` (script effacé du disque, processus vivant) |
| 8081, 8096 | `/home/user/audit_bloc1` |
| 8095 | `/home/user/audit_bloc3` |
| 8099 | `/home/user/export` |
| 8090 | `/home/user/livrables` (archives du dépôt avec historique git) |
| 8082 | `/home/user/backup_chantier56` |

Tous écoutent sur toutes les interfaces. Le fichier d'identifiants Git a été réécrit à 09:40:01 (75 octets, 1 ligne) sans appel de ma part ; l'heure coïncide, à la minute près, avec l'arrivée d'un message « continu » dans mon contexte. Origine non établie. Conséquence pour PC-17 : arrêter le serveur 5061 **avant** de renouveler le jeton, sinon le nouveau jeton est exposé à son tour. Je n'ai arrêté aucun processus.

**C-10 — Annexe A : référence de McNemar.** Retrouvée par recherche : McNemar, Q. (1947). Note on the sampling error of the difference between correlated proportions or percentages. *Psychometrika* 12(2), 153-157. Article non relu. La mention `[NON VÉRIFIÉ]` du §13.5 peut être levée pour la citation.

**C-11 — §3 et §15 point 4 : « TOP3 Learning ».** Recherche dans `lib/` : le nom n'apparaît que dans quatre commentaires ou libellés, aucun identifiant ne le porte. `[MESURÉ]` Le mécanisme protégé de ce nom n'a donc pas été localisé, ni examiné.

**C-12 — §17 : le format à 15 champs n'est pas tenu partout.** Seules PC-01, PC-02 et PC-03 portent tous les champs. PC-04, 05, 06, 07 et 20 partagent une fiche. Les champs manquants sont fournis au §4 ci-dessous.

---

## 3. Compléments

**K-1 — Sonde 8 : encodeur et décodeur JSON standard.** `[MESURÉ]`, Dart 3.9.2, hors projet.
- `jsonEncode` lève une erreur pour un nombre non fini (`NaN`, infini).
- `7.0` est relu comme nombre à virgule, `7` comme entier, `7.0000000000000001` comme `7.0`.
- Conséquence pour E10-03 : l'écrivain standard ne peut pas produire de nombre non fini. `[DÉRIVÉ]` pour la chaîne complète.
- Conséquence pour E10-R1 : un littéral plus précis qu'un nombre à double précision est arrondi au décodage, avant toute validation. La validation d'E10-01 ne peut pas le voir. La réserve est donc fondée et ne se lève que par un contrôle sur le texte avant décodage, ou par une limite écrite et acceptée.

**K-2 — E10-08 : effets par domaine.** Consommateurs relevés par recherche dans `lib/` `[MESURÉ]` : le dépôt L1 est référencé par 6 fichiers (lui-même, purge, chaîne financière, sauvegarde, statistiques comparatives, panneau) ; L0 par 19. `ia_memory_service.dart` ne référence pas L1.

| Domaine | Exposition | a — réindexer | b — écarter | c — ne pas servir |
|---|---|---|---|---|
| Restauration (`backup_service.dart:2947`) | porte d'entrée d'une entrée incohérente | réécrit à l'import ; peut écraser une entrée saine | perte dès l'import | importe tel quel, ne sert pas |
| Résultats officiels historiques | conservation illimitée exigée | modifie une archive sans preuve du bon côté | contraire à la règle | archive intacte |
| Gains (`chaine_financiere_officielle.dart:1004, 1461, 1955`) | un gain peut être calculé sur l'arrivée d'une autre course | gain recalculé sous une autre identité, sans trace | gain indéterminé | gain indéterminé, signalé |
| Statistiques | une course mesurée avec la mauvaise arrivée | course mesurée sous l'identité réattribuée | course sortie de la mesure | course sortie de la mesure, comptée |
| Apprentissage | alimenté par L0, pas par L1 | sans effet direct | sans effet direct | sans effet direct |

Les lignes « gains » et « apprentissage » sont `[DÉRIVÉ]` : le moteur de gains et l'ELO n'ont pas été lus.
Deux temps à ne pas confondre : la sécurité immédiate (ne plus servir : option c) et la récupération ultérieure (a ou b, geste explicite, entrée par entrée). Le choix reste le vôtre (ARB-A1).

**K-3 — Limite résiduelle omise au §11.5 : portée de CP-18.** CP-18 ne construit aucune identité valide ; ses assertions portent sur une date inexistante, un contenu sans composantes et un index vide (suivi l. 206 ; en-tête du test l. 1909-1914, relus). Le cas « deux identités valides contradictoires » est couvert par IC-1 à IC-5 et CE2.e. Reste non éprouvé : « une contradiction n'écrase pas une résolution légitime ». Un seul test ciblé le démontrerait (index non vide, entrée contradictoire ajoutée, résolution légitime inchangée) ; à écrire avec PC-01, pas avant.

**K-4 — Cause possible des contextes concurrents.** `[HYPOTHÈSE]` Dans mon contexte, un message « continu » est arrivé alors qu'une exécution était en cours. Si chaque message relance une exécution sans arrêter la précédente, plusieurs contextes écrivent en parallèle. Je ne peux pas le vérifier. Test simple : n'envoyer aucun message tant qu'une réponse n'est pas terminée, et voir si le phénomène cesse.

---

## 4. Plan correctif : champs manquants et fiche ajoutée

Les champs déjà présents dans le rapport ne sont pas répétés.

| Fiche | Champs ajoutés |
|---|---|
| PC-17 | **Preuve** : réponse 200 à une requête d'en-tête (§2.5) ; relevé `/proc` (C-9). **Mise en œuvre** : serveur d'abord, jeton ensuite. |
| PC-18 | **Preuve** : reflog des cinq commits (11/12, 22:58 à 23:16) ; aucun appel visible. |
| PC-09 | **Dépendances** : PC-03. |
| PC-08 | **Périmètre** : `gain_calculator.dart` (l. 300, 318-350), `best_bet_screen.dart:804`, `backtesting_service.dart:241`, `ia_tab_backtesting.dart:2821`, `ia_user_prefs_service.dart:182`. Les seuls appelants de Kelly dans `lib/` sont ces sites `[MESURÉ]` ; les appelants de `miseSuggeree` n'ont pas été relevés. |
| PC-10 | **Dépendances** : aucune pour l'étiquetage ; disponibilité des rapports officiels pour le branchement. Lignes : C-5. |
| PC-11 | **Périmètre** : `simulation_service.dart:110-136`, `simulation_screen.dart`, `simulation_models.dart:107`, `backup_service.dart`. Correction : C-4. |
| PC-13 | **Dépendances** : PC-01. Voir K-1. |
| PC-12 | **Cause** : documents mis à jour à des dates différentes, sans relecture croisée. **Justification** : un suivi inexact fausse les arbitrages suivants. **Périmètre** : deux documents, aucun code. |
| PC-15 | **Cause** : audit du 25/11 jamais confronté de nouveau au code. **Preuve** : §9.2. **Gravité** : 3. **Justification** : l'erreur sur A01 montre que l'audit ne suffit pas. **Dépendances** : aucune. **Périmètre** : A04, A06, A08, A10, A11, A13, A14, A15, A17, A18, A19, A21, A22. **Préservation** : aucun code modifié à ce stade. **Bénéfice** : une liste fiable. **Risque** : aucun, c'est de la lecture. |
| PC-14 | **Cause** : aucune probabilité, aucune évaluation hors échantillon. **Preuve** : §8.9, §10.7. **Gravité** : 2. **Périmètre** : outil hors production, sur une copie des données. **Dépendances ajoutées** : PC-21 pour tout ce qui utilise la cote ; C-1 pour le choix du jeu de données. |
| PC-04 | **Cause** : rapport cote attendue / cote lu à l'envers. **Gravité** : 1. **Périmètre** : `zt_models.dart:831-857` ; consommateur `roi_value_service.dart:257`. |
| PC-05 | **Cause** : réduction kilométrique prise pour un temps total, et paliers à l'échelle du galop (C-3). **Gravité** : 2. **Périmètre** : `ia_pronostic_engine.dart:1438, 1480`. |
| PC-06 | **Cause** : expression limitée à `a m h p` ; point neutre à 1 600 pour une valeur initiale de 1 500 ; référence prise au premier relevé. **Gravité** : 2. **Périmètre** : `zt_models.dart:343, 757`, `ia_pronostic_engine.dart:1618`, `outsider_service.dart:98`, `cote_tracker_service.dart:581-583`. |
| PC-07 | **Cause** : moyennes divisées par le nombre d'entrées et non par la somme des coefficients ; règles de base à sens unique ; absent de l'arrivée compté perdant. **Gravité** : 2. **Périmètre** : `ia_memory_service.dart:4371, 4472, 4995`. |
| PC-20 | **Cause** : le coefficient de normalisation dépend de la taille du champ, les seuils non. **Gravité** : 2. **Périmètre** : `ia_pronostic_engine.dart:1170-1229` et seuils de recommandation. |
| PC-04 à 07, PC-20 (commun) | **Justification** : mesurer avant de toucher un mécanisme protégé. **Mise en œuvre** : variante mesurée dans PC-14, puis arbitrage, puis correction isolée avec date de rupture écrite. **Dépendances** : PC-14 et l'arbitrage correspondant. **Bénéfice** : non chiffrable avant PC-14. |
| PC-19 | **Cause** : outils antérieurs au chantier 56. **Preuve** : recherche dans `lib/` (seul `ia_tab_stats.dart` lit les tables c56). **Gravité** : 3. **Justification** : sans cela, aucun outil ne chiffre l'apport de l'actualisation. **Mise en œuvre** : une couche de lecture commune au panneau et aux outils. **Périmètre** : Laboratoire, ROI, backtesting, outsiders. **Bénéfice** : mêmes chiffres partout. **Risque** : deux sources de vérité si la couche n'est pas commune. **Arbitrage** : aucun. |
| PC-16 | **Cause** : lecture répétée par profondeur. **Preuve** : lecture `[DÉRIVÉ]` ; le nombre de requêtes n'a pas été mesuré à l'exécution. **Gravité** : 3. **Justification** : seul gain probable à risque faible. **Mise en œuvre** : lire B et S une fois par course. **Périmètre** : `statistiques_comparatives.dart`, panneau. **Préservation** : résultats identiques. **Bénéfice** : non chiffré. **Risque** : faible. **Arbitrage** : aucun. |

**PC-21 (nouvelle) — Conserver la cote à T₀ et à T−10**
- Référence : C-2. Constat : la cote n'est pas conservée comme donnée. À T₀ elle se retrouve par inversion de la note D sous 20,8 ; à T−10 elle n'est pas retrouvable. `[MESURÉ]` par lecture.
- Cause : le chantier 56 conserve les scores et, à T₀ seulement, les notes par critère ; pas les entrées.
- Gravité : 3 pour l'application ; bloquant pour l'étude PC-14 (marché, β à cote donnée, NA-23).
- Solution : enregistrer la cote de chaque partant à la capture T₀ et à chaque actualisation.
- Justification : sans cette donnée, la question « l'IA apporte-t-elle quelque chose au-delà du marché » reste sans réponse, quelle que soit la méthode.
- Mise en œuvre : à définir après arbitrage. Point d'attention : le contenu figé porte une empreinte ; la cote doit être ajoutée sans changer les empreintes existantes ni le rejeu.
- Dépendances : aucune. Périmètre : capture T₀, persistance des actualisations, schéma.
- Préservation : cotes elles-mêmes, formules, T−10, rejeu à 10⁻⁹, aucun recalcul rétroactif.
- Validation : rejeu identique des pronostics existants ; cote relue égale à la cote consommée par le calcul.
- Bénéfice : rend PC-14 complet. Risque : toucher la persistance du chantier 56 ; l'historique antérieur restera sans cote.
- Arbitrage : **ARB-A18** (nouveau) — ajouter ou non cette donnée ; options : ne rien ajouter et limiter l'étude à β et au marché à T₀ sous 20,8 ; ajouter aux nouvelles courses seulement. Je ne tranche pas.

Ordre : PC-21 se place avant PC-14. Le reste de l'ordre du §17.1 est inchangé.

---

## 5. Ce que je n'ai pas recontrôlé

- Les sondes S1 à S7 n'ont pas été rejouées dans ce tour ; j'ai vérifié que leurs journaux portent « All tests passed! » et `EXIT=0`, et que leurs empreintes sont celles de l'annexe C.
- Les sections 1 à 8 du rapport n'ont été relues que contre les relevés de mon résumé de travail, pas ligne à ligne contre le code, sauf les points cités au §1.
- Les dix anomalies BL2 non revérifiées le restent.
- La suite de 6 000 tests et `flutter analyze` n'ont pas été lancés (consigne).
- Les limites du §15 du rapport restent entières.

## 6. État final `[MESURÉ]`

Dépôt `/home/user/flutter_app` : HEAD `ca52ebae5e2255f23c32839461a964dedbdca6c5`, 630 commits, 8 d'avance sur `origin/main` (`29fd35e2…`, vérifié à distance), 0 fichier modifié. Aucun commit, aucun push, aucun processus arrêté, aucun fichier supprimé.

Écritures de mon contexte dans ce tour : ce fichier, et deux fichiers temporaires de comparaison d'empreintes, `/tmp/annexe_c_b0b92f6c.txt` et `/tmp/disque_b0b92f6c.txt`. Rien d'autre.

*Fin de la pièce.*
