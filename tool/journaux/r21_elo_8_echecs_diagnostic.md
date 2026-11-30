# Diagnostic des 8 échecs de la chaîne réelle ELO — mesuré, non supposé

Point de départ : 20/28. Point d'arrivée : 28/28.
Aucune assertion n'a été affaiblie pour faire passer un test.

## Aucune anomalie de production sur 7 des 8 échecs

| # | Test | Cause RÉELLE mesurée | Nature |
|---|---|---|---|
| 1 | C6-1 | `type 'List<String>' is not a subtype of type 'String?'` — `_save()` écrit `alert_history_v1` avec **`setStringList`**, mon test lisait avec `getString` | **Erreur de test** |
| 2 | C6-2 | idem C6-1 (`getString` sur une `List<String>`) | **Erreur de test** |
| 3 | C6-3 | idem C6-1 | **Erreur de test** |
| 4 | C6-4 | idem C6-1 | **Erreur de test** |
| 5 | C7-2 | `alert_sent_ids_v1` est aussi une `List<String>` | **Erreur de test** |
| 6 | C7-3 | assertion texte : la file est `setString` d'une liste JSON-encodée, guillemets ÉCHAPPÉS ⇒ `contains('"cat":"elo"')` ne pouvait pas correspondre | **Erreur de test** |
| 7 | C1-4 | résidu d'état : `EloService._charger()` ne fait PAS `_ratings.clear()` (mesuré l.2431-2600) | **Erreur de test (isolation)** |
| 8 | C2-2 | même isolation (`_sentAlertIds` non vidé entre tests) | **Erreur de test (isolation)** |

## Une anomalie de PRODUCTION, trouvée par le diagnostic

`AlertService.signalerProgressionElo()` rendait **`true`** même quand `_addAlert`
écartait l'alerte comme doublon. Mesuré (DIAG-2) : second appel ⇒ retour `true`
alors que `alert_history_v1` et `alert_sent_ids_v1` restaient **absents**.

**Contradiction avec ma propre documentation** de la méthode, qui annonçait
« Rend `false` si elle a été écartée (… doublon…) ».

**Correction** : `_addAlert` rend désormais `bool` et `signalerProgressionElo`
propage ce résultat. Logique d'émission inchangée (mêmes deux gardes, même
insertion, même plafond, même `_save()`, même `_sendNativeNotification()`).

Conséquence mesurable : `RepercussionSurveillanceElo.notificationsEmises`
n'est plus gonflé par des refus silencieux.

## Points vérifiés à la demande

- **Format `R1C1_01012025_$i`** : réellement accepté. Preuve : `persistance:
  persistee` et `✅ 3 ELO mis à jour` dans les journaux. Le format invalide
  `R1C1_1000` produisait `identiteNonExploitable` et **aucune mutation**.
  `IdentiteCourseElo` exige `R^C^{num}_{JJMMAAAA}` (elo_service.dart l.182-188),
  ce qui est bien `R1C1_JJMMAAAA`.
- **Prémisse C1-4** : mesurée fausse dans mon test. Après 2 arrivées,
  `rating=1580.58`, `nb=2`, `var=80.58` ⇒ **non éligible** (`nbCourses 2 < 5`).
  Les 3 chevaux du peloton sont non éligibles. L'assertion était donc juste ;
  c'était l'isolation qui injectait l'entrée parasite.
- **Restauration** : `_importerDepuisBackup` (l.4341) et
  `chargerDepuisMapIsolate` (l.4577) font bien `_ratings.clear()`.
  **Aucun défaut de production** sur la restauration.
- **`_charger()` sans `_ratings.clear()`** : sans conséquence en production
  (instance neuve au démarrage de l'application), conséquence uniquement en
  test. **Non modifié** — ce serait un changement de production non validé.
