# BLOC 3 / LOT 6 — A38 : CORRECTION DE CONTRAT DE LA GARDE P3a

**Date** : 2026-12-31
**Base** : `5ccc28ce0f8b82516bb17574caf07a69ef81d0ec` (branche `main`)
**Objet** : documenter le changement de contrat de l'assertion structurelle **P3a**
(`test/services/e4_b4_initialisation_idempotente_test.dart`), sans affaiblissement
des protections historiques.
**Portée** : documentation seule — aucune règle métier, aucun poids, aucun seuil,
aucune formule, aucun apprentissage, aucune règle financière n'est touché.

---

## 1. L'ancienne assertion, citée en clair

L'assertion historique exigeait, **mot pour mot**, la présence dans
`lib/main.dart` de :

```dart
if (_effetsDemarrageEnCours) return;
```

Son motif était : « une entrée concurrente doit sortir immédiatement ».

Cette assertion **confondait deux intentions distinctes** :

| Intention | Ce que dit le contrat | Verdict |
|---|---|---|
| **ne pas rejouer** la séquence déjà en cours | une seconde entrée ne doit pas relancer les migrations | conservé, inchangé |
| **ne pas attendre** la séquence en cours | une seconde entrée rend la main tout de suite | **défaut** |

## 2. Le défaut que l'ancienne assertion protégeait

Un `return` immédiat **rend la main à l'entrée concurrente AVANT la fin réelle
de la séquence**. Trois conséquences mesurables :

1. l'appelant qui revient (chemin de récupération, diagnostic différé, lecture
   tardive du dépôt) peut **lire un dépôt en cours d'écriture** et conclure à
   tort à une disponibilité réelle ;
2. l'application normale peut être **présentée trop tôt**, avant que les
   migrations aient abouti ;
3. le `retour` donne l'illusion d'un « déjà fait » alors que rien n'est achevé.

Le défaut est donc **dans l'assertion**, pas dans la garde :
elle exigeait un comportement que la consigne du LOT 6 interdit explicitement
(« une demande concurrente partage l'attente réelle et ne relance pas »).

## 3. Le nouveau contrat

```dart
if (_effetsDemarrageEffectues) return;   // anti-rejeu APRES SUCCES (inchangé)
if (_effetsDemarrageEnCours) {           // entrée concurrente DÉTECTÉE
  final Completer<void>? attenteEnCours = _attenteEffetsDemarrage;
  if (attenteEnCours != null) await attenteEnCours.future;   // PARTAGE l'attente
  return;                                                     // ne relance JAMAIS
}
```

Propriétés, toutes vérifiées par des témoins comportementaux :

- **(a)** une entrée concurrente **ne relance jamais** la séquence ;
- **(b)** elle **partage l'attente réelle** (`_attenteEffetsDemarrage`,
  un `Completer` complété dans le `finally`) et ne rend la main qu'à la fin
  réelle — succès, refus ou échec ;
- **(c)** `_effetsDemarrageEffectues` reste armé **après achèvement réel**, et
  après lui seul ;
- **(d)** l'attente partagée est libérée dans le `finally`, sinon une entrée
  concurrente resterait gelée pour toujours.

## 4. Remplacement dans le test (P3a) — ce qui est vérifié désormais

L'ancienne ligne est **conservée en clair dans le fichier de test** (traçabilité),
et remplacée par **quatre** assertions, chacune plus exigeante que l'ancienne :

```dart
expect(source, contains('if (_effetsDemarrageEnCours) {'));
expect(source, contains('_attenteEffetsDemarrage'));
expect(source, contains('await attenteEnCours.future;'));
expect(source, contains('if (!attente.isCompleted) attente.complete();'));
```

**Aucune n'est plus faible que l'ancienne** : la première exige la *détection*
(pas le contournement), les trois suivantes exigent l'*existence* de l'attente
partagée, son *usage* effectif, et sa *libération garantie*.

Les gardes voisines **P3a2** (le succès armé après la séquence, libération dans
un `finally`, séquence entière dans le `try`) et **P3a3** (les effets de
démarrage ne sont pas dans `_initialiserConsommateurs()`) sont **inchangées**.

## 5. Preuves comportementales

### 5.1 Groupe A38 — six familles de témoins (`test/bloc3_lot6_a38_migrations_demarrage_test.dart`)

**20 tests, EXIT=0** (`+20: All tests passed!`). Ils mesurent les quatre
migrations prises isolément :

