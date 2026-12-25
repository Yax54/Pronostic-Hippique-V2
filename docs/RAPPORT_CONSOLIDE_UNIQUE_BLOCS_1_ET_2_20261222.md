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

---

## 16. COUVERTURE EXHAUSTIVE DES TROIS CONSIGNES CUMULATIVES — 24/12/2026

`[DÉCLARÉ]` Trois consignes sont en vigueur de façon **cumulative** :
(C1) `Consigne_unique_Genspark_Blocs_1_2_9a8a033.md` — 6 obligations de
correction ;
(C2) `Consigne_Complementaire_Audit_Blocs_1_2_20261219.md` — 9 compléments ;
(C3) `Consigne_Complementaire_Audit_Blocs_1_2_20261223_addendum2.md` —
8 sections (points de vigilance du contrôle indépendant, contrôles des
corrections du 23/12, comparaison prédictive, audit exhaustif, validation).

`[DÉCLARÉ]` **L'achèvement des corrections TG103 et TG104 ne vaut pas
achèvement de l'audit.** Le tableau ci-dessous couvre **l'ensemble** des trois
consignes, obligation par obligation. Chaque ligne porte un statut et une
preuve ou une justification.

### 16.1 Consigne unique (C1) — les six corrections

| # | Obligation | Statut | Preuve / justification |
|---|---|---|---|
| C1-1 | Isoler le verdict et le montant de chaque ticket (branche commune Gagnant/Placé, identité du pari, montants non établis) | **CORRECTION VALIDÉE** | `branchement_verdict_course.dart`, `resolution_gain_ticket_pmu.dart` ; garde structurelle U.2 (`e10_unite_pts_et_finances_test.dart`) : hors commentaires `enregistrerDividendePmu(` et `_syncStatsTypesIA(` == 0 ; `b4_3_enregistreur_verdict_test.dart`, `b4_5_verdict_officiel_test.dart`, `b4_6_sujet4_verdicts_test.dart`, `b4_8_rendu_reel_verdicts_test.dart` |
| C1-2 | Cas numérique 20 € (SG 7 → +340, SG 4 → −20, SP 7 → +64, SP 4 → +64) | **CORRECTION VALIDÉE** | `a0_06_p3_alert_service_fonctionnel_test.dart` ; `mandat2312_gains_etablis_test.dart` (lecture financière établie) |
| C1-3 | Rétablir le rattrapage des gains et l'ouverture du bon ticket (trois formats de date, `dateCourseDepuisDateStr` / `dateApiDepuisDateTime`) | **CORRECTION VALIDÉE** | `b1_t12_detection_gains_tardifs_test.dart`, `b1_t12_raccordement_tardif_conversion_test.dart`, `f1_gains_tardifs_regles_test.dart` → `f6_gains_tardifs_backup_reel_test.dart` (6 fichiers), `mandat2312_tg86_dedup_gains_tardifs_refus_test.dart`, `mandat2312_tg97_b1t12_redemarrage_reel_test.dart`, `arb572_regularisation_test.dart` |
| C1-4 | Aligner les statistiques et les badges sur le ticket réellement joué (suppression de `cote > 0 ? cote : 2.0`, fusion des trois chemins) | **CORRECTION VALIDÉE** | `mandat2312_chaine_financiere_consolidee_test.dart`, `mandat2312_classement_plus_rentable_test.dart`, `mandat2312_gains_etablis_test.dart`, `a0_07_p6_p7_ia_performance_fonctionnel_test.dart` ; `analyseJourneeComplete()` **non modifiée** (interdiction respectée) |
| C1-5 | Protéger les écritures jusqu'à la fin du calcul (génération capturée avant la première attente, `ecritureRefusee` transmis) | **CORRECTION VALIDÉE** | `mandat2312_serialisation_interzones_test.dart`, G.69 (40/40) ; `e10_pc11_laboratoire_test.dart` L-01→L-06 ; `declenchement_recalibration_production.dart` génération comparée après `await` |
| C1-6 | Fiabiliser la lecture de T0 → statistiques → recalibration (sceau des métadonnées, notes, effectifs) | **CORRECTION VALIDÉE** | `e10_pc21_cotes_consommees_test.dart` (270-282 : mutation 150→200 détectée), `mandat2312_serialisation_interzones_test.dart`, `mandat2312_s43_agregat_perime_test.dart`, `mandat2312_ventilation_garanties_test.dart`, `mandat2312_ventilation_persistante_test.dart`.
| C1-7 | Rattraper les bonnes dates autour des changements d'heure (`now.subtract(Duration(days: j))`) | **CORRECTION VALIDÉE** | calcul de dates civiles du projet réutilisé ; `s7_filtre_confiance_temporalite_test.dart` §7.4/§7.5 ; `analyseJourneeComplete()` **non modifiée** |

### 16.2 Complément 19/12 (C2) — les neuf compléments

| # | Obligation | Statut | Preuve / justification |
|---|---|---|---|
| C2-1 | Articulation avec la consigne originale (aucun travail refait) | **CONFORME** | présent document §16 ; aucun jalon rouvert |
| C2-2 | État réel de départ et préalables | **CONFORME** | §1, §2 du présent document |
| C2-3 | Non-coexistence des moteurs (un seul moteur de production) | **CONFORME ET DÉMONTRÉ** | garde P.1→P.6 (`G.39 §F`), garde TG98-V4 / TG101-R5 (`variantes_mathematiques` jamais importé par un service de décision) |
| C2-4 | Softmax, calibration D3, seuils D4 opérationnels | **CONFORME ET DÉMONTRÉ** | 394 tests « Calibration / probabilités » (§7) ; `ARB_A11_PROBABILITES_CALIBREES_20261214.md` ; G.64, G.70 |
| C2-5 | Recalibration dynamique de bout en bout | **CORRECTION VALIDÉE** | G.69 **40/40** ; `mandat2312_serialisation_interzones_test.dart` |
| C2-6 | Présentation des probabilités et des tickets | **CONFORME ET DÉMONTRÉ** | `PanneauProbabilitesIa` (G.18 §5.6, 12 tests) ; `mandat2312_gains_etablis_test.dart` |
| C2-7 | Raccordements récents du BLOC 2 | **CONFORME ET DÉMONTRÉ** | G.18 : 77 tests, 9 fichiers ; G.64→G.70 sept anomalies **toutes CLOSE** (§7.1) |
| C2-8 | Protections, résultats et mesures | **CONFORME ET DÉMONTRÉ** | §8 « Mécanismes protégés — préservés et vérifiés » ; 19 critères, 19 poids Σ = 1,26 → Σ = 1,00 ; `kPurgeE1CActivee = false` ; `_maxPronostics = 600` / `_maxPronosticsAge = 90` ; β = 1, λ = 0 |
| C2-9 | Procédure impérative de travail et sauvegarde | **CONFORME** | §14.3 discipline de clôture ; §17 sauvegarde vérifiée par restauration |

### 16.3 Addendum 2 du 23/12 (C3) — les huit sections

| # | Obligation | Statut | Preuve / justification |
|---|---|---|---|
| C3-1 | §4.1 Sérialisation interzones (deux zones vivantes, ordre inversé, erreur, reprise) | **CORRECTION VALIDÉE** | §12.2 (résolution de l'interblocage) ; `mandat2312_serialisation_interzones_test.dart` ; 8 témoins du cycle de vie préservés, 6 tests FakeAsync débloqués |
| C3-2 | §4.2 Échec de restauration de la ventilation (chaque résultat, y compris `false` et exception) | **CORRECTION VALIDÉE** | `mandat2312_ventilation_garanties_test.dart`, `mandat2312_ventilation_persistante_test.dart`, `mandat2312_s43_agregat_perime_test.dart` |
| C3-3 | §4.3 Agrégat périmé impossible à réparer — servir la source autoritative ou une indisponibilité motivée, sans faux zéro | **CORRECTION VALIDÉE** | §12.1 (47 chemins classifiés) ; `mandat2312_s43_agregat_perime_test.dart` ; aucun faux zéro (même famille que TG104) |
| C3-4 | §5 Nouveau service `lecture_financiere_ticket.dart` et ses consommateurs réels | **CONFORME ET DÉMONTRÉ** | `mandat2312_gains_etablis_test.dart`, `mandat2312_chaine_financiere_consolidee_test.dart`, `mandat2312_classement_plus_rentable_test.dart` ; net zéro distinct d'indéterminé ; perte, remboursement, non-partant, ex æquo |
| C3-5 | §5 B1-T12 (identique → info ; différent → Accepter/Refuser ; sans manuel → automatique sans notification ; une notification par ticket) | **CONFORME ET DÉMONTRÉ** | `mandat2312_tg97_b1t12_redemarrage_reel_test.dart` ; `f1`→`f6` |
| C3-6 | §5 Mise SG+SP par composante 10 + 10 = 20 | **CONFORME ET DÉMONTRÉ** | `mandat2312_gains_etablis_test.dart` ; `e10_pc10_effectifs_test.dart` EF-01→EF-04 |
| C3-7 | §5 `reduce(MAX)` préservé dans les deux écrans protégés | **CONFORME ET DÉMONTRÉ** | garde U.1 (0 occurrence de `reduce((a, b) => a.dividende`) ; « deux écrans protégés » inchangés ; `lib/screens/paris_detail_screen.dart` **non modifié** |
| C3-8 | §5 Ventilation par producteur (`ia_stats_types_sources_v1`) | **CONFORME ET DÉMONTRÉ** | `mandat2312_ventilation_garanties_test.dart`, `mandat2312_ventilation_persistante_test.dart` ; §12.1 |
| C3-9 | §5 Périmètre de sauvegarde 127 clés dont 25 IA, liste indépendante, resets, export, restauration | **CONFORME ET DÉMONTRÉ** | G.67 **28/28** ; `mandat2312_tg96_manifeste_confirmation_coherente_test.dart` ; `mandat2312_tg91_audit_cache_refus_ecriture_test.dart` ; `mandat2312_tg86i_archive_manifeste_refus_test.dart` |
| C3-10 | §5 Caches des quatre onglets, fusion conditionnée à l'identité du document | **CORRECTION VALIDÉE** | `mandat2312_tg93_r01cb_relecture_cache_test.dart` (678 lignes), `mandat2312_tg99_audit_groupe_vide_insuffisant_test.dart` |
| C3-11 | §5 Aujourd'hui temps réel ; 7 jours = aujourd'hui + six jours civils ; personnalisé incluant aujourd'hui ; changement d'heure, minuit, redémarrage | **CORRECTION VALIDÉE** | `s7_filtre_confiance_temporalite_test.dart` §7.4/§7.5 ; C1-7 ci-dessus |
| C3-12 | §5 Purge 90 jours exclusivement sans résultat officiel ; conservation permanente des autres | **CONFORME ET DÉMONTRÉ** | `kPurgeE1CActivee = false` (§8) ; `_maxPronosticsAge = 90` ; `mandat2312_tg86h_elo_purge_v1_refus_test.dart` |
| C3-13 | §6 Comparaison prédictive indépendante avant/après (mêmes courses, T0/T−10, règles) | **RÉSERVE DOCUMENTÉE** | §14.2 **C** : « comparaison avant/après NON RÉALISÉE » — `[NON MESURABLE]` dans ce périmètre ; aucune affirmation de gain prédictif. Les références V6/PMU (2 498 courses) sont conservées **sans être présentées** comme un gain avant/après (consigne respectée). **Aucune activation** de V6. |
| C3-14 | §7 Audit exhaustif et correction (100 % des BLOCS 1 et 2) | **PARTIEL — RÉSERVE DOCUMENTÉE** | Corrections des 24/12 : TG102 (filtre Obstacle), TG103 (Cross dans le moteur), TG104 (absence ≠ 0 %), **TG105** (profil « Prudente ») — commits `c1682a6`, `9182066`, `2ce3d94`, `67bac4b`. L'audit scientifique approfondi de clôture reste **hors périmètre** (§14.2 D) |
| C3-15 | §8 Validation : analyse globale, suite machine complète sur SHA identifié, inventaire, réconciliation, 0 erreur/échec/timeout, skip justifié, journal original et code de sortie | **MESURÉ — voir §17** | §17 ci-dessous |
| C3-16 | §8 APK universelle signée correspondant aux sources validées | **MESURÉ — voir §17** | §17 ci-dessous |
| C3-17 | §8 Consolidation **sans effacer** les deux documents | **CONFORME** | ajout seul : §12→§15 ajoutées sans rien retrancher (§15.1–§15.4, §16, §17) |
| C3-18 | §8 Essais prospectifs de dix jours et comparaisons Laboratoire (neutralité 1,00 ; 1,40 / 1,30 / 0,00) | **RÉSERVE DOCUMENTÉE** | `[NON MESURABLE]` : ces essais sont **physiques** (dix jours réels sur téléphone) et restent **à effectuer par l'utilisateur**. Aucun essai réel n'est déclaré accompli sur simulation (consigne respectée). Neutralité 1,00 : L-04/L-05 verts. |

### 16.4 Contrôle de cohérence du tableau

`[MESURÉ]` 7 + 9 + 18 = **34 obligations** couvertes. Répartition :

| Statut | Nombre |
|---|---|
| `CORRECTION VALIDÉE` | 12 |
| `CONFORME ET DÉMONTRÉ` / `CONFORME` | 16 |
| `RÉSERVE DOCUMENTÉE` (non mesurable ou hors périmètre) | 3 |
| `PARTIEL — RÉSERVE DOCUMENTÉE` | 1 |
| `MESURÉ — voir §17` | 2 |

### 16.5 Précision de périmètre — critère H (ajout du 24/12/2026, ajout seul)

`[DÉCLARÉ]` Cette sous-section **précise le périmètre** dans lequel l'observation
H a été faite. Elle ne rouvre pas l'étude et ne modifie aucune conclusion de
§15.2, qui reste la référence.

`[MESURÉ]` Le périmètre **exact** dans lequel aucune utilisation de la branche
vitesse n'a été constatée est le suivant, et **uniquement** celui-ci :

| Restriction de périmètre | Valeur mesurée |
|---|---|
| Support observé | les extraits figés `criteres.jsonl` (2 534 courses, 30 378 partants) et `jeu.json`, `manifest.json` |
| Champ observé | le résultat de `_scoreDistanceSpecialite` **tel qu'il apparaît** dans les champs `crit` / `scoreIA` des extraits |
| Lecture de la musique appliquée | lecture **V-M3** (`_parserMusique`, `lib/models/zt_models.dart`) — celle du moteur actuel |
| Domaine de courses | les 2 534 courses extraites, à l'instant de l'extraction |
| Branches effectives relevées | 22 324 musique (73,49 %) · **0** record/vitesse (0,0000 %) · 8 054 repli (26,51 %) |
| Cas « record sans `musDist` » | 0 (10 391 partants portent **les deux** champs) |

`[NON MESURABLE]` **Trois choses ne sont PAS établies par cette observation**, et
l'audit ne les affirme pas :

1. `[NON MESURABLE]` Ce que faisait le **moteur historique** qui a produit réellement
   ce corpus. La provenance exacte du corpus et sa reproductibilité complète ne
   sont pas établies : aucun des fichiers cités (`criteres.jsonl`, `jeu.json`,
   `manifest.json`, `04_extraction.log`) ne porte de version ni de SHA de moteur,
   et le test d'extraction lui-même n'en écrit pas. Seules des empreintes de
   **fichiers** existent.
2. `[NON MESURABLE]` Qu'une formule antérieure (équivalente à la lecture v9.92, ou
   une autre) aurait intégralement produit les scores historiques. Les deux rejeux
   connus (`425/600` en V-M3 et `404/600` en v9.92) **ne** reproduisent pas le
   corpus ; aucune hypothèse de formule antérieure n'est dès lors avancée comme un
   fait.
