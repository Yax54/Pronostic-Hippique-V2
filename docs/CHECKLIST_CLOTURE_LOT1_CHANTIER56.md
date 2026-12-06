# CHECKLIST DE CLÔTURE — LOT 1 / CHANTIER 56

**Référence opérationnelle de clôture.** Ne remplace aucun contrat
fonctionnel ni technique existant.

- Branche : `main` unique · **aucun push GitHub** · aucun engagement du LOT 2
- `kPurgeE1CActivee = false` · Flutter 3.35.4 / Dart 3.9.2 gelés
- Dernière actualisation : **É4-C TERMINÉ — PREUVES §8.3 À §8.8 EXÉCUTÉES (24 TESTS VERTS), ET CORRECTION D'UN RAPPORT ANTÉRIEUR ERRONÉ SUR LA SUITE INTÉGRALE** — la migration SQLite v4 → v5 est désormais démontrée additive, idempotente, non destructive, avec conservation du **contenu intégral** des 18 tables, de leurs index (dont l'index PARTIEL) et de leurs contraintes **effectives**, création conforme des 8 tables `c56_*`, passage réel de `user_version` 4 → 5, **rollback à 4 sur 4 points d'échec distincts** sans aucune table partielle, **chemin `onUpgrade` RÉEL** avec contre-épreuve anti-interblocage, et refus **non destructif** des downgrades. ★ **RECTIFICATION `[MESURÉ]`** : le run de suite intégrale du tour précédent **n'était PAS interrompu** — son verdict final est **`16:11 +5110 ~1: All tests passed!` EXIT=0**. Mon rapport antérieur, qui le décrivait comme coupé par son `timeout` et sans verdict, était **faux** ; il est corrigé ici et en 9.2. Les **66 exigences principales** sont conservées. Décompte **mesuré mécaniquement** après ce tour (script `re.match(r'^(\d+\.\d+)(-\w+)?$')` sur le champ 1 des lignes de tableau, statut lu au champ 3) : **55 VALIDÉ / 5 PARTIEL / 3 OUVERT / 3 À VÉRIFIER = 11 restantes** sur les **66 exigences principales** ; les **13 sous-lignes** sont comptées à part et sont désormais **13 VALIDÉ / 0 PARTIEL** (9.2-bis est close ce tour). ⚠️ Le total de 66 et le décompte 55/5/3/3 sont **inchangés par la clôture de 9.2-bis** : 9.2-bis est une SOUS-LIGNE de 9.2, qui était déjà `VALIDÉ`. Présenter cette clôture comme un gain d'exigence principale serait un mensonge. Voir §9bis.

## Statuts

| Statut | Sens |
|---|---|
| **VALIDÉ** | Exigence démontrée par une preuve exécutable citée. |
| **PARTIEL** | Une partie seulement est démontrée ; le reste est nommé. |
| **OUVERT** | Correction ou réalisation nécessaire, non commencée. |
| **À VÉRIFIER** | Preuve insuffisante ou absente ; ne doit jamais être lu comme acquis. |

> **Règle de lecture.** Une ligne `VALIDÉ` sans référence de test exécutable
> n'existe pas dans ce document. Une ligne `À VÉRIFIER` **n'est pas** un
> succès : c'est une absence de preuve, déclarée comme telle.

---

## 1. ARB-27 — Restauration volontaire ≠ retour arrière technique

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 1.1 | Le drapeau `rollbackTechnique` existe dans `DepotSqlite.restaurerDepuisInstantane` et pilote une politique distincte | **VALIDÉ** | `b1dc31b` | `e4_b3_arb27_test.dart` R2, R3 (31 verts avec `e4_b3_metadonnees_test.dart`) | — |
| 1.2 | Restauration **volontaire** ⇒ curseurs de balayage réinitialisés (ARB-18) | **VALIDÉ** | `b1dc31b` | R1 : `e1c_purge_curseur` → `{"d":null,"e":null}` | — |
| 1.3 | Retour arrière **technique** ⇒ curseurs **restitués** à la valeur authentique antérieure | **VALIDÉ** | `b1dc31b` | R2 | — |
| 1.4 | Les deux chemins produisent des résultats **différents** sur le même instantané (le drapeau n'est pas décoratif) | **VALIDÉ** | `b1dc31b` | R3 : `apresVolontaire != apresRollback` | — |
| 1.5 | Le **registre de purge** n'est jamais réinitialisé, ni en volontaire ni en rollback | **VALIDÉ** | `b1dc31b` | R4 | — |
| 1.6 | Le diagnostic **publie** la politique réellement appliquée et la nature de l'opération | **VALIDÉ** | `b1dc31b` | R5 (`nature_operation`, `curseurs_politique`) | — |
| 1.7 | **Site de production n°1** : `transaction_globale.dart` (retour arrière technique) passe `rollbackTechnique: true` | **VALIDÉ** | `bd6bce4` | Lecture `transaction_globale.dart:478-481` + `e4_b4_amorcage_test.dart` B1 (`etat_initial` réellement rétabli) | — |
| 1.8 | **Site de production n°2** : `restaurateur.dart` (restauration volontaire) laisse `rollbackTechnique` à `false` | **VALIDÉ** | `bd6bce4` | Lecture `restaurateur.dart:840` (aucun argument) + R1/R5 | — |
| 1.9 | **Chaîne réelle** de reprise après interruption : retour arrière exécuté et état antérieur rétabli, verdict `recupere` | **VALIDÉ** | `bd6bce4` | `e4_b4_amorcage_test.dart` B1, B2, C9 | — |
| 1.10 | Un retour arrière **annoncé mais échoué** est `BLOQUÉ`, jamais présenté comme réussi | **VALIDÉ** | `bd6bce4` | `e4_b4_amorcage_test.dart` C7 | — |
| 1.11 | `Restaurateur.restaurer()` (chaîne volontaire complète, layout structuré + legacy) exécuté de bout en bout | **VALIDÉ** | antérieur | `restaurateur_test.dart` (26 tests, appels réels `restaurateur.restaurer(`) | — |
| 1.12 | `kPolitiqueMeta` **déclarée** vs **geste réel** : confrontation mesurée, et la confrontation détecte des divergences connues | **VALIDÉ** | `b526282` | `e4_b4_arb38_politique_meta_test.dart` Q1a–Q4a (10 verts, contre-épreuve Q2a-bis : 5 divergences détectées + 1 cas concordant) | — |
| 1.13 | `kPolitiqueMeta` est **effectivement consultée** par un chemin de décision (et non seulement énumérée dans un diagnostic) | **VALIDÉ** | `c8bad31` | `e4_b4_s113_politique_meta_effective_test.dart` — **10 tests, 10 réussis**. Détail §9.3-sexies | — |

**Conclusion ARB-27 — `VALIDÉ`** sur l'exigence fonctionnelle (politique
distincte, deux sites de production câblés, chaînes réelles démontrées).
Le point **1.13** est désormais **`VALIDÉ`** : `kPolitiqueMeta` n'est plus
purement documentaire, elle **gouverne** le geste de réinitialisation.

---

## 2. Registre de purge, marqueur et quota — pendant les chaînes de restauration

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 2.1 | Registre de la fenêtre glissante 24 h : quota réel, expiration, contradiction | **VALIDÉ** | antérieur | `e1c_f2_fenetre_atomicite_test.dart`, `e1c_purge_pronostics_test.dart`, `e1c_cloture_verifications_test.dart` — **108 verts** | — |
| 2.2 | Le registre n'est **pas réinitialisé** par une restauration volontaire ni par un rollback | **VALIDÉ** | `b1dc31b` | `e4_b3_arb27_test.dart` **R4** | — |
| 2.3 | Le registre et le marqueur sont **conservés** par la politique meta (les deux sens) | **VALIDÉ** | `9261758` | `e4_b3_metadonnees_test.dart` (31 verts avec ARB-27) ; `e4_b4_arb38_politique_meta_test.dart` Q3a/Q3b | — |
| 2.7 | La chaîne `Restaurateur.restaurer()` (layout structuré) ne transporte ni n'écrase le registre local | **VALIDÉ** | `1f4557e` | **T2.7a** : registre local intact après restauration d'une sauvegarde portant un AUTRE registre (les deux valeurs diffèrent : le test discrimine) | — |
| 2.4 | Le registre **survit à une reprise après interruption** (retour arrière technique réel) | **VALIDÉ** | `1f4557e` | `e4_b4_f2_registre_chaines_reelles_test.dart` **T2.4a** (registre + marqueur restitués, quota reconstitué = 100−7), **T2.4b** (registre non corrompu : marqueur non perdu) | — |
| 2.5 | Le **quota effectif** est inchangé après une restauration volontaire (aucun quota rendu) | **VALIDÉ** | `1f4557e` | **T2.5a** (40 suppressions ⇒ quota 60 avant ET après restauration) ; **T2.5b** contre-épreuve (registre vide ⇒ 100, consommé ⇒ 60 : la mesure discrimine) | — |
| 2.6 | Le marqueur ne crée pas de **faux « disparition »** après restauration | **VALIDÉ** | `1f4557e` | **T2.6a** (vide + marqueur < 24 h ⇒ corrompu, quota 0) ; **T2.6b** (vide + ≥ 24 h ⇒ quota plein) ; **T2.6c** (la restauration ne fabrique pas cet état) | — |

---

