# CHANTIER 56 — É1 : RAPPORT FINAL

**Périmètre exécuté** : É1-A (vérification), É1-B (raccordement), É1-C (conception, non implémentée).
**Statut** : É1-B terminé et mesuré. É1-C livré en conception, **non implémenté, non activé**.
**Branche `main` seule. Aucun push. Aucune migration. Aucune table `c56_*`.**

---

## 1. Résumé des modifications

É1-B ajoute **trois capacités**, toutes additives :

1. **Lire un pronostic AVEC son empreinte de ligne** — `chargerPronosticsAvecEmpreinte`.
2. **Marquer un pronostic comme pourvu d'un résultat officiel** — `marquerResultatOfficiel`.
3. **Décider et exécuter le rattachement d'une course** — `raccorderResultatOfficielCourse`,
   `raccordementHistorique`, plus les décideurs `resultatOfficielEtabli`,
   `resultatOfficielDepuisArrivee`, `identiteDepuisContenu`.

**Diff mesuré** : `798 insertions(+), 0 suppression(-)` dans `lib/`.

---

## 2. Fichiers modifiés

| Fichier | Nature | Lignes |
|---|---|---|
| `lib/data/connaissances/_core/depot.dart` | Interface : 2 méthodes + classe `PronosticConserve` | +104 |
| `lib/data/connaissances/_adapters/depot_sqlite.dart` | Implémentation + `requeteBrute` + 2 sondes | +125 |
| `lib/services/chaine_financiere_officielle.dart` | Orchestration et décision | +569 |
| `test/audit/chantier56_e1_raccordement_resultat_test.dart` | **NOUVEAU** — 25 cas | — |
| `docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md` | **NOUVEAU** — conception É1-C | 256 |

**Aucune modification de** : `schema_sqlite.dart`, `politiques_conservation.dart`,
`ia_memory_service.dart`, `ia_pronostic_engine.dart`, `ia_memory_models.dart`,
`kTablesAPurgeExplicite`. Vérifié par `git status --porcelain` : ces fichiers ne
figurent pas dans le diff.

---

## 3. Méthodes ajoutées

| Méthode | Rôle |
|---|---|
| `DepotConnaissances.chargerPronosticsAvecEmpreinte(String)` | Lit `empreinte`, `contenu`, `date_course`, `cle_course`, `resultat_officiel`, `cree_le` |
| `DepotConnaissances.marquerResultatOfficiel({empreinte, resultatOfficiel})` | Écrit **seulement** `resultat_officiel` + `maj_le` |
| `DepotSqlite.requeteBrute(String)` | `rawQuery` en lecture, pour les `PRAGMA` |
| `integriteSqliteOk(DepotSqlite)` | `PRAGMA integrity_check == 'ok'` |
| `violationsClesEtrangeresSqlite(DepotSqlite)` | `PRAGMA foreign_key_check` |
| `raccorderResultatOfficielCourse({identite, ...})` | Raccorde **une course** |
| `raccorderResultatsOfficielsDuJour({date, numerosCourse, numReunion})` | Raccorde **des courses nommées** d'un jour |
| `raccordementHistorique({dateDebut, dateFin, maxJours})` | Raccorde un intervalle **borné** |
| `resultatOfficielEtabli(EntreeResultatOfficiel?)` | **La** décision : établi ou non |
| `resultatOfficielDepuisArrivee(List<List<int>>?)` | Groupes → texte `'3-1-7'` / `'1,2-3'` |
| `identiteDepuisContenu(String)` | `contenu` → `IdentiteCoursePmu` |

---

## 4. Récupération de l'empreinte ORIGINALE

**Le problème** : `chargerPronosticsParDate` ne projette que `contenu`
(`depot_sqlite.dart:1268`). L'empreinte de la ligne n'était donc pas disponible.

**Ce qui a été refusé** : recalculer l'empreinte depuis le `contenu` relu. Une
resérialisation, même fidèle, peut différer d'un octet et produire une empreinte
qui ne désigne aucune ligne — ou, pire, une autre.