| Famille | Ce qu'elle mesure |
|---|---|
| F1 | base non vide : la migration 1 écrit le gagnant, pas le perdant ; la migration 4 n'écrit que des gagnants v1 (`utilisableApprentissage=false`) ; le recalcul expose les écritures confirmées |
| F2 | suspension séparée de chacune des 4 migrations ; F2b/F2c : refus de drapeau ⇒ `refusee`, drapeau non consommé, reprise OK |
| F3 | distinguabilité : refus du dépôt, refus du magasin QGP, refus de chaque marqueur, fournisseur d'arrivées indisponible (getter qui lève) vs **vraie** absence (`vide` + drapeau), erreur de lecture |
| F4 | état déjà migré (`dejaTerminee`, aucune écriture) ; arrêt entre écriture et marqueur ; deux migrations simultanées ; recalculs concurrents |
| F5 | reset pendant écriture : aucune perte |
| F6 | preuve opposée : 4 drapeaux posés ⇒ aucune écriture, `dejaTerminee` ; le drapeau historique n'est jamais effacé |

### 5.2 Chemin réel `main()` — cinq fichiers, isolats séparés

| Fichier | Scénario | Contenu |
|---|---|---|
| `test/bloc3_lot6_a38_depart_reel_test.dart` | **R.1/R.2** | le vrai `main()` pose les QUATRE drapeaux (chacun ÉCRIT, pas seulement relu) et écrit réellement les données migrées sur le disque |
| `test/bloc3_lot6_a38_depart_reel_r3_test.dart` | **R.3** | tant qu'une migration est suspendue sur son écriture : `runApp()` n'a pas eu lieu, les trois autres drapeaux ne sont pas posés (séquentialité) ; après libération, les quatre drapeaux sont posés |
| `test/bloc3_lot6_a38_depart_reel_r45_test.dart` | **R.4/R.5** | un refus du magasin sur un drapeau ne le consomme pas et ne bloque pas les trois autres ; la reprise aboutit, idempotente (un seul gagnant, aucun doublon) |
| `test/bloc3_lot6_a38_depart_reel_r5b_test.dart` | **R.5b** | une seconde entrée concurrente **partage l'attente** et ne relance PAS les migrations (chaque drapeau écrit exactement une fois) ; le recalcul historique n'est pas appliqué deux fois |
| `test/bloc3_lot6_a38_depart_reel_r6_test.dart` | **R.6** | sur un état DÉJÀ migré : aucune des quatre clés de validation n'est réécrite ni même tentée ; le traitement n'est pas rejoué (aucun gagnant recalculé) ; les autres écritures légitimes du démarrage restent visibles |

**Total : 5 tests, EXIT=0.** Les fichiers réunis : **25 tests, EXIT=0.**

### 5.3 Gardes structurelles

`test/services/e4_b4_initialisation_idempotente_test.dart`,
`test/data/connaissances/e4_b4_amorcage_test.dart`,
`test/services/g58_rattrapage_demarrage_test.dart`,
`test/services/g54_declenchement_bout_en_bout_test.dart` :
**`+66: All tests passed!`**.

### 5.4 Analyse statique

`flutter analyze` : **87 issues, 0 erreur, 0 warning** — baseline inchangée.

---

## 6. Le diagnostic du harnais : deux causes mesurées, pas supposées

### 6.1 Cause n°1 — un drapeau de MODULE, partagé par tous les tests d'un fichier

**Ce qui a été MESURÉ** : `_effetsDemarrageEffectues` est une variable de
**niveau module** dans `lib/main.dart`. Elle est armée après le succès du
premier scénario (R.1/R.2) et **n'est jamais remise à zéro**. Comme tous les
`testWidgets` d'un même fichier partagent **un seul isolat**, le `app.main()`
du scénario suivant sortait immédiatement de `_effetsDeDemarrage()` :

```dart
if (_effetsDemarrageEffectues) return;
```

**Preuve** : le journal de R.3 ne contenait **aucun** `[GROS_PARIS_MIGRATION] START`,
contrairement à celui de R.1/R.2. Les migrations ne s'exécutaient donc pas du tout.

**Hypothèse initiale, INFIRMÉE par la mesure** : un cache statique de
`SharedPreferences`. Le source du greffon `shared_preferences-2.5.3`
(`shared_preferences_legacy.dart`) a été lu : `resetStatic()` existe et
remet bien `_completer` à `null`. Le cache n'était pas la cause.

**Résolution retenue (arbitrage)** : l'isolation des scénarios INDÉPENDANTS en
fichiers distincts — donc en **isolats neufs** (= module neuf = drapeaux neufs),
**sans aucun crochet de réinitialisation ajouté dans `lib/main.dart`** et sans
neutraliser aucun drapeau de production.