## 3. Cohérence RAM — 8 services (ARB-33 · ARB-35 · ARB-37)

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 3.1 | Le coordinateur de resynchronisation existe et son retrait est **mesuré** | **VALIDÉ** | `c8b1d52` | `e4_b4_arb29_coordinateur_test.dart` | — |
| 3.2 | La coordination **refuse réellement** les écritures pendant la restauration (réentrance par zone) | **VALIDÉ** | `52c3eec` | `e4_b4_arb30_ecritures_concurrentes_test.dart`, `e4_b4_arb34_producteurs_test.dart` K1–K8 | — |
| 3.3 | Réservation d'écriture prise **avant** la mutation RAM (la garde tardive est mesurée comme perte silencieuse) | **VALIDÉ** | `d60efa0` | K1 contre-épreuve mesurée (retrait du wrapper ⇒ échec) | — |
| 3.4 | ELO : lecture seule (`UnmodifiableMapView`), comparaison par **identités ET valeurs** | **VALIDÉ** | `804a308` | `e4_b4_arb35_elo_lecture_seule_test.dart` J1–J6 (J4 : 2 vs 2 valeurs différentes détectées) | — |
| 3.5 | Repository : comparaison de **contenus** (divergences à cardinalité identique détectées) | **VALIDÉ** | `1e46dc4` | `e4_b4_s4_repository_source_test.dart` N1a–N4a (10 verts) | — |
| 3.6 | Contrat historique du champ `source` établi **au niveau modèle** | **VALIDÉ** | `1e46dc4` | N1a/N1b/N1c | — |
| 3.7 | Identification fiable de la première installation, sans inventer de date | **VALIDÉ** | `8272f75` | `e4_b4_arb36_installation_test.dart` M1–M11 (M3 : date locale préservée) | — |
| 3.8 | Champs persistants **restants** de Alertes, UserPrefs, Personnalité, Badges, Mémoire IA, QGP vérifiés **par valeurs** | **PARTIEL** | `71a92cb` | 7 services sur 8 instrumentés ; UserPrefs vérifié sur `typeFavori` seulement | Nommer et vérifier les champs restants, ou déclarer l'écart. |
| 3.9 | Aucun `avertissement` ne remplace un contrôle **bloquant** de sécurité | **À VÉRIFIER** | — | Séparation `problemes` / `avertissementsCoherence` existe ; non auditée service par service | Audit : pour chaque service, dire si l'échec est bloquant ou seulement remonté. |

---

