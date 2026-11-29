# FEUILLE DE ROUTE DE REPRISE — 30 NOVEMBRE 2026

**Document compagnon** de `docs/CLOTURE_20261129.md` (état du chantier à la clôture du 29/11/2026).
**Commit de référence** : `4fd59b3` (branche `main`).
**Objet** : reprendre demain **exactement** là où nous nous arrêtons, sans refaire les investigations
déjà réalisées et sans rien laisser de côté.

## Règles de reprise — non négociables

1. Branche **`main` uniquement**. Pas de branche secondaire, pas de force-push, pas de réécriture.
2. Flutter **3.35.4** / Dart **3.9.2**, Android API 35/36, build-tools 35.0.0, Java 17. **Ne pas mettre à jour.**
3. **Protection de l'IA** : aucune modification des 19 critères, poids, seuils, gradient, momentum,
   TOP3, matrices, politique de sélection du corpus — **avant** l'étude mathématique conjointe.
4. Source externe : **PMU / DATAHIPPIQUE uniquement**. Périmètre France / Europe-Paris.
5. **HTTP 420 : aucun contournement.** A-2 / A-3 restent bloquées tant que la restriction n'est pas levée.
6. Aucun sujet n'est « terminé » parce qu'une solution a été proposée. Aucun chantier n'est abandonné
   de ma propre initiative.
7. Chaque résultat annoncé doit être **mesuré**, jamais supposé.

---

## Ordre de travail — par dépendances techniques

L'ordre ci-dessous n'est pas thématique : il suit les **dépendances réelles**. Chaque bloc ne peut
être commencé qu'une fois le précédent stabilisé.

```
BLOC 0  Décision utilisateur : 28 canaux Android (S1/S2/S3)
   │      → conditionne BLOC 4 (notifications)
   ↓
BLOC 1  Correction D1 : préfixe littéral (bloquant, indépendant)
   │      → débloque BLOC 4 et le worker
   ↓
BLOC 2  Vérification D18 : recharger() et poids  (mesure avant toute décision)
   │
BLOC 3  Rechargements manquants (5 services)
   │      → conditionne BLOC 5 (A3) car A3 suppose des services cohérents
   ↓
BLOC 4  Notifications : D1, D3, D6, D9, D10, D11/D12/D13
   │
BLOC 5  A3 : propriétaire unique des écritures
   │      → conditionne BLOC 6 (migration) et BLOC 7 (journal)
   ↓
BLOC 6  Migration SQLite V5 (schéma à deux tables)
   │
BLOC 7  Journal de reprise d'apprentissage
   ↓
BLOC 8  Mesures Android réelles (tout ce qui est [NON MESURÉ])
   ↓
BLOC 9  A-2 / A-3 — bloqué HTTP 420
```

---

## BLOC 0 — Décision en attente : 28 canaux Android

| Rubrique | Contenu |
|---|---|
| **État actuel** | 6 canaux créés (`createNotificationChannels()` l.920-990), jamais recréés. `enableVibration` codé en dur. Aucune création/modification effectuée. |
| **Décisions validées** | Aucune. Le modèle « canal = comportement figé » est imposé par Android, pas par nous. |
| **Preuves** | `setSound`/`setSilent`/`setDefaults` = 0 occurrence. `setVibrate` l.909 ignoré sur API ≥ 26. `isBlocked()` absent sur API 24-25. `setGroup` figé. |
| **Défauts restants** | D4 (vibration ignorée), D5 (canaux immuables → une correction n'atteint pas l'existant). |
| **Expérimentations à faire** | Aucune avant décision : le blocage est **conceptuel**, pas expérimental. |
| **Décision à valider** | **S1 (28 canaux)** / **S2 (7 canaux + son par notification, inefficace ≥ 26)** / **S3 (7 canaux, 2 combinaisons non garanties)**. |
| **Condition de démarrage** | Votre choix entre S1, S2, S3. Sans lui, BLOC 4 ne peut pas être finalisé. |

**Objection non résolue à trancher dans la décision** : avec S1, couper « variante 1 » ne coupe pas
« variante 2 » — c'est votre objection, elle reste valide.

---

## BLOC 1 — Correction D1 : préfixe littéral des notifications (bloquant, indépendant)

