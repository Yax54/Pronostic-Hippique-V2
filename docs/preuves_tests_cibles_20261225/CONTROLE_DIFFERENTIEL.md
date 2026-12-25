# Contrôle différentiel — passe A05 / A14 / A17 (3ᵉ passe)

Base de comparaison : `d754740` (état publié de clôture des 17 constats)
Tête contrôlée : `dbfce28` (branche `main`)

## 1. Fichiers touchés (11)

| Statut | Fichier | Nature |
|---|---|---|
| M | `lib/services/ia_memory_service.dart` | A05 — comparaison numérique exacte de `ok` / `v` |
| M | `lib/services/persistance_t0.dart` | A05 — occurrence équivalente `rang != rangInitial` |
| M | `lib/services/recherche/recalibration_dynamique.dart` | A05 — occurrence équivalente `v != kVersionSchemaCalibration` |
| M | `lib/services/arrivee_officielle_service.dart` | A05 — occurrence équivalente version non finie / future |
| M | `lib/screens/fiche_cheval_screen.dart` | A14 — affichage de la note EFFECTIVE + trace de provenance |
| M | `lib/services/zone_turf_service.dart` | A17 — `heureFiable`, `estAdmissibleAvant`, 6 sites filtrants, `_sourcePublieUneHeureDeCourse` |
| M | `test/mandat2312_a05_decodage_ok_sans_fabrication_test.dart` | 24 tests (T24 ajouté : résorbe `unused_element`) |
| A | `test/mandat2312_a05_occurrences_equivalentes_test.dart` | 7 tests A05-occ |
| M | `test/services/recalibration_dynamique_test.dart` | 43 tests (dont A05-occ-1/2/3) |
| A | `test/mandat2512_a14_fiche_affichage_note_effective_test.dart` | 9 tests A14 |
| M | `test/mandat2512_a17_admissibilite_historique_test.dart` | H7 réécrit + H8..H12 ajoutés |

Total : **6 fichiers de production, 5 fichiers de test — 0 suppression de fichier.**

## 2. Périmètres interdits — non touchés

- `pubspec.yaml`, `pubspec.lock`, `android/`, `ios/`, `web/`, `analysis_options.yaml` : **aucune modification**
- `lib/screens/paris_detail_screen.dart` : intact
- `lib/services/ia_pronostic_engine.dart` : intact (lecture seule)
- `analyseJourneeComplete()`, `MouvementCote.scoreIA`, poids IA, composite des 19 critères,
  sept seuils D4, TOP3/ELO/gains, `kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge` :
  **aucune ligne ajoutée ou retirée** (vérifié par filtrage du diff sur ces symboles)
- Aucun nouveau sous-chantier, aucune nouvelle architecture de stockage, aucun BLOC 3

## 3. Tests — intégrité

- Tests supprimés : **0**
- Tests `skip:` ajoutés : **0**
- Assertions retirées : **1**, remplacée par une assertion plus stricte dans le même test :
  `expect(occurrences, greaterThanOrEqualTo(5),` → `expect(occurrences, greaterThanOrEqualTo(6),`
  (le nombre exigé augmente : 5 → 6 sites filtrants)
- Assertions ajoutées : **79**

## 4. Justification de chaque modification de production

1. `ia_memory_service.dart` — A05 : `(ok != 0 && ok != 1)` comparait la valeur APRÈS
   conversion implicite ; une valeur 1.9 était acceptée comme `1`. Comparaison exacte
   désormais : `ok is! num || !ok.isFinite || (ok != 0 && ok != 1)`. Même règle sur `v`.
2. `persistance_t0.dart` L768 — A05 : `rang.toInt() != rangInitial` acceptait 3.7 comme 3.
   Comparaison exacte `rang != attendu.rangInitial`.
3. `recalibration_dynamique.dart` — A05 : `versionSchema` en `num` comparé exactement.
4. `arrivee_officielle_service.dart` L1253 — A05 : une version non finie (`NaN`, `Infinity`)
   n'est plus classée « intégrable ».
5. `fiche_cheval_screen.dart` — A14 : la fiche affiche `scoreMouvementCoteUtilise` (la note
   EFFECTIVEMENT employée par le moteur) et non plus `scoreMouvementCote` (la mesure brute),
   avec une trace de provenance quand la mesure est neutralisée.
6. `zone_turf_service.dart` — A17 : une performance datée d'une date CIVILE nue (le PMU ne
   publie jamais d'heure : 1 938 / 1 938 dates à 00:00:00) ne peut plus être comptée comme
   antérieure sur le seul argument de minuit < heure de départ. La fiabilité de l'heure est
   lue dans le CONTRAT (`_sourcePublieUneHeureDeCourse`), jamais déduite de la valeur reçue.

## 5. Preuves archivées (dossier courant)

- `cibles_machine.jsonl` — 9 suites ciblées, 117 réussites, 0 échec, 0 skip, EXIT 0
- `nr_a05.log`, `nr_a14.log`, `nr_a17.log` — journaux de non-régression
- `EMPREINTES.sha256` — empreintes de tous les artefacts