## 4. ELO — décisions effectives et tests E1 / E8

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 4.1 | Source de référence ELO gouvernée par `BasculeElo.sqliteEstReference` | **VALIDÉ** | `71a92cb` | `_verifierElo` + J1–J6 | — |
| 4.2 | Le marqueur ELO est **restitué**, pas seulement diagnostiqué | **VALIDÉ** | `0200d56` | `e4_b3_audit_elo_test.dart` | — |
| 4.3 | **Épreuve E1** « Intégrité de l'IA : 19 critères, poids, formules » | **À VÉRIFIER** | — | Aucun test nommé E1 ne couvre 19 critères + poids + Σ=1,26 | Localiser un test existant, sinon écrire l'inventaire comparatif **sans rien modifier**. |
| 4.4 | **Épreuve E8** « Absence de dérive » (séries temporelles, détection de rupture) | **À VÉRIFIER** | — | Aucun test correspondant identifié | Écrire la mesure, sans toucher aux poids ni aux formules. |
| 4.5 | Les **décisions effectives** de `BasculeElo` sont vérifiées (pas la conservation d'une chaîne JSON) | **PARTIEL** | `0200d56` | `bascule_elo_test.dart`, `bascule_elo_replique_test.dart` existent | Vérifier que les assertions portent sur `sqliteEstReference`, pas sur `meta`. |

---

## 5. ARB-26 — Diagnostic tri-partite de l'origine des incohérences

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 5.1 | Diagnostic couvrant **tous** les chemins et distinguant les origines | **VALIDÉ** | `ARB-26` | `e4_b4_arb26_diagnostic_tous_chemins_test.dart` **A1–A4, B1–B3, C1** (8 verts). Publication déplacée dans le `finally` : le diagnostic existe désormais sur les refus prononcés AVANT mesure (source = destination), sur les refus de version (inconnue, future) et sur la violation de clé étrangère détectée DANS la transaction. `kDiagnosticNonMesure` distingue explicitement « contrôle non effectué » de « zéro violation mesuré ». Isolation mesurée par A4 (le diagnostic d'une opération ne survit pas à la suivante). Aucune décision de refus modifiée, aucune exception masquée | — |
| 5.2 | Interdiction de déduire l'origine de l'égalité des tuples `foreign_key_check` | **VALIDÉ** | `8a20320` | Aucun `rowid` utilisé comme preuve d'origine (lecture) | — |
| 5.3 | Aucune réparation automatique, aucune désactivation des FK | **VALIDÉ** | `8a20320`, `1027a7f` | `d41983f` (refus non destructif) | — |
| 5.4 | La sécurité de la restauration prime sur la précision du diagnostic | **VALIDÉ** | `8a20320` | Refus avant écriture (`restaurateur.dart` §1) | — |

---

## 6. Compatibilité structurelle

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 6.1 | Ordre d'insertion **topologique** depuis le graphe FK réel | **VALIDÉ** | `8e56d91` | `e4_b1` (7 tests) | — |
| 6.2 | Ordre de **suppression** inverse exact | **VALIDÉ** | `d41983f`, `1027a7f` | Fixtures A–F, 10 tests | — |
| 6.3 | Refus **non destructif** des dépendances hors périmètre | **VALIDÉ** | `d41983f` | Fixtures A–F | — |
| 6.4 | Vérification de la **structure réelle** de l'instantané (colonnes), un numéro de version ne suffisant pas | **VALIDÉ** | `8a20320` | É4-B3 §4/§5 | — |
| 6.5 | Contrôles structurels **FK, UNIQUE, DEFAULT, triggers** avec compatibilité **démontrée** | **VALIDÉ** | `c1133d1` | `e4_b4_s65_compatibilite_structurelle_test.dart` — **11 tests, 11 réussis** : A1–A2, B1–B4, C1–C2, D1–D3. Détail §9.3-quater | — |

---

## 7. Contrôles bloquants du restaurateur · multi-supports

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 7.1 | Sauvegarde illisible / format non reconnu ⇒ refus **avant** écriture | **VALIDÉ** | antérieur | `restaurateur_test.dart` (171-207) | — |
| 7.2 | Bloc **altéré** ⇒ refus, aucun autre bloc appliqué | **VALIDÉ** | antérieur | `restaurateur_test.dart` (207-252) | — |
| 7.3 | `dossierTemp` inexistant ⇒ refus **avant** écriture | **VALIDÉ** | antérieur | `restaurateur_test.dart` (438) | — |
| 7.4 | Instantané de retour arrière **non vérifiable** ⇒ refus sans avoir touché aux données | **VALIDÉ** | antérieur | `restaurateur.dart:518-525` + tests | — |
| 7.5 | Échec **pendant** l'application ⇒ retour arrière **complet**, ou ÉCHEC DÉCLARÉ avec instantané conservé | **VALIDÉ** | antérieur | `restaurateur.dart:869-890` ; `reprise_restauration_test.dart` | — |
| 7.6 | Multi-supports : `dossierBase` absent ⇒ refus (jamais de restauration partielle) | **VALIDÉ** | antérieur | `restaurateur.dart:397-403` | — |
| 7.7 | Les **contrôles post-application** (`controlerCoherence`, références orphelines) sont-ils **bloquants** ou seulement des messages ? | **VALIDÉ** | `32f3553` + ARB-39 | `e4_b4_arb39_chemin_legacy_test.dart` — **20 tests, 20 réussis** (groupes A–I). Voir 7.7-bis. | — |
| 7.7-bis | **ARB-39 — LE CHEMIN LEGACY EST SÉCURISÉ PAR LE MÊME MOTEUR, ET LES CONTRÔLES SONT BLOQUANTS.** `[MESURÉ]` AVANT : les deux contrôles post-application n'ajoutaient qu'un `messages.add(...)` puis rendaient `reussie: true` — une perte présentée comme un succès ; et l'instantané legacy était un `.ptg` limité aux ratings qu'**aucun** mécanisme ne consommait (`grep` sur tout `lib/` : zéro référence hors `restaurateur.dart`), donc `rollbackDisponible` annonçait une garantie inexistante. ★ **Correctif** : `TransactionGlobale.capturer(supports: {'sqlite_complet'})` = `VACUUM INTO` de la **BASE ENTIÈRE** (ratings, rapports, bilans, références, meta), `declarerIntention` + marqueur durable `kMetaRestaurationEnCours` publié **avant toute écriture**, classification **bloquants / informatifs**, et **un seul** moteur de retour arrière (`TransactionGlobale.annuler`) — l'ancienne méthode `rollback` morte est supprimée. Périmètre du support **réduit à ce que ce chemin modifie réellement** : `prefs_complet` et `fichiers_permanents` ne sont **pas** capturés, parce qu'il n'y écrit ni préférence ni fichier (`[MESURÉ]` : sites d'écriture = `_appliquerElo`, `insererRapport`, `ajouterCopieRapport`, `insererBilan`, `ajouterReferenceBilan`, `enregistrerConflit`, `journaliser`). ★ **La provenance d'une référence orpheline est mesurée AVANT la première écriture par IDENTITÉ** (`empreintesReferencesOrphelines`, `SELECT DISTINCT`), **jamais par cardinalité** : `intersection` = **héritée** (informative, dite comme telle), `difference` = **introduite** (bloquante, annule). Une mesure d'entrée impossible rend le cas **bloquant** — une provenance inconnue n'autorise ni le succès ni la tolérance. ★ **Absence de faux succès** : deux gardes dans `annuler` refusent un instantané **sans manifeste** et un instantané **sans support connu**, après que j'eus mesuré qu'un instantané corrompu ne rétablissait RIEN en rendant `reussie: true`. ★ **Nouveaux groupes H et I** (voir 7.7-ter). | **VALIDÉ** | `32f3553` | Fichier **20/20** ; suite **679/679** (mesure du 1er tour) → **685/685** après le groupe J | — |
| 7.7-ter | **ÉCHEC RÉEL DU RETOUR ARRIÈRE, BLOCAGE, ET RESYNCHRONISATION RAM — LES QUATRE PREUVES DEMANDÉES.** `e4_b4_arb39_chemin_legacy_test.dart`, groupes **H** et **I**. **(H1)** retour arrière rendu **réellement impossible** (instantané conservé mais contenu inexploitable) : `annulation.reussie == false`, action **≠ `actionAnnulee`** et **= `actionIncoherence`**, **marqueur conservé** pointant l'instantané, `etatRestaurationSuspendu()` le voit, instantané **présent**, **aucune donnée supprimée en plus**. ★ **Défaut réel corrigé ici** : `[MESURÉ]` avant correction, ce chemin effaçait le marqueur **même en échec** (deux `_ecrireMeta` hors du `if (reussie)`) et rendait `actionAnnulee`, dont le libellé est « retour arrière rejoué » — donc `AmorcageRestauration` ne bloquait plus (`suspendu_persistant` repose sur ce marqueur) et `messageUtilisateur` (`profile_profil_tab.dart:1408`) annonçait « vos données antérieures ont été rétablies » sur un état **mixte**. Message désormais **séparé** selon `annulation.reussie`. **(H2)** blocage effectif : `etatRestaurationSuspendu()` rend le marqueur, `exigerEtatSain()` **lève**, et la reprise sans instantané rend `actionIrrecuperable` **sans rien détruire**. ⚠️ **Écart déclaré, non corrigé** : `exigerEtatSain()` n'a **aucun appelant de production** (`grep` sur `lib/` : définie `depot_sqlite.dart:224`, citée seulement en commentaire) — le blocage effectif repose donc sur `main.dart` via le verdict d'amorçage (`retour_arriere_echoue`), pas sur cette garde. **(H3)** **contre-épreuve** : un retour arrière qui réussit **lève** le marqueur et ne bloque rien — donc H1/H2 mesurent un indicateur, non un résidu permanent. **(I1)** après restauration legacy réussie, `CoordinateurResynchronisationRam.resynchroniser()` (ARB-28, appelé **chez l'appelant** comme `backup_service.dart:2042`) rend un bilan positif, `EloService` traité **une fois**, et la RAM porte **1900.0** (l'état restauré) et non **1400.0**. **(I2)** après retour arrière réussi, la RAM revient à **1000.0** : la base ne contient plus 2000.0, donc le service concerné **utilise** l'état rétabli. **(I3)** **contre-épreuve** : sans appel au coordinateur, la RAM reste sur **800.0** pendant que la base porte **1800.0** — donc I1/I2 ne sont pas des artefacts. ⚠️ **Mesure de méthode** : mes trois premières tentatives rendaient `Actual: <null>` non par absence de rechargement mais parce qu'`EloService` lit la base ouverte par `PontElo`, pas celle de la fixture ; le groupe **I** branche donc `PontElo.ouvrir(racineForcee:)`. **Aucun service rechargé inutilement, aucun `recharger()` dupliqué, aucune politique de revalorisation inventée.** | **VALIDÉ** | `32f3553` | Groupes H+I : **6/6** dans **20/20** | — |
| 7.7-quater | **APPLICATION DÉJÀ OUVERTE — LA PROTECTION MANQUANTE ÉTAIT L'AFFICHAGE, ET ELLE EST MAINTENANT PROUVÉE.** `e4_b4_arb39_app_ouverte_test.dart`, groupe **J**, **6 tests**. ★ **Ce qui était déjà couvert, et que je ne refais pas** : le blocage du **prochain démarrage** — `main.dart:119` refuse de construire l'application normale sur `!verdict.autoriseFonctionnementNormal`, `amorcage_restauration.dart:288` rend `suspendu_persistant` et `:343` `retour_arriere_echoue`, et le marqueur survit désormais à un échec (ARB-39 §7). ⚠️ `DepotSqlite.exigerEtatSain()` n'a **aucun appelant de production** : ce n'est **pas** un trou du blocage, c'est une garde **redondante non branchée**, prouvée fonctionnelle par `e4_b4_multisupports_test.dart:241-258` et dont l'absence d'appelant est **déjà déclarée** (`e4_b4_amorcage_test.dart:7`). Rien n'a été ajouté là. ★ **Ce qui manquait réellement** : `[MESURÉ]` `BackupService` calcule `memoireEnEchec` (`:2128`, `:2638`) et l'expose par `memoireResynchronisee`, mais le **seul** consommateur d'interface ne lisait NI ce getter, NI `avertissementMemoire`, NI `avertissementsMemoire` : il affichait **toujours** « ✅ Vos données sont disponibles immédiatement ». L'utilisateur dont l'application **reste ouverte** — celui que le blocage du prochain démarrage ne protège **pas encore** — lisait un succès plein sur un état où un service portait encore l'ancienne valeur : il pouvait retenter, donc produire un second apprentissage. **Correctif** : fonction pure `messageEtatMemoirePourAffichage` (extraite pour être vérifiable sans monter de widget) et branchée dans le dialogue. **J1** cas sain · **J2** échec ⇒ réserve nommée, risque dit, conduite à tenir, détail du service remonté · **J3 CONTRE-ÉPREUVE DISCRIMINANTE** : deux résultats ne différant **que** par `memoireEnEchec` produisent **deux messages différents** — cette assertion **échoue sur le code d'avant** · **J4** un simple avertissement (ARB-32 §4) ne déclenche **pas** la réserve ⇒ pas de faux positif · **J5** échec sans détail reste honnête · **J6** `kPurgeE1CActivee` reste `false`. | **VALIDÉ** | `c5b27b5` | Fichier **6/6** ; suite **685/685** | — |
| 7.8 | Sécurisation multi-supports **complète** (prefs, SQLite, fichiers permanents, cache exclu) | **PARTIEL** | antérieur | `raccordement_backup_test.dart` | Nommer les supports non co
| 7.8-bis | **ARB-40 — LA PROTECTION QUI SURVIT À L'ÉCHEC, ET LES QUATRE FAUX SUCCÈS QU'ELLE FERME.** `[MESURÉ]` Défauts trouvés et corrigés, chacun avec sa contre-épreuve : **(1)** `suspendre()` n'avait **aucun appelant de production** (`_suspendu` toujours `false`), donc la période critique n'existait que dans les tests. **(2)** Une restauration dont la **resynchronisation RAM** échouait était déclarée réussie : « ✅ Vos données sont disponibles immédiatement » s'affichait sur une mémoire en retard (défaut `c5b27b5` / ARB-39 §J). **(3)** `restauration_a_valider` — marqueur du travail TERMINÉ mais NON ACQUITTÉ — était **restitué** par un retour arrière technique (l'instantané ayant été capturé avant sa pose), ce qui **effaçait le verdict** ; et une **sauvegarde ordinaire** pouvait l'importer, produisant un faux blocage permanent. **(4)** Un **refus silencieux** d'une restauration interne laissait le stockage vide ; la resynchronisation relisait ce stockage vide, disque et mémoire **concordaient**, et la restauration était **déclarée réussie** en ayant perdu les données (T13). ★ **Architecture retenue, deux états distincts** : *période critique* (`_suspendu`, temporaire, refermée dans `finally`) vs *suspension durable* (`_suspenduDurablement`, VERDICT d'intégrité, levée **uniquement** par le responsable autorisé après récupération + relecture + mémoire confirmée + acquittement). `reparer()` ne touche **jamais** l'état durable — prouvé par K/L/M. ★ **Portée et expiration du jeton PROUVÉES** (`e4_b4_arb40_jeton_portee_test.dart`, **20 tests**), voir 7.8-ter. ★ **Consommation PROUVÉE** : `_restaurerDepuisJson` **consomme** désormais l'issue des restaurations internes ; une opération NÉCESSAIRE (clé présente, donnée non recalculable) refusée ou non appliquée interdit `succes: true` et force `integriteIndeterminee` ⇒ suspension durable + récupération par le mécanisme **existant** (`_appliquerVerdictIntegrite`). ★ **Contre-épreuve décisive anti-faux-succès** : le contrôle d'application est **structurel** (identité des objets attendus, pas un total) et **obligatoire** — une exception ABSORBÉE par un `try/catch` historique produit `appliquee = false` avec `absorbee = true`, jamais un succès. ★ **Ce qui n'a PAS été fait, et qui reste ouvert** : la **suite intégrale** (9.2), le comptage des `skip` (9.4) et le rapport de clôture (9.6). Les vérifications sur **appareil Android réel** restent **obligatoires et NON revendiquées** — tout est mesuré sous `sqflite_common_ffi`. | **VALIDÉ** | `66e6996`, `345decf`, `51ccea0`, `c6fd537`, `cf7e0fa`, `962b0ec` | **Preuves exécutables, toutes vertes** : `e4_b4_arb40_suspension_effective_test.dart` (groupes K/L/M, **11 tests**, `51ccea0`) · `e4_b4_arb40_marqueur_validation_test.dart` (**11 tests** N1–N11, `345decf`) · `e4_b4_arb40_interface_continuite_test.dart` (**5 tests** P1–P5, `c6fd537`) · `e4_b4_arb40_jeton_portee_test.dart` (**20 tests**, `962b0ec`) · `v5_backup_restore_test.dart` dont **T13** (`+17`, `66e6996`). **Mesures** : `flutter analyze lib/` → `No issues found!` ; jeton_portee `00:05 +20` EXIT=0 ; non-régression élargie v5+marqueur+interface+suspension+arb29+arb30+arb34 `00:24 +73` EXIT=0. | Poursuivre le LOT 1 (exigences non-`VALIDÉ`). **Ne pas recommencer** ARB-40. |
| 7.8-ter | **PORTÉE, EXPIRATION ET USURPATION DU JETON — LES QUATRE PROPRIÉTÉS DEMANDÉES, CHACUNE AVEC SA CONTRE-ÉPREUVE.** `e4_b4_arb40_jeton_portee_test.dart`, **20 tests, 20 réussis** (`00:05 +20`, EXIT=0). **(A) PORTÉE** : dans le périmètre, le propriétaire écrit (A1) ; **hors** du périmètre la **même** opération est **REFUSÉE** et le refus est **compté** dans `nbRefus` (A2) ; la portée ne **fuit pas** hors du bloc `runZoned` (A3) ; un producteur ordinaire reste refusé (A4) ; la **réentrance légitime du même jeton** reste possible (A5, C2) — les protections existantes ne sont donc pas cassées. **(B) EXPIRATION** : `estActif` devient `false` après `reparer()` (B1) ; ★ **B2 CONTRE-ÉPREUVE DÉCISIVE** : un jeton **périmé** ne redevient **pas** actif quand une **AUTRE** période s'ouvre — cette assertion **échouait sur le code de `cf7e0fa`**, où `estActif` valait `_coordination._suspendu` et où un jeton mort se croyait vivant parce qu'**une** période était ouverte ; un jeton périmé fourni **explicitement** est refusé (B3) et **ne referme pas** la période d'autrui (B4) ; `suspendre()` refuse une seconde ouverture simultanée (B5). **(C) JETON ÉTRANGER** : recouvrir un périmètre déjà ouvert par un **autre** jeton actif lève un `StateError` (C1). **(D) OPÉRATION DIFFÉRÉE** : une tâche **créée dans la zone** puis reprise **après** la fermeture ne bénéficie d'**aucune** autorisation de restauration (D1) ; ★ **D2 CONTRE-ÉPREUVE ANTI-USURPATION** : la même tâche reprise pendant la période d'un **AUTRE** est **REFUSÉE** — c'est le scénario exact où l'ancienne implémentation laissait passer ; elle ne peut pas non plus **refermer** la nouvelle période (D3). **(E) CONSOMMATION** : ★ **E2** aucune exception remontée mais contrat non rempli ⇒ `appliquee` **faux**, `absorbee` **vrai** — « absence d'exception » n'est pas « application réussie » ; une levée ⇒ `echouee` et **jamais** `appliquee` (E3) ; un **refus ne consulte pas** le contrôle d'application (E4), car sa cause est le refus et non une application partielle ; `refusee` et `echouee` restent **distinctes** (E5). | **VALIDÉ** | `962b0ec` | `e4_b4_arb40_jeton_portee_test.dart` **20/20** ; non-régression élargie **73/73** EXIT=0 | — |uverts. |
| 7.8-quater | **ARB-40 §5 — LE CONTRÔLE D'APPLICATION PORTE SUR LES VALEURS ET SUR LA PERSISTANCE RÉELLE, ET LA TOLÉRANCE SUR `dateCourse` ABSENTE EST BORNÉE.** `[MESURÉ]` **Ce qui était insuffisant, énoncé exactement** : le contrôle branché en `962b0ec` comparait des **identités** (`id`, ou `courseKey|typePari|source`) **dans l'ordre**. Deux listes peuvent porter les **mêmes identifiants**, dans le **même ordre**, et des **valeurs entièrement différentes** — le contrôle rendait alors « conforme », c'est-à-dire validait une altération de contenu. Il ne disait rien non plus du **disque** : les deux `_sauvegarder()` enveloppent leur écriture dans un `catch { debugPrint }`, donc une **écriture perdue** était **INOBSERVABLE**. ★ **Repository — ARB-37 RÉUTILISÉ, AUCUNE DUPLICATION** : `analyserJsonListe` (relecture au niveau MODÈLE) + `comparerListes` (multiplicités par identité complète, rapprochement `courseKey|typePari`, `champsDivergents` sur **10 champs** persistés). ★ **QGP — comparaison de VALEURS sans nouveau mécanisme** : les trois modèles portent déjà leur sérialisation canonique (`toJson`), celle-là même que `_sauvegarder()` écrit ; les maps sérialisées sont confrontées position par position, et un écart **NOMME** le champ divergent. Aucune liste de champs n'est recopiée : un champ ajouté au modèle entre dans la comparaison sans toucher au contrôle. ★ **PERSISTANCE rendue observable** : `ControleApplication` passe de `String? Function()` à `Future<String?> Function()`. `[MESURÉ]` dans `shared_preferences-2.5.3/lib/src/shared_preferences_legacy.dart` : `_setValue` écrit `_preferenceCache[key] = value` **AVANT** d'appeler le store (l.178-187) ⇒ un `getString` seul prouverait le **cache**, pas l'écriture. Seul `reload()` (l.227-232) vide le cache et le reconstruit **depuis le store**. ★ **DÉFAUT RÉEL DÉCOUVERT PAR LA CONTRE-ÉPREUVE, ET CORRIGÉ** : `fromJson` est tolérant sur `dateCourse` absent et fabrique `DateTime.now()` de **chaque côté** ⇒ deux horloges distinctes ⇒ **faux positif** de divergence. Tolérance **nommée et bornée** à ce seul champ et à ces seules entrées. ★ **LA BORNE DE CETTE TOLÉRANCE EST ELLE-MÊME PROUVÉE (T3)** : quand la date est **RÉELLEMENT PRÉSENTE**, une divergence de date est **signalée et nommée** ; deux dates **identiques** ne produisent **aucun** écart. Une tolérance mal bornée aurait réintroduit le défaut qu'elle corrige. ⚠️ **Ce que ce contrôle ne prouve PAS** : que l'écriture a atteint le support physique. Ce qui est prouvé est plus étroit et exactement énonçable : « le store expose la valeur attendue après `reload()` ». | **VALIDÉ** | `6fe98ff`, `e180c53`, `4a4c77a` | **Preuves exécutables** : `e4_b4_arb40_controle_valeurs_persistance_test.dart`, **12 tests**, `00:05 +12: All tests passed!` EXIT=0 — V1-V5 (valeurs à identités égales), P1-P4 (persistance échouée détectée / persistance réelle acceptée), T1-T3 (le contrôle n'est pas systématiquement négatif ; entrée illisible signalée ; tolérance `dateCourse` bornée). Non-régression ARB-40 (5 fichiers) : **`00:19 +58: All tests passed!`** EXIT=0. `flutter analyze lib/` → `No issues found!`. | Ne pas rouvrir sans lacune démontrée. |

---

## 8. É4-C — Migration SQLite v4 → v5 (autorisée, non engagée)

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 8.1 | Autorisation de passer `kVersionSchema` 4 → 5 | **VALIDÉ** | — | Arbitrage ARB-25 + confirmation explicite | — |
| 8.2 | **Prérequis** : stabilité du contrat de restauration et du retour arrière démontrée | **PARTIEL** | `bd6bce4`, `b526282`, `1f4557e`, `d4bc595` | ARB-27 validé ; **2.4, 2.5, 2.6 VALIDÉS au commit `1f4557e`** (`e4_b4_f2_registre_chaines_reelles_test.dart`, 8 tests) ; **7.7 VALIDÉ** (`d4bc595`) | — |
| 8.3 | Migration **additive**, transactionnelle, non destructive | **VALIDÉ** | `5142a76`, `cf1f3e6` | `test/audit/e4c_migration_v4_v5_test.dart` — `§8.3 A1` (différence ensembliste des tables vide + exactement 8 tables ajoutées) et `§8.3 A2` (rejeu du DDL : empreinte structurelle ET contenu identiques, **idempotence mesurée**). `00:05 +24: All tests passed!` | — |
| 8.4 | Les **18 anciennes tables** conservées avec données et contraintes | **VALIDÉ** | `cf1f3e6` | `§8.4 A1` (**contenu intégral** : chaque ligne sérialisée à clés triées, comparée ligne par ligne et colonne par colonne — pas un compte), `A1b` (contre-épreuve de la tolérance), `A2` (index historiques, **SQL de création comparé**, index PARTIEL `idx_courses_identite` et sa clause `WHERE` vérifiés), `A3` (empreinte structurelle : SQL + table_info + index + FK), `A4` (**contraintes EFFECTIVES** : l'index UNIQUE partiel refuse réellement un doublon à hippodrome différent et autorise plusieurs NULL). `00:05 +24: All tests passed!` | — |
| 8.5 | **8 tables `c56_*`** ajoutées | **VALIDÉ** | `cf1f3e6` | `§8.5 A1` (les 8 tables, **et elles seules**), `A2` (colonnes et **nombre de FK** de chaque table comparés au DDL déclaré, extrait de `kInstructionsCreationV5` et non recopié), `A3` (chaque index `idx_c56_*` déclaré existe réellement). DDL : `PLAN_TECHNIQUE_REALISATION_CHANTIER56.md:460-595`. | — |
| 8.6 | `PRAGMA user_version` = 5 après migration ; **retour à 4** après échec provoqué | **VALIDÉ** | `cf1f3e6` | `§8.6 A1` (**lu par `PRAGMA user_version` sur le FICHIER**, pas la constante) ; `§8.6 B0/B1/B4/B15` : **4 points d'échec distincts** ⇒ version ≠ 5, **aucune table `c56_*` partielle**, contenu des 18 tables v4 **strictement identique** ; `§8.6-C C1` : **le VÉRITABLE chemin `onUpgrade`** (ouverture par `DepotSqlite`, chaîne complète `onConfigure`/`onCreate`/`onUpgrade`) avec **`timeout(20 s)` explicite** comme contre-épreuve anti-interblocage. `00:05 +24: All tests passed!` | — |
| 8.7 | Fixture v4 **indépendante** du DDL v5 ; `neuve v5 ≡ migrée v5` | **VALIDÉ** | `cf1f3e6` | `§8.7 F1` (la fixture ne contient **ni `c56_` ni `schema_sqlite.dart`** hors commentaires ⇒ comparaison **non circulaire**), `F2` (18 tables mesurées, `user_version` = 4, aucune table c56 au départ), `E1` (**empreinte structurelle identique** table par table entre base neuve v5 et base v4 migrée ; écarts **nommés** en cas d'échec), `E2` (limite **dite** : `meta` ne peut pas avoir un contenu identique, seules ses valeurs d'horodatage diffèrent). | — |
| 8.8 | **Aucun downgrade destructif** : refus non destructif + diagnostic, jamais `onDatabaseDowngradeDelete` | **VALIDÉ** | `cf1f3e6` | `§8.8 F1` (**mesure textuelle de TOUT `lib/`** : `onDatabaseDowngradeDelete` absent — test qui échouerait s'il apparaissait un jour), `F2` (base marquée v6 ⇒ `StateError` levée, **version toujours 6**, **aucune table créée**, contenu intégral identique), `F3` (le message **nomme** v6 et v5 et affirme la non-destructivité ⇒ diagnosticable). **Ne protège pas rétroactivement les APK déjà distribuées** — écrit dans le code et ici. | — |
| 8.9 | Restauration d'une **ancienne sauvegarde** : migration sur **copie temporaire**, original inchangé octet par octet | **PARTIEL** | `fcef168` | Montée de version sur copie temporaire + autorisation explicite | Vérifier le refus par défaut en cas de perte de données `c56_*`. |

---

## 9. É4-D et suite intégrale

| Id | Exigence | Statut | Commit | Preuve | Action restante |
|---|---|---|---|---|---|
| 9.1 | É4-D — vérifications §10 | **OUVERT** | — | — | Réaliser après É4-C. |
| 9.2 | Suite **intégrale** du projet dans son état final | **VALIDÉ** | `962b0ec`, `cf1f3e6`, `edabfdc` (état final) | `[MESURÉ]` **★ VERDICT FINAL SUR L'ÉTAT DU LOT 1 : `/tmp/suite_finale2.log` → `15:54 +5134 ~1: All tests passed!` puis `EXIT=0`. Zéro échec (`-0` absent du verdict), zéro `[E]` compté dans le log, **1 skip** (le seul du dépôt).** ★ **RECTIFICATION D'UN RAPPORT ANTÉRIEUR ERRONÉ, CONSERVÉE ICI** : j'avais décrit le run `/tmp/suite_lot1_final.log` comme « coupé par son `timeout`, sans verdict final ». **C'était faux.** Relu jusqu'à la fin, il se terminait par `16:11 +5110 ~1: All tests passed!` EXIT=0 ; la ligne « `08:06 +3591` » que j'avais relevée n'était qu'un point de contrôle en cours de route, et le fichier contient des octets binaires (un `grep` le déclarait « binary file matches » et masquait le verdict). ★ **PREMIÈRE EXÉCUTION SUR L'ÉTAT FINAL (`/tmp/suite_finale_lot1.log`) : `16:16 +5130 ~1 -4: Some tests failed.`** Les 4 échecs ont été **identifiés nommément** puis corrigés (voir 9.3-bis). Ils avaient une **cause racine unique** : des assertions figées sur le littéral `4` alors qu'É4-C a porté `kVersionSchema` à 5 sous l'autorisation de l'exigence 8.1. Aucun n'était une régression de comportement. ★ **STATE FINAL** : `flutter analyze lib/` → `No issues found!` ; `flutter analyze` global → 82 avertissements, **0 dans `lib/`** (54 dans `test/`, 28 dans `tool/`, tous de style). ★ **Comparaison des deux états** : suite antérieure à É4-C `+5110`, état final `+5134` ⇒ **+24**, exactement le nombre de tests ajoutés par `e4c_migration_v4_v5_test.dart`. Aucun test perdu. || — || `cf1f3e6` | Run antérieur à É4-C : `16:11 +5110 ~1: All tests passed!` EXIT=0 (**corrige mon rapport erroné**). Run sur l'état final : `/tmp/suite_finale_lot1.log`, lancé le 2026-12-06 à 11:53 UTC. | Relever le verdict final du run sur l'état final ; exiger `-0` échec et aucun nouveau skip. |
| 9.2-bis | **Diagnostic des échecs antérieurs de 9.2 — NE PAS CONFONDRE FRAGILITÉ DE HARNESS, FAIT DE CALENDRIER ET DÉFAUT DE PRODUCTION.** `[MESURÉ]` **État à ce tour : 2 des 3 échecs sont QUALIFIÉS et CORRIGÉS ; le 3e (`chaine_pronostic_datahippique_test.dart:159`) est QUALIFIÉ lui aussi — voir ci-dessous. Cette ligne N'EST PAS CLOSE globalement : elle le sera quand la suite intégrale de l'état final du LOT 1 aura rendu zéro échec.** ★ **Échec n°3 — DATAHIPPIQUE, cause exacte `[MESURÉ]`** : la fixture était `const String dateAvenir = '2026-12-05'` avec `depart = DateTime.utc(2026,12,5,13,50)` — dates **figées** choisies FUTURES lors de l'écriture (commit `3f4c1e2`, commentaire « Course dans le FUTUR pour que l'acquisition soit licite »). Le **2026-12-06T11:28Z**, elles sont devenues **PASSÉES** : `acquisLe = DateTime.now().toUtc()` est alors **postérieur** à `depart`, et la règle **(c)** de `DepotPronosticsExternes.conserver` refuse — **À JUSTE TITRE** — avec le motif `fuite_temporelle`. ⇒ **L'échec était un FAIT DE CALENDRIER, pas une régression** de la chaîne DATAHIPPIQUE ni de ce chantier ; aucune dépendance de fuseau n'est en cause (le conteneur est en UTC, les deux dates sont en UTC). **Correction** : les instants de la FIXTURE deviennent **relatifs à l'horloge** (`_maintenant`), y compris le cas **négatif** D3 (départ passé, sinon il cesserait un jour d'être négatif). **AUCUN seuil, AUCUN contrôle de non-fuite, AUCUN motif de refus, AUCUNE règle métier n'a été touché** ; le contrat historique est préservé mot pour mot. `[MESURÉ]` Vérifié après correction : `00:05 +1: All tests passed!`, avec D3 → `fuite_temporelle` et D2-bis → `incoherence_horodatage` **toujours exerces**. ★ **À NE PAS CONFONDRE** : ce fichier mesure l'**ACQUISITION** face à l'**HEURE DE DÉPART** ; il ne mesure **pas** un verrouillage T−10 du futur pronostic IA + PMU, et aucun n'a été introduit. ★ **Échecs n°1 et n°2 — L2-1.1a et R1-T5, corrigés** : voir 9.2-ter. **[DIAGNOSTIC ANTÉRIEUR, CONSERVÉ]** `[MESURÉ]` Les deux échecs portent sur l'**ORDRE DE CHARGEMENT** dans `main.dart` : L2-1.1a exige `ArriveeOfficielleService.instance.charger()` **avant** `runApp(` ; R1-T5 exige le chargement de l'archive **après** `IaMemoryService.instance.init()` et **avant** `runApp(`. Or `IaMemoryService.instance.init()` **n'existe plus** sous cette forme dans `main.dart` (mesuré : `grep` ⇒ 0 occurrence), donc l'assertion `iInit, greaterThan(-1)` de R1-T5 porterait sur une **chaîne disparue** : le test est **périmé**, pas le code. Pour L2-1.1a, l'appel `charger()` est **réellement présent** (ligne **417** hors commentaires) et **après** le `runApp` de la ligne 175 — l'ordre réel est donc conforme à l'intention de L2-1, mais la mesure `indexOf` désigne la ligne 128 et rend le verdict **non concluant**. `[DÉCLARÉ]` **Aucune conclusion sur la production n'est tirée de ces deux échecs** : ils ne prouvent pas un défaut, ils ne prouvent pas non plus l'absence de défaut. Ils sont inscrits ici comme **mesures non concluantes**, et le resteront tant que le harness n'aura pas été corrigé. | **VALIDÉ** | `0dae7c2`, `3544cb9` | `chaine_pronostic_datahippique_test.dart` → **`00:04 +1: All tests passed!`** (re-mesuré ce tour, avec traces D1/D2/D3/D5 toutes exercées) ; `l2_1_calendrier_l0_test.dart` → `00:08 +16: All tests passed!` ; `v42_a1_series_archive_test.dart` → `00:06 +21: All tests passed!`. | — | ★ **CLOSE CE TOUR, SUR LES DEUX CONDITIONS QUE CETTE LIGNE S'ÉTAIT FIXÉES.** **Condition 1 — le run de l'état final rend zéro échec** : c'est fait, et la mesure est en 9.2 (`/tmp/suite_finale2.log` → `15:54 +5134 ~1: All tests passed!`, `EXIT=0`, `-0` échec). **Condition 2 — l'indépendance de la fixture à l'horloge RÉELLE est PROUVÉE, et non plus seulement constatée** : ajout de **D6** dans `chaine_pronostic_datahippique_test.dart` (`00:07 +2: All tests passed!`, `EXIT=0`, `flutter analyze` → `No issues found!`). D6 établit deux choses que D1..D5 ne pouvait pas établir. **(1) SUR LA SOURCE** `[MESURÉ]` : balayage du fichier, commentaires exclus, interdisant `DateTime.utc(`, `DateTime.parse(` et `DateTime(<chiffre>` ⇒ **0 occurrence fautive**. La seule occurrence de `DateTime.utc(2026, 12, 5, 13, 50)` subsistant dans le fichier est **dans un commentaire** (`:80`), qui CITE le défaut mesuré : elle est donc sans effet sur l'exécution. ⚠️ Cette mesure est ce qui manquait : D1..D5 restait vert même si une date figée revenait dans le code, puisque le défaut ne se manifeste qu'une fois la date devenue passée — un test qui ne tombe mal qu'après coup n'est pas une preuve d'indépendance. **(2) SUR LE COMPORTEMENT, AVEC SA CONTRE-ÉPREUVE POSITIVE** `[MESURÉ]` : sur des instants **relatifs**, la règle **(c)** refuse bien (`conserve: false`, motif `fuite_temporelle`) une acquisition postérieure au départ, et la règle **(a)** refuse bien (`incoherence_horodatage`) une publication postérieure à l'acquisition ; **et la même acquisition, antérieure à un départ futur, est CONSERVÉE** (`conserve: true`) — sans ce cas positif, les deux refus seraient compatibles avec un contrôle qui refuse TOUJOURS, donc sans valeur probante. ★ **CORRECTION D'UN ATTENDU FAUX, CONSERVÉE ICI** : j'avais écrit que le cas « publication postérieure au départ » devait rendre `fuite_temporelle` (règle (b)). **Mesure : `incoherence_horodatage`** (règle (a)), que (a) précède dans le code. C'est mon attendu qui était faux, **pas le comportement** ; aucun ordre de contrôle n'a été modifié. `[DÉRIVÉ]` La règle (b) paraît alors **inatteignable** : départ futur ⇒ `publieLe` futur ⇒ (a) refuse ; départ passé ⇒ `acquisLe` postérieur ⇒ (c) refuse. Elle reste un **contrôle défensif** écrit, et ce test **ne prétend pas l'exercer** — le caractère inatteignable est énoncé comme **raisonnement sur deux cas**, pas comme mesure exhaustive. ★ **AUCUN CHANGEMENT MÉTIER** : ni seuil, ni tolérance, ni contrôle de non-fuite, ni motif de refus, ni règle de conservation n'a été touché. La fixture seule est devenue relative à l'horloge. ★ **ANTÉRIORITÉ** `[MESURÉ]` : la date figée avait été introduite par `3f4c1e2` avec le commentaire « Course dans le FUTUR pour que l'acquisition soit licite » — l'intention était correcte, seul l'ancrage absolu était fragile. ⚠️ **Ce que cette ligne ne revendique PAS** : un comportement sur **appareil Android réel** (obligatoire, non revendiqué) ; et le fait que la règle (b) serait exercée. |comparer, ne citer que le chiffre réellement obtenu. |
| 9.2-ter | **LES DEUX TESTS STRUCTURELS SONT CORRIGÉS SANS QUE LEUR CONTRAT FONCTIONNEL SOIT AFFAIBLI — MESURE DANS LE GRAPHE D'APPELS, SUR LES DEUX CHEMINS.** `[MESURÉ]` **Ce qui était mesuré avant, et pourquoi c'était faux** : `indexOf` sur le TEXTE de `lib/main.dart`. Or `main.dart` porte **DEUX** `runApp(` RÉELS (bloc de récupération, puis démarrage normal) ; `indexOf` rend la **PREMIÈRE** occurrence textuelle, donc le `runApp` du chemin de **RÉCUPÉRATION**, et le compare à un appel situé dans `_initialiserConsommateurs()`, bien plus bas. On comparait deux endroits du fichier appartenant à des **chemins d'exécution DIFFÉRENTS**. ★ **Ce qui n'a PAS été fait** : remplacer `indexOf` par un autre `indexOf`, ni retirer `runApp(` de la mesure. Ce serait faire passer le test en changeant ce qu'il mesure, en prétendant qu'il mesure la même chose. ★ **Ce qui est mesuré maintenant** (`test/support/ordre_demarrage_mesure.dart`) : retrait des commentaires (le fichier PARLE de `runApp()` et de `charger()` dans sa documentation), extraction du **corps** de la fonction concernée par comptage d'accolades, puis mesure d'ordre **à l'intérieur de ce corps**. Une mesure incomplète (marqueur absent) **lève** au lieu de conclure : un ordre ne se conclut pas sur une mesure absente. ★ **CONTRAT FONCTIONNEL HISTORIQUE, CONSERVÉ MOT POUR MOT** : (i) le chargement L0 a lieu **avant** que l'interface normale ne soit construite ; (ii) l'archive est chargée **après** l'initialisation de la mémoire IA et **avant** le premier rendu. `[MESURÉ]` Ordre réel confirmé sur les **DEUX** chemins : `main()` appelle `_initialiserConsommateurs()` avant `runApp(const PronosticHippiqueApp())`, et `_initialiser()` — chemin de récupération — appelle la **même** séquence. ★ **R1-T5 vérifie le mécanisme ACTUEL d'initialisation de la mémoire IA** (`IaMemoryService.init()` dans la séquence de démarrage) et sa position **relative** au chargement de l'archive — il ne recherche plus un ancien nom de méthode disparu. ⚠️ **Ce que ces tests ne prouvent PAS** : un comportement observable à l'écran. Ce sont des mesures de **source** ; le comportement est mesuré séparément (L2-1.1b, groupes M/P). | **VALIDÉ** | `3544cb9`, `0dae7c2` | `l2_1_calendrier_l0_test.dart` → **`00:08 +16: All tests passed!`** EXIT=0 ; `v42_a1_series_archive_test.dart` → **`00:06 +21: All tests passed!`** EXIT=0 ; `flutter analyze` sur les quatre fichiers → `No issues found!`. **Aucun test supprimé, aucun `skip` ajouté, aucune assertion retirée.** | — |
| 9.3 | Non-régression élargie `test/services/` + `test/data/connaissances/` | **VALIDÉ** | `ARB-26`, `6.5`, `1.13`, `ARB-39` | **685 / 685 · 0 échec** (`+685: All tests passed!`, après intégration des groupes H, I et J) | Re-exécuter après chaque lot. |
| 9.3-quater | **§6.5 — COMPATIBILITÉ STRUCTURELLE DÉMONTRÉE, ET LE REFUS STRUCTUREL LUI-MÊME.** `e4_b4_s65_compatibilite_structurelle_test.dart`, **11 tests, 11 réussis**. Groupes : **A** inventaire réel du schéma v4 (FK/UNIQUE/DEFAULT non vides ; `[MESURÉ]` **0 trigger** publié, non asserté à une valeur) · **B** une restauration réussie ne modifie AUCUNE des quatre familles (comparaison famille par famille, identité **et** valeur), et les contraintes sont **réellement en vigueur APRÈS** restauration : le moteur refuse un doublon (UNIQUE), refuse un orphelin (FK), applique le DEFAULT · **C** une incompatibilité de contrainte n'est jamais silencieuse, avec contre-épreuve C2 sur les mêmes données sans doublon · **D** refus non destructif des **différences structurelles source/destination**. ★ **La distinction qui fait la valeur du fichier** : « la contrainte figure dans `sqlite_master` » (lecture de catalogue) et « la contrainte refuse encore une écriture invalide » (comportement du moteur) ne sont pas la même affirmation ; **B2/B3/B4 mesurent la seconde**. ★ **D1/D2/D3 comblent une absence de preuve établie par grep** : aucun test n'exerçait `_structureIncompatible`. D1 = colonne **absente** de l'instantané ⇒ refus nommant `ABSENTE` + `colonne_b`, ligne locale **intacte** après refus, `integrity_check` ok ; D2 = colonne **inconnue** ⇒ refus nommant `INCONNUE` ; D3 = **contre-épreuve** (structure identique ⇒ restauration acceptée et ligne remplacée), donc les refus de D1/D2 viennent bien de l'écart et non d'un échec générique. | **VALIDÉ** | `6.5` | Fichier seul **11/11** ; suite **649/649** | — |
| 9.3-quinquies | **Ordre réel des contrôles sur le chemin du refus structurel — ASSERTION FAUSSE CORRIGÉE, CODE INCHANGÉ.** `[MESURÉ]` J'avais écrit en D1 que le refus structurel précède « la première mesure » et que `preexistante_locale` devait valoir `[NON MESURÉ]` ; l'exécution a rendu `false`. Ordre établi par lecture du code : mesures de clé étrangère de l'état d'entrée **avant** le refus — instantané `depot_sqlite.dart:3561`, local `:3576`, refus structurel `:3797`, classification `:4281` jamais atteinte. Le diagnostic correct est donc **asymétrique** : les **deux mesures FK ont EU LIEU** (listes **vides-et-mesurées**), les **deux catégories de classification** sont **réellement non mesurées**. D1 vérifie désormais les deux côtés plus `mesures_effectuees` (`locale_avant=0`, `instantane=0`, `classification=non atteinte`). **C'est exactement la distinction que les drapeaux ARB-26 rendent possible ; publier `[NON MESURÉ]` pour une mesure faite aurait été le mensonge symétrique.** Aucune ligne de production modifiée. | **VALIDÉ** | `6.5` | D1 dans **11/11** | — |
| 9.3-sexies | **§1.13 — `kPolitiqueMeta` GOUVERNE le geste, au lieu d'être énumérée.** `e4_b4_s113_politique_meta_effective_test.dart`, **10 tests, 10 réussis**. `[MESURÉ]` avant correctif : `kPolitiqueMeta` n'était lue que par sa propre énumération dans le diagnostic ; aucune condition d'exécution ne la consultait. ★ **Le câblage choisi est un SECOND FILTRE, pas un remplacement** : une clé n'est réinitialisée que si elle est **à la fois** voulue par le protocole (`kCurseursReinitialisesARestauration`) **et** déclarée `reinitialisee`. Les deux sources restent **distinctes**, ce qui préserve la détection de leur divergence (ARB-38 Q1a reste vert). En cas de divergence : **refus non destructif** (transaction annulée, base intacte) — réinitialiser violerait la politique, sauter silencieusement créerait un état qu'aucune table ne décrit. Le **format** de la valeur vient toujours de la table de geste. `[DÉRIVÉ]`+`[MESURÉ]` Sur les constantes actuelles, l'ensemble déclaré `reinitialisee` **égale** l'ensemble du geste (A1), donc le filtre laisse passer toutes les clés : **comportement observable identique**, prouvé au niveau du comportement par B1 (les deux curseurs réinitialisés à leur format natif), B2 (registre de purge **non** réinitialisé, ARB-18 tenu), B3 (**retour arrière technique** restitue la valeur de l'instantané, le filtre ne s'y immisce pas). ★ **Contre-épreuves** : A2 (clé du geste déclarée `conservee` ⇒ refusée **et** détectée par la confrontation), A3 (clé absente ⇒ refusée, `ABSENTE` nommée), C2 (divergences injectées détectées ⇒ C1 n'est pas un faux négatif). ★ **Limite mesurée et inscrite, non masquée** : C2-bis établit qu'une clé déclarée `reevaluee` ne déclenche **aucune** des quatre règles de la confrontation — ce n'est pas un défaut (la confrontation compare réinitialisation et conservation), mais une clé `reevaluee` dont le recalcul n'aurait jamais lieu ne serait signalée par rien. **Aucune constante de politique, aucun quota, aucun seuil, aucun format, aucune règle de purge modifié.** | **VALIDÉ** | `c8bad31` | Fichier seul **10/10** ; suite **659/659** | — |
| 9.3-bis | **LES 4 ÉCHECS DE LA PREMIÈRE EXÉCUTION SUR L'ÉTAT FINAL — CAUSE RACINE UNIQUE, CORRIGÉS SANS AFFAIBLIR AUCUN CONTRAT.** `[MESURÉ]` Les 4 tests en échec et leur cause, mesurés un par un : **(1)** `e1c_purge_pronostics_test.dart` O1 — `expect(depot.versionSchema(), 4)` ; **(2)** `e1c_chaine_reelle_pmu_test.dart` Y3 — même assertion `== 4` ; **(3)** `e4_b3_metadonnees_test.dart` V4 — simulait un instantané « antérieur » en posant `PRAGMA user_version = 3` sur une base créée avec `kVersionSchema` (= 5), ce qui fabriquait un état **inexistant** (écart de DEUX versions) et faisait échouer `expect(v['version_schema'], '4')` ; **(4)** `chantier56_e1_raccordement_resultat_test.dart` cas 4 — exigeait qu'**aucune** table `c56_*` n'existe « car É4 n'a pas eu lieu », assertion **devenue fausse par construction** en v5. ★ **Diagnostic** : **aucune régression de comportement**. Le socle a changé de version **avec autorisation explicite** (8.1), et ces quatre tests mesuraient un **état historique** au lieu d'un **contrat**. ★ **Corrections, et pourquoi elles ne sont pas des affaiblissements** : O1 et Y3 comparent désormais à `kVersionSchema` — c'est **plus strict** qu'un littéral, puisque le contrat visé (« la purge ne provoque aucune migration ») reste intégralement vérifié et qu'une base restée en 4 échouerait toujours ; V4 ramène l'instantané à `kVersionSchema - 1`, ce qui reproduit **exactement** le scénario « sauvegarde de la version précédente » quelle que soit la version, au lieu d'un littéral qui périmait ; le cas 4 remplace une assertion d'**existence** devenue fausse par une mesure **plus forte** de **contenu** : les 8 tables `c56_*` existent (état normal v5) mais É1 ne doit y écrire **aucune ligne**, avec témoin `meta` non vide pour prouver que `inventaire()` mesure réellement. ★ **Erreur commise par moi et corrigée** : ma première contre-épreuve du cas 4 était `expect(inv['pronostics'], greaterThan(0))` ; **mesuré** `Expected: a value greater than <0> / Actual: <0>` — ce test n'insère aucun pronostic. Témoin remplacé par `meta`, qui est peuplée à la création. ★ **Aucun test supprimé, aucun `skip` ajouté, aucune assertion retirée sans remplacement démontré.** ★ **Ce que cela NE prouve PAS** : que les 4 contrats sont respectés sur **appareil Android réel** — tout est mesuré sous `sqflite_common_ffi`. | **VALIDÉ** | `edabfdc` | `chantier56_e1_raccordement_resultat_test.dart` → **`00:07 +25: All tests passed!`** ; les 4 fichiers ensemble → **`00:23 +100 -1`** puis, après correction du témoin, suite intégrale **`15:54 +5134 ~1: All tests passed!`** EXIT=0. `flutter analyze lib/` → `No issues found!` | — |
| 9.3-ter | **Fragilité de harness du groupe G — EXPLIQUÉE ET CORRIGÉE SANS TOUCHER À AUCUNE RÈGLE.** `[MESURÉ]` `poserVolume(10000)` seul coûte **21 438 ms** pour 10 000 insertions séquentielles, pour un délai de harness de 30 s ⇒ marge ~8 s, perdue en exécution parallèle (`TimeoutException after 0:00:30`). `[MESURÉ]` `B4c` et `B5` appelaient en outre `executerPassage` SANS `budgetMsPourTest`, donc bornés par `kBudgetCibleMs` de PRODUCTION : sous charge, le budget coupait avant 100 suppressions et l'assertion de plafond tombait, sans que le plafond soit en cause. Correctifs : `timeout: 5 min` sur les deux tests à 10 000 lignes, et `budgetMsPourTest: 600000` sur B4c, B5, D6 — paramètre de TEST préexistant (`purge_pronostics_sqlite.dart:694`), déjà employé par `e1c_purge_pronostics_test.dart` et `e1c_cloture_verifications_test.dart`. **Aucun quota, aucune fenêtre, aucun seuil, aucun budget de production modifié ; aucune assertion affaiblie.** | **VALIDÉ** | `ARB-26` | Fichier seul **43/43** ; suite **638/638** | — |
| 9.3-bis | **Instabilité du test A6 — EXPLIQUÉE ET CORRIGÉE.** Écart mesuré `100 attendu / 83 obtenu` | **VALIDÉ** | `303b721` | **A0** : budget 0 ms ⇒ `budgetDepasse = true`, `plafondAtteint = false`, `supprimes < 100`, quota cohérent ; puis budget large ⇒ `plafondAtteint = true`, et `court.supprimes + large.supprimes = 100` exactement. Cause : **budget temporel** (`kBudgetCibleMs` = 1500 ms), **pas** la fenêtre 24 h (`maintenant: kT0` est constant). Correctif : `budgetMsPourTest: 600000` sur A2/A3/A6/B4 (4 tests exposés), comme le font déjà `e1c_purge_pronostics_test` et `e1c_cloture_verifications_test`. Aucune règle, aucun quota, aucune fenêtre, aucun budget de production modifié ; assertions renforcées (`budgetDepasse`/`plafondAtteint`) | — |
| 9.4 | Aucun nouveau test ignoré (`skip`) | **VALIDÉ** | `962b0ec` (mesure) | `[MESURÉ]` Comptage exercé sur **tout `test/`** : `grep -rn 'skip:' test/ --include=*.dart` ⇒ **2 occurrences**, dont **une seule** est un `skip` effectif — `test/a26_coexistence_bareme_test.dart:251`, qui désactive **A26-COEX-2.1**, une **preuve HISTORIQUE** devenue fausse **par construction** après la correction A26 (elle constatait la divergence *avant* convergence : 1452 courses, 3 types émis au lieu de 5). Le contrat **actuel** est vérifié séparément par `test/a26_convergence_test.dart`. La seconde occurrence est un **commentaire** dans `c3_reproductibilite_suite_test.dart:133` (« Un `skip: true` posé à la main désactiverait un test sans que le… »), pas un `skip`. **Aucun `skip` ajouté par ARB-40 ni par aucun des fichiers de ce tour** : les cinq fichiers ARB-40 (`jeton_portee` 20, `marqueur_validation` 11, `interface_continuite` 5, `suspension_effective` 11, et T13 dans `v5_backup_restore`) n'en contiennent aucun. | Vérifier qu'aucun `skip` n'apparaît dans un fichier futur. |
| 9.5 | Inscription ARB-30 → ARB-38 dans les documents de référence | **OUVERT** | — | — | Inscrire au registre. |
| 9.6 | Rapport unique de clôture du LOT 1 | **OUVERT** | — | — | Produire **après** 8.x et 9.1/9.2. |

---

## 9bis. Composition et décompte EXACT des exigences

`[MESURÉ]` Section **réécrite intégralement après la clôture de 9.2-bis**. Elle
était périmée : elle annonçait `48 / 6 / 9 / 3`, un total de `58 / 6 / 9 / 4`
et **77** lignes de tableau, alors que les exigences 8.3 à 8.9 et 9.2 ont été
validées depuis. Les chiffres ci-dessous sont **produits par script**, non
estimés.

### Méthode de comptage, exécutée à chaque actualisation

`[MESURÉ]` Le comptage se fait par script Python sur ce document, en trois
passes distinctes, parce qu'une seule ne suffit pas :

1. **Lignes de tableau** — `ligne.strip().startswith('|')` ;
2. **Champ 1** — `ligne.strip().strip('|').split('|')[0].strip()` ;
3. **Classification** — `re.match(r'^(\d+\.\d+)(-[a-z]+)?$', champ1)`, puis
   **statut lu au champ 3** (index 2).

⚠️ Les trois passes sont nécessaires : un `split('|')` naïf casse dès qu'un
**texte de cellule contient lui-même une barre verticale**. C'est un défaut
réellement rencontré dans ce document — une ligne produit un champ 1 parasite
valant `typePari`. Ce parasite est **écarté par le filtre du champ 1** (il ne
correspond pas à `^\d+\.\d+`), et il est nommé ici pour qu'on ne le confonde
pas avec une exigence : il ne l'est pas, et **aucun décompte ne l'inclut**.

### Composition par section

`[MESURÉ]` Chaque plage est **sans trou** et sa borne haute égale son cardinal :

| Section | Exigences | Plage mesurée |
|---|---|---|
| 1. ARB-27 | 13 | 1.1 → 1.13 |
| 2. Registre de purge / marqueur / quota | 6 | 2.1 → 2.6 |
| 3. Cohérence RAM | 9 | 3.1 → 3.9 |
| 4. ELO (décisions effectives E1/E8) | 5 | 4.1 → 4.5 |
| 5. ARB-26 | 4 | 5.1 → 5.4 |
| 6. Compatibilité structurelle | 5 | 6.1 → 6.5 |
| 7. Contrôles bloquants / multi-supports | 8 | 7.1 → 7.8 |
| 8. É4-C (v4 → v5) | 9 | 8.1 → 8.9 |
| 9. É4-D et suite intégrale | 6 | 9.1 → 9.6 |
| **Total exigences principales** | **66** | **aucun numéro manquant** |

⚠️ La section 2 compte **6** exigences (`2.1` → `2.6`) et non 7 : la plage
mesurée est sans trou et sa borne haute vaut 6. Le chiffre « 7 » figurait dans
la rédaction précédente de cette section et **ne correspondait à aucune ligne
du tableau** ; il est corrigé ici. Le total reste **66** : la somme des
plages mesurées fait bien 66 (13+6+9+5+4+5+8+9+6).

### Sous-lignes de traçabilité

`[MESURÉ]` Le document contient **14** lignes dont le champ 1 est de la forme
`N.N-suffixe` :
`7.7-bis`, `7.7-ter`, `7.7-quater`, `7.8-bis`, `7.8-ter`, `7.8-quater`,
`9.2-bis`, `9.2-ter`, `9.3-bis`, `9.3-ter`, `9.3-quater`, `9.3-quinquies`,
`9.3-sexies`, et **une seconde** `9.3-bis`.

⚠️ `[MESURÉ]` **DÉFAUT DE DOCUMENTATION CONSTATÉ, NON RÉPARÉ, ET SIGNALÉ COMME
TEL** : l'identifiant **`9.3-bis` est utilisé DEUX FOIS** pour deux contenus
distincts — « les 4 échecs de la première exécution sur l'état final » (créée
au commit `4d5c77b`) et « instabilité du test A6 » (antérieure, commit
`303b721`). **Je n'ai PAS renommé ces lignes** : renommer un identifiant
réécrirait la traçabilité de tours antérieurs, ce que la consigne interdit.
Les deux lignes ont des contenus, des preuves et des statuts différents, et
les compter comme deux lignes est exact ; c'est leur **étiquette** qui est
ambiguë, pas leur nombre. À corriger par un renommage explicite et daté, jamais
en silence.

