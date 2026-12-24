# RAPPORT CONSOLIDÉ UNIQUE — BLOCS 1 ET 2

**Pronostic Hippique — `com.racepredictor.predict`**
**Version 9.94.0+184**

| | |
|---|---|
| Date de clôture | 22/12/2026 — **actualisée le 23/12/2026** (§12 à §14) |
| Commit validé | `45735e8c37e89a705e7d38c6048f3184829fbcf8` (23/12/2026) · précédent : `e6b91c373b6570c0765544584b3d74d39e3c52c9` (22/12/2026) |
| Branche | `main` |
| Flutter / Dart | 3.35.4 / 3.9.2 (**figés**, aucune mise à niveau) |
| Registre détaillé | `docs/SUIVI_E10_RENFORCEE_CHANTIER56.md` (§ « CLÔTURE DÉFINITIVE DES BLOCS 1 ET 2 — révision 23 » ; **§12 « MANDAT DU 23 DÉCEMBRE 2026 »**) |

> Ce document est le **rapport consolidé unique** des BLOCS 1 et 2. Il intègre
> l'ensemble des améliorations de l'audit du 22 décembre **et** la clôture
> technique du 23 décembre (sections §12 à §14, ajoutées sans rien retrancher
> des sections §1 à §11, qui restent intégralement lisibles).
>
> ⚠️ **Le corps des sections §1 à §11 décrit l'état du 22/12/2026** (commit
> `e6b91c3`, 546 suites) et n'est **pas** réécrit. Les chiffres à jour sont
> ceux de **§13** : commit `45735e8`, **563 suites**.

`[DÉCLARÉ]` Les sections §12 à §14 sont **exclusivement documentaires** : aucun
fichier de `lib/` ni de `test/` n'a été modifié pour les produire.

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

`[MESURÉ]` Classification des **47 fichiers** de `empreintes.tsv` **au 22/12/2026** :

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

> ⚠️ **Actualisation du 23/12/2026 — voir §12.1.** La classification ci-dessus
> est conservée comme état historique du 22/12. La classification **à jour** est
> **36 strictement conformes + 11 évolués + 0 absent** ; les 2 fichiers
> supplémentaires sont `lib/screens/ia_performance_screen.dart` et
> `test/a4_lot2_restauration_reset_test.dart`.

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

> ⚠️ **Chiffres du 22/12/2026.** Les chiffres **à jour** (23/12/2026) sont en §13.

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

---

## 12. MANDAT DU 23 DÉCEMBRE 2026 — CLÔTURE TECHNIQUE

**Commit de référence** : `45735e8c37e89a705e7d38c6048f3184829fbcf8`
**TREE** : `c68d40c939ba6aebbdc71e1107a0014ec874d805`
**Branche** : `main` (unique) · **24 commits locaux** depuis `origin/main`
(`21d951a67b85644b58774e9c49ec7e55299f8d50`), poussés en **un seul push final**.

`[DÉCLARÉ]` Cette section **ne réécrit** aucune des sections §1 à §11 : elle les
complète. Le détail par mécanisme est au
`docs/SUIVI_E10_RENFORCEE_CHANTIER56.md` **§12**.

### 12.1 Les 47 chemins — classification à jour

`[MESURÉ]` Manifeste conservé : `/home/user/audit_22dec/empreintes.tsv`
(1 en-tête + 47 chemins), avec `changements.patch` (226 981 octets) et
`Audit_Blocs_1_2_revision_22dec_c5eca86.md` (113 427 octets).

| Constat | Nombre |
|---|---|
| Chemins présents dans le dépôt | **47 / 47** |
| Strictement identiques au candidat ChatGPT | **36** |
| Évolués | **11** |
| Absents | **0** |
| Écarts du **paquet** de référence | **0** |
| Nouveaux tests (4 fichiers) | **38 tests — 38 réussis** |
| Programmes scientifiques présents | **2** (`controle_decisions_v6.py`, `validation_d4_appariee.py`) |

`[MESURÉ]` `verifier_lot.py apres` (script d'origine, non modifié) rend
**exactement 11 écarts** — les 11 fichiers évolués, aucun autre ; le paquet
lui-même est intact.

**Les 11 évolués, et la nature exacte de l'écart** (comparaison directe
candidat ↔ HEAD, sans attribution commit par commit) :

