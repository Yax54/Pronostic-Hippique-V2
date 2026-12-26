# BLOC 3 — LOT 2 : ÉTAT D'AVANCEMENT MESURÉ (NON CLÔTURÉ)

**Date :** 26 décembre 2026
**Référence Git de départ et d'arrivée :** `3a3b9b6909496702303e32720d0cda24de5646ec`
(TREE `347ed68b0105c5c8ccbb870b9ebf2199a73c6119`) — branche `main`.
**Nature :** relevé de mesure. **Aucune correction de production n'a été appliquée.**
**Statut du LOT 2 : OUVERT — NON CLÔTURÉ.**

Étiquettes : `[MESURÉ]` lu dans le code courant · `[DÉRIVÉ]` · `[DÉCLARÉ]` · `[DÉMONTRÉ]` · `[NON MESURABLE]`.

---

## §1 — CONSTAT PRINCIPAL

`[MESURÉ]` L'arbre de travail est **propre** (`git status --porcelain` vide) et `HEAD` est resté
`3a3b9b6`. **Aucun fichier `lib/`, `test/` ou `android/` n'a été modifié.** Le LOT 2 a couvert la
**phase de mesure** des 17 obligations, non la phase de correction.

`[DÉMONTRÉ]` Aucune preuve de validation n'a été produite pour le LOT 2 : ni `flutter analyze`,
ni test ciblé, ni suite globale n'ont été exécutés dans cette intervention.

---

## §2 — LES 17 OBLIGATIONS DU LOT 2 : ÉTAT MESURÉ