**Soit 66 + 14 = 80 lignes de tableau** au périmètre de comptage.

### Décompte des quatre statuts

`[MESURÉ]` Script exécuté sur ce document à cet instant :

| Statut | Exigences principales | Sous-lignes | Total |
|---|---|---|---|
| **VALIDÉ** | 55 | 13 | **68** |
| **PARTIEL** | 5 | 0 | **5** |
| **OUVERT** | 3 | 0 | **3** |
| **À VÉRIFIER** | 3 | 0 | **3** |
| **Total** | **66** | **13** | **79** |

⚠️ Le total de la colonne « Sous-lignes » est **13** et non 14 : la quatorzième
ligne `N.N-suffixe` est le **parasite `typePari`** décrit plus haut, qui est
écarté. Le total général est donc **79 lignes valides** sur les 80 lignes de
tableau brutes.

### Les 11 exigences principales restantes, nommées

`[MESURÉ]` Liste produite par le script (statut ≠ `VALIDÉ`), dans l'ordre du
document :

| # | Intitulé | Statut |
|---|---|---|
| `3.8` | Champs persistants restants | **PARTIEL** |
| `3.9` | `avertissement` ≠ contrôle bloquant | **À VÉRIFIER** |
| `4.3` | Épreuve E1 — intégrité IA | **À VÉRIFIER** |
| `4.4` | Épreuve E8 — absence de dérive | **À VÉRIFIER** |
| `4.5` | Décisions effectives de `BasculeElo` | **PARTIEL** |
| `7.8` | Sécurisation multi-supports | **PARTIEL** |
| `8.2` | Restauration / retour arrière | **PARTIEL** |
| `8.9` | Ancienne sauvegarde, copie temporaire | **PARTIEL** |
| `9.1` | É4-D — vérifications §10 | **OUVERT** |
| `9.5` | Inscription ARB-30 → ARB-38 dans les documents de référence | **OUVERT** |
| `9.6` | Rapport unique de clôture du LOT 1 | **OUVERT** |

