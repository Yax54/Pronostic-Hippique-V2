# Validation globale — 25/12/2026 (passe A05 / A14 / A17)

SHA figé : `076759e11b173c5a72d34b899168eb4c022b2852` (branche `main`)
Commande : `flutter test --machine --concurrency=2` (tâche détachée), `EXIT=0`

## 1. Inventaire (`verifier_lot.py inventaire`)

```
fichiers attendus 628 retrouvés 628 hors périmètre []
tests ignorés visibles 3 échecs 0 fin positive True lignes hors JSON 819
```

## 2. Compteurs — comparaison avec la validation précédente

| Validation | Fichiers | Réussites (visibles + cachés) | Échecs | Skips | Total |
|---|---|---|---|---|---|
| `451f7b6` / `d754740` (réf.) | 626 | 8 079 + 845 = **8 924** | **0** | **3** | 8 927 |
| `e3e0d9f` (passe A05/A14/A17) | 628 | 8 117 + 849 = **8 966** | **0** | **3** | 8 969 |
| `076759e` (final, + A02 import) | 628 | 8 117 + 849 = **8 966** | **0** | **3** | 8 969 |

`[MESURÉ]` **Écart des réussites : +42**, intégralement réconcilié par fichier :

| Δ | Fichier de test | Cause |
|---|---|---|
| +14 | `test/mandat2312_a05_decodage_ok_sans_fabrication_test.dart` | T1–T23 + T24 ajouté |
| +7 | `test/mandat2312_a05_occurrences_equivalentes_test.dart` | nouvelle suite (7 témoins) |
| +5 | `test/mandat2512_a17_admissibilite_historique_test.dart` | H8..H12 |
| +3 | `test/services/recalibration_dynamique_test.dart` | A05-occ-1/2/3 |
| **+29** | | |
| +9 | cas de `widget_tester.dart` (sous-tests des 9 `testWidgets` A14) | nouvelle suite A14 |
| +1 | cas caché `a05_occurrences_equivalentes` | nouvelle suite |
| +3 | cas cachés `nourl` | suites ajoutées |
| **+13** | | |
| **+42** | **total** | |

## 3. Analyse statique (`flutter analyze`, projet entier)

| | Réf. `20261225` | Final `076759e` |
|---|---|---|
| `error` | 0 | **0** |
| `warning` | 2 | **0** |
| `info` | 87 | 87 |
| **Total** | 89 | **87** |

`[MESURÉ]` Les deux warnings de la référence ont disparu :
- `unused_element _relance` (A05) — résorbé par T24
- `unused_import shared_preferences` (`mandat2312_a02_refus_preservation_test.dart:42`) —
  résorbé par le commit `076759e` (import jamais référencé, retrait sans effet sémantique)

Les 87 items résiduels sont **tous** des `info` `avoid_print` du dossier `tool/`
(hors périmètre, préexistants, inchangés).

## 4. Skips — justification

`[MESURÉ]` 3 skips, **les mêmes noms qu'avant** :

1. `A26-COEX-2 — … [PREUVE HISTORIQUE — AVANT CORRECTION]` — témoin de mémoire
   conservé pour documenter l'écart d'origine, jamais exécuté par construction.
2. `TG85-n59/60 — historique de cotes : un refus ne fait plus retomber la RAM sur
   le disque périmé` — skip conditionné à un environnement de plateforme.
3. `TG85-n63/64 — surveillance ELO : un refus laisse l'état demandé lisible` — idem.

Aucun skip nouveau. Aucun skip supprimé.