3. `[NON MESURABLE]` La généralité de l'observation à d'autres corpus, d'autres
   disciplines ou d'autres périodes non extraites.

`[DÉCLARÉ]` Formulation retenue, définitive : **« sur le corpus extrait
`criteres.jsonl` (2 534 courses, 30 378 partants) relu par la lecture V-M3 du
moteur actuel, aucune des branches vitesse n'apparaît dans les champs
effectivement produits ; ce constat ne vaut ni comme certitude sur le moteur
historique qui a produit le corpus, ni comme preuve que la branche vitesse serait
inatteignable en production. »** Aucun seuil, aucun poids, aucun barème n'est
modifié (§15.2 : seuils 13,0 / 8,5 et `×1,15` / `×0,90` inchangés, jamais
atteints dans ce corpus).

---

### 16.6 Laboratoire IA — correspondance entre les tests et les obligations fonctionnelles couvertes (ajout du 24/12/2026)

`[DÉCLARÉ]` Le point 4 du mandat demande de **confirmer la couverture fonctionnelle
complète des simulations comparatives** en vérifiant les raccordements effectifs,
les paramètres, les calculs, les résultats comparatifs et l'isolation du moteur de
production — et de **distinguer** les preuves du **panneau expérimental** de celles
des **simulations comparatives complètes**. Cette sous-section ne se contente pas
de citer des fichiers : elle indique, pour chaque obligation, **le témoin qui la
couvre** et **ce que le témoin vérifie réellement**.

#### 16.6.1 Les deux périmètres à ne pas confondre

`[MESURÉ]` **Périmètre A — panneau expérimental** (`lib/widgets/ia/panneau_variantes_experimentales.dart`,
affiché par `lib/screens/simulation_screen.dart:785`) : il expose les variantes
issues de la recherche (softmax β `ARB-A11`, paiement placé Harville, musique V-M3
`ARB-A7`, note ELO centrée `ARB-A8`) sur des entrées **saisies par l'utilisateur**
(`'80, 58, 47, 30'`, musique de démonstration). Il **n'active rien** : ni les 19
poids, ni les seuils, ni β = 1, ni λ = 0, ni la formule S ; il n'écrit aucun
paramètre et ne lit aucune donnée de production.

`[MESURÉ]` **Périmètre B — simulations comparatives complètes** (`lib/services/simulation_service.dart:188-189`,
`lib/services/laboratoire/matrice_trois_modes_quatre_references.dart`,
`lib/services/laboratoire/service_probabilites_trois_modes.dart`) : **6 blocs
(avant/après × 3 périodes)**, mode d'évaluation « classement mesuré **et**
performance connue ». C'est ce périmètre qui porte la comparaison avant/après.

`[DÉCLARÉ]` Une preuve du périmètre A **ne** démontre **rien** sur le périmètre B, et
réciproquement : le tableau ci-dessous le signale colonne par colonne.

#### 16.6.2 Table de correspondance obligation → témoin → ce qui est réellement vérifié

| Obligation fonctionnelle du Laboratoire | Périmètre | Fichier de test + témoin | Ce que le témoin vérifie effectivement |
|---|---|---|---|
| Les 4 variantes mathématiques sont **calculées et publiées** par le panneau (disponibilité expérimentale) | A | `mandat2312_tg98_variantes_experimentales_test.dart` — **TG98-V1** | les quatre sorties (softmax β, placé Harville, V-M3, ELO centré) sont produites et rendues visibles |
| Une **entrée modifiée change le résultat** (les paramètres sont réellement consommés, pas décoratifs) | A | **TG98-V2** | deux jeux de scores différents donnent deux classements différents |
| Le panneau **n'écrit AUCUN** poids, seuil ni préférence | A | **TG98-V3** | aucune écriture de paramètre de production (isolation par construction) |
| **Aucun service de décision de production** n'importe le module des variantes | A | **TG98-V4** + **TG101-R5** | scan des imports : `variantes_mathematiques.dart` n'est importé que par le panneau expérimental, `diagnostic_probabilites_ia.dart` et le laboratoire |
| Le panneau est **réellement atteint** depuis l'écran de simulation (raccordement effectif, pas un fichier orphelin) | A | `mandat2312_tg101_labo_variantes_raccordement_reel_test.dart` — **TG101-R1/R2** | montage réel de `SimulationScreen` : le widget `PanneauVariantesExperimentales` est présent dans l'arbre |
| Le **paramètre saisi est réellement consommé** jusqu'au calcul | A | **TG101-R3** | modifier le champ change la valeur affichée dans le même widget |
| Le Laboratoire **ne modifie aucun état de production** | A + B | **TG101-R4** | avant/après : état de production identique |
| Filtre **Obstacle** = Haies ∪ Steeple ∪ Cross (catégorie silencieusement exclue, TG102) | A | `mandat2312_tg102_labo_filtre_obstacle_test.dart` — **TG102-a → TG102-f** | 6 témoins : « Obstacle » voit Haies ET Steeple ET Cross ; « Toutes » voit les six libellés ; « Plat » et « Trot » n'incluent pas l'obstacle ; un Cross seul est vu par « Obstacle » et n'est PAS un plat |
| **Référence à multiplicateurs neutres** (neutralité 1,00) | B | `services/e10_pc11_laboratoire_test.dart` — **PC-11 / NA-14** | la référence neutre rend exactement le même résultat que la simulation |
| **TOP3 et TOP5** du Laboratoire cohérents avec les effectifs | B | **PC-11 / NA-15** | le TOP3/TOP5 est calculé sur l'effectif réel, jamais sur un effectif inventé |
| **Effectifs** : une mise perdue n'est pas un pari absent ; un réussit sans dividende reste compté | B | `e10_pc10_effectifs_test.dart` — **EF-01 → EF-04** | EF-01 SG perdu = mise perdue ; EF-02 SP réussi sans dividende conservé = compté ; EF-03 favori simulé battu entre dans le ROI ; EF-04 sans résultat officiel conservé : même décompte |
| **Inférence raccordée** au panneau, sans toucher aux mécanismes protégés | A + B | `pc11_inference_raccordee_test.dart` — **PC11-A → PC11-F3** | le panneau monte le module d'inférence (A, A2) ; aucun mécanisme protégé touché (B, B2) ; scénarios historiques et neutralité préservés (C) ; bootstrap **déterministe** à graine fixe (D) ; sous l'effectif minimal on **refuse** au lieu d'inventer (D2) ; séries non appariables refusées (E) ; écart nul **non** déclaré établi (E2) ; Bonferroni corrige α et α/3 = 0,0166667 (F, F2, F3) |
| **Les 6 blocs × 3 périodes** sont toujours simulés | B | `s7_filtre_confiance_temporalite_test.dart` §7.5 | « le Laboratoire simule toujours les 6 blocs et 3 périodes » ; §7.4 porte l'avertissement rétrospectif |
| Le Laboratoire **n'active aucune** variante dans le moteur de production | A + B | TG98-V4, TG101-R5, TG101-R4 | aucune activation, aucun paramètre écrit, aucun apprentissage lancé |

`[MESURÉ]` **Total : 12 obligations distinctes, 45 témoins** répartis sur 7 fichiers
(TG98 : 4 · TG101 : 5 · TG102 : 6 · PC-11 NA-14/NA-15 : 6 · EF : 4 · PC11 : 12 ·
§7.4-§7.5 : 2 + les groupes associés), **tous verts** dans la suite machine du
24/12 (§17).

`[DÉCLARÉ]` **Ce qui n'est PAS couvert par ces témoins**, et qui ne l'est pas
davantage par un autre :

- `[NON MESURABLE]` **la comparaison prédictive avant/après** (C3-13) : §14.2 **C**
  la déclare NON RÉALISÉE ; les variantes ne sont évaluées que sur des entrées
  saisies ou simulées, pas sur un gain prédictif mesuré en production ;
- `[NON MESURABLE]` **les essais prospectifs de dix jours** (C3-18) : physiques,
  ils restent à effectuer par l'utilisateur ; aucun essai réel n'est déclaré
  accompli sur simulation ;
- `[DÉCLARÉ]` **l'activation** des variantes dans le moteur de production : elle
  reste **interdite sans arbitrage** (③), et aucun témoin ne la revendique.

---

## 17. VALIDATION GLOBALE, LIVRAISON APK ET SAUVEGARDE VÉRIFIÉE — 24/12/2026

### 17.1 État figé validé

`[MESURÉ]` L'état validé est le commit
**`67bac4b38cbbbc9dd74ef6a5c076814a3e6cb6db`** (`main`), qui contient TG105.
**Aucun fichier de `lib/` ni de `test/` n'a été modifié après ce commit** — le
différentiel postérieur est purement documentaire (`docs/` uniquement), ce qui est
vérifié avant le push final (§17.9).