| ID | Statut initial (LOT 1) | Mesure du code courant (26/12/2026) | Correction appliquée |
|---|---|---|---|
| **A05** | AR | `[MESURÉ]` 3 sites `lib/` confirmés : `profile_profil_tab.dart` l.1806/1808 (`'R${tc.numReunion}C${tc.numCourse}'` + comparaison `pk == courseKey`), `mes_paris_screen.dart` l.1483/1865 (`courseKeyStr.startsWith(pk)`), `alert_service.dart` l.3926/3968 (`getPronostic(courseKey)` non datée) | **NON** |
| **A29** | AR | `[MESURÉ]` `pmu_provider.dart` : `getPredictionForCourse` l.2530, `getAllPredictionsForCourse` l.2542, `getPendingPredictionForCourse` l.2550 — **aucune date**. `[DÉMONTRÉ]` `ResultatOfficielCourse` (`resolution_gain_ticket_pmu.dart:120-156`) et `RapportPmu` (`gain_calculator.dart:690`) ne portent **aucun** champ date/identité ⇒ la garde ne peut vivre que dans le provider (`paris_detail_screen.dart` interdit) | **NON** |
| **A21** | AR | `[MESURÉ]` cause racine **déjà corrigée** au niveau service (`8e99b9f`, `IssueChargement` + `estReussite`, `data_refresh_service.dart` l.893-923 / 999-1000). Résidu **UI** confirmé : `programme_screen.dart` l.371-375 affiche « Utilisation des données de démonstration » ; `races_screen.dart` l.163 synchronise seulement si `lastError == null` | **NON** |
| **A22** | **TV** | `[DÉCLARÉ]` corrigé `643af65` — **ne pas retoucher** | sans objet |
| **A23** | PR | `[DÉCLARÉ]` raccordé `1ec25ac` ; validation **corpus PMU réel non faite** (P5 reportée) | **NON** |
| **A24** | PR | `[DÉCLARÉ]` raccordé + prouvé en test ; **preuve corpus réel non faite** | **NON** |
| **A30** | AR | `[MESURÉ]` `pmu_provider.dart` l.333 `loadProgramme()` → l.340 `PmuApiService.fetchProgramme(dateStr: _dateStr)` ; **1 seul consommateur** : `mes_paris_screen.dart` l.314 (`provider.reunions.firstWhere`, repli) | **NON** |
| **A35** | AR | `[MESURÉ]` `main.dart` l.1331 `k.contains(courseKey) \|\| courseKey.contains(k.split('_').first)` — sous-chaîne, **sans date** ; canal `com.racepredictor.predict/deep_link`, méthode `openCourse` | **NON** |
| **A37** | AR | `[MESURÉ]` `pmu_provider.dart` l.117 `final Map<String, EquidiaPronostics> _equidiaCache = {};` — **0** `clear()`, **0** `remove`, **0** `dispose()` | **NON** |
| **A39** | AR | `[MESURÉ]` 5 sentinelles exactement localisées : `ia_memory_service.dart:1264` (`dateVerif ?? DateTime(2026,5,21)`, diagnostic debug) ; `quasi_gros_paris_service.dart:468/521/573` (**date de départ de 3 migrations one-shot** `migrerGrosParisDesordreSiBesoin` / `migrerGrosParisStatsSiBesoin` / `migrerStatsParTypesSiBesoin`, chacune protégée par drapeau) ; `main.dart:319` (appel de diagnostic à `kDebugMode`, `Future.delayed(3s)`) | **NON** |
| **A45** | AR | `[DÉCLARÉ]` conversion non centralisée (dépend de A05/A29) | **NON** |
| **A46** | AR | `[MESURÉ]` `widget_service.dart:397` `return DateTime.fromMillisecondsSinceEpoch(ms);` — **sans `.toLocal()`** | **NON** |
| **A47** | AR | `[MESURÉ]` `zt_models.dart` `heureSurDateProgramme` : `return DateTime(2000, 1, 1, h, m);` si `dateStr.length != 8`, et `catch (_) => DateTime(2000, 1, 1)` — sentinelle année 2000 | **NON** |
| **H-02** | PR | `[MESURÉ]` `cote_tracker_service.dart` l.759-765 (TG86-d) : `HippiqueWorker.kt` **ne lit pas** `cote_mouvements_live_v1` ; écriture l.809 conservée (périmètre sauvegarde, `backup_service.dart:549`), préservée par `NettoyageCotesObsoletes.kt:19` et `MainActivity.kt:64` | confirmation seule |
| **H-04** | AR | `[MESURÉ]` `data_refresh_service.dart` **l.854** `if (_loading) return;` (ligne déplacée depuis l.764 de l'audit) — **aucune file d'attente** ; une demande concurrente est perdue sans trace | **NON** |
| **BT-4bis** | PR | `[MESURÉ]` `PmuReunion.fromJson` (`pmu_models.dart` l.75-89) ne lit que `numOfficiel`, `hippodrome.libelleCourt`/`code`/`libelleLong`, `courses` — **aucun statut de réunion** | **NON** |
| **BT-9** | **NA** | `[DÉCLARÉ]` restriction serveur HTTP 420 ; contournement **interdit par D9** — statut **maintenu NON APPLICABLE** | sans objet |

**Décompte mesuré :** TV **1** (A22) · NA **1** (BT-9) · PR **4** (A23, A24, H-02, BT-4bis) ·
AR **11** (A05, A21, A29, A30, A35, A37, A39, A45, A46, A47, H-04) — conforme au LOT 1, **aucune
requalification de statut**.

---

## §3 — TRAVAIL RESTANT (inchangé, prêt à être exécuté)

1. **A05 / A29** (P0) — dater les 7 sites F1 en réutilisant les helpers existants
   (`dateDepuisCourseKey`, `dateCourseDepuisDateStr`, `cleCourseDuPari`) **sans réécrire les clés
   persistées** ; garde d'identité dans `PmuProvider.getAllPredictionsForCourse` /
   `getPredictionForCourse` / `getPendingPredictionForCourse` (paramètre optionnel, compatibilité
   des appelants historiques préservée).
2. **A21** (P0) — UI : retirer la phrase « Utilisation des données de démonstration »
   (`programme_screen.dart:374`), distinguer `IssueChargement` non-réussie de l'absence réelle
   dans `programme_screen.dart`, `races_screen.dart` (l.163 et `_charger`), `home_screen.dart`.
3. **A30** — décider du sort du 2ᵉ programme (`pmu_provider.dart:333`) après re-mesure (1 seul
   consommateur, en repli).
4. **A45/A46/A47** — `.toLocal()` (`widget_service.dart:397`), centralisation de la conversion,
   suppression de la contradiction sentinelle 2000 / purge 90 jours.
5. **A39** — retirer les 5 sentinelles, **en distinguant les 3 dates de départ de migration
   (fonctionnelles) des 2 sentinelles de diagnostic**.
6. **A37** — purge + `dispose()` de `_equidiaCache`.
7. **H-04** — file d'attente de rafraîchissement (D7).
8. **BT-4bis** — lire les statuts réels de réunion PMU.
9. **A35** — deep-link daté (`main.dart` l.1331 + côté Kotlin).
10. **A23/A24** — vérification sur corpus réel sans modifier les critères IA.
11. **Témoins comportementaux avant/après**, tests ciblés, non-régression, **suite globale**
    (0 échec, 0 erreur, 0 timeout, 0 warning), archivage des preuves et empreintes SHA-256,
    mise à jour ajout-seul du document BLOC 3 et de la feuille de route, commits locaux.

---

## §4 — PROTECTIONS VÉRIFIÉES PENDANT LA MESURE

`[MESURÉ]` Aucune modification n'ayant été introduite : les acquis BLOCS 1–2, les mécanismes IA
protégés, les règles PMU, les historiques, les preuves, les formules, poids, seuils, gradient
descent, TOP3 learning et mécanismes ELO sont **intacts** (`git status` vide).
`paris_detail_screen.dart` n'a pas été touché. Aucun APK compilé, aucun push, aucune suppression.

**Fin du relevé LOT 2 (non clôturé).**