### Mouvement de statut de CE tour, et ce qu'il ne faut PAS en conclure

`[MESURÉ]` **Un seul mouvement**, et il ne porte pas sur une exigence
principale : `9.2-bis` passe de `PARTIEL` à **`VALIDÉ`**.

⚠️ **Le décompte des exigences principales (55 / 5 / 3 / 3) est INCHANGÉ.**
`9.2-bis` est une **sous-ligne** de `9.2`, qui était déjà `VALIDÉ`. La
conséquence mesurable est sur la colonne « Sous-lignes » : `PARTIEL` 1 → **0**
et `VALIDÉ` 12 → **13**. Présenter cette clôture comme un gain d'exigence
principale serait un mensonge, et c'est pourquoi elle est énoncée dans la
colonne des sous-lignes.

### Sur l'évolution « 66 → 75 » évoquée dans les échanges

`[MESURÉ]` Je **ne peux pas reproduire 75**. Le document contient **66**
exigences principales. Le chiffre 75 avait été annoncé oralement, sans être
vérifiable sur ce document ; il n'est donc pas repris ici.

`[DÉCLARÉ]` Aucune exigence n'a été **supprimée** pour améliorer un
pourcentage : les plages 1..13 / 1..6 / 1..9 / 1..5 / 1..4 / 1..5 / 1..8 / 1..9
/ 1..6 sont **sans trou**, ce qui est la preuve mécanique qu'aucun numéro n'a
disparu.