### 17.2 Analyse statique globale

`[MESURÉ]` `flutter analyze` sur `67bac4b` : **85 issues, 0 erreur, 0 avertissement**,
exécution 4,8 s. Les 85 `info` sont historiques, majoritairement `avoid_print` dans
`tool/m_dateiso.dart`. `[DÉCLARÉ]` Le code de sortie vaut **1** parce que
`flutter analyze` signale les `info` ; `[MESURÉ]` le décompte ligne à ligne donne
`0 error •`, `0 warning •`, `85 info •`. Preuve archivée :
`docs/preuves_validation_20261224/analyse_statique_67bac4b.txt`.

### 17.3 Suite machine complète (terminée, non interrompue)

`[MESURÉ]` Commande : `flutter test --machine --concurrency=2`, lancée en détaché
(`setsid -f`), **jamais interrompue à 600 s** (durée ≈ 856 s). Journal complet :
`docs/preuves_validation_20261224/suite_finale_67bac4b.jsonl`
(11 922 447 octets, SHA-256 `5a144b7c2b633a7018b7fe819f95998f68daf796acc4d075e3f99ce7d40c9d05`).

| Compteur | Valeur mesurée |
|---|---|
| Événements `testDone` | **8 793** |
| dont visibles | **7 964** |
| dont visibles réussis | **7 961** |
| dont visibles ignorés (`skipped`) | **3** |
| dont internes (`hidden`) | **829** |
| `failure` | **0** |
| `error` | **0** |
| timeout | **0** |
| Événement `done` | **présent, `success = true`** |
| Fichiers de tests (`suite`) | **610** |
| Code de sortie du processus | **`EXIT=0`** |

`[MESURÉ]` `python3 /home/user/audit_22dec/verifier_lot.py inventaire <journal>` →
**« fichiers attendus 610 retrouvés 610 hors périmètre [] »** ·
**« tests ignorés visibles 3 échecs 0 fin positive True lignes hors JSON 802 »** ·
code de sortie **0**.

### 17.4 Justification des trois tests ignorés

| Test ignoré | Motif | Justification |
|---|---|---|
| `A26-COEX-2.1 — [PREUVE HISTORIQUE — AVANT CORRECTION]` | `skip:` historique préexistant | Pièce d'histoire conservée comme telle : elle documente l'état **avant** correction. Ce n'est pas un test actif retiré. |
| `TG85-n59/60` | `skip:` « MONTAGE INCOMPLET » (`test/mandat2312_tg85_refus_huit_sites_test.dart:175`) | Le montage est reconnu incomplet ; il est **explicitement remplacé** par `mandat2312_tg86a_cote_tracker_refus_test.dart` (en-tête : « REMPLACE LE MONTAGE INCOMPLET »), qui est vert. |
| `TG85-n63/64` | `skip:` « MONTAGE INCOMPLET » (même fichier, l.258) | Idem, remplacé par `mandat2312_tg86b_surveillance_elo_refus_test.dart`, vert. |

`[DÉCLARÉ]` Aucun test n'est ignoré sans motif écrit dans le code ; les deux motifs
« MONTAGE INCOMPLET » ont un remplaçant déclaré et vert. Aucun test n'a été
affaibli ni supprimé (0 suppression entre `45735e8` et `HEAD`, vérifié par
`git diff --diff-filter=D`).

### 17.5 Réconciliation exacte des compteurs

`[DÉMONTRÉ]` L'écart apparent **563 / 604 / 610** était un **artefact de comptage**,
et non une incohérence :

| Comptage | `45735e8` | `HEAD` (`67bac4b`) |
|---|---|---|
| Fichiers `*_test.dart` **réels** (ancre `$`) | **563** | **610** |
| Archives `*_test.dart.txt` sous `test/audit/ARCHIVES_EXPERIMENTALES/sources/` | 41 | 41 |
| Correspondances d'un `grep "_test.dart"` **sans ancre** | 604 | 651 |

`[MESURÉ]` Le chiffre **563** du §13 était donc **exact** : il comptait les seuls
fichiers de tests réels. Le **604** provenait d'un `grep` sans ancre de fin, qui
capturait aussi les **41 archives `*.dart.txt`** — non exécutables par la suite.
Contrôles arithmétiques : **563 + 47 = 610** ✔ ; `git diff --name-status 45735e8 HEAD -- test/`
→ **48 ajouts** dont **47 `*_test.dart`** + 1 non-test `test/support/store_refuseur.dart`,
**2 modifications**, **0 suppression**. **610 suites exécutées = 610 fichiers
`*_test.dart` de l'arbre** (§17.3 et inventaire 610/610) : correspondance exacte.

`[NON MESURABLE]` Le chiffre de 8 586 identifiants cité par le §13 provenait d'un
journal de validation du 23/12 **qui n'est plus présent** dans la sandbox ; l'écart
« +207 » n'est donc **pas rattaché** à une pièce vérifiable et n'est pas présenté
comme tel. `[DÉCLARÉ]` La seule liaison solide est : le journal
`/tmp/suite_machine.log` (antérieur, **incomplet** : 6 313 `testDone`, 5 707 succès
visibles, 604 `hidden`, 412 suites, 2 `error`, événement `done` absent) ne peut
pas être comparé terme à terme à une
exécution **complète** (8 793 `testDone`, 0 `error`, `done` présent). **Les
2 480 identifiants supplémentaires ne sont donc PAS attribués aux seuls nouveaux
fichiers de tests** : la comparaison porte sur une exécution incomplète et une
exécution complète.

### 17.6 APK universelle signée — 24/12/2026

`[MESURÉ]` Compilation : `flutter build apk --release` depuis `67bac4b`,
`lib/` et `test/` intacts, `assembleRelease` **209,1 s**. **Une seule APK**.

| Caractéristique | Valeur mesurée |
|---|---|
| Fichier | `build/app/outputs/flutter-apk/app-release.apk` |
| Taille | **76 227 013 octets** (72,7 Mo) |
| SHA-256 | `ae444d660d812531d65b1fb4d20ff6cfe9f5097d8f6fcaef083bc0595bc69725` |
| Architectures | **arm64-v8a, armeabi-v7a, x86_64** (APK universelle) |
| `package` | `com.racepredictor.predict` |
| `versionName` / `versionCode` | **9.94.0** / **184** |
| `minSdkVersion` / `targetSdkVersion` / `compileSdkVersion` | **24** / **36** / **36** |
| Signature | **APK Signature Scheme v2 : vérifiée** (`apksigner verify` → `Verifies`) |
| Certificat (DN) | `CN=Flutter App, OU=Mobile Development, O=GenSpark, L=San Francisco, ST=California, C=US` |
| Empreinte SHA-256 du certificat | `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` |
| Clé | RSA 2048 |
| Commit source de la compilation | **`67bac4b`** |

`[DÉCLARÉ]` Cette APK **remplace** la précédente, celle de `45735e8` (§14.1), qui
est **périmée** et n'est plus la livraison. `[MESURÉ]` Le mot de passe de la
keystore n'est pas reproduit ici et `android/key.properties` reste hors dépôt.

### 17.7 Sauvegarde vérifiée

`[MESURÉ]` Les valeurs mesurées du `ProjectBackup` de l'état final consolidé
(archive, taille, SHA-256, téléchargement de contrôle, restauration isolée) sont
consignées au **§17.9** ci-dessous.

### 17.8 Clôture

`[MESURÉ]` Le journal des valeurs définitives est au **§17.9** ; le rapport final
consolidé remis à la clôture couvre l'intégralité de l'audit des BLOCS 1 et 2.

### 17.9 Sauvegarde vérifiée et journal des valeurs définitives — 24/12/2026

`[MESURÉ]` **ProjectBackup** de l'état consolidé (commit **`d27d4dd`**, branche `main`) :

| Contrôle | Valeur mesurée |
|---|---|
| Archive | `pronostic_hippique_cloture_blocs12_24dec_20261224` |
| URL | `https://www.genspark.ai/api/files/s/m8eH8iE6` |
| Taille | **136 810 139 octets** (130,47 Mo) |
| SHA-256 de l'archive | `3b7366949985ea928a9e19a47cc10a47a72a37677eabea5cdda3e0d4b0710846` |
| Intégrité `gzip -t` | **OK** |
| Téléchargement de contrôle | effectué (`/tmp/ctrl_backup_24dec/backup_d27d4dd.tar.gz`, taille identique) |
| Restauration isolée | `/tmp/restore_24dec/flutter_app` — **HEAD restauré = `d27d4dd49ee61631e2996620dadc6f8ea9539b18`**, branche `main`, **arbre propre** |
| Fichiers `*_test.dart` restaurés | **610** (identique au dépôt) |
| Documents restaurés | rapport consolidé + `SUIVI_E10_RENFORCEE_CHANTIER56.md` + `docs/preuves_validation_20261224/` (les 2 preuves) |
| Correspondance de contenu | `sha256` rapport `2fce13c09ebe7b602966a2079b1a02e03674703f55ca208fe6403587de2f1055`, journal de suite `5a144b7c2b633a7018b7fe819f95998f68daf796acc4d075e3f99ce7d40c9d05`, analyse `3ce0bd37f83e819ae4d8901928685ab594a3253cbfb16489260b457ea7221c07` — **identiques** entre source et restauration |
| Code validé restauré | `lib/widgets/profile/profile_profil_tab.dart` (3 occurrences de `aucuneDonnee`), `test/mandat2312_tg105_profil_forme_sans_course_test.dart`, `lib/widgets/ia/panneau_variantes_experimentales.dart` — présents |

`[DÉCLARÉ]` `build/` est exclu de l'archive (règles `.gitignore` du projet) : l'APK
n'est **pas** dans l'archive ; elle est livrée séparément (§17.6) et son SHA-256 y
est consigné. `[DÉCLARÉ]` Cette sous-section §17.9 a été ajoutée **après** ce
backup ; le backup définitif de clôture, postérieur et identique par ailleurs, est
consigné dans le rapport final remis à la clôture.

`[MESURÉ]` **Journal des valeurs définitives de la clôture** (à retenir) :