| Rubrique | Contenu |
|---|---|
| **État actuel** | `alert_service.dart` l.1302 et l.1311 écrivent `'flutter.hippique_pending_notifs'` (préfixe **littéral**). Clé physique = `flutter.flutter.hippique_pending_notifs`. `HippiqueWorker.kt` l.64 + l.381 attend `hippique_pending_notifs` ⇒ **null**. |
| **Décisions validées** | Convention `flutter.` + logique ; constantes Kotlin dans le référentiel physique. |
| **Preuves** | **E1, 4/4** (CONVENTION A / B / MIGRATION / DÉDUPLICATION). |
| **Défauts restants** | D1, D2 (worker ne lit jamais, suppression l.423 no-op), D17 (2 tests encodent le défaut). |
| **Expérimentations à faire** | Validation **sur appareil Android** que le worker lit après correction. [NON MESURÉ] |
| **Décision à valider** | Aucune — la correction découle de la mesure. À confirmer par vous avant écriture. |
| **Condition de démarrage** | Aucune dépendance. **Peut être fait en premier.** |
| **Fichiers concernés** | `lib/services/alert_service.dart` (l.1302, l.1311) ; `test/v24_b5c_reset_alertes_test.dart` (l.905, l.909) ; `test/a4_lot2_restauration_reset_test.dart` (l.353-354). |

**Point d'attention** : ces 2 tests **asserte** le comportement fautif. Ils doivent être **corrigés**,
pas conservés. C'est la seule fois où « corriger un test » ne signifie pas « affaiblir une assertion ».

---

## BLOC 2 — Vérification D18 : `recharger()` et les poids

| Rubrique | Contenu |
|---|---|
| **État actuel** | `recharger()` l.2299-2318 : `_poids = IaPoidsAdaptatifs.effectif()` **l.2316, avant** `await _load()` l.2317. |
| **Décisions validées** | Aucune. |
| **Preuves** | Lecture du code. **Aucune exécution.** |
| **Défaut suspecté** | Si `_load()` ne restaure pas les poids (blob absent/illisible), les poids **appris** sont remplacés par les **poids par défaut** — et ce **silencieusement**. |
| **Expérimentation à faire (PRIORITAIRE, courte)** | Test unitaire : persister des poids non standards, appeler `recharger()`, vérifier la valeur après. Avec blob valide / blob absent / blob corrompu. |
| **Décision à valider** | Aucune : c'est une mesure. Le résultat décidera s'il y a un défaut. |
| **Condition de démarrage** | Aucune. **À faire avant BLOC 3**, car cela peut changer la liste des rechargements à corriger. |

**Ne pas conclure avant mesure.** J'ai déjà commis une erreur sur ce point en n°18 ; elle est signalée
comme suspecte, pas comme défaut.

---

## BLOC 3 — Rechargements manquants (5 services)

| Rubrique | Contenu |
|---|---|
| **État actuel** | Inventaire **mesuré : 10 services**. 5 rechargements **manquent** : `PronosticResultatsRepository` (`_charge` l.52), `QuasiGrosParisService` (l.190), `IaArchiveService` (l.193), `ResultatOfficielRepository` (l.481), `ArriveeOfficielleService`. 2 sans objet : `IaBadgesService`, `IaUserPrefsService` (**pas de `_charge`**, commentaires l.217). |
| **Décisions validées** | Aucune. |
| **Preuves** | Tableau complet dans `CLOTURE_20261129.md` §4.5. |
| **Défauts restants** | Après restauration de sauvegarde, 5 services peuvent conserver un cache mémoire périmé. |
| **Expérimentations à faire** | Pour chacun : restaurer un backup, vérifier que la lecture post-restauration vient bien du disque. |
| **Décision à valider** | Aucune (correction mécanique), à confirmer par vous. |
| **Condition de démarrage** | BLOC 2 terminé (le résultat peut modifier la liste). |

---

## BLOC 4 — Notifications : défauts mesurés restants