| # | Fichier | Écart |
|---|---|---|
| 1 | `lib/services/laboratoire/lecture_cohorte_probabilites.dart` | **cosmétique** (accolades) |
| 2 | `lib/services/recherche/recalibration_dynamique.dart` | **cosmétique** (accolades) |
| 3 | `lib/services/recherche/raccordement_seuils_d4.dart` | **cosmétique** (accolades) |
| 4 | `lib/services/ia_pronostic_engine.dart` | **raccordement** (5 lectures → `poidsEffectifsServisPour` ; repli `defaut()` → `poidsInitiauxV6()`) |
| 5 | `lib/services/ia_audit_cache_service.dart` | **correction** (écriture par champ + fusion par identité) |
| 6 | `lib/services/coordinateur_resynchronisation_ram.dart` | **correction** (poids servis, 3 états vierges, `comparerPoidsIa` pure) |
| 7 | `lib/services/ia_memory_service.dart` | **correction** (ventilation par producteur, paire atomique, chaîne par zone) |
| 8 | `lib/screens/ia_performance_screen.dart` | **correction** (aucune cote de secours, `jourCivil`, horloge injectable, source `suivi_ia`) |
| 9 | `test/a4_lot2_restauration_reset_test.dart` | **périmètre 108 → 127 + garde anti-dérive A4-T7-0** |
| 10 | `test/audit/poids_initialisation_effective_test.dart` | **ajout pur** (0 ligne retirée ; 7 → 8 tests) |
| 11 | `test/services/v6_s63_cadence_hebdomadaire_test.dart` | **montage favorable additif** ; corpus anti-prédictif conservé |

`[DÉMONTRÉ]` Pour les 3 fichiers cosmétiques, une normalisation retirant
commentaires, espaces et accolades donne une empreinte **identique** : aucune
instruction, constante ou formule ne diffère.

`[DÉCLARÉ]` **La conformité d'empreinte n'est pas une preuve de raccordement.**
Le raccordement est établi par les témoins (§12.3).

### 12.2 Résolution de l'interblocage inter-zone

`[MESURÉ]` Six `TimeoutException` de dix minutes, **sans aucun échec
d'assertion**, chaque fichier passant seul : `l2_1_calendrier_l0_test.dart`
(L2-1.4b, L2-1.7a, L2-1.7b), `l2_2_detail_l0_test.dart` (L2-2.4, L2-2.5),
`l2_4_1_memoire_ia_l0_test.dart` (L2-4.1).

`[DÉMONTRÉ]` **Cause** : dans `dart:async`, la propagation d'un `Future` est
planifiée sur la zone de sa **source** (`_Future._zone.scheduleMicrotask`,
`future_impl.dart` l. 542, 576, 689, 803, 831 ; `_Future._zone` l. 352). Le
champ `_chainePaireStats`, initialisé à la construction par
`Future<void>.value()`, héritait de la zone FakeAsync du **premier** test ; un
test ultérieur le réutilisait et sa continuation était planifiée dans une zone
**morte**.

`[MESURÉ]` **Correctif** : création **paresseuse** de la chaîne dans la zone de
l'appelant + garde d'identité de zone (`_zoneChainePaireStats`), remise à `null`
dans `resetPourTest()`. Aucune garantie de concurrence modifiée ; aucun code de
production spécifique à FakeAsync.

`[MESURÉ]` **Témoin permanent** `test/mandat2312_chaine_paire_cycle_de_vie_test.dart`
(8 tests) : **bloque sur l'ancien code (EXIT=124)**, **8/8** sur le correctif.
Les trois fichiers fautifs réunis : **36/36 dans trois ordres différents**.

### 12.3 Garanties démontrées par témoin (contrôle §4 du mandat)

`[MESURÉ]` **112 tests ciblés, 112 réussis** : 13 fichiers `mandat2312_*.dart`
**+** `f2_gains_tardifs_decision_test.dart` (12 tests).