| Grandeur | Valeur |
|---|---|
| Commit validé (code) | `67bac4b38cbbbc9dd74ef6a5c076814a3e6cb6db` |
| Commit documentaire final | `d27d4dd49ee61631e2996620dadc6f8ea9539b18` |
| Analyse statique | 85 `info` · **0 erreur** · **0 avertissement** |
| Suite machine | **8 793** `testDone` · 7 964 visibles (7 961 réussis + **3 ignorés**) · 829 `hidden` · **0 failure** · **0 error** · `done.success = true` · **`EXIT=0`** |
| Fichiers de tests | **610 / 610** (inventaire) |
| APK | 76 227 013 o · SHA-256 `ae444d660d812531d65b1fb4d20ff6cfe9f5097d8f6fcaef083bc0595bc69725` · 9.94.0 (184) · v2 vérifiée · universal (arm64-v8a, armeabi-v7a, x86_64) |
| Sauvegarde | 136 810 139 o · SHA-256 `3b7366949985ea928a9e19a47cc10a47a72a37677eabea5cdda3e0d4b0710846` · restauration isolée vérifiée |
| Réserves documentées | C3-13 (comparaison prédictive avant/après NON RÉALISÉE) · C3-18 (essais prospectifs de 10 jours, physiques, à effectuer par l'utilisateur) · C3-14 (audit scientifique approfondi hors périmètre) · provenance du corpus non identifiable (H) |

---

## §18 — CLÔTURE DÉFINITIVE DES BLOCS 1 ET 2 (25/12/2026)

`[MESURÉ]` Cette section est **ajoutée en ajout seul** ; elle ne modifie aucune
section antérieure (§1 à §17). Elle consigne la clôture des deux derniers constats
(A17, A01) et la validation globale définitive.

### 18.1 Les deux derniers constats

**A17 — Admissibilité temporelle des historiques** — `[DÉMONTRÉ]` commit `5045b72`.

Défaut : cinq statistiques sont construites depuis `histo.courses`
(`coursesCourues` du PMU). **Une seule** filtrait l'antériorité
(`_recordDepuisHistorique`). Les quatre autres — `_statsJockeyDepuisHistorique`,
`_statsTerrainDepuisHistorique`, `_statsHippoDepuisHistorique`,
`_musiqueDistDepuisHistorique` — parcouraient `histo.courses` **sans aucun
contrôle de date**. La garantie reposait sur une convention de l'API, alors que
le commentaire de production lui-même déclarait « on ne fait pas reposer
l'absence de fuite temporelle sur une convention ».

Sixième défaut corrélé : `dateDerniereCourse` prenait le **maximum** des dates
sans borne. Une entrée postérieure au départ donnait `jours < 0`, que la garde
A16 convertissait en `null` : le partant **perdait** son antécédent légitime à
cause de la donnée inadmissible.

Correctif : antériorité **stricte** exigée dans les quatre consommateurs
dépourvus (`c.dateLocale.isBefore(departCourse)`), même prédicat que le témoin
déjà validé ; variante bornée `dateDerniereCourseAvant(departCourse)` employée
par les jours de repos. Aucune formule, aucun barème, aucun seuil, aucun poids
touché ; `_kMinCoursesJockey = 3` intact.

Témoins permanents (`mandat2512_a17_admissibilite_historique_test.dart`, **+7**) :
H1 antérieure ⇒ alimente les cinq ; H2 postérieure ⇒ n'entre dans aucune ;
H3 du jour du départ ⇒ exclue ; H4 date illisible ⇒ jamais supposée antérieure ;
H5 historique mixte ⇒ seuls les antécédents comptent ; H6 données identiques avec
et sans information future ⇒ résultat **identique** ; H7 gardes structurelles.

**A01 — Concurrence des écritures interzones** — `[DÉMONTRÉ]` **soldé sans
modification** le 25/12/2026.

Preuves existantes rejouées sur le code définitif, toutes vertes :
`mandat2312_g6_contre_epreuves_test.dart`,
`mandat2312_serialisation_interzones_test.dart` (IZ1),
`mandat2312_tg85_refus_huit_sites_test.dart`,
`mandat2312_tg86_dedup_gains_tardifs_refus_test.dart` — **18 réussis, 2 ignorés**.
Les 2 ignorés sont déclarés dans `tg85` comme « MONTAGE INCOMPLET », antérieurs
à ce mandat et justifiés. Les corrections A02/A04/A06/A14/A17 n'ont pas invalidé
ces preuves : **aucun défaut résiduel démontré**, aucune modification inutile.

### 18.2 Régression démontrée par la validation globale et corrigée

`[DÉMONTRÉ]` La première suite complète sur `5045b72` a rendu **8 923 réussis,
1 échec** : `B1-A22-5 — analyserCourseAvecCriteres() alimente le critère R`
(attendu `75.0`, obtenu `50.0`).

Cause — le **montage**, non la production : le témoin plaçait
`depart = DateTime.now() + 10 min`, donc la limite T−10 valait **exactement
« maintenant »**. Le writer de production écrit le mouvement au moment de
l'exécution : l'observation était **postérieure** à la borne effective
(`ZtCourse.heureDateTime` tronquant l'heure à la minute). Avec les deux bornes
simultanées (arbitrage A14 §2), la provenance est `temporellementInadmissible`
et la note effectivement utilisée vaut 50,0 — le comportement corrigé au §3.

Correctif (`451f7b6`) : `depart = DateTime.now() + 25 min` (fenêtre R ouverte,
limite T−10 à +15 min, observation antérieure aux deux bornes). Objectif,
`kScoreAttendu = 75.0` et toutes les assertions quantitatives **conservés**.

### 18.3 Valeurs définitives de la clôture

`[MESURÉ]` Table des grandeurs définitives :

| Grandeur | Valeur |
|---|---|
| Commit du code validé | `451f7b6b2e3d27cd63505c28337220d97cb4b333` |
| Analyse statique (`flutter analyze`) | 89 `info` · **0 erreur** · **0 avertissement** |
| Suite machine (`--machine --concurrency=2`) | **8 924 réussis** · **3 ignorés** · **0 échec** · **0 erreur** · `done.success = true` · **`EXIT=0`** · 848 708 ms |
| Inventaire `verifier_lot.py inventaire` | fichiers attendus **626**, retrouvés **626**, hors périmètre `[]`, échecs **0**, fin positive `True` |
| Preuves archivées | `docs/preuves_validation_20261225/` — `suite_complete.jsonl` SHA-256 `237d8f91cc026d8bfea1f0530162298ac9db757255f4276fbc0f64db6238065e`, `analyze_globale.txt`, `sha_fige.txt`, `exit_code.txt`, `inventaire_lot.txt` |
| APK universelle signée | 76 243 397 o · SHA-256 `ff24caf6526e87c374816f91b344f78b769f3c5f6df6e96f8cafef17cf19c5ef` · `com.racepredictor.predict` · v2 vérifiée · 1 signataire · certificat SHA-256 `5b3a5973335722eebf0a3cba18d857a3ecf70620c7c848f97341f3f29dfbe21b` |
| Préversion web | reconstruite depuis `451f7b6` · `main.dart.js` 6 372 290 o (HTTP 200) · service servant `index.html` (type `text/html`) et non un listing · `https://5060-ilt6ww9jtq2dj7oqluwio-5185f4aa.sandbox.novita.ai` |

`[DÉCLARÉ]` Les 3 ignorés sont : 2 dans `tg85` (« MONTAGE INCOMPLET », déclarés
avant ce mandat) et 1 ailleurs, tous justifiés et antérieurs. `[DÉCLARÉ]` Une
contrainte d'espace disque a été rencontrée pendant la construction de l'APK
(disque à 100 %, `.gradle` 4,2 Go) ; elle a été levée par suppression des sorties
de build **régénérables** (`build/app`, `build/test_cache`), sans toucher aux
journaux, preuves, sauvegardes ni au dépôt.

---

## §19 — RE-VÉRIFICATION DE CLÔTURE ET PUSH FINAL (25/12/2026)

`[MESURÉ]` Re-vérification indépendante des deux derniers constats sur le code
du commit `1aefdc5` — dont `lib/` et `test/` sont **strictement identiques** à
`451f7b6b2e3d27cd63505c28337220d97cb4b333` (le seul écart est `docs/`, vérifié
par `git diff --name-only 451f7b6..HEAD -- lib test` → sortie vide) :

| Vérification | Résultat mesuré |
|---|---|
| `test/mandat2512_a17_admissibilite_historique_test.dart` | **+7** — H1–H7, `All tests passed!` |
| Non-régressions ciblées (`a15_contexte_course_isole`, `a16_jours_repos_date_reference`, `non_regression_rm02_hippodromes`, `audit_c5_diagnostic`) | **+24** — `All tests passed!` |
| `flutter analyze lib/services/zone_turf_service.dart test/mandat2512_a17_admissibilite_historique_test.dart` | **No issues found!** |
| Famille A01 complète (`g6_contre_epreuves`, `serialisation_interzones`, `tg67`, `tg68`, `tg69`, `b1_a01_a05`) | **+17** — `All tests passed!`, **0 ignoré** |

### 19.1 Raccordement A17 confirmé sur le code d'exécution

`[MESURÉ]` Les cinq sites d'appel de `lib/services/zone_turf_service.dart`
transmettent bien `heureDt` (le départ de la course analysée) :

| Site d'appel | Ligne |
|---|---|
| `_recordDepuisHistorique(...)` | 2241 |
| `_musiqueDistDepuisHistorique(histoPourDist, distanceCourse, heureDt)` | 2440 |
| `_statsJockeyDepuisHistorique(histo, driverNom, heureDt)` | 2526 |
| `_statsHippoDepuisHistorique(histo, hippodromeLocal, heureDt)` | 2603 |
| `_statsTerrainDepuisHistorique(histo, heureDt)` | 2673 |

`[MESURÉ]` Prédicat d'antériorité stricte présent **cinq fois** (l. 4331, 4664,
4714, 4745, 4901) et dans la variante bornée `dateDerniereCourseAvant`
(l. 5157, filtre l. 5160). Aucune formule, aucun seuil (`_kMinCoursesJockey = 3`)
et aucun mécanisme protégé n'a été touché.

### 19.2 Recalcul indépendant de la valeur attendue H5

`[DÉMONTRÉ]` La fixture H5 place 4 courses **antérieures** (places 1, 3, 2, 1) et
3 courses **postérieures** (places 1, 1, 1). Calcul manuel, hors exécution du
code :

- victoires antérieures : places égales à 1 → **2** ; taux = 2/4 × 100 = **50** ⇒
  jockey `JOCKEY_A17|50|100` ;
- top-3 antérieurs : places ≤ 3 → **4** sur 4 ⇒ **100** ;
- hippodrome : 4 courses, 2 victoires, 4 top-3 ⇒ **`4|2|4`** ;
- terrain normalisé en minuscules (`bon`) : **`bon|4|2|4`** ;
- jours de repos : antécédent le plus récent à 20 jours ⇒ **20** ;
- musique par distance : **4** entrées (les postérieures n'en ajoutent aucune).

`[DÉMONTRÉ]` La valeur `4|2|4` est donc **confirmée par calcul** et non retenue
parce qu'elle correspondrait à la sortie du code. `[DÉMONTRÉ]` La fixture
renseigne `"driver": "JOCKEY_A17"` (format réellement consommé : `driverField =
pm['driver'] ?? pm['jockey']`, puis `driverField['nom']` si `Map`, ou la String
directement) — le décodeur de production **n'a pas été modifié**.

### 19.3 Push final

`[MESURÉ]` `git push origin main` → `87c7669..1aefdc5  main -> main` (sans force
push, sans branche secondaire). Après `git fetch origin` :
`HEAD = origin/main = 1aefdc537cdf41ddc9a34ab7283dd6403e8ac7fc`.

---

## §20 — RAPPORT DÉFINITIF A01 → A17 : LES DIX-SEPT CONSTATS, QUALIFIÉS (25/12/2026)

`[DÉCLARÉ]` Section **ajoutée en ajout seul** : aucune section antérieure (§1 à §19)
n'est modifiée. Elle répond à la demande de clôture : rapport individuel des
17 constats A01–A17, avec les quatre qualifications autorisées. Elle **ne
remplace** aucune preuve déjà consignée, elle les référence.

### 20.1 Tableau récapitulatif — les 17 constats

| Constat | Objet | Correction / preuve | Commits | Témoins permanents | Qualification définitive |
|---|---|---|---|---|---|
| **A01** | Concurrence des écritures inter-zones | Sérialisation FIFO inter-zones + `ventilationAvant` lue dans la section sérialisée (G6-D / G6-E). **Rejoué le 25/12 sans modification.** | `cad8570` | `mandat2312_serialisation_interzones_test.dart` (IZ1, 4) · `mandat2312_g6_contre_epreuves_test.dart` (6) → **+18 réussis, 2 ignorés déclarés** | **Déjà corrigé — preuves existantes suffisantes.** |
| **A02** | Refus de compensation non contrôlé | Retour arrière C2 vérifié (symétrique de C1) ; puis refus des clés de préservation `ia_poids_fautif_v1` / `ia_seuils_fautif_v1` : booléen jeté → `_ecrireOuLeve`, marquage `_refusEcritureObserve`, resynchronisation du cache **seulement** sur refus observé. | `004633c` (§4.2) · `0595369` | `mandat2312_s42_echec_restauration_test.dart` (4) · `mandat2312_a02_refus_preservation_test.dart` (5) · NR 9 suites / 55 tests | **Défaut résiduel démontré et corrigé.** |
| **A03** | Statistiques de sauvegarde périmées | `obtenirInfos().nbStatsTypes` lisait l'agrégat disque **en toutes circonstances** (D1 : valeur périmée servie ; **faux zéro** après retrait) ; `_agregatReconciliationEchouee` n'était remis à `false` que par les deux resets (D2). Agrégat périmé jamais servi : `nbStatsTypes` depuis la **ventilation autoritaire** ou `null`. | `2fea54d` · `fcc6b9c` · `5e1731f` · `ac909ed` | `mandat2312_s43_agregat_perime_test.dart` (**8**, T1→T8) · `mandat2312_reconciliation_garanties_test.dart` (7) · `mandat2312_ventilation_persistante_test.dart` (11) | **Déjà corrigé — preuves existantes suffisantes.** |
| **A04** | Montant inconnu ≠ zéro | `BacktestResult.tauxReussite` / `.roi` / `gainNetAffiche` **null-ables** ; résumé et UI en « N/D » ; cohorte vide ⇒ `null` ; tri des ROI : indéterminé **après** les mesures. | `5d278ed` | `mandat2312_a04_valeurs_indeterminees_test.dart` (**12**) · NR 17 suites / 229 testDone / 0 échec | **Défaut résiduel démontré et corrigé.** |
| **A05** | Décodage permissif de la ventilation | `(e['ok'] as num?)?.toInt() != 0` rendait **`true`** quand `ok` était absent/nul (`null != 0`). Seule `ok == 1` est une réussite, `ok == 0` une défaite, **toute autre valeur est ignorée** ; contrôle de version du format (`v != 1` ⇒ refusé). | `fd76464` | `mandat2312_a05_decodage_ok_sans_fabrication_test.dart` (**10**), contre-épreuve **6 échecs avant** · NR ventilation 27/27 | **Défaut résiduel démontré et corrigé.** |
| **A06** | Effacement des contributions | Décaissement de l'héritage **par identité** et non par type. | `cd2f34a` | `mandat2312_a06_perte_contributions_test.dart` (**5**) | **Défaut résiduel démontré et corrigé.** |
| **A07** | Réussite sportive ≠ réussite du pari | `isCorrect` = « favori IA dans le TOP 3 » (indicateur **sportif**) publié comme réussite de pari. Remplacé par `_estBonConseilParType(p, typePariConseille)` — mécanisme **existant** (ARB-57, règles PMU officielles). Aucun historique recalculé. | `3665cc0` (confirmé, laissé ouvert) → `68284fd` | `mandat2312_a07_isCorrect_sportif_ou_pari_test.dart` (**6** : SG favori 2ᵉ ⇒ 0 gagnant, SG favori 1ᵉʳ ⇒ gagnant, CG ⇒ perdant, indicateurs sportifs intacts, garde structurelle, `scorePerformance` non contaminé) · NR 5 suites / 29 tests | **Défaut résiduel démontré et corrigé.** |
| **A08** | Libellé « Plus rentable » | Le classement retient le **gain net** ; le libellé évoquait le **rendement (ROI)**. Calcul **inchangé** ; libellé exact : « Gain net le plus élevé ». | `b03da1f` | `mandat2312_classement_plus_rentable_test.dart` (4) — adapté **sans affaiblissement** | **Défaut résiduel démontré et corrigé.** |
| **A09** | Déduplication par ordre alphabétique | Ordre alphabétique **déterministe** ; identités réellement en concurrence **équivalentes** (`profil:` et `suivi_ia:` produisent la même clé) ; **aucune incidence métier démontrée**. | `4398408` (témoins seuls) | `mandat2312_a09_dedup_ordre_arbitraire_test.dart` (3 : T1 identiques ⇒ l'ordre ne change rien ; T2 divergentes ⇒ l'ordre décide | **Constat non confirmé — justification fournie.** |
| **A10** | Convergence des estimateurs de recalibration | `converge` est **strictement calculé** (`pasAccepte && it <= iterationsMax && pasMax < tolerance && pasMax < 1e-8 && gradient fini && information finie`) ; le **seul** consommateur de production refuse de publier un résultat non convergent ou non fini. Aucun « dernier résultat » annoncé convergent. | `2bb2df8` (témoins seuls) | `mandat2312_a10_non_convergence_test.dart` (6) | **Constat non confirmé — justification fournie.** |
| **A11** | Signe de la comparaison appariée IA / IA+PMU | `a` = IA+PMU (T−10), `b` = IA seule (T0) ⇒ `ecartMoyen = IA+PMU − IA`, **cohérent avec le libellé** ; favorable positif. `comparerApparie` **inchangé**. | `14777ae` | `mandat2312_a11_signe_ecart_ia_pmu_test.dart` (**7**) · NR PC11 14/14 | **Défaut résiduel démontré et corrigé.** |
| **A12** | Cohérence de la correction de Bonferroni | `comparerApparie` accepte un `niveau` (défaut **0,95** = contrat historique) ; le panneau passe et **affiche** le niveau corrigé de la famille ; les intervalles restants sont étiquetés « brut, non corrigé » ; `alpha` (0,01667) et le niveau (98,33 %) publiés **séparément** dans leur unité. | `28e2207` | `mandat2312_a12_coherence_bonferroni_test.dart` (**11**) · NR PC11 26/26 | **Défaut résiduel démontré et corrigé.** |
| **A13** | Valeurs non finies dans les statistiques | Garde de **finitude** avant tout calcul aux trois points d'entrée (`intervalleConfianceMoyenne`, `intervalleConfianceRapportDeSommes`, `comparerApparie`) ; motif publié `kMotifValeurNonFinie = 'valeur_non_finie'` ; **aucune borne de repli inventée, aucun zéro substitué** : intervalle déclaré **INDISPONIBLE**. | `3f02d25` | `mandat2312_a13_non_finis_statistiques_test.dart` (**9**, T1→T9) | **Défaut résiduel démontré et corrigé.** |
| **A14** | Cote neutre 50 / provenance R | Voir **§20.2** (chaîne `87c7669` → `0406cca` → `451f7b6`). | `87c7669` · `0406cca` · `451f7b6` | `mandat2312_a14_cote_neutre_50_test.dart` (8) · `mandat2512_a14_neutralisation_provenance_test.dart` (**7**) · `mandat2512_a14_contre_epreuves_temporelles_test.dart` (**9**) | **Défaut résiduel démontré et corrigé.** |
| **A15** | Contexte de course en champs **statiques** | `_hippodromeCourant` / `_distanceCourante` partagés : deux chargements entrelacés s'écrasaient ; `chargerPartantsCourse` n'en renseignait **aucun**. Remplacés par deux paramètres **requis** ; les 2 statiques supprimés. | `642d3ed` · `ef03582` | `mandat2312_a15_contexte_course_isole_test.dart` (**7**, T1→T7) ; **contre-épreuve : 6 échecs sur 7** sur le code antérieur | **Défaut résiduel démontré et corrigé.** |
| **A16** | Date de référence des jours de repos | `DateTime.now().difference(x).inDays.abs()` : référence « maintenant », `.abs()` transformant une performance **postérieure** en repos positif. Différence **signée** depuis `heureDt`, `.abs()` supprimé, `jours < 0` **refusé**. Barème inchangé. | `25c8aa6` | `mandat2312_a16_jours_repos_date_reference_test.dart` (**6**) · NR Zone Turf 77/77 | **Défaut résiduel démontré et corrigé.** |
| **A17** | Admissibilité temporelle des historiques | Voir **§20.3** (`5045b72`). | `5045b72` | `mandat2512_a17_admissibilite_historique_test.dart` (**7**, H1→H7) | **Défaut résiduel démontré et corrigé.** |

`[DÉCLARÉ]` **Aucun constat n'a reçu la qualification « Limite scientifique
documentée — aucune modification arbitraire ».** Elle n'est pas factice : la
seule limite scientifique documentée du dossier est la **limite de traçabilité
du critère H** (§15.2), **hors** du périmètre A01–A17, et elle **ne masque
aucun défaut technique confirmé non corrigé**. Attribuer cette qualification à
un constat A01–A17 aurait été artificiel.

`[DÉCLARÉ]` Bilan des qualifications : **13 x « Défaut résiduel démontré et
corrigé »** (A02, A04, A05, A06, A07, A08, A11, A12, A13, A14, A15, A16, A17),
**2 x « Déjà corrigé — preuves existantes suffisantes »** (A01, A03),
**2 x « Constat non confirmé — justification fournie »** (A09, A10).

### 20.2 A14 — le constat le plus profond du lot (détail définitif)

`[DÉMONTRÉ]` Trois défauts distincts, mesurés successivement :

1. **Origine du critère R non déclarée** (`87c7669`). `scoreMouvementCote =
   score ?? 50.0` coalesçait **trois** situations dans la même valeur 50,0 :
   observation **stable réelle**, **substitut** hors fenêtre, **donnée absente**.
   `labelMouvementCote` traitait 50,0 comme « hors fenêtre » : un mouvement
   authentiquement mesuré et stable était présenté comme **absent**. Ajout
   **additif** : `enum DisponibiliteMouvementR` (5 états : `observee`,
   `neutreCalculee`, `substitutNeutre`, `absente`, `temporellementInadmissible`),
   `lib/services/disponibilite_mouvement_r.dart`, champ
   `ZtPartant.disponibiliteMouvementR` transporté par `copyWith`, origine
   déclarée aux **deux** sites d'alimentation via `_origineMouvementR`
   (réutilise `limiteVerrouillageT10`, ARB-51).
2. **Contrat temporel à deux bornes** (`0406cca`, arbitrage §2 du 25/12).
   `dernierSnap <= instantReference` **ET** `dernierSnap <= limiteVerrouillageT10` ;
   **borne effective = la plus restrictive** :
   `borneEffective = instantReference.isBefore(limite) ? instantReference : limite` ;
   **égalité admise aux deux bornes** (`!isAfter`) ; preuve `horsInstantReference`
   distinguant l'exclusion **par la référence** de l'exclusion **par le verrou**.
   `ZtCourse.heureDateTime` **tronque à la minute** (piège mesuré).
3. **Neutralisation effective jusqu'au composite et à D4** (`0406cca`).
   Défaut **résiduel** découvert par mes propres témoins : neutraliser la seule
   contribution du composite **ne suffisait pas**. `scoresBrutsV6` (chaîne D4)
   **relit les 19 notes** (`Σ w·note`) ; la note publiée
   `ScoresCriteres.mouvCote` portait encore la **valeur brute**.
   Getter `scoreMouvementCoteUtilise` (50,0 si `temporellementInadmissible`) ;
   la note publiée porte désormais la **valeur effectivement utilisée**.
   C'est la **dépendance indirecte de D4 au critère R** (boucle générique des
   19 critères, `score_brut_v6.dart:181`) — le nom `mouvCote` n'apparaît pas
   dans `lib/services/recherche/*.dart`. **Aucune nouvelle condition D4.**

`[MESURÉ]` Preuves permanentes : **N1–N7** (`mandat2512_a14_neutralisation_provenance_test.dart`,
+7, dont N3 qui asserte `mouvCote == 50.0` **et** une contre-épreuve admissible
à 90,0) ; **P1–P6** (`mandat2512_a14_contre_epreuves_temporelles_test.dart`, +9 :
exclusion **sans influence indue** — `brutT`, `scoreNormalise`, rang et confiance
**identiques** à une course sans preuve ; égalités aux deux bornes **et** à 1 ms ;
conservation `poidsEffectif × 40` ;
`mouvCoteAdmissibilite == null` ; borne = minimum). Trois montages de test
temporellement incohérents adaptés (`l2_e5_arb54_conservation_evolution`,
`l2_e5_l2513_verrou_b`, `l2_e5_arb51` témoin C1). Sonde temporaire supprimée.

`[MESURÉ]` **Régression révélée par la validation globale** : `B1-A22-5`
(attendu `75.0`, obtenu `50.0`). Cause = le **montage** (`depart = now + 10 min`
⇒ limite T−10 == maintenant ⇒ observation **postérieure** à la borne effective),
**non** la production. Corrigé en `now + 25 min` (`451f7b6`) ; objectif,
`kScoreAttendu = 75.0` et toutes les assertions quantitatives **conservés**.

`[MESURÉ]` **Ce qui n'a pas bougé** : barème `MouvementCote.scoreIA`, poids
`mouvCote`, formule composite des 19 critères, `scoreCritereR`, fenêtre 30 min,
les **sept seuils D4**, valeurs numériques (50,0 reste 50,0).

### 20.3 A17 — admissibilité temporelle des historiques (détail définitif)

`[DÉMONTRÉ]` **Défaut** : cinq statistiques sont construites depuis
`histo.courses` (`coursesCourues` de `/performances-detaillees`). **Une seule**
(`_recordDepuisHistorique`) filtrait l'antériorité. Les **quatre autres** —
`_statsJockeyDepuisHistorique`, `_statsTerrainDepuisHistorique`,
`_statsHippoDepuisHistorique`, `_musiqueDistDepuisHistorique` — parcouraient
`histo.courses` **sans aucun contrôle de date** : la garantie reposait sur une
convention de l'API, alors que le commentaire de production lui-même déclarait
ne pas faire reposer l'absence de fuite temporelle sur une convention.
**Sixième défaut corrélé** : `dateDerniereCourse` prenait le **maximum** des
dates sans borne ; une entrée postérieure au départ donnait `jours < 0`, que la
garde A16 convertissait en `null` — le partant **perdait** son antécédent
légitime à cause de la donnée inadmissible.

`[DÉMONTRÉ]` **Correctif** (`5045b72`) : antériorité **stricte** exigée dans les
quatre consommateurs dépourvus (`c.dateLocale.isBefore(departCourse)`), même
prédicat que le témoin déjà validé ; variante bornée
`dateDerniereCourseAvant(departCourse)` pour les jours de repos ;
`_joursReposDepuisHistorique` réordonné (`ref = dateReference ?? DateTime.now()`).
Quatre sites d'appel transmettent `heureDt` (le départ de **la** course analysée).
**Aucune formule, aucun barème, aucun seuil, aucun poids touché ;
`_kMinCoursesJockey = 3` intact ; le décodeur de production n'a pas été modifié.**

`[MESURÉ]` **Témoins permanents H1→H7** (`mandat2512_a17_admissibilite_historique_test.dart`, +7) :
H1 antérieure ⇒ alimente les cinq ; H2 postérieure ⇒ n'entre dans aucune ;
H3 du **jour du départ** ⇒ exclue ; H4 date illisible ⇒ jamais supposée
antérieure ; H5 historique **mixte** ; H6 données identiques **avec et sans**
information future ⇒ résultat **identique** ; H7 gardes structurelles.
Fixture : `"driver": "JOCKEY_A17"` (format réellement consommé :
`pm['driver'] ?? pm['jockey']`, puis `['nom']` si `Map`, ou la `String`).

`[DÉMONTRÉ]` **Attendus recalculés manuellement** (hors exécution du code) sur H5 :
4 courses antérieures (places 1, 3, 2, 1) et 3 postérieures (1, 1, 1) ⇒
victoires antérieures **2** ⇒ taux **50** ⇒ `JOCKEY_A17|50|100` ; top-3
antérieurs **4/4** ⇒ **100** ; hippodrome **`4|2|4`** ; terrain normalisé en
**minuscules** ⇒ **`bon|4|2|4`** ; repos **20** ; musique par distance : **4**
entrées. La valeur `4|2|4` est **confirmée par calcul**, non retenue parce
qu'elle correspondrait à la sortie du code.

`[MESURÉ]` **Raccordement vérifié sur le code d'exécution** (5 sites, lignes
2241 / 2440 / 2526 / 2603 / 2673) ; prédicat d'antériorité présent **cinq fois**
(l. 4331, 4664, 4714, 4745, 4901) et dans `dateDerniereCourseAvant` (l. 5157,
filtre l. 5160). **Non-régressions** : +33 (5 suites) puis +24 (4 suites en
re-vérification du 25/12). `flutter analyze` ciblé : **No issues found!**

### 20.4 A01 — concurrence des écritures inter-zones (détail définitif)

`[DÉMONTRÉ]` **Soldé sans modification** le 25/12/2026. La correction date du
mandat du 23/12 (§4.1 : `cad8570` — sérialisation **FIFO** inter-zones,
`ventilationAvant` lue dans la **section sérialisée**, indicateur de divergence
courante G6-D, resynchronisation du cache prefs avant relecture G6-E).

`[MESURÉ]` Preuves **rejouées** sur le code définitif, toutes vertes :
`mandat2312_g6_contre_epreuves_test.dart`,
`mandat2312_serialisation_interzones_test.dart` (IZ1),
`mandat2312_tg85_refus_huit_sites_test.dart`,
`mandat2312_tg86_dedup_gains_tardifs_refus_test.dart` → **+18 réussis,
2 ignorés**. Les **2 ignorés** sont déclarés dans `tg85` (l. 175 et l. 258,
« MONTAGE INCOMPLET ») et **antérieurs au mandat**. Famille A01 complète
(6 fichiers, `g6_contre_epreuves`, `serialisation_interzones`, `tg67`, `tg68`,
`tg69`, `b1_a01_a05`) : **+17, 0 ignoré**.

`[DÉMONTRÉ]` Les corrections A02/A04/A06/A14/A17 **n'ont pas invalidé** ces
preuves : **aucun défaut résiduel démontré**, aucune modification inutile
n'a été introduite.

### 20.5 Validation globale définitive — rappel des grandeurs

`[MESURÉ]` Code validé : **`451f7b6b2e3d27cd63505c28337220d97cb4b333`**
(`lib/` et `test/` **strictement identiques** dans `1aefdc5`, `39ae1e4` :
`git diff --name-only 451f7b6..HEAD -- lib test` → sortie vide).

| Grandeur | Valeur mesurée |
|---|---|
| Fichiers de tests | **626** (`find test -name "*_test.dart"`) |
| Suites exécutées | **626** (`allSuites.count = 626`) |
| Tests | **8 927** `testDone` = **8 079 visibles** + **845 internes** + **3 ignorés** |
| Réussites | **8 924** (8 079 visibles + 845 internes), **0 échec**, **0 erreur**, **0 timeout** |
| Ignorés | **3** (voir ci-dessous) |
| Code de sortie | **`EXIT = 0`** |
| Événement final | **`done.success = true`** · durée **848 708 ms** |
| Inventaire `verifier_lot.py` | attendus **626**, retrouvés **626**, hors périmètre `[]`, échecs **0**, fin positive `True`, lignes hors JSON 817 |
| Analyse statique | **89 `info`** · **0 `warning`** · **0 `error`** · **0 item dans `lib/`** |
| Journal | `docs/preuves_validation_20261225/suite_complete.jsonl` — 12 027 657 o — SHA-256 `237d8f91cc026d8bfea1f0530162298ac9db757255f4276fbc0f64db6238065e` |

`[DÉCLARÉ]` **Les 3 ignorés** : (1) `a26_coexistence_bareme_test.dart`
« A26-COEX-2.1 — PREUVE HISTORIQUE » (constatait la divergence **avant**
convergence, devenue fausse par construction ; contrat actuel vérifié par
`test/a26_convergence_test.dart`) ; (2) et (3) `mandat2312_tg85_refus_huit_sites_test.dart`
l. 175 et l. 258, « MONTAGE INCOMPLET », déclarés **avant** ce mandat.
Aucun ignoré n'a été ajouté durant ce mandat.

`[MESURÉ]` Analyse statique détaillée (`docs/preuves_validation_20261225/analyze_globale_complet.txt`,
93 lignes, EXIT=1 — code du à la seule présence d'`info` préexistantes) :
56 `avoid_print` (outils `tool/`, scripts), 9 `unnecessary_string_interpolations`,
8 `unnecessary_brace_in_string_interps`, 5
`unnecessary_nullable_for_final_variable_declarations`, 2 `unnecessary_import`,
2 `unintended_html_in_doc_comment`, 2 `constant_identifier_names`,
1 `unused_import`, 1 `unused_element`, 1 `unnecessary_string_escapes`,
1 `prefer_interpolation_to_compose_strings`, 1 `file_names`.

`[MESURÉ]` **Preuves archivées** (`docs/preuves_validation_20261225/`) :
`suite_complete.jsonl` (12 027 657 o), `suite_complete.sha256`,
`analyze_globale.txt`, `analyze_globale_complet.txt`, `sha_fige.txt`
(`451f7b6b2e3d27cd63505c28337220d97cb4b333`), `exit_code.txt` (`0`),
`inventaire_lot.txt`.

### 20.6 APK, préversion, sauvegarde, GitHub — état définitif

- `[MESURÉ]` **APK universelle signée** : `76 243 397 o` · SHA-256
  `ff24caf6526e87c374816f91b344f78b769f3c5f6df6e96f8cafef17cf19c5ef` ·
  `com.racepredictor.predict` · versionName `9.94.0` / versionCode `184` ·
  architectures `arm64-v8a`, `armeabi-v7a`, `x86_64` · `apksigner verify` :
  **Verifies** (v2 = `true`, 1 signataire) · compilée depuis `451f7b6`.
  Copie de livraison : `/home/user/livrables/Pronostic_Hippique_2_451f7b6_app-release.apk`
  (SHA-256 identique, vérifié le 25/12).
- `[MESURÉ]` **Préversion** : `preview_server.py` — port **5060**, PID
  **415387**, HTTP **200**, `main.dart.js` **6 372 290 o** réellement servi,
  `<title>Pronostic Hippique</title>`, `flutter_bootstrap.js` 9 517 o HTTP 200,
  en-têtes `Cache-Control: no-cache, no-store, must-revalidate` /
  `Pragma: no-cache` / `Expires: 0`. **Application servie, non un listing.**
  Service **non redémarré** (déjà actif et sain).
- `[MESURÉ]` **Sauvegarde** : `https://www.genspark.ai/api/files/s/QhA7H3Rs`
  (`141 670 345 o`). `[MESURÉ]` Téléchargement depuis le sandbox :
  **HTTP 403** (`{"detail":"Access denied","reason":"Backend denied access"}`,
  59 octets) — **le SHA-256 de l'archive n'a PAS pu être calculé** et sa
  restauration intégrale **n'a PAS pu être contrôlée**. Vérification
  **substituée** sur copie isolée : HEAD
  `1aefdc537cdf41ddc9a34ab7283dd6403e8ac7fc`, TREE
  `1b3a8fb9696579de170e7c4dfbb68d854068058f`, `git fsck` propre, arbre de
  travail propre, **2 123 fichiers suivis**, **639 fichiers de test**.
  `[DÉCLARÉ]` **Cette vérification n'est pas la restauration de l'archive.**
  **Réserve ouverte** jusqu'au contrôle indépendant du fichier.
- `[MESURÉ]` **GitHub** : branche `main` · `HEAD = origin/main =
  39ae1e45d78ddbf1d6edf3d0845cba5a1c888f87` · arbre de travail **propre** ·
  commits `0406cca`, `5045b72`, `451f7b6`, `1aefdc5`, `39ae1e4` **tous présents**
  dans `origin/main` · **aucune divergence**, **aucun force push**,
  **aucune branche secondaire**.

---

## §21 — Passe complémentaire A05 / A14 / A17 (25/12/2026) — ajout seul

`[DÉCLARÉ]` Cette section est **documentaire, en ajout seul**. Aucune ligne
antérieure n'a été modifiée. Elle clôt les cinq points de la consigne reçue
après `865c408`.

### §21.1 A05 — réconciliation des témoins

`[MESURÉ]` **34 témoins** (et non 31) :

| Suite | Témoins |
|---|---|
| `test/mandat2312_a05_decodage_ok_sans_fabrication_test.dart` | **24** (T1–T23 + T24 « après 3 relances, la ventilation valide est inchangée ») |
| `test/mandat2312_a05_occurrences_equivalentes_test.dart` | **7** (P1–P3, F1–F4) |
| `test/services/recalibration_dynamique_test.dart` | **3** (A05-occ-1/2/3) |
| **Total** | **34** |

`[DÉMONTRÉ]` T24 référence le helper `_relance` qui, auparavant, n'était
référencé nulle part : le warning `unused_element` de
`docs/preuves_validation_20261225/analyze_globale_complet.txt:43` a disparu.

### §21.2 A14 — cohérence stricte de la note affichée

`[DÉMONTRÉ]` **Sans aucun recalcul indépendant** : la fiche
(`lib/screens/fiche_cheval_screen.dart`) et le moteur
(`lib/services/ia_pronostic_engine.dart`) lisent **le même getter**
`ZtPartant.scoreMouvementCoteUtilise`. Chaîne vérifiée :

`ZtPartant.scoreMouvementCoteUtilise` (50.0 si `temporellementInadmissible`)
→ `final scoreMouvCoteUtilise = p.scoreMouvementCoteUtilise;` (moteur l.1797)
→ `ScoresCriteres(mouvCote: scoreMouvCoteUtilise)` (l.1924)
→ `scoresBrutsV6` relit les 19 notes (`score_brut_v6.dart:181`).

La valeur affichée est donc **la note effectivement employée** ; la mesure
brute n'est plus présentée comme la note du critère.

### §21.3 A17 — fiabilité fondée sur le CONTRAT de la source

`[MESURÉ]` Balayage exhaustif de `test/fixtures_corpus/*_perfdet.json` :
**1 938 / 1 938** dates historiques à `00:00:00` heure locale, **0** avec une
heure. Le contrat `coursesCourues[]` du PMU ne contient **aucun champ
horaire** (`date`, `timezoneOffset`, `hippodrome`, `nomPrix`, `discipline`,
`allocation`, `distance`, `nbParticipants`, `tempsDuPremier`, `participants`).

`[DÉMONTRÉ]` Conséquence : **une heure différente de minuit ne constitue pas
à elle seule une preuve de fiabilité**. La première implémentation
(`dateLocale.hour != 0`) déduisait la précision de la **représentation** ;
elle est remplacée par une lecture du **contrat** :

```dart
final bool heureFiable = _sourcePublieUneHeureDeCourse(cr);
```

`_sourcePublieUneHeureDeCourse` reconnaît nommément `heureDepart`, `heure`,
`startTime`, `postTime`. **Aucun horodatage n'est inventé.**

Contrat en 5 cas, porté par la propriété `_CoursePassee.estAdmissibleAvant` :

1. jour civil strictement antérieur ⇒ **admis** ;
2. jour civil postérieur ⇒ **inadmissible** ;
3. jour même + champ horaire publié ⇒ comparaison stricte d'instants ;
4. jour même sans preuve d'heure ⇒ **exclu** ;
5. performance de la course analysée ⇒ **exclue**.

Les **6 sites filtrants** (jockey, terrain, hippodrome, musique/distance, etc.)
appellent tous `c.estAdmissibleAvant(departCourse)` ; plus aucun
`c.dateLocale.isBefore(departCourse)` ne subsiste (0 occurrence).

Témoins : **H7** réécrit sur le contrat, **H8–H12** ajoutés —
H8 jour même exclu · H9 antérieur admis · H10 postérieur refusé ·
H11 champ horaire explicite ⇒ retour à la comparaison d'instants ·
H12 heure ≠ minuit **sans** champ horaire ⇒ jour même toujours exclu.

### §21.4 Contrôle différentiel

`[MESURÉ]` `git diff --name-status d754740..HEAD` : **11 fichiers**
(6 production, 5 test), **0 suppression**.
Aucune modification de `pubspec.yaml`, `pubspec.lock`, `android/`, `ios/`,
`web/`, `analysis_options.yaml`, `lib/screens/paris_detail_screen.dart`,
`lib/services/ia_pronostic_engine.dart`.
Aucune ligne touchée dans `analyseJourneeComplete()`, `scoreIA`, les poids IA,
le composite des 19 critères, les 7 seuils D4, TOP3/ELO/gains,
`kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge`.
Tests supprimés : **0** · `skip:` ajoutés : **0** · assertions retirées : **1**,
remplacée par une assertion **plus stricte** (`>= 5` → `>= 6`).
Détail : `docs/preuves_tests_cibles_20261225/CONTROLE_DIFFERENTIEL.md`.

### §21.5 Validation globale

`[MESURÉ]` SHA figé `076759e11b173c5a72d34b899168eb4c022b2852`,
`flutter test --machine --concurrency=2`, **EXIT 0**, preuves dans
`docs/preuves_validation_20261225c/`.

| | Référence (`d754740`) | Finale (`076759e`) |
|---|---|---|
| Fichiers de test | 626 | **628** |
| Réussites | 8 924 | **8 966** |
| Échecs | 0 | **0** |
| Skips | 3 | **3** (les mêmes, justifiés) |
| `error` / `warning` / `info` | 0 / 2 / 87 | **0 / 0 / 87** |

`[MESURÉ]` Écart **+42** intégralement réconcilié par fichier : +14 (A05 T24)
+7 (A05-occ) +5 (A17 H8–H12) +3 (recalibration) +9 (sous-tests `widget_tester`
de la suite A14) +1 (cas caché A05-occ) +3 (cas cachés `nourl`) = **42**.

`[MESURÉ]` Le dernier warning (`unused_import shared_preferences`,
`test/mandat2312_a02_refus_preservation_test.dart:42`) a été résorbé par le
commit `076759e` — import jamais référencé, retrait sans effet sémantique.
Les 87 `info` restants sont **tous** `avoid_print` dans `tool/`, préexistants.

### §21.6 Livrables

`[MESURÉ]` **APK universelle signée** :
`build/app/outputs/flutter-apk/app-release.apk`, **76 243 397 o**,
SHA-256 `4869664db0b10dfd1c924d919bd1c1be6cde7f40a93fc80044e08918ccf7c37d`,
`apksigner verify` ⇒ **Verifies**, schéma **v2**, **1 signataire**
(`CN=Flutter App`, RSA 2048), ABIs `arm64-v8a` + `armeabi-v7a`,
`package com.racepredictor.predict`, `versionName 9.94.0`, `versionCode 184`.

`[MESURÉ]` **Préversion** : `preview_server.py --port 5060`,
`build/web/main.dart.js` **6 374 079 o** (SHA-256
`456dc6b1faa33fafac013ad85ad44b2e094915f0867894aef7889f72e648f47b`),
HTTP **200**, en-têtes `Cache-Control: no-cache, no-store, must-revalidate` /
`Pragma: no-cache` / `Expires: 0`, build `--pwa-strategy=none`.

`[MESURÉ]` **Incident de build résolu** : premier `assembleRelease` en échec
`java.io.IOException: No space left on device` (disque à 100 %). Libération
de **3,0 Go** de caches **régénérables** uniquement (`build/app`,
`build/test_cache`, `~/.gradle/caches/8.12/transforms`) — **aucun journal,
aucune preuve, aucune sauvegarde supprimés**. Second build : **succès**.

---

## §22 — CLÔTURE DE LA PASSE A05 / A14 / A17 : RECTIFICATION APK ET ÉTAT FINAL (25/12/2026) — ajout seul

`[DÉCLARÉ]` Section **documentaire, en ajout seul**. Aucune ligne antérieure
n'est modifiée. Elle **rectifie** un point factuel du §21.6 et consigne l'état
final de livraison.

### §22.1 Rectification — APK de la passe : **reportée**, retirée du disque

`[MESURÉ]` L'APK release de cette passe **a bien été construite** (second
`assembleRelease`, 25/12/2026 19:46, `Built build/app/outputs/flutter-apk/app-release.apk`,
**76,2 MB`), puis l'activité de build a été **arrêtée** sur décision explicite
de la consigne (`Option A`), et le nettoyage de disque nécessaire à la
libération d'espace a supprimé `build/app/outputs/`.

`[MESURÉ]` **Conséquence vérifiée** : `find build/app -name "*.apk"` → **aucun
fichier** ; `find / -name "app-release.apk" -newermt "2026-12-25 19:30"` → **aucun
fichier**. **L'APK de cette passe n'est donc plus sur le disque et n'est PAS
livrée.**

`[MESURÉ]` L'empreinte `4869664d…ccf7c37d` citée au §21.6 **ne correspond à
aucun fichier présent** et n'est pas reproductible : l'**APK de référence
livrée reste** `/home/user/livrables/Pronostic_Hippique_2_451f7b6_app-release.apk`,
**76 243 397 o**, SHA-256
`ff24caf6526e87c374816f91b344f78b769f3c5f6df6e96f8cafef17cf19c5ef` — compilée
depuis `451f7b6`, antérieure aux corrections de cette passe.

`[DÉCLARÉ]` **Statut APK** : **reportée** par la consigne (« la compilation APK
est exceptionnellement reportée et ne constitue plus une condition bloquante »).
Elle n'est **ni livrée, ni présentée comme livrée**. **Réserve ouverte** :
*une APK universelle signée incluant A05/A14/A17 **reste à produire**.*

`[MESURÉ]` **Cause** : disque du sandbox saturé. Premier `assembleRelease` →
`java.io.IOException: No space left on device` (disque à 100 %, 848 K libres).
Libération de **3,0 Go** de caches **régénérables** (`build/app`,
`build/test_cache`, `~/.gradle/caches/8.12/transforms`), puis purge des
intermédiaires partiels (`build/app/intermediates|outputs|.cxx|tmp|generated`)
→ **1,2 Go libres**. **Aucun journal, aucune preuve, aucune sauvegarde
supprimés** (vérifié : `sauvegardes/`, `backups/`, `docs/`, `livrables/*.apk`
intacts).

### §22.2 Validation globale — confirmée sur le code corrigé

`[MESURÉ]` SHA figé `076759e11b173c5a72d34b899168eb4c022b2852` ;
`git diff --name-only 076759e..HEAD -- lib test pubspec.yaml pubspec.lock android web analysis_options.yaml`
→ **sortie vide** : **aucune ligne de code n'a changé depuis la validation**.

| Mesure | Référence `d754740` | Finale `076759e` |
|---|---|---|
| Fichiers de test | 626 | **628** |
| Réussites | 8 924 | **8 966** (+42) |
| Échecs | 0 | **0** |
| Skips | 3 | **3** (les mêmes) |
| `error` / `warning` analyze | 0 / 2 | **0 / 0** |
| `info` analyze | 87 | 87 (`tool/` uniquement) |
| `EXIT` | 0 | **0** |

`[MESURÉ]` Écart **+42** réconcilié fichier par fichier : +14 (T24 A05),
+7 (A05-occ), +5 (H8–H12), +3 (recalibration A05-occ), +9 (sous-tests
`widget_tester` de la suite A14), +1 (caché A05-occ), +3 (cachés `nourl`).
Preuves : `docs/preuves_validation_20261225c/` (`RECONCILIATION.md`,
`suite_complete.jsonl`, `EMPREINTES.sha256`).

### §22.3 Préversion — actualisée

`[MESURÉ]` `flutter build web --release --pwa-strategy=none` → **Built
`build/web`** ; `preview_server.py --port 5060` servi, **HTTP 200**,
`main.dart.js` **6 374 079 o** SHA-256
`456dc6b1faa33fafac013ad85ad44b2e094915f0867894aef7889f72e648f47b`,
`flutter_bootstrap.js` 9 517 o, `<title>Pronostic Hippique</title>`,
`flutter_service_worker.js` **0 o** (neutralisé), en-têtes
`Cache-Control: no-cache, no-store, must-revalidate` / `Pragma: no-cache` /
`Expires: 0`. URL publique vérifiée **HTTP 200**.

### §22.4 Périmètre — aucun élargissement

`[MESURÉ]` Aucun fichier `pubspec.*`, `android/`, `web/`,
`analysis_options.yaml`, `lib/services/ia_pronostic_engine.dart`,
`lib/screens/paris_detail_screen.dart` modifié ; `analyseJourneeComplete()`,
`scoreIA`, poids IA, composite 19 critères, sept seuils D4, TOP3/ELO/gains,
`kPurgeE1CActivee`, `_maxPronostics`, `_maxPronosticsAge` : **aucune ligne
touchée**. Aucun test supprimé, aucun `skip:` ajouté. **BLOC 3 non ouvert.**

## §23 — FINALISATION A14 (3ᵉ passe) ET A17 (4ᵉ passe) — CLÔTURE DÉFINITIVE (25/12/2026) — ajout seul

`[DÉCLARÉ]` Section **en ajout seul** : aucun contenu antérieur (§1 → §22) n'est
modifié, tronqué ou supprimé. Objet : clore **intégralement** les deux défauts
résiduels signalés par le contrôle externe, sur le code figé
`80f4cbcf18dca54569a39ab625b3aa838eb8aaf8` (branche `main`, TREE
`0313cbabec2bcd384493db123450a75977a2eaa6`), en partant de `4b01e73`.

### §23.1 A14 — le défaut résiduel, mesuré avant correction

`[MESURÉ]` Diagnostic exécuté sur le code d'alors (test temporaire,
`attendu` reproduit puis fichier supprimé) — jeu `brut = 90.0`,
`disponibiliteMouvementR = null` :

```
DIAG points-forts present=true
DIAG texte 90 trouve=1
DIAG Mouv. cote trouve=1
DIAG TEXT: "✅ Points forts"
DIAG TEXT: "Mouv. cote"
DIAG TEXT: "Critère R (mouv. cote) : provenance indisponible (donnée ancienne) — note effective non établie, valeur brute affichée : 90"
```

`[DÉMONTRÉ]` Contradiction : le critère R apparaissait en **point fort à 90**
**pendant que** la ligne de traçabilité déclarait « note effective non établie ».

### §23.2 A14 — correction appliquée (trois pièces)

| Pièce | Fichier | Contenu |
|---|---|---|
| 1 | `lib/models/zt_models.dart` | getter `bool get noteMouvementREtablie => disponibiliteMouvementR != null;` — ne recalcule rien, refuse seulement de présenter comme établie une note sans origine |
| 2 | `lib/screens/fiche_cheval_screen.dart` | `_buildDetailCriteres` : `if (p.noteMouvementREtablie) 'Mouv. cote': p.scoreMouvementCoteUtilise,` — le critère n'entre dans points forts / faibles **que** si sa provenance est déclarée |
| 3 | `lib/screens/fiche_cheval_screen.dart` | `_buildTraceMouvementCote` branche `null` : « note effective INDISPONIBLE — provenance non déclarée (donnée ancienne). Critère EXCLU des points clés ; valeur brute observée N conservée pour traçabilité seule (elle n'est PAS une note de critère). » |

`[DÉMONTRÉ]` Après correction : la valeur brute **demeure visible** (traçabilité
distincte), le message d'indisponibilité est **explicite**, et le critère est
**absent** des points clés. Aucune note effective n'est inventée ; aucun
recalcul indépendant du pronostic n'est introduit dans l'écran.

### §23.3 A14 — témoins (W6 complété, W9 ajouté) — 10 → 11 réussites

`[MESURÉ]` `test/mandat2512_a14_fiche_affichage_note_effective_test.dart` :
**9 → 10** témoins, **11** réussites comptées par le runner (sous-tests
compris), tous verts.

**W6** (réécrit — vérifie **simultanément** message **et** absence) :
`find.textContaining('note effective INDISPONIBLE')` present ·
`find.textContaining('EXCLU des points clés')` present ·
`find.text('Mouv. cote')` **findsNothing** · `find.text('90')` **findsNothing** ·
`find.textContaining('valeur brute observée 90')` present ·
`find.textContaining('traçabilité seule')` present.

**W9** (nouveau — matrice exhaustive **15 combinaisons**) :
`bruts = [90.0, 10.0, 50.0]` × `dispos = [observee, neutreCalculee,
substitutNeutre, absente, temporellementInadmissible, null]`. Attendu lu **par
le même getter** `scoreMouvementCoteUtilise` (aucun recalcul indépendant) :
`d == temporellementInadmissible ⇒ 50.0`, sinon `brut`. Vérifie que la ligne
`Mouv. cote` n'apparaît **jamais** quand `d == null` et que le message
d'indisponibilité n'apparaît **que** dans ce cas.

### §23.4 A17 — le défaut résiduel et sa suppression définitive

`[MESURÉ]` Le helper `_sourcePublieUneHeureDeCourse` retournait `true` sur la
simple **présence** d'une clé (`if (coursePassee.containsKey(c)) return true;`)
— ni validité, ni décodage, ni fuseau, ni usage effectif (le décodeur lit
`date` + `timezoneOffset`, pas ce champ).

`[MESURÉ]` Contrat PMU re-mesuré sur les fixtures : **1 938 / 1 938** dates
historiques à `00:00:00` locale ; champs de `coursesCourues[]` = `date`,
`timezoneOffset`, `hippodrome`, `nomPrix`, `discipline`, `allocation`,
`distance`, `nbParticipants`, `tempsDuPremier`, `participants` — **aucun champ
horaire**.

`[DÉMONTRÉ]` Suppressions **définitives** (pas désactivation) dans
`lib/services/zone_turf_service.dart` :
1. `_sourcePublieUneHeureDeCourse` — **supprimé** ;
2. champ `final bool heureFiable;` + paramètre constructeur `this.heureFiable`
   de `_CoursePassee` — **supprimés** ;
3. déduction `dateLocale.hour != 0` — **supprimée** ;
4. argument `heureFiable:` à l'appel du producteur PMU — **retiré**.

Règle unique restante, portée par la donnée :

```dart
bool estAdmissibleAvant(DateTime departCourse) {
  final jourPerf = DateTime(dateLocale.year, dateLocale.month, dateLocale.day);
  final jourRef  = DateTime(departCourse.year, departCourse.month, departCourse.day);
  return jourPerf.isBefore(jourRef);   // antériorité STRICTE du jour civil
}
```

`[MESURÉ]` Les **6** sites filtrants appellent tous ce prédicat : lignes
**4430, 4763, 4813, 4844, 5000, 5296** (`if (!c.estAdmissibleAvant(departCourse))
continue;`). Aucune règle temporelle dupliquée, aucune comparaison d'instants
subsistante pour une date civile nue.

### §23.5 A17 — témoins comportementaux obligatoires (H13 → H20) — 12 → 20

`[MESURÉ]` `test/mandat2512_a17_admissibilite_historique_test.dart` :
**12 → 20** témoins (**21** réussites runner), tous verts. Chacun est un test
**comportemental** : il lit les statistiques publiées sur le partant (et, pour
H20, le score IA et l'ordre du classement).

| Témoin | Ce qu'il exerce | Ce qu'il démontre |
|---|---|---|
| **H13** | champ horaire **absent / nul / vide / invalide / contradictoire** (5 variantes × 4 antécédents + 1 jour même) | `3|3|3` dans les 5 cas, repos `J−10`, jockey `100|100` : **aucune** variante n'établit une antériorité |
| **H14** | champ `heureDepart: "12:15"` **présent** mais non lu par le décodeur | sortie **identique au caractère près** avec/sans le champ ⇒ le champ n'est pas une preuve |
| **H15** | jour même horodaté **00 h, 06 h, 12 h, 18 h, 23 h** | **exclu** dans les 5 cas ; symétrique : veille à 23 h **admise** `1|1|1` |
| **H16** | **J−1 / J / J+1** dans le même historique | `1|1|1`, repos `1` : seul le jour civil précédent entre |
| **H17** | **égalité exacte** avec la borne `_departMs`, puis `départ − 1 s` (même jour) | exclus tous les deux ⇒ `isBefore` strict **et** primauté du jour civil |
| **H18** | performance de la **course analysée** (VINCENNES, jour du départ) | `3|3|3`, repos `5` : elle ne se compte pas elle-même |
| **H19** | `timezoneOffset` : `−1 h` sur J 00:00 UTC ⇒ J−1 ; `+1 h` sur J−1 23:00 ⇒ J ; `0` et **absent** ⇒ J−1 | `1|1|1` / vide / `1|1|1` / `1|1|1` ⇒ **le fuseau décale bien le jour civil** et l'absence vaut 0 (aucune invention) |
| **H20** | 6 performances **inadmissibles** de toutes natures (jour même ×2 heures, lendemain, futur lointain, égalité de borne, autre hippodrome) ajoutées à 4 antécédents légitimes | les **6** consommateurs (jockey, hippodrome, terrain, musique, record, repos) **inchangés au caractère près** ; **et** `IaPronosticEngine.analyserCourse` rend le **même ordre de classement** et les **mêmes `scoreIA`** partant par partant |

`[DÉMONTRÉ]` « Une garde structurelle ne remplace pas un test comportemental » :
H13–H20 sont des tests d'exécution. H7 (structurel) est **conservé** et mis à
jour : il vérifie désormais la **suppression** (`heureFiable`,
`_sourcePublieUneHeureDeCourse`, `dateLocale.hour != 0`,
`isBefore(departCourse)` tous `isFalse`) en plus de la présence du prédicat
unique et des 6 sites. H11 est réécrit : le cas « champ explicite ⇒ comparaison
d'instants » **n'existe plus** (jour même exclu, champ présent ou non) ; H12
(heure ≠ minuit sans champ dans le contrat) demeure vrai.

### §23.6 Validation globale sur le code figé

`[MESURÉ]` SHA figé `80f4cbc`, TREE `0313cbabec2bcd384493db123450a75977a2eaa6`,
`flutter test --machine --concurrency=2` en tâche détachée, **EXIT 0**.

| Validation | Fichiers | Réussites (visibles + cachés) | Échecs | Skips |
|---|---|---|---|---|
| `076759e` (précédente) | 628 | 8 117 + 849 = **8 966** | **0** | **3** |
| **`80f4cbc`** (cette passe) | 628 | 8 126 + 849 = **8 975** | **0** | **3** |

`[MESURÉ]` **Écart +9**, réconcilié **fichier par fichier** (différentiel des
deux `suite_complete.jsonl`) : `a14_fiche_affichage…` **10 → 11** (+1, W9) ;
`a17_admissibilite_historique…` **13 → 21** (+8, H13–H20) ; **aucune autre
ligne** ⇒ aucune régression, aucun test perdu.

`[MESURÉ]` `verifier_lot.py inventaire` : `fichiers attendus 628 retrouvés 628
hors périmètre []` · `tests ignorés visibles 3 échecs 0 fin positive True`.

`[MESURÉ]` `flutter analyze` projet entier : **0 error, 0 warning**, 87 `info`
(tous `avoid_print` dans `tool/`, préexistants, inchangés).

`[MESURÉ]` `git diff 4b01e73 HEAD --diff-filter=D --name-only` → **vide**
(aucun test supprimé) ; `skip:` ajouté → **0**.

Preuves : `docs/preuves_validation_20261225d/` — `RECONCILIATION.md`,
`suite_complete.jsonl` (SHA-256
`9d7dd095204a8abe1ed68f9d756535b8e938fae499fc4a2d508833e3f08ad4ba`),
`analyze_globale_complet.txt`, `inventaire_lot.txt`, `sha_fige.txt`,
`tree_fige.txt`, `exit_code.txt`, `EMPREINTES.sha256`.

### §23.7 Préversion — actualisée

`[MESURÉ]` `flutter build web --release --pwa-strategy=none
--dart-define=flutter.inspector.structuredErrors=false
--dart-define=debugShowCheckedModeBanner=false` → **Built `build/web`** (68,1 s) ;
`preview_server.py --port 5060` → **HTTP 200** ; URL publique
`https://5060-ilt6ww9jtq2dj7oqluwio-5185f4aa.sandbox.novita.ai`.

### §23.8 Périmètre — aucun élargissement

`[MESURÉ]` Fichiers modifiés depuis `4b01e73` (hors documentation et preuves) :
`lib/models/zt_models.dart`, `lib/screens/fiche_cheval_screen.dart`,
`lib/services/zone_turf_service.dart`,
`test/mandat2512_a14_fiche_affichage_note_effective_test.dart`,
`test/mandat2512_a17_admissibilite_historique_test.dart`.

`[MESURÉ]` **Aucune** modification de `pubspec.*`, `android/`, `web/`,
`analysis_options.yaml`, `lib/services/ia_pronostic_engine.dart`,
`lib/screens/paris_detail_screen.dart`. `analyseJourneeComplete()`, barème
`MouvementCote.scoreIA`, poids IA, composite des 19 critères, sept seuils D4,
fenêtres temporelles, TOP3/ELO/gains, `kPurgeE1CActivee`,
`_maxPronostics`, `_maxPronosticsAge`, notifications R21, échéances T0/T−10,
compatibilité sauvegardes, archives T0 : **aucune ligne touchée**. Aucun test
affaibli, ignoré ou supprimé. **BLOC 3 non ouvert.**

### §23.9 Statut APK — inchangé

`[DÉCLARÉ]` **APK non compilée dans cette passe** (consigne : « Ne pas compiler
d'APK pour le moment »). La réserve ouverte au §22.1 reste ouverte : une APK
universelle signée incluant A05/A14/A17 reste à produire. L'APK de référence
demeure `/home/user/livrables/Pronostic_Hippique_2_451f7b6_app-release.apk`
(76 243 397 o). **Aucune sauvegarde, preuve ou historique supprimé.**