**Solution** : un lecteur dédié qui projette **la colonne `empreinte` telle
qu'elle est stockée**. Aucun recalcul.

**Preuve (cas 14)** : une empreinte inventée (`'empreinte-recalculee-qui-nexiste-pas'`)
ne touche **aucune** ligne (`marquerResultatOfficiel` rend `false`, le compteur
de lignes marquées reste à 0). Le marquage sur l'empreinte stockée réussit.

---

## 5. Rapprochement des identités de course

**Le problème** : `pronostics.cle_course` est un **hash irréversible**
(`'co_' + sha256[0:16]`, `identifiants.dart:177-190`), alors que le résultat
officiel est indexé par une clé **réversible** (`'R{n}C{n}_{ddmmyyyy}'`,
`resultat_officiel_repository.dart:115-119`). Deux espaces de clés.

**Solution** : ne jamais convertir une clé en l'autre. Décoder `contenu` pour
extraire `dateCourse`, `reunion`, `course`, puis reconstruire l'identité par
`IdentiteCoursePmu.construire` — le mécanisme **existant**, non réimplémenté.

**Comparaison** : `IdentiteCoursePmu` implémente `==` sur
`(numReunion, numCourse, date)`. Égalité **exacte**, aucune tolérance.

**Défaut mesuré et corrigé pendant É1** : `IdentiteCoursePmu.construire` valide
les dates par **aller-retour**, mais Dart **normalise à la construction**
(`DateTime(2026,2,31)` → 2026-03-03). L'aller-retour compare donc une valeur
déjà corrigée à elle-même : il ne peut pas détecter un débordement de mois.
`'2026-02-31'` produisait silencieusement une identité au **3 mars**.
**Correction** : contrôle calendaire explicite **avant** l'appel, dans
`identiteDepuisContenu` — le code protégé n'est pas modifié.

---

## 6. Traitement des pronostics historiques

`raccordementHistorique({dateDebut, dateFin, maxJours = 90})` parcourt les
**jours** de l'intervalle et lit une fois par jour via `idx_pronostics_date`.

- **Aucun balayage intégral** : l'intervalle est explicite et borné ; un
  intervalle supérieur à `maxJours` ne traite **rien** et le déclare.
- **Coût** : 1 `SELECT` indexé / jour + 1 lecture d'entrée en mémoire / course +
  1 `UPDATE` / ligne concernée.
- **Idempotent** : relancer ne réécrit rien.
- **Cas 16** : un pronostic du 15/06/2026 est rattaché à un résultat du
  15/06/2026 — la ligne existait bien avant le raccordement.
- **Cas 22** : une ligne de janvier 2025 (> 90 j) est rattachable. La
  conservation dépend du **contenu**, pas de l'âge.

---

## 7. Traitement des résultats tardifs

| Situation | Comportement mesuré |
|---|---|
| Aucun résultat à la 1ʳᵉ tentative | `resultatNonEtabli`, 0 écriture (cas 7 ①) |
| Résultat définitif reçu après | `rattache`, 1 écriture (cas 7 ②) |
| Résultat déjà présent avant le pronostic | `rattache` (cas 15) |
| Réception répétée | `dejaRattache`, 0 écriture (cas 8) |
| Échec puis reprise | `depotIndisponible` → `rattache` (cas 20) |
| Redémarrage avant succès | `rattache` après réouverture (cas 21) |

---

## 8. Caractère définitif INCONNU

**C'est le piège que le code évite explicitement.** `estProvisoire` vaut
`arriveeDefinitive == false` : une entrée à drapeau `null` renvoie donc
**`false`**. Confondre « non provisoire » avec « définitif » est exactement le
défaut corrigé dans `obtenirResultatOfficiel`.

**Décision écrite** :
```dart
if (entree.arriveeDefinitive != true) return null;  // établi = true SEULEMENT
```

