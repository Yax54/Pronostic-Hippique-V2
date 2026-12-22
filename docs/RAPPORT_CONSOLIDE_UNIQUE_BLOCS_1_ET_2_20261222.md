# RAPPORT CONSOLIDÉ UNIQUE — BLOCS 1 ET 2

**Pronostic Hippique — `com.racepredictor.predict`**
**Version 9.94.0+184**

| | |
|---|---|
| Date de clôture | 22/12/2026 |
| Commit validé | `e6b91c373b6570c0765544584b3d74d39e3c52c9` |
| Branche | `main` |
| Flutter / Dart | 3.35.4 / 3.9.2 (**figés**, aucune mise à niveau) |
| Registre détaillé | `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md` (§ « CLÔTURE DÉFINITIVE DES BLOCS 1 ET 2 — révision 23 ») |

> Ce document est le **rapport consolidé unique** des BLOCS 1 et 2. Il intègre
> l'ensemble des améliorations de l'audit du 22 décembre. Il est **exclusivement
> documentaire** : aucune ligne de code exécutable ni de test n'a été modifiée
> depuis le commit validé ci-dessus.

---

## 1. Verdict

`[MESURÉ]` **BLOCS 1 ET 2 : CLOS.** Validation globale **EXIT = 0** sur
`e6b91c3` : **546 fichiers de tests, 8 436 identifiants enregistrés,
7 675 tests visibles dont 1 test historique ignoré, 0 échec, 0 erreur,
`done.success = true`**. Analyse statique : **84 informations, 0 erreur,
0 avertissement**. Inventaire : **546/546**, aucun fichier de test oublié.

`[DÉCLARÉ]` Ne sont pas entamés, conformément aux interdictions :
**BLOC 3**, **agent IA indépendant**, **nouveau sous-chantier**, **ZIP de
contrôle**. Aucun retour en arrière, aucune réécriture d'historique.

---

## 2. Ce qui a été décidé et pourquoi (arbitrage des pondérations)

`[MESURÉ]` Deux tables coexistent dans le code :

| Table | Nature | Somme |
|---|---|---|
| Table **brute historique** (`IaPoidsAdaptatifs.defaut()`) | référence historique brute, jamais migrée physiquement | **1,26** |
| **Pondérations effectives V6** (`poidsInitiauxV6()`) | table réellement servie au calcul | **1,00** |

`[DÉMONTRÉ]` La **résolution se fait à la lecture** :
`IaMemoryService.poidsEffectifsServisPour(poids, discipline)` (l.5119) convertit
un état vierge reconnu en `poidsInitiauxV6()` ;
`estEtatInitialVierge(poids)` (l.5140) reconnaît trois références vierges
(`defaut()`, `effectif()`, `poidsInitiauxV6()`).
`poidsOverride` **traverse** cette résolution (`analyserCourse` l.403-404,
`capturerDepuisPartants` l.646-648). **Conséquence assumée** : `defaut()` et
`poidsInitiauxV6()` produisent le **même** classement — c'est le **contrat**,
pas un défaut. Aucune migration physique n'a lieu ; la distinction
1,26 / 1,00 est **préservée** et **mesurée** par les tests.

### 2.1 Les 19 critères et les 19 poids effectifs V6 (Σ = 1,00)

`[MESURÉ]` Valeurs relevées et recopiées comme référence indépendante
(`kEffectifsAttendus`) dans `test/audit/poids_effectifs_contre_epreuves_test.dart` :

| Critère | Poids V6 | | Critère | Poids V6 |
|---|---|---|---|---|
| forme | 0,06481894511466915 | | hippo | 0,005223542880795593 |
| gains | 0,05185515609173532 | | entraineur | 0,005223542880795593 |
| record | 0,03889136706880149 | | elo | 0,1 |
| cote | 0,34999813299413635 | | terrain | 0,0077310266902499035 |
| constance | 0,03889136706880149 | | divergence | 0,08 |
| victoires | 0,04258124263892238 | | poidsRel | 0,005223542880795593 |
| discipline | 0,01296378902293383 | | progression | 0,08 |
| distSpec | 0,005223542880795593 | | mouvCote | 0,005223542880795593 |
| jockey | 0,007221040202559024 | | placeDepart | 0,07 |
| repos | 0,028930218703213106 | | **Σ** | **1,0** |

