# Validation globale — 25/12/2026 (passe finale A14 3ᵉ / A17 4ᵉ)

SHA figé   : `80f4cbcf18dca54569a39ab625b3aa838eb8aaf8` (branche `main`)
TREE figé  : `0313cbabec2bcd384493db123450a75977a2eaa6`
Commande   : `flutter test --machine --concurrency=2` (tâche détachée), `EXIT=0`

## 1. Inventaire (`verifier_lot.py inventaire`)

```
fichiers attendus 628 retrouvés 628 hors périmètre []
tests ignorés visibles 3 échecs 0 fin positive True lignes hors JSON 819
```

## 2. Compteurs — comparaison avec la validation précédente

| Validation | Fichiers | Réussites (visibles + cachés) | Échecs | Skips | Total |
|---|---|---|---|---|---|
| `451f7b6` / `d754740` (réf.) | 626 | 8 079 + 845 = **8 924** | **0** | **3** | 8 927 |
| `076759e` (précédente, A05/A14/A17) | 628 | 8 117 + 849 = **8 966** | **0** | **3** | 8 969 |
| **`80f4cbc`** (cette passe) | 628 | 8 126 + 849 = **8 975** | **0** | **3** | 8 978 |

`[MESURÉ]` **Écart des réussites : +9**, intégralement réconcilié par fichier
(différentiel `suite_complete.jsonl` précédent vs courant, fichier par fichier) :

| Δ | Fichier de test | Cause |
|---|---|---|
| **+1** | `test/mandat2512_a14_fiche_affichage_note_effective_test.dart` | **W9** ajouté : matrice exhaustive 15 combinaisons (brut ∈ {90, 10, 50} × provenance ∈ {observee, neutreCalculee, substitutNeutre, absente, temporellementInadmissible, null}) |
| **+8** | `test/mandat2512_a17_admissibilite_historique_test.dart` | **H13 → H20** ajoutés (témoins comportementaux obligatoires §2) |
| **+9** | **total** | |

Aucun autre fichier de test n'a bougé : `[MESURÉ]` le différentiel ne produit
que ces deux lignes (aucune régression, aucun test perdu).

## 3. Analyse statique (`flutter analyze`, projet entier)

| | Précédente `076759e` | **Cette passe `80f4cbc`** |
|---|---|---|
| `error` | 0 | **0** |
| `warning` | 0 | **0** |
| `info` | 87 | **87** |
| **Total** | 87 | **87** |

`[MESURÉ]` Les 87 items résiduels sont **tous** des `info` `avoid_print` du
dossier `tool/` (hors périmètre, préexistants, inchangés) — mêmes fichiers,
mêmes lignes qu'avant. Sortie complète : `analyze_globale_complet.txt`.

## 4. Skips — justification (inchangés)

`[MESURÉ]` 3 skips, **les mêmes noms qu'avant** :

1. `A26-COEX-2 — … [PREUVE HISTORIQUE — AVANT CORRECTION]` — témoin de mémoire
   conservé pour documenter l'écart d'origine, jamais exécuté par construction.
2. `TG85-n59/60 — historique de cotes : un refus ne fait plus retomber la RAM sur
   le disque périmé` — skip conditionné à un environnement de plateforme.
3. `TG85-n63/64 — surveillance ELO : un refus laisse l'état demandé lisible` — idem.

Aucun skip nouveau. Aucun skip supprimé.

## 5. Contrôle différentiel du code (vs `4b01e73`)

`[MESURÉ]` 5 fichiers modifiés, aucun fichier supprimé, aucun fichier ajouté
hors documentation :

```
lib/models/zt_models.dart                                     (+29)
lib/screens/fiche_cheval_screen.dart                          (+15/-…)
lib/services/zone_turf_service.dart                           (189 ±)
test/mandat2512_a14_fiche_affichage_note_effective_test.dart  (+114)
test/mandat2512_a17_admissibilite_historique_test.dart        (+108 puis +380)
```

`[MESURÉ]` Nombre de témoins (comptage `test(` / `testWidgets(`) :

| Fichier | Avant `4b01e73` | Après | Verdict |
|---|---|---|---|
| A14 `…_fiche_affichage_note_effective_test.dart` | 9 | **10** | +1 (W9) |
| A17 `…_admissibilite_historique_test.dart` | 12 | **20** | +8 (H13–H20) |

`[MESURÉ]` `git diff 4b01e73 HEAD --diff-filter=D --name-only` → **vide**
(aucun test supprimé). `skip:` ajouté : **0**.

## 6. Correction A14 — rappel de la preuve

Défaut résiduel (diagnostic avant correction, provenance `null`, brut 90) :
`« Mouv. cote »` listé en **point fort** à 90 **et** ligne de traçabilité
annonçant « note effective non établie » ⇒ contradiction.

Après correction :
- `ZtPartant.noteMouvementREtablie` (= `disponibiliteMouvementR != null`) ;
- `_buildDetailCriteres` n'injecte `'Mouv. cote'` **que** si `noteMouvementREtablie` ;
- `_buildTraceMouvementCote` branche `null` : « note effective INDISPONIBLE —
  provenance non déclarée (donnée ancienne). Critère EXCLU des points clés ;
  valeur brute observée N conservée pour traçabilité seule (elle n'est PAS une
  note de critère). » ;
- W6 vérifie **simultanément** présence du message **et** absence de
  `'Mouv. cote'` / de `'90'` ; W9 couvre 15 combinaisons.

## 7. Correction A17 — rappel de la preuve

Supprimé définitivement :
- `_sourcePublieUneHeureDeCourse` (retournait `true` sur la simple présence d'une
  clé — ni validité, ni décodage, ni fuseau, ni usage) ;
- le champ `bool heureFiable` de `_CoursePassee` et son paramètre constructeur ;
- la déduction `dateLocale.hour != 0`.

Règle unique restante, portée par la donnée :
`estAdmissibleAvant(departCourse)` compare les **jours civils** strictement.
Les **6** sites filtrants appellent tous ce prédicat (l. 4430, 4763, 4813, 4844,
5000, 5296).

Témoins comportementaux : H13 (champ horaire absent/nul/vide/invalide/
contradictoire), H14 (champ présent non utilisé ⇒ sortie identique), H15 (minuit
vs 23 h), H16 (J−1 / J / J+1), H17 (égalité avec la borne + 1 s avant même jour),
H18 (course analysée), H19 (fuseau horaire ⇒ changement de jour civil, 4 cas),
H20 (les 6 consommateurs **et** les `scoreIA` / l'ordre du classement inchangés).

## 8. Reproduction

```bash
cd /home/user/flutter_app
flutter analyze
flutter test --machine --concurrency=2 > /tmp/val_full.txt   # EXIT=0
python3 /home/user/audit_22dec/verifier_lot.py inventaire /tmp/val_full.txt
```