| Domaine | Témoin | Tests |
|---|---|---|
| Ventilation persistante par producteur | `mandat2312_ventilation_persistante_test.dart` | 11 |
| Garanties de ventilation (aucun effacement croisé) | `mandat2312_ventilation_garanties_test.dart` | 9 |
| Paire atomique (capture commune, génération) | `mandat2312_paire_atomique_test.dart` | 6 |
| Réconciliation (R1→R7, retrait d'agrégat périmé, R7 octet pour octet) | `mandat2312_reconciliation_garanties_test.dart` | 7 |
| Témoin financier consolidé (coupure entre les deux écritures) | `mandat2312_temoin_financier_consolide_test.dart` | 4 |
| **Chaîne financière 20 € / 14 € / −6 € / −30 % ROI** | `mandat2312_chaine_financiere_consolidee_test.dart` | 10 |
| Cycle de vie de la chaîne de sérialisation | `mandat2312_chaine_paire_cycle_de_vie_test.dart` | 8 |
| Plus aucune cote de secours (gain non établi = indéterminé) | `mandat2312_gains_etablis_test.dart` | 10 |
| **Cache des quatre onglets** (C1→C6, 24 permutations) | `mandat2312_cache_audit_quatre_onglets_test.dart` | 6 |
| **Classement** « Plus rentable » (R1→R4) | `mandat2312_classement_plus_rentable_test.dart` | 4 |
| **Badges** (chaîne complète, 4 consommateurs) | `mandat2312_badges_chaine_complete_test.dart` | 9 |
| **Filtres de période** (vrai widget) | `mandat2312_filtres_periode_widget_test.dart` | 5 |
| **Périmètre des clés 127** (égalité ensembliste bidirectionnelle) | `mandat2312_perimetre_des_cles_test.dart` | 11 |
| **B1-T12 Accepter / Refuser** (persistance + relecture disque) | `f2_gains_tardifs_decision_test.dart` | 12 |

`[MESURÉ]` **Comportement d'un consommateur face à un agrégat périmé** :
`R5` démontre qu'une paire **divergente** est **signalée** lorsque la réparation
**et** le retrait sont impossibles ; `R4` démontre le **retrait** effectif d'un
agrégat périmé quand l'écriture est refusée. Le consommateur n'exploite donc
jamais un agrégat non réparable sans que l'état divergent soit exposé.

### 12.4 Compteurs — réconciliation des 191 lignes hors JSON

`[MESURÉ]` `compter.py` **non modifié**, sur le journal **original**
(`/tmp/suite_machine.jsonl`, 11 771 796 octets, 60 019 lignes) :
compteurs justes, **191 lignes hors JSON**, **EXIT = 1 non masqué**.

`[DÉMONTRÉ]` Copie dérivée sans ces 191 lignes → compteurs **strictement
identiques**, **EXIT = 0**. Classification exhaustive : **97**
`Shell: [EloService/isolate] ✅ …` + **94** `Shell: [CoteTracker/isolate] ✅ …`,
toutes contenant `✅`, **0 suspecte** ⇒ **aucun événement machine perdu ou
corrompu**. Le même phénomène existe dans la suite de référence
`suite_finale2.jsonl`, aux mêmes positions : **antérieur, non régressif**.

`[DÉCLARÉ]` **Réserve explicite** : réconciliation conforme **sous réserve de la
pollution de stdout** par ces deux services. Aucune correction générale des
journaux de production n'est engagée pour ce seul motif.

---

## 13. VALIDATION GLOBALE — ÉTAT DÉFINITIF DU 23/12/2026

`[MESURÉ]` `flutter test --machine` sur `45735e8` → **EXIT Flutter = 0**.

| Grandeur | Valeur |
|---|---|
| Fichiers de tests attendus / retrouvés | **563 / 563** |
| Identifiants enregistrés | **8 586** |
| Identifiants internes (`hidden`) | **780** |
| Tests visibles | **7 806** |
| Tests visibles réussis | **7 805** |
| Tests visibles ignorés | **1** — `a26_coexistence_bareme_test.dart` → `A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION]` |
| Échecs | **0** |
| Erreurs | **0** |
| Timeouts | **0** |
| `done.success` | **`true`** |
| Analyse statique | **84 diagnostics · 0 erreur · 0 avertissement** (84 `info` historiques) |

`[MESURÉ]` Aucun fichier de `lib/` ni de `test/` n'a été modifié depuis cette
validation : elle reste donc **valide pour l'état livré**. Les seules
modifications postérieures sont **documentaires** (`docs/`), plus les journaux
de preuve de `logs/`.

---

## 14. APK UNIVERSELLE SIGNÉE — 23/12/2026 ET CLASSEMENT DES PREUVES

### 14.1 APK

`[MESURÉ]` Compilée depuis l'arbre **propre** au commit `45735e8`
(`flutter build apk --release`, `assembleRelease`, **EXIT 0**, 167,0 s).

| Contrôle | Valeur |
|---|---|
| Taille | **76 095 941 octets** (76,1 Mo) |
| SHA-256 | `e087255c824aff174a852f4989f7458be8873f9ba2fb659ccf73e953149b26a4` |
| Signature | `apksigner verify` → **`Verifies`**, schéma **v2**, **1 signataire** |
| Certificat SHA-256 | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` — **identique au registre historique** |
| Clé | RSA 2048 |
| ABI | `arm64-v8a`, `armeabi-v7a`, `x86_64` |
| `applicationId` | `com.racepredictor.predict` |
| Version | **9.94.0**, `versionCode` **184** |
| `minSdk` / `targetSdk` | 24 / 36 |
| Commit source | `45735e8c37e89a705e7d38c6048f3184829fbcf8` |

`[DÉCLARÉ]` ⚠️ L'APK du **22/12** (§10 : 75 997 637 octets, SHA-256
`45048a7b…`) est **périmée** et n'est **pas** la livraison : elle a été
compilée sur le code d'avant les correctifs du 23/12. La livraison est
l'APK du §14.1 ci-dessus, **jamais réutilisée d'un build antérieur**.

### 14.2 Classement impératif des preuves

**A — Corrections techniques démontrées** (`[MESURÉ]`, chacune avec témoin) :
interblocage inter-zone ; écriture par champ du cache d'audit ; suppression de
la cote de secours ; jour civil aux changements d'heure ; ventilation par
producteur ; paire atomique ; réconciliation et retrait d'agrégat périmé ;
périmètre des clés 127 et garde anti-dérive ; resynchronisation RAM sur poids
servis ; ordre rétabli de `_finPublicationV6`.

**B — Améliorations mathématiques et statistiques démontrées** (`[MESURÉ]`,
sections §7 et G.64 → G.70) : calibration réestimée servie par tous les
chemins ; Tiercé partiel ≠ Trio réel ; β/Platt/évaluation et leurs dix
contre-épreuves ; effectif réglementaire unique ; domaine de validité du
recalage Platt ; instantané, génération et persistance de la recalibration ;
γ réestimé, empreinte v2, cotes PMU dans la matrice 3×4.
**Mécanismes protégés intacts** : 19 critères et 19 pondérations brutes
**Σ = 1,26** projetées à **Σ = 1,00** ; cascade décisionnelle unique ; 7 seuils
D4 ; formule S **β = 1, λ = 0** ; 18 coefficients externes non activés ;
`kPurgeE1CActivee = false` ; `_maxPronostics = 600` ; `_maxPronosticsAge = 90` ;
ELO ; moteurs financiers PMU officiels ; notifications + déduplication +
persistance native R21 ; échéances T0 / T−10 ; compatibilité des sauvegardes ;
formules de gain ; plancher de 2 000 ; archives T0 ; liste fermée R-13.1.

**C — Performances prédictives : comparaison avant/après NON RÉALISÉE.**
`[NON MESURABLE]` dans ce périmètre. Aucune affirmation de gain prédictif
n'est avancée nulle part dans ce document.

**D — Réserves et travaux scientifiques non encore validés.** L'**audit
scientifique approfondi de clôture** des BLOCS 1 et 2 **n'est pas terminé** ;
il fera l'objet d'une consigne ultérieure déjà préparée. La **réserve de
pollution stdout** (§12.4) subsiste. **BLOC 3 non entamé.**

### 14.3 Discipline de clôture

`[DÉCLARÉ]` Respectés : aucun nouveau sous-chantier ; aucune branche secondaire ;
aucun ZIP de contrôle ; aucun `git reset`, aucune réécriture d'historique,
aucun `git push --force` ; aucun retour à un commit antérieur ; aucun secret
dans le dépôt public ; aucune suppression de preuve, de journal ou de
sauvegarde ; aucune question d'arbitrage sur une décision déjà prise ;
**aucune modification de mécanisme IA, mathématique ou financier protégé** ;
**aucun test affaibli, supprimé ou ignoré**.

---

## 15. CLÔTURE DES INVESTIGATIONS P ET H — MANDAT DU 24 DÉCEMBRE 2026

`[DÉCLARÉ]` Section **exclusivement documentaire**, ajoutée **en ajout seul**.
Aucun fichier de `lib/` n'a été modifié par les investigations P et H.
Aucun seuil, multiplicateur, poids ni barème du critère H n'a été touché.
Aucune réécriture d'ancienne version n'a été produite. Les deux sondes
temporaires de rejeu (`test/_rejeu_h_test.dart`, `test/_ech_h.json`) ont été
**supprimées** ; elles n'ont jamais été commitées.

### 15.1 CRITÈRE P — qualification des mesures (poids effectifs réellement servis)

`[MESURÉ]` **Explication des deux concordances apparemment contradictoires**

Les deux valeurs proviennent du **même** calcul `concordance(x, M, Y)` de
`outils/recherche_math/rm_lib.py` (P(gagnant > perdant) + 0,5·P(égalité), IC 95 %
par grappes de jours), sur des **périmètres différents** :

| Périmètre | Courses | Concordance `poidsRel` | IC 95 % |
|---|---|---|---|
| **Toutes courses** | 2 534 | **0,4707** | [0,4618 ; 0,4796] |
| **Galop seul** | 1 242 | **0,4402** | [0,4234 ; 0,4576] |
| **Trot seul** | 1 292 | 0,5000 | [0,5000 ; 0,5000] |

`[MESURÉ]` Le **trot** est **exactement neutre** (0,5000, IC dégénéré) : le
critère y est **constant à 50,0** (poids porté non renseigné au trot). La valeur
0,471 de `10_criteres.log` est la concordance **toutes courses** ; 0,440 est la
même mesure **restreinte au galop**. Détail par période (galop : 0,4474
apprentissage / 0,4249 épreuve ; toutes courses : 0,4737 / 0,4645).
**Aucune contradiction** : deux périmètres, une seule mesure.

`[MESURÉ]` **Coefficient θ V6 négatif**

`IaMemoryService.kThetaInitialV6` (l.5926) :
`poidsRel = -0,005533`, `distSpec = -0,003694` — estimés sur le corpus X1.

`[MESURÉ]` **Poids effectif 0,005224 et mécanisme exact du plancher**

Enchaînement mesuré (4 étapes, aucune interprétation) :

1. **θ appris négatif** : `kThetaInitialV6['poidsRel'] = -0,005533`.
2. **Projection positive normalisée** : `poidsPositifsNormalises`
   (`v6_estimateur.dart:462`, `variantes_mathematiques.dart:221`) applique
   `c > 0 ? c : 0.0` → le critère tombe à **0** (annulé, pas négatif).
3. **Plancher de projection** : `IaPoidsAdaptatifs.projeter()`
   (`ia_memory_models.dart:1279`) clip sur `bornesIndividuelles()`
   (`poidsRel [0,005 ; 0,07]`, `distSpec [0,005 ; 0,18]`) → **plancher 0,005**,
   tracé `NÉGATIF … → plancher`.
4. **Renormalisation** (`_remplirGroupe`, budgets `kPartEnrichieMin..Max`) →
   poids **effectivement servi** : **`poidsRel = distSpec = 0,005224`**
   (somme des 19 poids = 1,000000 ; `cote = 0,349998`, `elo = 0,100000`,
   `forme = 0,064819`).

`[DÉMONTRÉ]` **Réponse à la question posée** : la réduction de l'influence du
critère résulte de **leur combinaison** — (a) **l'apprentissage V6** produit un
θ **négatif**, (b) la **normalisation positive** l'annule, (c) le **plancher de
projection** lui rend 0,005, (d) la **renormalisation** le porte à 0,005224.
Aucune des trois étapes prise seule ne suffit.

`[MESURÉ]` **Distinction coefficient initial de référence ↔ poids effectif servi**

| Grandeur | `poidsRel` | `distSpec` | Nature |
|---|---|---|---|
| Poids brut `defaut()` | 0,030000 | 0,080000 | table brute historique (Σ = 1,26) |
| Poids enregistré dans `criteres.jsonl` | **0,021818** | **0,058182** | instantané d'extraction (Σ = 1,00, **une seule empreinte** sur 2 534 courses) |
| Coefficient θ V6 | −0,005533 | −0,003694 | estimation, **non servi** |
| **Poids effectif servi** | **0,005224** | **0,005224** | ce que le moteur utilise réellement |

`[MESURÉ]` **Gain de neutralisation avec les poids effectifs de production**

| Comparaison (épreuve) | Δ log-loss | IC 95 % | Verdict |
|---|---|---|---|
| Neutraliser (50 partout) vs production — **847 courses** | **−0,00012** | [−0,00036 ; +0,00011] | **IC inclut zéro** |
| Idem, galop seul (400) | −0,00031 | [−0,00071 ; +0,00016] | IC inclut zéro |
| Inverser vs production | −0,00023 | [−0,00070 ; +0,00025] | IC inclut zéro |
| Inverser vs neutraliser | −0,00011 | [−0,00034 ; +0,00013] | IC inclut zéro |

`[MESURÉ]` ΔTOP1 = **+0,00 pt**. À comparer à l'ancien chiffre −0,00094
[−0,00166 ; −0,00021] obtenu avec le poids du corpus (0,02182) : avec le poids
**réellement servi** (0,005224), **la neutralisation n'apporte aucun gain
significatif**.

`[DÉCLARÉ]` **Décision** : en l'absence de gain supplémentaire démontré, le
**mécanisme de production actuel est conservé** — aucune modification.

### 15.2 CRITÈRE H — rejeu ciblé, branches effectives et limite de traçabilité

`[MESURÉ]` **Aucun extrait ne conserve la branche empruntée**

| Source | Champs présents | Branche H |
|---|---|---|
| `corpus/extraits/criteres.jsonl` (2 534 lignes) | `categorie, distance, key, partants, piste, poids, type` + partant : `num, nom, cote, musique, record, gains, poidsKg, placeDepart, joursRepos, statsJockey, statsHippo, statsEntr, eloRating, eloNb, musDist, scoreIA, rang, crit` | **absent** (0 clé de branche) |
| `corpus/extraits/jeu.json` (30 378 partants) | idem sans `musDist` | **absent** |
| `corpus/admissible/manifest.json` (2 614 entrées, 24 clés) | métadonnées course | **aucune version ni SHA de moteur** |

`[MESURÉ]` **Aucune métadonnée de version/SHA du moteur d'extraction** :
ni `manifest.json`, ni `resultats/04_extraction.log`, ni
`test/recherche/extraction_corpus_recherche_test.dart` n'en écrivent. Le
dossier `corpus/extraits/` ne porte que des empreintes de **fichiers**
(`criteres.jsonl` = `0225f584…`), pas de code. **La provenance exacte du
moteur ayant produit `criteres.jsonl` n'est donc pas identifiable.**

`[MESURÉ]` **Branches effectives (rejeu fidèle de la règle sur les 30 378 partants)**

| Branche | Effectif | Part |
|---|---|---|
| **1 — musique distance spécifique** (±100 m) | **22 324** | **73,49 %** |
| **2 — record → vitesse** | **0** | **0,0000 %** |
| **fallback — `scoreForme × 0,90`** | **8 054** | **26,51 %** |

`[DÉMONTRÉ]` **La branche vitesse est théoriquement accessible mais jamais
utilisée sur ce corpus** : `record` n'existe **jamais** sans `musDist`
(10 391 « les deux », 0 « record seul ») et, parmi les 10 391 partants portant
un record, la **branche 1 est prise dans 100,00 %** des cas. Répartition
branche 1 : Plat 7 206, Haies 1 357, Steeple Chase 704, Attelé 10 955,
Monté 2 001, Cross 101.

`[MESURÉ]` **Seuils de vitesse par discipline** (`criteres.jsonl`, `record` parsé)

| Discipline | n | médiane (m/s) | ≥ 13,0 | ≥ 8,5 |
|---|---|---|---|---|
| Plat | 4 766 | 15,99 | **100,0 %** | 100 % |
| Haies | 699 | 13,83 | 93,3 % | 100 % |
| Attelé | 3 727 | 13,30 | 76,1 % | 100 % |
| Monté | 786 | 13,33 | 80,3 % | 100 % |
| Steeple Chase | 365 | 13,23 | 66,6 % | 100 % |
| Cross | 48 | 12,78 | 33,3 % | 100 % |

`[DÉCLARÉ]` **Les cinq partants précédemment cités ne sont pas représentatifs** :
la branche vitesse n'ayant été prise **aucune fois** sur 30 378 partants, il
n'existe pas d'« utilisateurs de la branche vitesse » à échantillonner.

`[MESURÉ]` **Rejeu par le moteur réel** (`IaPronosticEngine.extraireScoresCriteres`,
échantillon 600 partants : 400 avec `musDist`, 200 sans)

| Rejeu | Scores reproduits | Écarts |
|---|---|---|
| **Moteur actuel (V-M3)** | **425 / 600** | **175** |
| **Lecture historique figée v9.92** (`lecture_musique_v992.dart`) | **404 / 600** | 196 |

`[MESURÉ]` **Ni l'une ni l'autre lecture ne reproduit intégralement les scores
historiques.** Exemples d'écarts (moteur actuel) : `01102026_R4C1` md
`2400:4p,2400:1p,2400:0p` obtenu 65,5620 / attendu 80,2222 ; `01102026_R1C1`
md `3500:5s,3700:2s` obtenu 72,2222 / attendu 40,0000.

`[HYPOTHÈSE]` **Non démontrée** : l'écart pourrait relever d'une lecture de
musique ou d'un barème différents au moment de l'extraction, d'une
ré-extraction contemporaine de `musDist` (le champ conservé n'est pas
nécessairement celui utilisé au scoring), ou d'un autre état de poids. **Le
rapport ne conclut à aucune de ces causes.** Le seul élément **mesuré** est
que le vecteur de poids **enregistré** dans `criteres.jsonl` (une seule
empreinte sur 2 534 courses : `distSpec = 0,058182`, `poidsRel = 0,021818`,
Σ = 1,00) **diffère** du vecteur **effectivement servi** aujourd'hui
(`distSpec = poidsRel = 0,005224`) — ce qui établit que l'extraction a eu lieu
dans un **état de poids antérieur**, sans permettre d'identifier la formule.

`[DÉCLARÉ]` **Limite scientifique documentée et clôture**

- **Impossibilité de valider intégralement le rejeu historique** : ni la
  branche, ni la version de moteur, ni le `musDist` tel qu'utilisé au scoring
  ne sont conservés. Le rejeu **ne peut pas** être opposé aux scores historiques.
- **Données nécessaires à une future expérimentation reproductible** (à
  consigner dès l'extraction, sans nouvelle architecture de stockage) :
  1. `brancheH` effectivement empruntée par partant (`1` / `2` / `fallback`) ;
  2. `musiqueDistanceSpecifique` **telle qu'extraite au moment du scoring**
     (et non une ré-extraction contemporaine) ;
  3. `distanceUtilisee`, `vitesseCalculee`, `seuilApplicable`,
     `multiplicateurApplique`, `scoreHFinal` ;
  4. provenance et admissibilité temporelle de chaque entrée de musique ;
  5. **SHA du commit** et `versionFormule` du moteur au moment de l'extraction.
- **Aucune reconstruction artificielle** n'a été produite. **Aucun seuil,
  multiplicateur, poids ni barème du critère H n'a été modifié.**
- `[DÉCLARÉ]` **Le moteur actuel n'est pas déclaré erroné** par cette limite :
  elle est une limite de **traçabilité**, pas une preuve d'erreur.
- `[DÉCLARÉ]` Ces constats sont **conservés** pour la contre-expertise de janvier.

### 15.3 Qualification des derniers consommateurs statistiques internes

`[MESURÉ]` Recherche exhaustive (0 occurrence en dehors des sites listés) :

| Grandeur | Occurrences | Consommateurs | Conséquence |
|---|---|---|---|
| `precisionIA` | 31 dans `lib/` — **0 dans `lib/screens/` et `lib/widgets/`** | écriture (`ia_memory_service.dart` 4556, 4859, 4977, 5343, 5518, 7405, 9132) ; lecture `l.8455` (copie) ; sérialisation `l.522/573` | **aucune décision** : 0 comparaison, 0 seuil, 0 `if`, 0 `clamp` sur `precisionIA`. **Innocuité démontrée** |
| `bestScore` | local à chaque fonction (4 sites `ia_memory_service`, 6 `home_screen`) | alimente `scoreCriteres` de `calculerPrecision` et un tri d'affichage | **aucun effet de bord** ; simple max locale |
| `_tauxReussite` (`ia_personality_service.dart`) | 4 sites | `forme` (l.349-352) → affichage `profile_profil_tab.dart:117` | **affichage dérivé** : `IaForme` change de libellé, jamais la décision de paris |
| `tauxFavoriGagnant` (`IaStats`) | 9 sites | `IaForme`, tuiles `ia_performance_screen` 1620, bandeau 1140 (gardé `hasData` → `~33 %`), `ia_tab_stats.dart:197` | **gardé** (`hasData` / `coursesAvecResultat == 0 ? 0 : …`) |

`[MESURÉ]` Réserve **déjà consignée** et **sans effet sur une décision** :
`ia_personality_service.mettreAJourStats` est appelé depuis
`profile_profil_tab.dart:122` **sans garde** — à 0 course résolue,
`_tauxReussite = 0` donne `IaForme.prudente` (« Prudente 🤔 ») dans le profil.
`[DÉCLARÉ]` Ce point est **cosmétique** (libellé d'humeur), **n'entre dans
aucune décision**, et n'a **pas** été modifié dans ce mandat (aucune
modification de `lib/` pour P/H). Il est consigné pour un mandat ultérieur.

### 15.4 Laboratoire IA — distinction panneau expérimental ↔ simulations comparatives complètes

`[MESURÉ]` Deux objets distincts, souvent confondus :

| Objet | Ce qui est prouvé | Preuves |
|---|---|---|
| **Panneau de variantes expérimentales** (4 variantes : ELO centré, positions musique, proba victoire, proba placé) | Il est **atteignable** depuis l'écran, il **affiche la sortie directe** du module de recherche, les paramètres saisis sont **consommés**, il **n'écrit aucun poids/seuil**, et **aucun service de décision n'importe** `variantes_mathematiques` | `mandat2312_tg98_variantes_experimentales_test.dart` (V3, V4) ; `mandat2312_tg101_labo_variantes_raccordement_reel_test.dart` (R1→R5) |
| **Simulations comparatives complètes** (6 blocs = avant/après × 3 périodes : total, 30 j, 7 j) | Les 6 blocs sont **toujours produits**, la référence « avant » est **recalculée à multiplicateurs neutres** (NA-14), TOP3/TOP5 = part des n premiers arrivés dans les n places (NA-15), le filtre de confiance du backtesting reste utilisable | `test/services/e10_pc11_laboratoire_test.dart` (L-01→L-06, NA-14, NA-15) ; `s7_filtre_confiance_temporalite_test.dart` §7.4/§7.5 (6 blocs × 3 périodes, capacités préservées) ; `e10_pc10_effectifs_test.dart` (EF-01→EF-04) ; `mandat2312_tg102_labo_filtre_obstacle_test.dart` (a→f) |

`[DÉCLARÉ]` **La validation du panneau expérimental (TG98/TG101) ne vaut pas
validation des simulations comparatives complètes**, et réciproquement : les
preuves sont distinctes, portées par des fichiers distincts. Les deux familles
sont **toutes vertes** dans la suite complète (voir §16).

`[MESURÉ]` Le module de recherche (`recherche/variantes_mathematiques.dart`,
`v6_estimateur.dart`) est **isolé** : aucun service de décision ne l'importe
(garde TG98-V4 / TG101-R5, vérifiée).