Table brute historique : forme 0,25 · gains 0,13 · record 0,10 · cote 0,08 ·
constance 0,09 · victoires 0,04 · discipline 0,02 · distSpec 0,08 ·
jockey 0,07 · repos 0,03 · hippo 0,04 · entraineur 0,04 · elo 0,05 ·
terrain 0,05 · divergence 0,04 · poidsRel 0,03 · progression 0,03 ·
mouvCote 0,06 · placeDepart 0,03 → **Σ = 1,2600000000000002**.

### 2.2 Montage discriminant — trois références indépendantes reproduites

`[MESURÉ]` Montage à 2 partants (gains 10 000 / cote 8 ; gains 5 000 / cote 4,
musique et record vides, ELO inconnu, sans `placeDepart` ni `gainsDernierAn`) :
note gains 100 / note cote 36,7756368329646 pour le cheval 1 ;
note gains 50 / note cote 56,183757888643065 pour le cheval 2.

| Référence | Écart théorique | Classement | Concordance |
|---|---|---|---|
| Table brute Σ = 1,26 | **+4,947350** (cheval 1) | `[1,2]` | reproduit |
| V6 Σ = 1,00 | **−4,200048** (cheval 2) | `[2,1]` | reproduit |
| Table personnalisée (+0,08 gains / −0,08 cote) | **+1,352601** (cheval 1) | `[1,2]` | reproduit |

Les **17 autres notes** mesurées sont identiques deux à deux : forme 25,0 ·
record 50,0 · constance 25,0 · victoires 0,0 · discipline 50,0 ·
distSpec 27,0 · jockey 50,0 · repos 87,1 · hippo 50,0 · entraineur 50,0 ·
elo 50,0 · terrain 50,0 · divergence 90,0 · poidsRel 50,0 · progression 50,0 ·
mouvCote 50,0 · placeDepart 50,0.

---

## 3. Les quatre vérifications de pondérations — résolues

| Vérification | Objet | Résultat |
|---|---|---|
| **K-1 → K-8** | 19 pondérations effectives contre référence indépendante | **10/10 vertes** |
| **E-1 → E-8** | initialisation effective et repli du moteur | **8/8 vertes** |
| **K-4** | le montage discriminant reproduit les trois références | **MESURÉ** (cf. §2.2) |
| **K-5** | table de discipline hostile à travers le moteur | écart **0,0**, classement inchangé |
| **K-6 (a)/(b)** | comparateur pur extrait, testé directement | divergence injectée **réparée** / divergence **détectée et nommée** |

`[MESURÉ]` Extraction réalisée : `comparerPoidsIa(ram, {disque, defaut})`,
comparateur **statique pur** dans
`lib/services/coordinateur_resynchronisation_ram.dart`, **utilisé par la
production** et **testé directement** — aucun écrit, aucune migration, aucun
temporisateur artificiel. Précédent respecté : `comparerRatingsElo()` (ARB-35 §4).
Motif : dans la chaîne du coordinateur, `_executer()` appelle d'abord
`IaMemoryService.instance.recharger()`, puis recharge 7 autres services, **puis**
`_verifierCoherence()` → `_verifierPoidsIa()` : une divergence injectée avant
l'appel est **absorbée** par le rechargement. Un test de bout en bout ne peut
donc mesurer que la **réparation** ; la **détection** exige le comparateur pur.

---

## 4. Z.2 — garde du moteur unique : réancrage et durcissement

`[MESURÉ]` Carte exacte des porteurs de la table brute historique :

| Fichier | Occurrences | Rôle |
|---|---|---|
| `lib/services/ia_memory_models.dart` | 3 | déclaration + 2 constructions internes |
| `lib/services/ia_memory_service.dart` | 1 | reconnaissance d'un état vierge |
| `lib/services/coordinateur_resynchronisation_ram.dart` | 1 | reconnaissance / comparaison, **lecture seule** |
| `lib/services/ia_pronostic_engine.dart` | **0** | **exclu** — plus aucune autorisation historique |

Contrôles ajoutés (le contexte est contrôlé, pas seulement la liste de fichiers) :

- chaque occurrence tolérée est **élément d'un `<IaPoidsAdaptatifs>[`** et est
  **suivie de `IaPoidsAdaptatifs.effectif()`** ;
- repli du moteur = `poidsInitiauxV6()`, avec **`constructions == 1`** comptée
  sur **toute** occurrence, **quel que soit le nom de variable** ;
- **Σ brute 1,26 ≠ Σ V6 1,00** (1,2600000000000002 vs 1,0), écart > 0,2 ;
- aucune consultation de discipline dans le moteur :
  `poidsEffectifsPourDiscipline(` = **0**, `poidsParDiscipline` = **1**
  (diagnostic `containsKey('global')`) ;