⚠️ Les **étapes d'un même comportement** (reprise R.4/R.5, concurrence R.5b)
restent, elles, dans le **même fichier et le même isolat** — c'est une exigence
explicite de l'arbitrage.

### 6.2 Cause n°2 — une `Completer` créée hors de la zone `runAsync`

**Ce qui a été MESURÉ** par deux sondes exécutées puis supprimées :

| Sonde | Résultat |
|---|---|
| `Completer` créée **hors** de `tester.runAsync()`, libérée **dans** la zone | l'`await` enregistré dans la zone **n'est PAS réveillé** |
| `Completer` créée **dans** la zone, libérée dans la zone | l'`await` **est réveillé** |

**Conséquence** : une porte créée avant `tester.runAsync()` produit une
libération **sans effet** — les migrations restent suspendues et l'attente
expire. **Résolution** : toute porte est **ouverte DANS la zone `runAsync`**,
avant le lancement de `main()`.

### 6.3 Cause n°3 — la condition d'attente d'un SECOND démarrage

`arbreContient<PronosticHippiqueApp>()` reste **vrai** après un premier
`main()` (l'arbre n'est pas démonté entre deux appels dans un même isolat).
Utilisée telle quelle pour un second démarrage, elle rend la main
**immédiatement**, avant toute migration. **Résolution** :
`demarrerMainReelA38()` accepte une `condition` explicite ; un second
démarrage fournit un fait que le démarrage précédent n'avait pas produit
(ex. la pose effective du drapeau refusé).

### 6.4 Cause n°4 — une assertion trop large en R.6

La première version comparait `ecrituresAcceptees` (compteur **global**) à 0.
**Mesuré faux** : le démarrage écrit légitimement d'AUTRES clés (cache de
rafraîchissement, narrative, marqueurs de services, sauvegarde de l'état QGP
par le service lui-même). Compteur global mesuré à **6** écritures au premier
essai. **Résolution** : la mesure est désormais **individuelle** — par clé de
drapeau (aucune écriture, aucune tentative) et par contenu des clés de données
(`{"grosParisGagnants":[]}` : **aucun gagnant recalculé**), les autres
écritures restant **visibles** dans le journal du magasin.

---

## 7. Ce qui n'a PAS été fait

- **Aucun** crochet de réinitialisation ajouté dans `lib/main.dart`.
- **Aucune** neutralisation de `_effetsDemarrageEffectues`,
  `_effetsDemarrageEnCours`, `_attenteEffetsDemarrage`.
- **Aucune** modification des gardes P3a / P3a2 / P3a3 (P3a : remplacement
  documenté ci-dessus ; P3a2 et P3a3 : inchangées).
- **Aucune** suppression de témoin, **aucun** `skip` ajouté, **aucun**
  affaiblissement d'assertion métier.
- **Aucun** délai fixe utilisé comme preuve : toutes les attentes sont
  **conditionnelles et bornées**, la borne n'étant qu'un garde-fou anti-blocage.
- **Aucun** changement de formule, de poids, de seuil, d'apprentissage, de
  règle financière, ni du moteur IA.

---

## 8. Fichiers concernés

| Fichier | Statut |
|---|---|
| `lib/main.dart` | modifié (raccordement A38 — inchangé depuis le tour précédent) |
| `lib/models/resultat_migration_demarrage.dart` | créé |
| `lib/services/quasi_gros_paris_service.dart` | modifié |
| `lib/services/pronostic_resultats_repository.dart` | modifié |
| `lib/services/ia_memory_service.dart` | modifié |
| `lib/models/pronostic_resultat_utilisateur.dart` | modifié |
| `test/services/e4_b4_initialisation_idempotente_test.dart` | modifié (P3a : correction de contrat) |
| `test/bloc3_lot6_a38_migrations_demarrage_test.dart` | créé (20 tests, F1–F6) |
| `test/bloc3_lot6_a38_depart_reel_test.dart` | créé (R.1/R.2) |
| `test/bloc3_lot6_a38_depart_reel_r3_test.dart` | créé (R.3) |
| `test/bloc3_lot6_a38_depart_reel_r45_test.dart` | créé (R.4/R.5) |
| `test/bloc3_lot6_a38_depart_reel_r5b_test.dart` | créé (R.5b) |
| `test/bloc3_lot6_a38_depart_reel_r6_test.dart` | créé (R.6) |
| `test/support/harnais_demarrage_reel_a38.dart` | créé (helpers mutualisés) |
| `docs/BLOC3_LOT6_A38_CORRECTION_DE_CONTRAT_20261231.md` | ce document |