**Preuve (cas 17)** : le test vérifie les trois faits simultanément —
`estProvisoire == false`, `estDefinitiveInconnue == true`,
`resultatOfficielEtabli(...) == null` — puis que **0 ligne** n'est marquée.
Un test qui ne vérifierait que `estProvisoire` passerait à tort.

---

## 9. Garanties contre les conflits avec la purge

| # | Garantie | Preuve |
|---|---|---|
| G1 | **Aucun `DELETE` ajouté** | `git diff --numstat lib/` = `798 0` ; `grep DELETE` dans le diff = 0 |
| G2 | Le marquage n'écrit que `resultat_officiel` + `maj_le` | `Map` de l'`UPDATE` (2 clés) |
| G3 | Une valeur vide/null est **refusée** | `if (cle.isEmpty || valeur.isEmpty) return false;` |
| G4 | Idempotence forte, sans réécrire `maj_le` | lecture préalable + sortie `true` si identique |
| G5 | Une ligne disparue entre lecture et écriture **n'est pas recréée** | comptée `identitesIndeterminables`, aucun `INSERT` |
| G6 | Aucune transaction longue | écritures ligne à ligne, aucune fenêtre tenue |
| G7 | Durée de 90 j **inchangée** | constante non modifiée ; cas 23 |
| G8 | Aucune nouvelle politique | `politiques_conservation.dart` **non modifié** |

`[LIMITE DÉCLARÉE]` **Il n'existe aucun exécuteur de purge SQLite.** Les cas 1,
2, 5 et 22 vérifient donc la **condition** qu'une purge future devra respecter,
pas l'effet d'une purge qui n'existe pas. Cette limite n'est pas masquée.

---

## 10. Résultats des 25 tests É1

**25/25 verts.** `test/audit/chantier56_e1_raccordement_resultat_test.dart`

| # | Cas | Résultat |
|---|---|---|
| 1 | Avec résultat ⇒ hors population purgeable | ✅ |
| 2 | Sans résultat ⇒ distinct, non marqué | ✅ |
| 3 | `contenu` **bit à bit identique** avant/après | ✅ |
| 4 | Invariants du schéma, **aucune table `c56_*`** | ✅ |
| 5 | **Aucune suppression**, intégrité `ok` | ✅ |
| 6 | Provisoire ⇒ **rien** rattaché | ✅ |
| 7 | Définitif tardif ⇒ rattaché | ✅ |
| 8 | Idempotence (2 passages, 1 écriture) | ✅ |
| 9 | `PRAGMA integrity_check = ok` | ✅ |
| 10 | `PRAGMA foreign_key_check` vide | ✅ |
| 11 | 3 courses / 1 jour ⇒ **3 résultats distincts** | ✅ |
| 12 | 2 pronostics / 1 course ⇒ 2 marqués | ✅ |
| 13 | 2 courses, contenus identiques ⇒ **pas de contamination** | ✅ |
| 14 | Empreinte **stockée**, pas recalculée | ✅ |
| 15 | Résultat déjà disponible ⇒ rattaché | ✅ |
| 16 | Pronostic historique ⇒ rattaché | ✅ |
| 17 | Définitif **inconnu** ⇒ **rien** rattaché | ✅ |
| 18 | 6 contenus dégradés ⇒ 0 écriture | ✅ |
| 19 | Identité ambiguë ⇒ pas de ressemblance | ✅ |
| 20 | Échec puis reprise | ✅ |
| 21 | Redémarrage ⇒ rattachement ultérieur | ✅ |
| 22 | Ligne > 90 j ⇒ rattachable, non supprimée | ✅ |
| 23 | Borne 90 j **non modifiée** | ✅ |
| 24 | Arrivée corrigée, mécanisme existant | ✅ |
| 25 | Aucune table IA touchée | ✅ |

---

## 11. Suite complète

`flutter test` → **`+4472 ~1: All tests passed!`** en **12 min 30 s**.
`grep -c "[E]"` sur le log = **0**.

Log archivé : `docs/etudes/chantier56_confrontation/47_suite_complete_E1_post_chantier56.log` (13 Mo).