- `poidsEffectifsServisPour(` ≥ 2 dans le moteur (**mesuré 5**).

Autres protections **intactes** : Z.1 (moteur unique), ①②③⑤, Z.3, Z.4.

### 4.1 Quatre contre-épreuves de la garde

Injections réalisées **en mémoire** sur une copie de travail (`Map.from`),
**jamais dans le dépôt** :

| Réf. | Injection | Verdict |
|---|---|---|
| Z.5 | réintroduction des pondérations brutes comme **repli du moteur** | **détectée** |
| Z.6 | **nouveau consommateur non autorisé** (`ia_narrative_engine.dart`) | **détectée** |
| Z.7 | **seconde construction concurrente** renommée `w2` | **détectée** |
| Z.8 | **retour de la priorité des anciennes tables de discipline** | **détectée** |

`[MESURÉ]` **Z.7 a révélé une faiblesse réelle de la garde** : elle ne comptait
que le motif `final w = …` et renvoyait `1` au lieu de `2`
(`Expected: <2> Actual: <1>`). La garde a donc été **durcie** — comptage de
toute occurrence de `IaMemoryService.poidsInitiauxV6()`. C'est un **gain de
sécurité**, pas un assouplissement.

`[DÉCLARÉ]` **Aucune modification de la production n'a été faite pour
satisfaire l'ancienne assertion.** Aucun test n'a été affaibli, désactivé ou
neutralisé.

---

## 5. Réconciliation définitive des décomptes — question CLOSE

`[DÉCLARÉ]` Convention tranchée par l'utilisateur : **test visible :=
`hidden == false`**. Le préfixe `loading ` reste un **outil de diagnostic** des
événements internes ; il n'est **pas** un second filtre d'exclusion.
`[MESURÉ]` Les 546 événements `loading ` sont tous `hidden == true` : les deux
définitions **coïncident numériquement**.

| Grandeur | Valeur mesurée |
|---|---|
| Fichiers de tests | **546** |
| Identifiants enregistrés (`testStart`) | **8 436** |
| Événements internes masqués | **761** |
| — dont chargements `loading …` | **546** |
| — dont `(setUpAll)` / `(tearDownAll)` | **215** |
| Tests visibles (`hidden == false`) | **7 675** |
| — effectivement exécutés et réussis | **7 674** |
| — historique ignoré (`skipped`) | **1** |
| Échecs | **0** |
| Erreurs | **0** |
| `done.success` | **true** |
| `EXIT` | **0** |

`7 675 + 761 = 8 436` · `7 674 + 1 = 7 675`.

**Le test ignoré, libellé complet :**

> **A26-COEX-2 — ÉCART DE FOND : branches présentes dans UN SEUL barème
> A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION] le parallèle n'émet
> JAMAIS Couplé Placé** — `test/a26_coexistence_bareme_test.dart`,
> `hidden=false`, `skipped=true`, `result=success`.

Il est **déjà inclus** dans les résultats `success` et ne doit **jamais** être
additionné une seconde fois. **L'ambiguïté historique 8 413 / 8 414 est levée** :
elle provenait du double comptage de ce même test. Aucun test manquant.

### 5.1 Écart avec la base `c5eca86` — +23 identifiants

| Fichier | Nouveaux libellés |
|---|---|
| `test/audit/apprentissage_gel_degel_test.dart` | E2-a, E2-b, E2-c (3) |
| `test/services/l3_e9_d1_d4_panneau_raccordement_test.dart` | CP-0, CP-0bis (2) |
| `test/services/l2_e5_raccordement_cycle_t0_test.dart` | R8.1-bis (1) |
| `test/audit/poids_initialisation_effective_test.dart` | E-8 (1) — fichier 7 → 8 tests |
| `test/e10_affichage_probabilites_composant_test.dart` | A.4-bis, A.4-ter (2) |
| `test/audit/poids_effectifs_contre_epreuves_test.dart` | K-1 … K-8 (10) |
| `test/e10_l2_08_moteur_unique_test.dart` | Z.5, Z.6, Z.7, Z.8 (4) |
| **Total nouveaux** | **23** |

- 1 libellé **disparu** : `E2` (remplacé par E2-a / E2-b / E2-c)
  ⇒ **+22 tests visibles nets** ;
- **+1** événement de chargement interne (le 546ᵉ fichier) — c'est « la
  dix-neuvième unité » annoncée ;
- **+23 identifiants** au total = 8 436 − 8 413.