| Rubrique | Contenu |
|---|---|
| **État actuel** | 6 défauts mesurés non corrigés : **D3** (`alerter30MinAvantDepart` sans `dejaParI`, `KEY_NOTIF_SENT` marqué **avant** envoi, Kotlin l.435-478) ; **D6** (`MainActivity.kt` l.206 `result.success(true)` inconditionnel) ; **D9** (`alert_service.dart` l.836-837 `take(200)` garde les 200 **plus anciens**) ; **D10** (`_addAlert` l.1261-1275 sans contrôle de config) ; **D11/D12/D13** (statuts PMU, voir BLOC 4bis). |
| **Décisions validées** | Garantie absolue sans perte/ni doublon : **impossible** — assumé. `SOUMIS` fiable seulement si propriétaire unique. `EN_COURS` **signalé**, jamais rejoué automatiquement. |
| **Preuves** | 5 issues d'envoi (`SOUMIS`, `BLOQUE_SOMMEIL`, `DESACTIVE_UTILISATEUR`, `OBSOLETE`, `ERREUR_TECHNIQUE`). `setCotesChuteCallback` = 2 occurrences totales ⇒ suppression des 2 notifications de cote **sûre**. |
| **Défauts restants** | Ceux ci-dessus, plus `verifierCotesChute` l.1956-2002 **0 appelant**. |
| **Expérimentations à faire** | Inventaire des **lecteurs résiduels** de `cote_mouvements_live_v1` après suppression. [NON MESURÉ] |
| **Décision à valider** | Correction de `take(200)` : garder les 200 **plus récents** ? (impact comportemental — à valider) |
| **Condition de démarrage** | BLOC 0 (canaux) + BLOC 1 (clé) terminés. |

### BLOC 4bis — Statuts PMU (indépendant, peut avancer seul)

| Rubrique | Contenu |
|---|---|
| **État actuel** | **11** cours non définitives sur 316 : `ARRIVEE_DEFINITIVE_COMPLETE` 298, `FIN_COURSE` 10, `COURSE_ANNULEE` 7, `ARRIVEE_PROVISOIRE_NON_VALIDEE` 1. Statuts de **réunion** (`TERMINEE` 40, `ANNULEE` 1, `PROGRAMMEE` 1) **jamais lus** (`PmuReunion.fromJson` l.75-89). |
| **Décisions validées** | Aucune. |
| **Preuves** | **E8** + tableau croisé des 4 signaux. |
| **Défauts restants** | D11 (statut absent → `PROGRAMME` l.208) ; `COURSE_ANNULEE` **non reconnu** par `switch` l.231-242 ⇒ **course annulée proposée comme à venir** (`mes_paris_screen.dart` l.297) ; D13 (`enCours` jamais alimenté) ; 5 sites consommateurs (l.114/116/118/126 + l.297). |
| **Expérimentations à faire** | **Observer une même course à deux instants** pour trancher `FIN_COURSE` = délai de publication **ou** sémantique distincte. Bloqué sans accès réseau vivant. [NON MESURÉ] |
| **Décision à valider** | **Métier** : accepter `FIN_COURSE` comme arrivée définitive ? Aujourd'hui refusé ⇒ **10 arrivées complètes écartées**. |
| **Condition de démarrage** | Aucune pour la partie `COURSE_ANNULEE` (bug franc). La partie `FIN_COURSE` attend une décision métier **et** une mesure. |

---

## BLOC 5 — A3 : propriétaire unique des écritures

| Rubrique | Contenu |
|---|---|
| **État actuel** | Principe **validé**. Implémentation **non commencée**. |
| **Décisions validées** | Propriétaire unique. A1/A2 rejetées. Intention, jamais valeur pré-calculée. Deux classes : écriture pure / calculer-et-écrire. Réservation remplaçant les 5 drains. |
| **Preuves** | E9 (aucun registre ne franchit une frontière de moteur) ; E2 (deux connexions ⇒ dernière écriture gagne, silencieusement). |
| **Défauts restants** | Unicité du `object` Kotlin **non prouvée** : `android:process` absent du manifeste source mais **manifeste fusionné non vérifiable sans build Android** ⇒ [NON MESURÉ]. |
| **Expérimentations à faire** | (a) Build Android → lire le manifeste fusionné ; (b) `FileChannel.tryLock` sur fichier dédié ⇒ l'échec prouve l'unicité ; (c) contention réelle sous 2 moteurs. |
| **Décision à valider** | Accepter `FileChannel.tryLock` comme **preuve d'unicité** (au lieu d'une garantie documentaire). |
| **Condition de démarrage** | BLOC 3 terminé. Le contrat MethodChannel doit être écrit et validé **avant** toute ligne de code. |

---