---

## 10. Ce que cette checklist ne démontre pas

`[DÉCLARÉ]` Les lignes **À VÉRIFIER** (3.9, 4.3, 4.4) sont des
**absences de preuve**.

`[DÉCLARÉ]` **CORRECTION D'UNE ERREUR DE SUIVI, PAS D'UN TRAVAIL NOUVEAU.**
Les lignes 8.2 et le paragraphe ci-dessus annonçaient 2.4, 2.5 et 2.6 comme
« encore ouverts ». C'était **faux** : ces trois exigences étaient déjà
`VALIDÉ` au commit `1f4557e`, avec les huit tests de
`e4_b4_f2_registre_chaines_reelles_test.dart` (T2.4a/b, T2.5a/b, T2.6a/b/c).
Le suivi est corrigé ici ; **aucun de ces travaux n'a été recommencé**, et
aucune preuve nouvelle de régression n'est apparue. Elles ne doivent être lues
ni comme des succès, ni comme des échecs.

`[DÉCLARÉ]` Les lignes **PARTIEL** nomment explicitement ce qui manque.
Aucune n'est arrondie à `VALIDÉ`.

`[DÉCLARÉ]` Aucune conclusion de cette checklist ne porte sur un appareil
Android réel (permissions, chemins, disque saturé) : ce point reste
`[NON MESURABLE]` en sandbox.