**Réduction des échecs** : `26 failure + 6 error = 32` (base) → `1`
(candidat `39c9017`, Z.2) → **0** (`e6b91c3`).

---

## 6. Conformité du patch

`[MESURÉ]` Classification des **47 fichiers** de `empreintes.tsv` :

| Classe | Nombre |
|---|---|
| Strictement conformes au patch (`sha256 == apres`) | **38** |
| Adaptés après le patch (adaptations d'intégration autorisées) | **9** |
| Revenus à l'état antérieur au patch | **0** |

Les 9 fichiers adaptés : `coordinateur_resynchronisation_ram.dart`,
`ia_audit_cache_service.dart`, `ia_memory_service.dart`,
`ia_pronostic_engine.dart`, `laboratoire/lecture_cohorte_probabilites.dart`,
`recherche/raccordement_seuils_d4.dart`, `recherche/recalibration_dynamique.dart`,
`test/audit/poids_initialisation_effective_test.dart`,
`test/services/v6_s63_cadence_hebdomadaire_test.dart`.

`[MESURÉ]` `verifier_lot.py apres` échoue **par conception** : il exige
`sha == apres` pour les 47 fichiers, ce qui contredit les adaptations
d'intégration autorisées. Le contrôle correct est la classification ci-dessus.
`verifier_lot.py inventaire` **passe** : 546/546, hors périmètre `[]`, ignorés
visibles `1`, échecs `0`, `fin positive True`.

---

## 7. Couverture des obligations scientifiques, fonctionnelles et architecturales

`[MESURÉ]` Extraction directe du journal de la suite validée (`suite_v2.jsonl`),
**tests visibles, tous verts** :

| Obligation | Tests visibles | Fichiers |
|---|---|---|
| Rechargement / restauration | 122 | 12 |
| Persistance | 218 | 16 |
| Concurrence / verrou | 110 | 10 |
| Interruption / reprise | 22 | 2 |
| Reset / réinitialisation | 120 | 17 |
| Statistiques par discipline | 25 | 1 |
| Laboratoire | 16 | 2 |
| Diagnostic | 136 | 11 |
| Backtesting | 26 | 2 |
| Trois modes d'analyse | 48 | 4 |
| Quatre références comparatives | 21 | 2 |
| Mesures É11 / performances | 25 | 4 |
| Obligations R21 | 396 | 29 |
| Anomalies G.64 → G.70 | 182 | 7 |
| Notifications | 64 | 4 |
| Calibration / probabilités | 394 | 17 |
| Apprentissage V6 (dont cadence S63) | 81 | 13 |
| Tickets | 13 | 2 |
| Mécanismes financiers | 322 | 18 |

### 7.1 Les sept anomalies G.64 → G.70 — toutes CLOSE

| # | Anomalie | Correctif | Contre-épreuves | Statut |
|---|---|---|---|---|
| 1 | Calibration réestimée non servie par tous les chemins | G.64 — résolution centralisée dans `contexteD4PourCourse` | témoin G.64 | **CLOSE** |
| 2 | Tiercé partiel et Trio réel confondus | G.65 — deux événements distincts | témoin G.65 | **CLOSE** |
| 3 | β / Platt évalués à deux températures | G.66 — les sept H recalculées à la température retenue | G.66 CP-1→CP-10, **27/27** | **CLOSE** |
| 4 | Deux effectifs réglementaires concurrents | G.67 — un seul effectif pour calcul, affichage, capture | G.67 **28/28** | **CLOSE** |
| 5 | Domaine de Platt ignoré | G.68 — domaine démontré, grandeur publiée nommée | G.68 vert | **CLOSE** |
| 6 | Déclenchement / empreinte / persistance non prouvés | G.69 — empreinte canonique, scellement, persistance | G.69 **40/40** | **CLOSE** |
| 7 | γ non réestimé, cotes absentes des cellules PMU | G.70 — `ajusterGammaPmu` raccordé, `probabilitesReferencePmu` consommé, empreinte v2, arbitrage T₀/T−10 | G.70 **32/32** | **CLOSE** |

---

## 8. Mécanismes protégés — préservés et vérifiés

`[DÉCLARÉ]` Intégralement préservés, chacun couvert par la suite verte :

- les **19 critères** et les **19 poids bruts** (Σ = 1,26) **projetés** sur la
  table effective V6 (Σ = 1,00) ;
- l'**estimateur V6**, la **cadence hebdomadaire V6**, le **TOP3 Learning** ;
- les **7 seuils D4** et la **cascade de décision unique** ;
- la formule du **chantier 56** (β = 1, λ = 0) ;
- la **non-activation des 18 coefficients externes** ;
- `kPurgeE1CActivee = false` ; `_maxPronostics = 600` ; `_maxPronosticsAge = 90` ;
- la **conservation des pronostics** avec résultat officiel ; l'**ELO** ;
- les **moteurs financiers PMU officiels** ; les **notifications** + déduplication
  + persistance native **R21** ; les **échéances T0 / T−10** ;
- la **compatibilité des sauvegardes** ; les **deux écrans de tickets protégés**
  (`mes_paris_screen.dart` **jamais modifié**) ; les **formules de gain** ; le
  **plancher de 2 000** ; les **archives T0**.

---

## 9. Validation globale

| Contrôle | Résultat |
|---|---|
| Commit validé | `e6b91c373b6570c0765544584b3d74d39e3c52c9` |
| `flutter analyze --no-fatal-infos` | **84 informations · 0 erreur · 0 avertissement** |
| `flutter test --machine --concurrency=2` | **EXIT = 0** · 546 suites · 8 436 identifiants · 7 675 visibles · **0 échec** · 0 erreur · `done.success = true` |
| `verifier_lot.py inventaire` | **546 / 546** · hors périmètre `[]` · échecs `0` · `fin positive True` |
| Fichier de test oublié | **aucun** |
| Nouvel ignorant (`// ignore`) | **aucun** |
| Test supprimé / désactivé / affaibli | **aucun** |
| Règle d'analyse retirée | **aucune** |

Preuves conservées **hors dépôt** (`/home/user/preuves_22dec/`) :
`suite_v2.jsonl` (11 321 187 octets), `suite_v2.err`, `suite_v2.exit` (`0`),
`analyse_v2.log`, `inventaire_v2.log`, `reconciliation_22dec.txt`
(réconciliation définitive, convention tranchée).

`[MESURÉ]` Antériorité : commit `e6b91c3` créé à `17:03:41Z` ; journal de suite
`17:21:50`, analyse `17:23:25`, inventaire `17:24:44`. **Aucune modification de
`lib/`, `test/`, `pubspec.yaml` ou `android/` depuis le commit validé.**

---

## 10. APK Android release universelle signée

| Contrôle | Valeur mesurée |
|---|---|
| Chemin | `build/app/outputs/flutter-apk/app-release.apk` |
| Taille | **75 997 637 octets** (76,0 Mo) |
| SHA-256 | `45048a7b2f8bdb5a8224ff53c67e55fccf36a41b5c2d2c96b9273f533db57d85` |
| Signature (`apksigner verify`) | **`Verifies`**, schéma **v2** `true`, **1** signataire |
| Signataire | `CN=Flutter App, OU=Mobile Development, O=GenSpark, L=San Francisco, ST=California, C=US` |
| Empreinte certificat SHA-256 | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` |
| Clé | **RSA 2048** |
| ABI embarquées | `arm64-v8a`, `armeabi-v7a`, `x86_64` — **une seule** APK universelle, 9 entrées natives |
| applicationId | `com.racepredictor.predict` |
| Version | `9.94.0` — `versionCode 184` |
| `targetSdkVersion` | `36` |
| Compilation | `assembleRelease` — **EXIT 0**, 169,7 s |

`[MESURÉ]` L'empreinte du certificat est **identique** à celle du registre
précédent : la clé existante `android/release-key.jks` (et
`android/key.properties`) a été **réutilisée**, non recréée. Les deux fichiers
restent **hors suivi git** (`android/.gitignore:9,11`) — **aucun secret dans le
dépôt public**.
Journaux : `logs/cloture_apk_release_v2.txt`, `.exit`, `.verif.txt`.

---

## 11. Discipline de clôture

`[DÉCLARÉ]` Respectés intégralement :

- **aucun** nouveau sous-chantier, **aucune** branche secondaire ;
- **aucun** ZIP de contrôle (l'utilisateur télécharge celui de GitHub) ;
- **BLOC 3 non entamé**, **agent IA indépendant non commencé** ;
- **aucun** retour à un commit antérieur, **aucune** réécriture d'historique,
  **aucun** `git reset`, **aucun** `git push --force` ;
- **aucune** nouvelle question d'arbitrage sur une décision déjà prise ;
- **aucune** suite relancée sans modification susceptible d'affecter son
  résultat ;
- analyses et preuves conservées hors dépôt, jamais supprimées.

**Un seul verdict de clôture définitive est prononcé** : celui du §1.