## BLOC 6 — Migration SQLite V5

| Rubrique | Contenu |
|---|---|
| **État actuel** | `kVersionSchema = 4` (`schema_sqlite.dart` l.32). **V5 inexistante dans `lib/`.** Aucune migration réelle exécutée. |
| **Décisions validées** | Schéma à **deux tables** : `pronostic_contenus` (PK `empreinte_contenu`) + `pronostic_confirmations` (une ligne par acquisition). Unicité = PK d'une table **séparée** ⇒ contournement structurellement impossible. Aucun arbitrage automatique des résultats contradictoires. |
| **Preuves** | **E3 : 59/59** sur 17 scénarios. Dont : interruption 137/300 → `partielle` → `integrity_check = ok` → reprise = 300 confirmations **sans doublon** → 3ᵉ appel **no-op**. 5 000 lignes : insertion 0,12 s, migration 0,19 s, 0 altération. Base V4 pure : 50 lignes, 50 confirmations, 10 résultats intacts. |
| **Défauts restants** | Le schéma V4 **perd A→B→A** (D14). Aucun `UPDATE` de `resultat_officiel` dans `lib/` ⇒ **une correction tardive n'est pas enregistrable aujourd'hui**. |
| **Expérimentations à faire** | Rejouer les 59 assertions **sous `sqflite`/Android** (elles l'ont été en Python). Mesurer `busy_timeout` Android. Trancher **WAL vs DELETE**. |
| **Décision à valider** | Migration **réelle** sur base existante : quand, avec quelle sauvegarde préalable, avec quel retour arrière. |
| **Condition de démarrage** | BLOC 5 terminé (A3 écrit seul ⇒ la migration ne peut pas courir avec d'autres écrivains). |

---

## BLOC 7 — Journal de reprise d'apprentissage

| Rubrique | Contenu |
|---|---|
| **État actuel** | Conception seulement. Aucune ligne écrite. |
| **Décisions validées** | Marqueur **contient le produit**, écrit **avant** promotion, la reprise **applique** — **ne rejoue jamais** le gradient. Marqueur = `courseKey` du corpus + `empreinte_corpus`. Divergence ⇒ `corpus_divergent` : aucune application, aucune perte silencieuse. |
| **Preuves** | **Aucune exécution.** Conception pure. Justifié par : non-idempotence mesurée (+130 % au 2ᵉ passage), 44 écritures en 4 groupes non atomiques (R1 à R6, §5.12). |
| **Défauts restants** | R1 (résultat consommé, apprentissage perdu — l'anti-double l.3541 empêche le rattrapage), R2, R6. |
| **Expérimentations à faire** | Simuler une interruption entre `_save()` n°1 (l.3643) et n°2 (l.4269), puis vérifier que la reprise applique sans rejouer. |
| **Décision à valider** | Politique en cas de `corpus_divergent` : **refuser** (aucune perte silencieuse) ou **signaler et poursuivre** ? Décision **métier** ⇒ vôtre. |
| **Condition de démarrage** | BLOC 6 terminé (le marqueur doit vivre dans un schéma stable). |

---

## BLOC 8 — Mesures nécessitant un environnement Android réel

Tout ce qui suit est **[NON MESURÉ]** et **ne peut pas** être tranché ici.

| # | À mesurer | Pourquoi c'est bloquant |
|---|---|---|
| 1 | Manifeste **fusionné** (`android:process`) | Détermine si `object` Kotlin est réellement unique (BLOC 5) |
| 2 | `FileChannel.tryLock` sous 2 moteurs | Preuve d'unicité A3 |
| 3 | `busy_timeout` réel sur Android | Décide WAL vs DELETE (BLOC 6) |
| 4 | Livraison effective des notifications | Valide D1 après correction |
| 5 | Comportement **Doze** / Sommeil | Valide §4.11 |
| 6 | `createNotificationChannels` sur appareil | Valide D5 (canaux immuables) |
| 7 | `LegacySharedPreferencesPlugin` réel | Confirme `.commit()` synchrones |
| 8 | `DatabaseWorkerPool.onlyEligibleWorkers` (l.103) | Valide la sérialisation par `databaseId` |

**Condition de démarrage** : accès à un appareil ou un émulateur Android. Aucun substitut possible.

---

## BLOC 9 — A-2 / A-3 — BLOQUÉ par HTTP 420

| Rubrique | Contenu |
|---|---|
| **État actuel** | Aucune mesure possible. |
| **Preuves** | `online.turfinfo/client/1`, `turfinfo/client/7`, `online.turfinfo/client/7` → **420**. `/programme/{date}` racine → **200** (634 541 octets). `/pronostics` → 400. `/cotes` → 400. |
| **Défauts restants** | Équivalence `client/1` ≡ `client/7` **non établie**. Acquisition authentique des pronostics **non démontrée**. |
| **Expérimentations à faire** | Attendre la levée de la restriction. **Aucun contournement.** |
| **Décision à valider** | Aucune : dépendance externe. |
| **Condition de démarrage** | Restriction levée, constatée par mesure. |

---

## Points ouverts SANS bloc assigné (à ne pas oublier)

| # | Point | Nature |
|---|---|---|
| 1 | `_mettreAJourCalibration` **idempotence** | Jamais mesurée. À instrumenter. |
| 2 | Lecteurs résiduels de `cote_mouvements_live_v1` après suppression des 2 notifications | [NON MESURÉ] |
| 3 | `verifierCotesChute` (l.1956-2002) : **0 appelant** | Code mort à trancher |
| 4 | D7 : `_doRefresh` l.759 `if (_loading) return` ⇒ **demande perdue sans trace** | File d'attente à concevoir |
| 5 | D16 : deux `generationCache` séparés (commentaire l.1493-1499) | Compteur global proposé |
| 6 | D14 : A→B→A perdu | Résolu par BLOC 6, pas avant |
| 7 | `utilisableAvantCourse` **absent** du contenu stocké (16 clés) | Réponse tardive peut écraser une référence pré-départ |
| 8 | `_evictionsNonArchivees` / `_moisARepersister` **mémoire seule** | Perdus au redémarrage |
| 9 | D8 : `take(200)` garde les plus anciens | Correction à valider |
| 10 | Purge 90 jours **jamais exécutée** | Interdite par la consigne de clôture |
| 11 | `_resetEnCours` bloqué à `true` après interruption | Non mesuré en exécution |

---

## Ce qu'il ne faut PAS refaire demain

Investigations **déjà conclues** — les refaire serait une perte de temps :

1. Convention des clés (`flutter.` + logique) — **mesurée, E1 4/4**.
2. `singleInstance` par défaut = `true` — **mesuré, E2** (une seule connexion).
3. `busy_timeout = 0` sous FFI — **mesuré, E2**.
4. `journal_mode = delete`, `synchronous = 2`, `foreign_keys = 1` sous FFI — **mesurés**.
5. Les 59 assertions de migration V5 — **mesurées, 59/59**.
6. Interruption/reprise de migration — **mesurée, idempotente**.
7. Nombre réel de cours PMU non définitives = **11** (pas 51) — **mesuré**.
8. Statuts de réunion **jamais lus** — **mesuré**.
9. Les **19 critères** nommés (l.3999) — **lus**.
10. Fenêtres 45 j / 90 j et `.take(50)` — **lues** (l.3969-3978).
11. **5** chemins de `datePronostic`, tous dérivés de la date de course — **mesurés**.
12. `setCotesChuteCallback` = **2 occurrences** ⇒ suppression sûre — **mesuré**.
13. **10** services à recharger, **5** manquants, **2** sans objet — **mesuré**.
14. Registres de mutualisation **par isolate** — **mesuré**.
15. `_poidsDeserialisesAvecAnomalies` : **0 occurrence** dans `_save()` — **mesuré**.
16. 4 `_save()` par résultat ⇒ **44 écritures**, 4 groupes non atomiques — **mesuré**.
17. `FIN_COURSE` porte un `ordreArrivee` complet sur **10/10** — **mesuré**.

---

## Première action concrète demain

**Dans cet ordre, sans sauter d'étape :**

1. **Votre décision** sur les 28 canaux (BLOC 0) — ou l'acceptation explicite de reporter BLOC 4.
2. **BLOC 2** : mesure de D18 (`recharger()` et poids) — courte, sans dépendance, et son résultat
   conditionne BLOC 3.
3. **BLOC 1** : correction D1 + correction des 2 tests qui encodent le défaut.

Ne pas commencer par A3 : A3 dépend de BLOC 2 et BLOC 3.