Non-régression ciblée préalable (4 suites SQLite/conservation) : **+34, All tests passed!**

---

## 12. `flutter analyze`

| Périmètre | Résultat |
|---|---|
| `flutter analyze lib` | **No issues found!** |
| `flutter analyze` (projet) | **69 infos, 0 erreur, 0 warning** |
| Anomalies dans `lib/` | **0** |
| Erreurs + warnings projet | **0** |

**Identique au dernier état validé** (69 infos, dont 0 dans `lib/`).

---

## 13. Contrôles SQLite

`PRAGMA integrity_check` = `ok` (cas 9).
`PRAGMA foreign_key_check` = aucune ligne (cas 10).
Aucune table `c56_*` créée (cas 4).
`kVersionSchema` inchangé (cas 4).

---

## 14. Intégrité des mécanismes IA protégés

| Mécanisme | État |
|---|---|
| 19 critères, formules, poids | **non modifiés** (`ia_pronostic_engine.dart` absent du diff) |
| Seuils, gradient, TOP3, ELO, calibration | **non modifiés** |
| Normalisation `_normaliserScores` | **non modifiée** |
| Purge mémoire IA `_purgerVieuxPronostics()` | **non modifiée** (`ia_memory_service.dart` absent du diff) |
| `_maxPronostics = 600`, `_maxPronosticsAge = 90` | **non modifiés** |
| Mémoire IA (SharedPreferences) | **non touchée** |
| Calculs de gains, notifications | **non touchés** |

**Preuve** : `git status --porcelain` ne liste **aucun** de ces fichiers.

---

## 15. Conservation des 45 fichiers d'étude

**46 fichiers** dans `docs/etudes/chantier56_confrontation/` : **45 d'origine + 1**
(le log de la suite complète d'É1, archivé conformément à « ne rien laisser dans
`/tmp` seul »). **Aucune étude supprimée, aucune refaite.**

---

## 16. État Git

| Élément | Valeur |
|---|---|
| Branche | **`main`** (seule) |
| HEAD | `ff76f3d46bb20176040821541ddae6b1513c1e2a` |
| Push | **aucun** |
| Diff `lib/` | **798 insertions, 0 suppression** |

```
 M lib/data/connaissances/_adapters/depot_sqlite.dart
 M lib/data/connaissances/_core/depot.dart
 M lib/services/chaine_financiere_officielle.dart
 M docs/PLAN_FONCTIONNEL_PRONOSTIC_IA_PMU_CHANTIER56.md
?? test/audit/chantier56_e1_raccordement_resultat_test.dart
?? docs/CONCEPTION_E1C_PURGE_SQLITE_CHANTIER56.md
?? docs/RAPPORT_E1_RACCORDEMENT_CHANTIER56.md
?? (+ documents du chantier et docs/etudes/)
```

---

## 17. Limites et anomalies restant à résoudre

| # | Limite | Nature |
|---|---|---|
| **L1** | **Aucun exécuteur de purge SQLite** | Réel. É1-C en propose la conception, **non implémentée** |
| **L2** | L'irréversibilité de la purge n'est pas traitée | Un résultat publié après suppression = perte définitive. Décision **vôtre** (§12 d'É1-C) |
| **L3** | Volume de la table `pronostics` **non mesuré** | Le coût d'un balayage est une évaluation, pas une mesure |
| **L4** | `identiteDepuisContenu` ne lit que le format de `DepotPronosticsExternes` | Un autre producteur au `contenu` différent serait indéterminable ⇒ **conservé** (comportement sûr) |
| **L5** | Le raccordement n'est **branché sur aucun déclencheur de production** | Aucun appel dans `main.dart` : il est disponible, pas actif. C'est volontaire (É1-B seul) |

`[DÉRIVÉ]` **Aucune de ces limites n'est un échec d'É1-B.** L1 et L2 relèvent
d'É1-C ; L3 doit être mesurée avant activation ; L4 est un choix sûr ; L5 est le
périmètre demandé.
