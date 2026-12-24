// ═══════════════════════════════════════════════════════════════════════════
//  BackupService — Sauvegarde & Restauration COMPLETE des donnees
//  Pronostic Hippique v5.0 — Couverture 100% de toutes les SharedPreferences
//
//  ── INVENTAIRE COMPLET DES CLES SAUVEGARDEES ─────────────────────────────
//
//  🧠 MEMOIRE IA (ia_memory_service.dart) — 9 cles
//     ia_poids_v3          : Poids adaptatifs (19 criteres + PoidsIndices
//                            [criteres/confiance/reussite] + momentum
//                            + poidsParDiscipline) — COEUR de l'IA
//     ia_pronostics_v2     : 600 pronostics avec scores par critere,
//                            arrivee reelle, rangFavori, nbTop3, nbTop5,
//                            scorePerformance, typePariConseille,
//                            tauxReussiteAuMoment, precisionIA
//     ia_journal_v2        : 150 entrees journal gradient (avant/apres poids,
//                            diagnostic, methode, scorePerf)
//     ia_rapports_v1       : 60 rapports journaliers glissants (stats, note, discipline,
//                            19 criteres poidsApres, detail cours par cours,
//                            stats par type de pari, heure analyse)
//     ia_derniere_analyse_v1 : Date dernière analyse journée (format ddMMyyyy)
//     ia_stats_types_v1    : Stats cumulatives par type de pari (nbJoues,
//                            nbGagnes, nbPerdus, gainNet)
//     ia_precision_v2      : Precision IA par type de pari (StatsPrecisionParType)
//     ia_seuils_v1         : Seuils de confiance adaptatifs (SeuilsConfianceAdaptatifs)
//     ia_premium_historique_v1 : ★ v10.38 — Historique premium calendrier étoile (multi-jours)
//     ia_premium_du_jour_v1    : ★ v10.38 — Ancien format compat lecture (migration)
//     premium_widgets_selection_jour_v1 : ★ v10.62 — Figeage 5 widgets premium du jour
//
//  🎯 CONFIG FUSION BestBet — 4 CLES HERITEES, MODULE SUPPRIME (BL1-A16)
//     fusion_poids_confiance : Poids confiance (double)
//     fusion_poids_gain      : Poids qualite gain (double)
//     fusion_poids_risque    : Poids rapport risque (double)
//     fusion_seuil_min       : Seuil confiance minimum (int)
//
//     Le module qui ecrivait ces 4 cles a ete supprime (BL1-A16 : ecran,
//     service et moteur inatteignables). Elles sont CONSERVEES dans les
//     listes de collecte et de restauration pour une SEULE raison :
//     une sauvegarde ANCIENNE qui les contient doit pouvoir etre restauree
//     sans erreur. Elles sont restaurees telles quelles, sans etre relues,
//     et ne reactivent AUCUN module. Ne pas les retirer.
//
//  📋 PARIS UTILISATEUR (pmu_provider.dart) — 1 cle
//     user_predictions_v2  : Liste complete des paris (id, date, cheval,
//                            cote, typePari, mise, gain, isCorrect, scoreIA)
//
//  🔔 ALERTES (alert_service.dart) — 5 cles
//     alert_config_v2               : Configuration alertes (activees, seuil, types)
//     alert_history_v1              : Historique des alertes recues
//     tracked_courses_v1            : Courses actuellement suivies
//     alert_sent_ids_v1             : Anti-doublons notifications
//     alert_resultats_verifies_v1   : Resultats deja verifies
//
//  👤 PROFIL UTILISATEUR (profile_screen.dart) — 2 cles
//     profil_nom        : Nom affiche dans l'app
//     profil_gmail      : Adresse email de l'utilisateur
//     NOTE: profil_photo_path exclu (chemin local non portable entre appareils)
//
//  📱 WIDGET ANDROID (widget_service.dart) — clés écrites via MethodChannel
//     widget_course_name  : Nom de la course affichee dans le widget
//     widget_horse_name   : Nom du cheval favori IA
//     widget_horse_num    : Numero du cheval favori
//     widget_confiance    : Niveau de confiance IA (%)
//     widget_gain         : Gain potentiel estime
//     widget_hippodrome   : Hippodrome
//     widget_heure        : Heure de la course
//     widget_nb_courses   : Nombre de courses disponibles
//     widget_updated_at   : Derniere mise a jour du widget
//     widget_score_ia     : Score IA du cheval favori
//     widget_type_pari    : Type de pari conseillé
//     widget_tendance     : Tendance du cheval
//     widget_elo          : Rating ELO du cheval
//     widget_course2_name / widget_horse2_name / widget_heure2 / widget_confiance2
//     widget_course3_name / widget_horse3_name / widget_heure3 / widget_confiance3
//
//  🧪 LABO IA — Simulations sauvegardées (simulation_candidate_service.dart) — 1 clé
//     simulation_candidates_v1 : Pistes de simulation enregistrées (candidats)
//                                Obligatoire — non recalculable.
//
//  📊 CACHE AUDIT — Cache de calcul IA (ia_audit_cache_service.dart) — 1 clé
//     ia_audit_cache_v1 : Cache des 4 onglets Audit (Utilité, Morts,
//                         Corrélations, Discipline). Optionnel — recalculable.
//
//  ── TOTAL : 41 CLES — COUVERTURE 100% ────────────────────────────────────
//
//  ── CE QUE CONTIENT CHAQUE CLE ───────────────────────────────────────────
//
//  ia_poids_v3 (String JSON) contient :
//    • forme, gains, record, cote, constance, victoires, discipline (7 poids de base)
//    • distSpec, jockey, repos, hippo (4 poids enrichis v4.1/v7.0)
//    • momentum (Map<String,double> : vitesse apprentissage par critere)
//    • poidsParDiscipline (Map<discipline, Map<critere, double>>)
//    • nbMisesAJour (compteur d'apprentissages)
//    • poidsIndices.pc / pco / pr (PoidsIndices : criteres/confiance/reussite)
//    • calibration (score de calibration global)
//
//  ia_pronostics_v2 (StringList<JSON>) contient par pronostic :
//    • courseKey, nomCourse, hippodrome, discipline, datePronostic
//    • scoresIA : Map<numCheval, scoreIA>
//    • rangFavori : rang predit du favori IA
//    • scoresCriteres : Map<numCheval, ScoresCriteres{19 criteres}>
//    • arriveeReelle : liste d'arrivee (si connue)
//    • nbTop3, nbTop5, scorePerformance
//    • typePariConseille, tauxReussiteAuMoment, precisionIA
//    • confianceIA : score de confiance (0-100)
//
//  ── RETROCOMPATIBILITE ───────────────────────────────────────────────────
//     v1.0 : Sans configIA/alertes/widget → import partiel, sans crash
//     v2.x : Sans ameliorations IA v6.0   → restaure, formules appliquees
//     v3.0 : Sans widget + double/int fusion → restaure correctement
//     v4.0 : Couverture 100% (groupes separes)
//     v5.0 : Correction caracteres + reinitialisation complete + compteurs corrects
//     v7.2 : +cooldown bulle, +message jour, +heure analyse, +conseils notifiés
//     v7.3 : +résumé hebdo lundi, +anti-doublon cote chute, retrait clé orpheline
//     v7.4 : +bt_discipline, +bt_hippodrome, +flags transitoires ELO/conseils
//     v7.6 : +ia_premium_historique_v1 (étoiles calendrier), +ia_premium_du_jour_v1 (compat)
//     v7.7 : +premium_widgets_selection_jour_v1 (figeage 5 widgets premium du jour)
//     v7.8 : +ia_narrative_memory_v1 (mémoire narrative anti-répétition)
//     v7.9 : +ia_narrative_daily_cache_v1 (cache journalier narratif anti-rebuild)
//     v8.0 : +ia_stats_filtre_actif_v1, +ia_stats_date_debut_v1, +ia_stats_date_fin_v1 (filtres Précision IA — préférences affichage uniquement)
//     v9.0 : +ia_quasi_gros_paris_v1 (Gros paris à surveiller + Quasi gagnants — non recalculable)
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
// ★ R21 tour 4 — nécessaire pour effacer le stockage NATIF du widget
//   (`RacePredictorWidgetData`) via le canal existant de `MainActivity`.
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'alert_service.dart'; // ★ v10.26d
import 'elo_service.dart'; // ★ v8.0
import 'cote_tracker_service.dart'; // ★ B5b
import 'ia_memory_service.dart'; // ★ v10.26c
import 'ia_archive_service.dart'; // ★ E3
// ★ L0 : stockage passif des arrivées officielles complètes (lecture seule
//   vis-à-vis de l'apprentissage). Utilisé UNIQUEMENT pour l'export et la
//   restauration des sauvegardes, jamais pour déclencher un calcul.
import 'arrivee_officielle_service.dart';
import 'resultat_officiel_repository.dart'; // ★ BLOC 1 (périmètre financier)
import 'pronostic_resultats_repository.dart'; // ★ v10.85 (B4)
import 'quasi_gros_paris_service.dart'; // ★ v10.72
import 'ia_badges_service.dart'; // ★ B5c
import 'ia_user_prefs_service.dart'; // ★ B5c
import 'data_refresh_service.dart'; // ★ B5c-RDR-01-b
import 'source_projections.dart';
import 'zone_turf_service.dart'; // ★ B5c-RDR-01-b
import 'raccordement_cycle_t0.dart'; // ★ AUD5-A02 — génération de données
import '../data/connaissances/_adapters/depot_sqlite.dart';

// ★ R21 §10.1 — resynchronisation de la surveillance après restauration.
import 'surveillance_elo_coordination.dart';
// ★ ARB-39 §2 (raccordement manquant) — la période critique de restauration.
import 'coordination_restauration.dart';

// ★ ENSEMBLE 4 — nouveau système de sauvegarde/restauration.
import '../data/connaissances/_adapters/pont_elo.dart';
import '../data/connaissances/_migration/migrateur_elo.dart';
import '../data/connaissances/_migration/recuperateur_rapports.dart';
import '../data/connaissances/_sauvegarde/format_sauvegarde.dart';
import '../data/connaissances/_sauvegarde/restaurateur.dart';
import 'file_notifs_native.dart'; // ★ R21 §3 — effacement natif de la file
import '../data/connaissances/_sauvegarde/transaction_globale.dart';
import '../services/prefs_coherence.dart';
import 'coordinateur_resynchronisation_ram.dart'; // ★ ARB-28 §1 / ARB-29 §3

/// Capture les fichiers PERMANENTS (`archives/` et `config/`) sous une racine.
///
/// ═══════════════════════════════════════════════════════════════════════════
///  POURQUOI CETTE FONCTION EST PUBLIQUE ET SÉPARÉE
///
///  Une sauvegarde qui n'emporte pas `archives/` n'est pas complète : elle
///  annoncerait une réussite en laissant hors conteneur des connaissances que
///  l'application refuse de perdre (§15, §16).
///
///  Cette capture était écrite EN LIGNE dans `exporterDonneesStructurees()`.
///  Un test ne pouvait donc la vérifier qu'en la RECOPIANT — et une copie de
///  test ne prouve que sa propre existence. Elle est extraite ici pour que la
///  mesure porte sur le code RÉELLEMENT exécuté par la sauvegarde.
///
///  ⚠️ Aucune donnée n'est filtrée ni plafonnée (§11) : tout fichier présent
///     entre dans le bloc, à l'octet près.
/// ═══════════════════════════════════════════════════════════════════════════
Future<Map<String, Object?>> capturerFichiersPermanents(String racine) async {
  final fichiers = <String, Object?>{};
  for (final sousDossier in <String>['archives', 'config']) {
    final dir = Directory('$racine/$sousDossier');
    if (!await dir.exists()) continue;
    await for (final e in dir.list(recursive: true)) {
      if (e is! File) continue;
      final relatif =
          e.path.substring(racine.length + 1).replaceAll('\\', '/');
      final octets = await e.readAsBytes();
      fichiers[relatif] = <String, Object?>{
        'base64': base64Encode(octets),
        'octets': octets.length,
      };
    }
  }
  return fichiers;
}

class BackupService {
  BackupService._();
  static final instance = BackupService._();

  // ── Numero de version du format backup ───────────────────────────────────
  static const _backupVersion =
      '9.1'; // ★ E3 : +archiveIA (archive permanente des pronostics évincés)

  // ════════════════════════════════════════════════════════════════════════
  //  ★ X6 — NOM DE FICHIER DE SAUVEGARDE UNIQUE
  //
  //  DÉFAUT CORRIGÉ (mesuré) : le nom ne portait que le JOUR
  //     'backup_pronostic_hippique_ddMMyyyy.json'
  //  Deux exports effectués le même jour produisaient donc le MÊME nom, donc
  //  le MÊME chemin dans le répertoire temporaire : le second ÉCRASAIT le
  //  premier (`writeAsBytes` sur une `File` existante). Un utilisateur qui
  //  exportait deux fois dans la journée perdait la première sauvegarde sans
  //  le moindre message — et le partage Android proposait alors un fichier
  //  dont le contenu ne correspondait plus à ce qu'il croyait avoir exporté.
  //
  //  CE QUI CHANGE : le nom porte désormais date + heure + millisecondes,
  //     'backup_pronostic_hippique_ddMMyyyy_HHmmssSSS.json'
  //
  //  ⚠️ COMPATIBILITÉ PRÉSERVÉE, ET VÉRIFIABLE :
  //     • le PRÉFIXE 'backup_pronostic_hippique_' et le SUFFIXE '.json' sont
  //       inchangés — c'est ce que le test `v5_backup_restore_test.dart:421-422`
  //       verrouille (`contains` + `endsWith`) ;
  //     • le nom reste un IDENTIFIANT de fichier, jamais une donnée lue pour
  //       restaurer : la restauration ne parse PAS ce nom. Aucune ancienne
  //       sauvegarde ne devient illisible, puisqu'aucun code ne dépend de la
  //       forme exacte du nom.
  //     • le suffixe horaire est APRÈS le jour, donc deux noms d'un MÊME jour se
  //       trient dans l'ordre des heures.
  //       ⚠️ NUANCE MESURÉE : ce tri n'est PAS chronologique ENTRE deux jours
  //       différents d'un même mois ni entre deux mois d'une même année, parce
  //       que le label est `JJMMAAAA` (jour en tête). '01102026' se trie avant
  //       '30092026'. Ce défaut d'ORDRE est antérieur à X6, il n'a AUCUNE
  //       incidence sur l'unicité (qui n'utilise que l'égalité) et sur aucun
  //       autre comportement : le nom n'est jamais trié ni parsé par l'app. Il
  //       est signalé ici pour ne pas laisser croire que la propriété tient.
  //
  //  ⚠️ PORTÉE : cette méthode ne touche NI au contenu JSON, NI à Google Drive,
  //     NI au partage, NI à la restauration. Elle ne produit qu'une chaîne.
  //
  //  ── POURQUOI UN COMPTEUR, ET PAS SEULEMENT L'HORODATAGE (MESURÉ) ─────────
  //     L'exigence « garantir l'absence de collision, même pour deux exports
  //     très rapprochés » ne peut PAS être satisfaite par l'horloge seule. Sur
  //     cette machine, mesuré :
  //       • deux `DateTime.now()` consécutifs partagent la MILLISECONDE dans
  //         199 981 cas sur 200 000 ;
  //       • même en descendant aux MICROSECONDES, le delta est nul dans
  //         90 859 cas sur 100 000.
  //     Un nom purement horodaté serait donc identique en pratique pour deux
  //     exports enchaînés.
  //
  //  ── DÉFAUT DE LA PREMIÈRE CORRECTION, MESURÉ PUIS CORRIGÉ ────────────────
  //     Une première version comparait le nom CANDIDAT au nom ÉMIS juste avant
  //     avec `compareTo`, et n'ajoutait un suffixe `_qN` que si le candidat
  //     n'était pas strictement supérieur. C'ÉTAIT FAUX, pour deux raisons
  //     distinctes :
  //
  //     1) L'ORDRE LEXICOGRAPHIQUE D'UN LABEL `JJMMAAAA` N'EST PAS CHRONOLOGIQUE.
  //          '01102026' < '30092026'  → le 1er octobre « recule » devant le 30/09
  //          '01012027' < '31122026'  → le 1er janvier « recule » devant le 31/12
  //        Un changement de mois, un changement d'année, ou un simple RECUL
  //        d'horloge (resynchronisation NTP) étaient donc interprétés comme un
  //        recul. Mesuré sur la version fautive :
  //          X6f-1 : 01/10/2026 après 30/09/2026 → '..._01102026_000000000_q999'
  //          X6f-2 : 01/01/2027 après 31/12/2026 → '..._01012027_000000000_q999'
  //          X6f-3 : recul de 400 ms le même jour  → '..._140509100_q999'
  //        Le suffixe `_q999` trahissait une plage de suffixes déjà consommée.
  //
  //     2) LA BORNE `sequence < 1000` RENDAIT UN DOUBLON SILENCIEUX.
  //        Quand la plage de suffixes était épuisée, la boucle s'arrêtait et la
  //        fonction rendait `_q999` — un nom DÉJÀ ÉMIS. Mesuré sur la version
  //        fautive :
  //          X6f-4 : 1000 émissions du même instant → 30 noms uniques (970 doublons)
  //          X6f-5 : 1000 émissions après un changement de mois → 1 nom unique
  //          X6f-6 : 7 émissions → 6 noms uniques ('_140509500.json' rendu 2 fois)
  //        C'est exactement l'écrasement que X6 doit empêcher.
  //
  //  ── CE QUI GARANTIT L'UNICITÉ MAINTENANT ─────────────────────────────────
  //     La clé de comptage n'est PLUS le nom de fichier : c'est l'HORODATAGE
  //     lui-même, comparé par ÉGALITÉ et non par ordre. Pour chaque horodatage
  //     (à la milliseconde), un compteur du processus retient combien de noms
  //     ont déjà été émis :
  //        1re émission  → 'backup_pronostic_hippique_JJMMAAAA_HHmmssSSS.json'
  //        2e émission   → '..._HHmmssSSS_q0001.json'
  //        3e émission   → '..._HHmmssSSS_q0002.json'
  //        Ne émission   → '..._HHmmssSSS_q000(N-1).json'
  //     Propriétés, toutes mesurées par les tests X6 :
  //       • deux noms émis ne peuvent pas être égaux : à horodatage égal le
  //         numéro croît, à horodatage différent le label diffère ;
  //       • AUCUNE hypothèse sur l'horloge : un recul, un changement de mois ou
  //         d'année ne change rien, puisque seule l'ÉGALITÉ est utilisée ;
  //       • AUCUNE borne supérieure : le numéro n'est pas tronqué, donc la
  //         fonction ne peut pas « atterrir » sur un nom déjà émis. Il n'y a
  //         plus de `sequence < 1000` ;
  //       • le numéro est écrit sur 4 chiffres (`_q0001`), donc un tri
  //         lexicographique des noms d'un même horodatage reste NUMÉRIQUE
  //         jusqu'à 9 999 exports dans la même milliseconde.
  //     Le suffixe reste APRÈS le label de date, donc le préfixe et le suffixe
  //     `.json` sont inchangés et l'unicité tient sans toucher au format.
  //
  //     ⚠️ MÉMOIRE : une entrée de compteur par HORODATAGE distinct exporté,
  //        soit une poignée d'entrées par jour en usage réel. Aucune purge n'est
  //        faite : purger réintroduirait la collision. La rétention du registre
  //        (lot X1) est un sujet différent et n'est pas traitée ici.
  //
  //     ⚠️ Le garde-fou final est un CONTRÔLE, pas une troncature : si un nom
  //        déjà émis était sur le point d'être rendu, la fonction LÈVE une
  //        `StateError` au lieu de le rendre en silence.
  // ════════════════════════════════════════════════════════════════════════

  /// Nombre de noms déjà émis, par HORODATAGE (clé = label complet
  /// `JJMMAAAA_HHmmssSSS`). Comparaison par ÉGALITÉ : aucune hypothèse sur
  /// l'ordre ni sur la monotonie de l'horloge.
  static final Map<String, int> _compteurParHorodatage = <String, int>{};

  /// Tous les noms déjà émis par [nomFichierBackup] dans ce processus.
  /// Sert uniquement de CONTRÔLE d'invariant : si un candidat y figurait déjà,
  /// ce serait un défaut de la présente logique, et il faut le voir plutôt que
  /// de rendre un doublon.
  static final Set<String> _nomsEmis = <String>{};

  /// Réinitialise l'état de génération. Réservé aux tests : en production l'état
  /// doit survivre à tous les exports du processus, c'est lui qui garantit
  /// l'unicité.
  @visibleForTesting
  static void reinitialiserNomsPourTest() {
    _compteurParHorodatage.clear();
    _nomsEmis.clear();
  }

  /// Nom de fichier de sauvegarde, UNIQUE dans ce processus.
  ///
  /// Format nominal : `backup_pronostic_hippique_ddMMyyyy_HHmmssSSS.json`
  /// (`dd`/`MM`/`yyyy` = jour/mois/année, `HH`/`mm`/`ss` = heure/minute/seconde,
  /// `SSS` = millisecondes), tous les champs à largeur fixe.
  ///
  /// Si ce nom a déjà été émis (deux exports dans la même milliseconde), un
  /// suffixe `_q0001`, `_q0002`… est ajouté AVANT l'extension, à partir de la
  /// DEUXIÈME émission. Exemple réel (mesuré en test, X6b-1) :
  ///   `backup_pronostic_hippique_18112026_140509123.json`
  ///   `backup_pronostic_hippique_18112026_140509123_q0001.json`
  ///   `backup_pronostic_hippique_18112026_140509123_q0002.json`
  ///
  /// Garanties, toutes vérifiables par test :
  ///   • deux appels rendent TOUJOURS deux noms DIFFÉRENTS, même avec le MÊME
  ///     [instant], même après un recul d'horloge, même à un changement de mois
  ///     ou d'année ;
  ///   • l'unicité ne dépend PAS de l'ordre des instants ni de la monotonie de
  ///     l'horloge : seule l'égalité des horodatages est utilisée ;
  ///   • le préfixe `backup_pronostic_hippique_` et le suffixe `.json` sont
  ///     INCHANGÉS (compatibilité des tests et des usages existants) ;
  ///   • aucun nom déjà émis n'est rendu silencieusement : le dépassement de la
  ///     capacité de numérotation lèverait une `StateError` (jamais observé, la
  ///     numérotation n'étant pas bornée).
  ///
  /// [instant] est injecté pour rendre la garantie testable ; en production il
  /// vaut `DateTime.now()`.
  static String nomFichierBackup(DateTime instant) {
    String deux(int v) => v.toString().padLeft(2, '0');
    final String jour = '${deux(instant.day)}${deux(instant.month)}'
        '${instant.year.toString().padLeft(4, '0')}';
    final String heure = '${deux(instant.hour)}${deux(instant.minute)}'
        '${deux(instant.second)}'
        '${instant.millisecond.toString().padLeft(3, '0')}';

    // La clé est l'HORODATAGE, pas le nom : une égalité stricte de chaînes.
    // Aucun `compareTo` n'intervient, donc l'ordre des dates n'a plus
    // d'influence — c'est ce qui neutralise le changement de mois, le
    // changement d'année et le recul d'horloge.
    final String horodatage = '${jour}_$heure';
    final int emission = (_compteurParHorodatage[horodatage] ?? 0) + 1;
    _compteurParHorodatage[horodatage] = emission;

    final String base = 'backup_pronostic_hippique_$horodatage';
    // 1re émission : nom nominal. Ensuite : numéro NON BORNÉ, sur 4 chiffres.
    final String candidat = emission == 1
        ? '$base.json'
        : '${base}_q${(emission - 1).toString().padLeft(4, '0')}.json';

    // CONTRÔLE d'invariant — jamais une troncature. Rendre un nom déjà émis
    // écraserait un fichier existant en silence : on refuse bruyamment.
    if (!_nomsEmis.add(candidat)) {
      throw StateError(
        'X6 : le nom "$candidat" a déjà été émis dans ce processus. '
        'Refus de rendre un doublon (il écraserait une sauvegarde existante).',
      );
    }
    return candidat;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  INVENTAIRE COMPLET DES CLES — toutes les SharedPreferences de l'app
  // ════════════════════════════════════════════════════════════════════════

  // 🧠 Memoire IA — coeur de l'apprentissage
  // ia_poids_v3 inclut : 19 poids adaptatifs + PoidsIndices + momentum
  //                      + poidsParDiscipline + nbMisesAJour + calibration
  //                      + mouvCote (R) + placeDepart (S) + atypiques_YYYY-MM
  static const _keysIA = [
    'ia_pronostics_v2', // 600 pronostics (non compressé — rétrocompatibilité)
    'ia_pronostics_v2_gz', // ★ Lot 4 : pronostics compressés gzip+base64
    'ia_poids_v3', // Poids adaptatifs (19 critères v10.x : +mouvCote, +placeDepart)
    // ★ §4 — θ V6 (coefficients du logit conditionnel pénalisé + écarts-types).
    //   Clé distincte de `ia_poids_v3` : θ et les poids sont deux objets sur
    //   deux échelles. Elle doit être effacée par une réinitialisation
    //   complète, sinon l'apprentissage V6 survivrait à un reset et la
    //   « réinitialisation complète » serait fausse.
    'ia_v6_theta_v1',
    // ★ §8.4 — OBJET DE CALIBRATION DATÉ et JOURNAL des décisions de
    //   recalibration. Tous deux décrivent l'état de la CALIBRATION : les
    //   laisser survivre à une réinitialisation complète reviendrait à servir
    //   les paramètres d'un modèle qui n'existe plus. Ils doivent donc être
    //   effacés avec le reste du périmètre IA.
    'ia_calibration_v1',
    'ia_calibration_journal_v1',
    // ★ G.53 — §15 : DÉFAUT MESURÉ ET CORRIGÉ.
    //   `ia_v6_derniere_reestimation_v1` (date de la dernière réestimation des
    //   19 poids V6, `IaMemoryService._derniereReestimationV6Key`) était écrite
    //   par le code de production mais ABSENTE de cette liste. Conséquence
    //   mesurée : elle SURVIVAIT à une réinitialisation complète, et une
    //   application « remise à zéro » croyait donc avoir réestimé ses poids à
    //   la date d'avant l'effacement — la cadence hebdomadaire de V6 restait
    //   bloquée jusqu'à cette échéance. Elle appartient au périmètre IA : elle
    //   décrit l'état de l'apprentissage, comme `ia_v6_theta_v1`.
    'ia_v6_derniere_reestimation_v1',
    // ★ G.52/G.53 — l'état du DÉCLENCHEUR de recalibration (clés déjà vues,
    //   empreinte du corpus, date du dernier run). Il décrit l'état du
    //   mécanisme de calibration : le laisser survivre à une réinitialisation
    //   complète ferait croire que des courses déjà traitées le sont encore,
    //   et empêcherait une recalibration légitime après effacement.
    'ia_recalibration_declencheur_v1',
    'ia_journal_v2', // Journal gradient (150 entrées) + journées atypiques
    'ia_rapports_v1', // 365 rapports journaliers glissants (★ v9.91 : monté de 60→365)
    'ia_bilans_semaine_v1', // ★ v9.91 : Bilans de semaine archivés
    'ia_bilans_mois_v1', // ★ v9.91 : Bilans de mois archivés
    'ia_derniere_analyse_v1', // ★ v9.6 : Date dernière analyse (pour rappel Worker Kotlin)
    'ia_stats_types_v1', // Stats cumulatives par type de pari
    // ★ MANDAT 23/12 (suite) — VENTILATION PAR PRODUCTEUR (profil / suivi_ia /
    //   analyse_journee / héritage). Le service la persiste désormais SOUS
    //   CETTE CLÉ DÉDIÉE, à côté de l'agrégat ci-dessus.
    //
    //   Sans cette ligne, la ventilation ne serait ni sauvegardée, ni
    //   restaurée, ni effacée par une réinitialisation — et une restauration
    //   de sauvegarde laisserait un résidu d'une génération précédente
    //   ressusciter alors que l'agrégat, lui, aurait été remplacé. Elle
    //   entre donc dans `_keysIA` exactement comme l'agrégat.
    'ia_stats_types_sources_v1', // Ventilation par producteur des stats par type
    'ia_precision_v2', // Précision IA par type de pari
    'ia_stats_labels_v1', // ★ v9.0 : Stats par label IA
    'ia_seuils_v1', // Seuils de confiance adaptatifs
    // ★ R21 tour 5 (D18) — DÉFAUT CORRIGÉ : LES DEUX CLÉS TÉMOINS ÉTAIENT HORS
    //   DU PÉRIMÈTRE.
    //
    //   MESURE (exécution réelle de `clesSauvegardeesPourTest()`) :
    //   `ia_poids_fautif_v1` et `ia_seuils_fautif_v1` n'apparaissaient dans
    //   AUCUN groupe de `_toutesLesCles`. Elles survivaient donc à une
    //   réinitialisation pourtant qualifiée de complète.
    //
    //   POURQUOI C'EST LE MÊME DÉFAUT QUE `ia_apprentissage_sante_v1` :
    //   ces clés décrivent une CORRUPTION ANTÉRIEURE au reset (blob de poids
    //   ou de seuils illisible au moment de la lecture). Les conserver après
    //   un reset revient à affirmer que l'apprentissage NEUF est corrompu,
    //   alors que poids et seuils sont revenus à la table d'usine. C'est
    //   exactement le diagnostic mensonger que D18 doit empêcher, pas
    //   produire.
    //
    //   PORTÉE VÉRIFIÉE AVANT CORRECTION : ces clés ne sont JAMAIS relues par
    //   l'IA (`poidsFautifPreserve` n'a aucun appelant dans `lib/`) ; elles ne
    //   participent à aucun calcul, aucun poids, aucun seuil, aucune formule.
    //   Les ajouter au périmètre ne modifie donc AUCUNE protection D18 en
    //   fonctionnement normal : elles restent écrites par `_save()` en
    //   append-only dès qu'un incident réel survient.
    'ia_poids_fautif_v1', // ★ R21/D18 : témoin de poids illisible (append-only)
    'ia_seuils_fautif_v1', // ★ R21/D18 : témoin de seuils illisible (append-only)
    // ★ R21 tour 4 — DÉFAUT CORRIGÉ : `ia_apprentissage_sante_v1` ÉTAIT HORS
    //   DU PÉRIMÈTRE.
    //
    //   MESURE : la clé n'apparaissait que dans `ia_memory_service.dart`
    //   (constante `_santeApprentissageKey`) et n'était inscrite dans AUCUN
    //   groupe de `_toutesLesCles`. Conséquence exacte : la réinitialisation
    //   complète ne la supprimait jamais, si bien que le test R03-B
    //   (`v35_b5c_rdr03_resultats_test.dart`) la retrouvait intacte sur le
    //   disque et concluait à une « réapparition ». Il n'y avait en réalité
    //   AUCUNE écriture post-reset : la clé n'avait jamais été effacée.
    //
    //   POURQUOI ELLE DOIT ÊTRE EFFACÉE : elle décrit l'état d'intégrité de
    //   l'apprentissage (`secours`, `motifs`, `nbMisesAJour`). Après une
    //   réinitialisation complète, les poids et les seuils reviennent à la
    //   table d'usine et le compteur `nbMisesAJour` repart de zéro : conserver
    //   un drapeau « cet apprentissage repose sur des données de secours »
    //   décrirait alors un état ABOLI, et pourrait faire passer des poids
    //   d'usine frais pour un apprentissage dégradé — ou l'inverse.
    //
    //   CONFORMITÉ À L'ARBITRAGE D18 : D18 protège contre les pertes
    //   ACCIDENTELLES, pas contre une suppression VOLONTAIRE. Inscrire la clé
    //   ici ne retire donc aucune protection : la clé reste écrite par `_save()`
    //   en fonctionnement normal, et sera légitimement recréée par la première
    //   sauvegarde de la NOUVELLE génération.
    'ia_apprentissage_sante_v1', // ★ R21/D18 : état d'intégrité de l'apprentissage
    // ★ v10.38 : Historique premium calendrier (étoiles multi-jours)
    'ia_premium_historique_v1', // Historique premium calendrier étoile (non recalculable)
    'ia_premium_du_jour_v1', // Ancien format compat (lecture seule — migration vers _historique)
    // ★ v10.62 : Figeage des 5 widgets premium du jour (conseilJour/meilleurPari/topEquilibre/plusSur/plusRentable)
    // Non recalculable — doit être restauré pour préserver le figeage inter-sessions.
    'premium_widgets_selection_jour_v1',
    // ★ R21 tour 6 (§3) — `ia_rapport_hebdo_v1` ENTRE AU PÉRIMÈTRE.
    //
    //   ANOMALIE MESURÉE : la clé restait hors de `_toutesLesCles`, donc elle
    //   survivait à une réinitialisation complète. Or
    //   `IaMemoryService.calculerRapportHebdo()` la calcule à partir des
    //   rapports des 7 derniers jours, eux-mêmes stockés dans `ia_rapports_v1`
    //   — clé qui, elle, EST effacée par le reset. Après une réinitialisation,
    //   le disque portait donc un bilan de la semaine ABOLIE dont la source
    //   n'existait plus. Le Worker Kotlin, lui, lit cette clé telle quelle
    //   (`HippiqueWorker`, « flutter.ia_rapport_hebdo_v1 ») : il aurait
    //   notifié un bilan chiffré d'un historique supprimé.
    //
    //   RAISONNEMENT APPLIQUÉ : une donnée entièrement DÉRIVÉE d'une donnée
    //   effacée doit être effacée avec elle. La conserver ne protège rien —
    //   elle n'est pas recalculable à l'identique, puisqu'elle décrit un état
    //   qui n'a plus de source.
    //
    //   ELLE RESTE HORS DU PÉRIMÈTRE DE SAUVEGARDE : c'est un produit dérivé,
    //   recalculable à partir de `ia_rapports_v1`, qui est sauvegardé. La
    //   restaurer réinjecterait un bilan obsolète. Cette DISTINCTION
    //   (sauvegarde ≠ réinitialisation) est celle déjà appliquée aux autres
    //   caches : elle est conservée telle quelle.
    'ia_rapport_hebdo_v1', // ★ R21/D18 dérivé : bilan hebdo, source ia_rapports_v1
  ];

  // 📡 ELO & Cote — données dynamiques par discipline
  static const _keysELO = [
    'elo_ratings_v2', // ★ v9.92 : Ratings ELO par cheval×discipline (K-factor adaptatif)
    'elo_ratings_v2_ts', // ★ v9.92 : Timestamp dernière mise à jour ELO
    'elo_ratings_v1', // ★ B5 : relique de migration — réimportée par EloService
    //   au démarrage (_charger l.66) si elo_ratings_v2 est
    //   absente. Sans cette ligne, un reset complet laisse la
    //   clé v1 sur le disque et les anciens ratings
    //   ressuscitent au prochain lancement.
    'cote_tracker_mouvements_v1', // ★ v9.97 : Mouvements de cote en temps réel
    'cote_mouvements_live_v1', // ★ v9.97 : Sync Flutter→Kotlin Worker (alertes cote)
    // ★ A7 (3.1) : registre d'application ELO — clé SÉPARÉE de
    //   `elo_ratings_v2`, qui garde son format plat. Le registre est un
    //   TÉMOIN d'application : il ne duplique AUCUN rating et ne doit
    //   JAMAIS servir de source pour reconstruire `elo_ratings_v2`.
    //
    //   POURQUOI ICI, ET PAS AILLEURS : les ratings et leur témoin doivent
    //   appartenir au MÊME périmètre. Mesuré : sans cette ligne, un reset
    //   complet efface `elo_ratings_v2` mais LAISSE le registre sur le
    //   disque — le registre témoignerait alors de courses dont les ratings
    //   n'existent plus, c'est-à-dire l'état « appliqué » sans la donnée.
    //   Le contrat de reset est donc : les deux disparaissent ensemble.
    'elo_registre_v3', // ★ A7 : témoin d'application ELO (jamais
    //   une source de reconstruction)
    // ★ R21 §10.1 — LA LISTE DES CHEVAUX SURVEILLÉS.
    //
    //   ⚠️ ANOMALIE MESURÉE AVANT CETTE CORRECTION : `surveillance_elo_v1`
    //      n'était dans AUCUN groupe de `backup_service.dart`. Elle était donc :
    //        • absente de la sauvegarde exportée ;
    //        • absente de la restauration ;
    //        • SURVIVANTE à une réinitialisation complète, puisque le reset
    //          n'efface que `_toutesLesCles`.
    //      Une réinitialisation laissait donc sur le disque une liste de
    //      chevaux surveillés dont les ratings ELO venaient d'être effacés.
    //
    //   ✅ ELLE EST RECONSTRUCTIBLE, ET ELLE EST QUAND MÊME SAUVEGARDÉE.
    //      `SurveillanceEloService.synchroniserStrictementDepuisElo()` recalcule
    //      intégralement la liste à partir de `elo_ratings_v2` : les critères
    //      (progression > 60, nbCourses >= 5, rating > 1600) sont les seuls
    //      déterminants de la présence d'un cheval, donc la liste est une
    //      PROJECTION des ratings, jamais une donnée indépendante.
    //      Deux champs ne sont PAS reconstructibles et justifient la
    //      sauvegarde : `premiereEntree` (« ce cheval est suivi depuis le … »)
    //      et `idFournisseur` (identité fournisseur mémorisée au moment où
    //      elle était connue). Les perdre ne fausserait aucun rating, mais
    //      effacerait un historique d'entrée — donc on les conserve.
    //
    //   ⚠️ ELLE EST PLACÉE DANS `_keysELO`, ET C'EST DÉLIBÉRÉ : cette liste
    //      n'a de sens que rapportée aux ratings. Les faire disparaître
    //      ensemble est le contrat déjà écrit juste au-dessus pour
    //      `elo_registre_v3`.
    'surveillance_elo_v1',
  ];

  // 🎯 Config fusion BestBet — 4 cles HERITEES, MODULE SUPPRIME (BL1-A16)
  // IMPORTANT : fusion_poids_* sont stockes en DOUBLE, fusion_seuil_min en INT
  // On les serialise tous en String JSON pour une restauration universelle
  // ⚠️ CONSERVER CES 4 CLES : une sauvegarde ancienne doit rester restaurable.
  //    Aucun module ne les lit plus ; leur presence ici est de la
  //    COMPATIBILITE, pas une fonctionnalite.
  static const _keysConfigIA = [
    'fusion_poids_confiance',
    'fusion_poids_gain',
    'fusion_poids_risque',
    'fusion_seuil_min',
    // ★ v9.80 : Préférences Backtesting
    'bt_mise',
    'bt_jours',
    'bt_type',
    'bt_confiance_min',
    'bt_discipline', // ★ v10.371-audit : filtre discipline backtesting
    'bt_hippodrome', // ★ v10.371-audit : filtre hippodrome backtesting
    // ★ v10.22 : Filtres Conseils IA (persistés dans conseils_screen.dart)
    'conseils_filtres_types_paris',
    'conseils_filtres_confiance_min',
    'conseils_filtres_hippodromes',
    'conseils_filtres_disciplines',
    'conseils_filtres_tri_mode', // ★ v10.24 audit
    'conseils_filtres_actifs', // ★ v9.93 : état ON/OFF bouton filtres
    // ★ v9.85 : Identité de l'IA
    'ia_prenom',
    'ia_avatar_id',
    'ia_date_installation',
    'ia_bulle_active',
    // ★ v9.94 : Cooldown bulle et message du jour (manquants dans v7.1)
    'ia_derniere_bulle', // Timestamp dernière bulle affichée (cooldown 30min)
    'ia_dernier_message_jour', // Message IA du jour (évite répétition)
    // ★ v9.85 : Préférences utilisateur et badges
    'ia_user_prefs_v1',
    'ia_badges_v1',
    // ★ v10.27 : Seuils paliers calendrier (editables par l'utilisateur)
    'ia_calendrier_seuils_v1',
    // ★ v10.34/v10.35 : Flags migration précision (recalcul après fix Couplé)
    'ia_precision_migrated_v2',
    'ia_precision_migrated_v3',
    // ★ v10.65 : Mémoire narrative anti-répétition (secondaire — recréable si absente)
    // Si absente dans un ancien backup : créée vide automatiquement, jamais crash
    'ia_narrative_memory_v1',
    // ★ v10.66 : Cache narratif journalier (secondaire — recréable proprement si absent)
    // En cas d'absence dans un ancien backup → reset cache uniquement, jamais bloquer la restauration
    'ia_narrative_daily_cache_v1',
    // ★ v10.371-audit : flags transitoires (one-shot — restaurer évite un recalcul inutile)
    'elo_orphelins_purges_v1', // Flag purge ELO orphelins (elo_service)
    'conseils_inject_pending', // Flag injection conseils en attente
    // ★ v10.70 : Filtres Précision IA (préférences d'affichage uniquement)
    // Ces clés NE touchent PAS : apprentissage IA, poids, premium, backtesting, calendrier.
    // Si absentes dans un ancien backup → filtre par défaut '60j' utilisé. Jamais bloquant.
    'ia_stats_filtre_actif_v1', // Filtre actif : '60j', 'all', '7j', 'today', 'custom'
    'ia_stats_date_debut_v1', // Date début période personnalisée (ISO 8601)
    'ia_stats_date_fin_v1', // Date fin période personnalisée (ISO 8601)
    // ★ PC-15 / BL2-A22 : Préférences d'affichage du filtre ROI / Value.
    // Même statut que les trois clés ci-dessus : affichage seul, aucune
    // incidence sur l'apprentissage, les poids ou les pronostics. Absentes
    // d'un ancien backup → filtre par défaut 'complet'. Jamais bloquant.
    'roi_filtre_discipline_v1', // 'Toutes' | 'Plat' | 'Trot' | 'Obstacle'
    'roi_filtre_periode_v1', // 'aujourdhui' | '7j' | '30j' | 'perso' | 'complet'
    'roi_filtre_type_pari_v1', // 'Tous' | type de pari
    'roi_filtre_debut_perso_v1', // Date début période perso (ISO 8601)
    'roi_filtre_fin_perso_v1', // Date fin période perso (ISO 8601)
  ];

  // 📋 Paris utilisateur — historique complet
  static const _keysParis = [
    'user_predictions_v2',
  ];

  // 🔔 Alertes — config + historique + courses suivies
  static const _keysAlertes = [
    'alert_config_v2',
    'alert_history_v1',
    'tracked_courses_v1',
    'alert_sent_ids_v1',
    'alert_resultats_verifies_v1',
    'hippique_favorites_v1', // ★ v9.5 : Cours favorites (FavoriButton)
    // ★ v9.94 : Conseils IA notifiés (anti-spam + résumé matinal)
    'conseil_ia_notifies_v1', // CourseKeys déjà notifiées ce jour
    // ★ B5c R-12 : marqueur de jour associé à 'conseil_ia_notifies_v1'.
    //   Cette clé était absente de TOUS les groupes : elle survivait donc au
    //   reset complet. Conséquence : `_resetConseilIANotifiesIfNewDay()`
    //   comparait `stored == todayKey`, concluait « même jour » et ne remettait
    //   jamais le compteur anti-doublon à zéro APRÈS le vidage — tout en
    //   réécrivant la liste effacée au passage.
    'conseil_ia_notifies_v1_date',
    'conseil_ia_resume_date', // Date du dernier résumé matinal
    // ★ v9.94-audit : clés manquantes
    // ★ R21 §1 — `alert_cote_chute_notifies_v1` RETIRÉE de ce groupe.
    //
    //   Autorisation explicite. Cette clé n'était que l'anti-doublon de la
    //   famille « cote qui chute », supprimée en §3. Son unique producteur
    //   (`_coteChuteNotifies.add(...)` dans `verifierCotesChute()`) a disparu
    //   avec la famille : le service ne pouvait plus qu'y relire puis y
    //   réécrire une liste figée, sans jamais y ajouter quoi que ce soit.
    //
    //   Effet du retrait : elle cesse d'être sauvegardée, restaurée et
    //   réinitialisée. C'est la décision validée (cf. §1 « procéder à leur
    //   nettoyage complet »), et elle ne touche AUCUNE donnée de cote —
    //   `cote_tracker_mouvements_v1`, `cote_mouvements_live_v1` et les cotes
    //   acquises restent, eux, dans `_keysELO` / intégralement préservés.
    'data_refresh_resume_hebdo_date', // Date dernier résumé hebdo lundi (data_refresh_service)
    'alerte_sommeil_v1', // ★ v10.41 : Mode Sommeil — plage horaire sans alertes
    // ★ CHANTIER 2/3 — IDEMPOTENCE DES GAINS OFFICIELS TARDIFS.
    //
    //   DÉFAUT QUE CETTE PRÉSENCE CORRIGE : sans elle, un export/restauration
    //   reperdait les trois familles de marqueurs (`ge1:` écriture, `gt1:`
    //   notification, `gd1:` décision). Conséquences mesurables : une
    //   notification DÉJÀ ÉMISE était réémise après restauration, et une
    //   reprise d'écriture était retentée inutilement.
    //
    //   ⚠️ ELLE EST PLACÉE DANS LE GROUPE « ALERTES », ET C'EST DÉLIBÉRÉ :
    //      ce groupe est le seul dont la sauvegarde ET la restauration
    //      passent par `_lireEntree` / `_restaurerGroupe`, donc la seule
    //      façon d'obtenir la couverture complète sans écrire un second
    //      chemin d'export. La nommer « alertes » reste exact : c'est bien
    //      l'état de la remontée d'alerte qui est conservé.
    //
    //   ⚠️ CETTE CLÉ N'EST PAS FINANCIÈRE. Sa perte ne fausse aucun montant :
    //      elle ne peut produire qu'un doublon visuel ou une reprise
    //      inutile. Les montants, décisions et remboursements vivent dans
    //      `user_predictions_v2`, déjà sauvegardé dans `_keysParis`.
    'gains_tardifs_notifies_v1',
    // ★ CHANTIER 2/3 — temporisation des tentatives (15 min → 48 h, sans
    //   abandon définitif). La perdre ne fait que réinterroger plus tôt : ce
    //   n'est pas une donnée financière, mais sa conservation évite une rafale
    //   de requêtes juste après une restauration.
    'gains_tardifs_backoff_v1',
  ];

  // 👤 Profil — identite de l'utilisateur
  // profil_photo_path exclu : chemin local non portable entre telephones
  static const _keysProfil = [
    'profil_nom',
    'profil_gmail',
    'chevaux_suivis_v1',
    // ★ v9.85 : Bankroll
    'bankroll_capital_v1',
    // ★ v9.94 : Heure dernière analyse (manquante dans v7.1)
    'ia_derniere_analyse_heure_v1', // Heure précise de la dernière analyse journée
  ];

  // 📱 Widget Android — etat du widget affiche sur l'ecran d'accueil
  // Clés alignées avec widget_service.dart (écrites via MethodChannel → RacePredictorWidgetData)
  // NOTE : ces clés sont dans FlutterSharedPreferences (préfixe flutter. ajouté automatiquement)
  // mais le widget natif lit dans RacePredictorWidgetData via son propre getSharedPreferences.
  // Le backup de ces clés sert à restaurer l'affichage inter-sessions (régénéré au prochain refresh).
  static const _keysWidget = [
    'widget_course_name',
    'widget_horse_name',
    'widget_horse_num',
    'widget_confiance',
    'widget_gain',
    'widget_hippodrome',
    'widget_heure',
    'widget_nb_courses',
    'widget_updated_at',
    // ★ Lot 4 : nouveaux champs widget v2.0
    'widget_score_ia',
    'widget_type_pari',
    'widget_tendance',
    'widget_elo',
    'widget_course2_name',
    'widget_horse2_name',
    'widget_heure2',
    'widget_confiance2',
    'widget_course3_name',
    'widget_horse3_name',
    'widget_heure3',
    'widget_confiance3',
    // ★ v10.24 audit : Feature #7 — compteur Conseils IA + forme top cheval
    'widget_nb_criteres',
    'widget_forme',
    // ══════════════════════════════════════════════════════════════════════
    // ★ R21 tour 4 — LE WIDGET NATIF ENTRE AU PÉRIMÈTRE (décision validée).
    //
    //   DÉFAUT CORRIGÉ : `RacePredictorWidgetData` — l'espace de stockage que
    //   lit réellement `RacePredictorWidget.kt` — n'était dans AUCUNE liste.
    //   Après une réinitialisation COMPLÈTE, le widget continuait donc
    //   d'afficher les anciennes données (course, cheval, confiance, gain).
    //
    //   PÉRIMÈTRE EXACT : on n'ajoute QUE l'effacement du fichier natif. Les
    //   23 clés `widget_*` ci-dessus sont des écritures SANS EFFET (clés
    //   logiques de `FlutterSharedPreferences`, jamais lues par le widget, cf.
    //   contrat §2.3) ; les conserver telles quelles ne change rien au
    //   comportement observable et ne concerne que le reset des données
    //   logiques. On ne crée ici AUCUN stockage, AUCUN service, AUCUN canal.
    //
    //   Pourquoi ce n'est pas une donnée restaurable : `RacePredictorWidgetData`
    //   est un CACHE D'AFFICHAGE recalculé intégralement par
    //   `WidgetService.updateFromReunions` au prochain rafraîchissement. Le
    //   sauvegarder n'apporterait rien ; l'effacer est en revanche nécessaire,
    //   sinon l'utilisateur voit des données abolies.
    //
    //   Voir `BackupService._effacerStockageWidgetNatif()` pour l'exécution :
    //   elle passe par le MÊME canal MethodChannel que le reste du widget
    //   (`MainActivity`), sans ouvrir de second processus.
    // ══════════════════════════════════════════════════════════════════════
  ];

  // 🧪 Labo IA — pistes de simulation sauvegardées par l'utilisateur
  // OBLIGATOIRE : non recalculable (données saisies manuellement par l'utilisateur)
  static const _keysLaboIA = [
    'simulation_candidates_v1', // Pistes Labo IA (SimulationCandidateService)
    // ★ PC-15 / BL2-A05 — ÉTAT DU LABORATOIRE (`SimulationScreen._kEtatLabo`,
    //   `simulation_screen.dart:142`). Il était sauvegardé nulle part : les
    //   réglages expérimentaux du Laboratoire (multiplicateurs, critères
    //   actifs, discipline, période) disparaissaient à chaque restauration,
    //   alors que les PISTES enregistrées, elles, revenaient — incohérence
    //   visible par l'utilisateur.
    //
    //   PÉRIMÈTRE : ce sont les paramètres EXPÉRIMENTAUX du Laboratoire, pas
    //   les paramètres de production. Aucun poids, aucun seuil, aucun
    //   coefficient d'apprentissage n'est concerné. La neutralité à 1,00 et
    //   les scénarios 1,40 / 1,30 / 0,00 restent inchangés.
    //
    //   OBLIGATOIRE comme les pistes : non recalculable (saisie manuelle).
    //   Rétrocompatibilité : absent d'un ancien backup → la clé reste absente,
    //   le Laboratoire repart de son état par défaut, sans crash.
    'labo_ia_etat_v1', // État du Laboratoire IA (SimulationScreen)
  ];

  // 📊 Cache Audit — résultats pré-calculés des 4 onglets Audit
  // OPTIONNEL : recalculable, mais évite 30s de recalcul au premier lancement
  static const _keysAuditCache = [
    'ia_audit_cache_v1', // Cache des onglets Audit (IaAuditCacheService)
  ];

  // ⚠️ Gros Paris — signaux Gros paris à surveiller + Quasi gagnants archivés
  // OBLIGATOIRE : non recalculable (signaux d'avant-course disparus après la course)
  // Rétrocompat : absent dans un ancien backup → reset à liste vide (jamais crash)
  static const _keysGrosParis = [
    'ia_quasi_gros_paris_v1', // ★ v10.72 : Signaux Gros paris + Quasi gagnants
    'ia_gros_paris_resultats_v1', // ★ v10.75b : Vrais gagnants ordre/désordre
    // ★ v10.76 : Nouvelles clés
    'pronostic_resultats_repository_v2', // Repository résultats utilisateur
    'home_best_bet_snapshot_v2', // Snapshot "Meilleur Pari" Home
    'home_best_bet_snapshot_date_v2', // Date snapshot Home
    'ia_migration_gros_paris_desordre_v1_done', // Flag migration one-shot v10.76
    // ★ v10.77 : Migration stats — branchement PronosticResultatsRepository dans écrans stats
    'ia_migration_gros_paris_stats_v2_done', // Flag migration stats v10.77
    // ★ v10.79 : Migration types dérivés — évalue Tiercé/Quarté+/Quinté+ séparément
    'ia_migration_gros_paris_types_derives_v1_done', // Flag migration types dérivés v10.79
    // ★ v10.80 : Migration suite IA classique — réussites dérivées depuis topNIA figé
    'ia_migration_suite_ia_classique_v1_done', // Flag migration suite IA classique v10.80
  ];

  // 📨 File de notifications natives en attente (lue par HippiqueWorker.kt)
  //
  // ★ B5c R-13 : cette clé est écrite par `AlertService._sendNativeNotification()`
  //   et consommée par le Worker Kotlin. Elle n'était effacée par aucun groupe,
  //   donc jusqu'à 10 anciennes notifications pouvaient encore sortir après un
  //   reset complet.
  //
  //   Volontairement ABSENTE de `_collecterDonnees()` : restaurer une file de
  //   notifications périmées n'a aucun sens. Présente dans `_toutesLesCles` et
  //   dans `reinitialiserAlertes()`.
  //
  //   Rappel technique : `SharedPreferences` préfixe TOUTE clé par 'flutter.'
  //   côté natif (shared_preferences_legacy.dart:173). Une clé LOGIQUE
  //   'flutter.hippique_pending_notifs' produit donc la clé PHYSIQUE
  //   'flutter.flutter.hippique_pending_notifs' — c'était la clé écrite avant
  //   R21 §5, et c'est elle que l'ancienne liste ci-dessous visait.
  //
  //   ★ R21 §6 — CORRECTION D'UN DÉFAUT INTRODUIT PAR R21 §5.
  //
  //   Depuis §5, `AlertService` écrit la clé LOGIQUE 'hippique_pending_notifs',
  //   soit la clé PHYSIQUE 'flutter.hippique_pending_notifs' — celle que lit
  //   réellement `HippiqueWorker.kt`. L'ancienne liste ne visait que l'ancienne
  //   clé physique : `reinitialiserComplet()` et `reinitialiserAlertes()`
  //   auraient donc laissé INTACTS jusqu'à 10 notifications en attente, et le
  //   Worker les aurait émises après le reset. C'est exactement le défaut B5c
  //   R-13 que la liste avait été créée pour corriger.
  //
  //   Les DEUX emplacements sont désormais effacés :
  //     • 'hippique_pending_notifs'         → physique 'flutter.hippique_…'
  //       (clé courante, lue par Kotlin) ;
  //     • 'flutter.hippique_pending_notifs' → physique 'flutter.flutter.hippique_…'
  //       (clé historique, encore présente sur les installations non encore
  //       migrées — cf. `AlertService._migrerFileNotificationsSiBesoin`).
  //
  //   Aucune règle métier n'est modifiée : la file reste hors de
  //   `_collecterDonnees()` (restaurer des notifications périmées n'a aucun
  //   sens) et reste effacée par les deux mêmes points d'entrée.
  static const _keysNotificationsEnAttente = [
    'hippique_pending_notifs', // clé logique courante → 'flutter.hippique_…'
    'flutter.hippique_pending_notifs', // clé logique historique → 'flutter.flutter.…'
  ];

  // Toutes les cles reunies (pour reinitialisation complete)
  // ★ B5c-RDR-01-a — PRÉFIXE DES CLÉS DE CACHE DYNAMIQUES.
  //
  //  `DataRefreshService` persiste le programme du jour sous DEUX clés dont le
  //  nom dépend de la date (data_refresh_service.dart l.180, l.288, l.329-330) :
  //      cache_reunions_<ddmmyyyy>        → JSON des réunions
  //      cache_reunions_<ddmmyyyy>_ts     → horodatage (epoch ms)
  //
  //  Une clé dynamique ne peut pas être nommée dans une liste fixe : elle
  //  échappait donc totalement à `_toutesLesCles` (mesuré V31 R01-B : les deux
  //  clés survivaient au reset, puis étaient réinjectées par
  //  `_chargerCacheLocal()` — mesuré V31 R01-F).
  //
  //  La constante est DUPLIQUÉE depuis `DataRefreshService._prefsCachePrefix`,
  //  qui est privée et donc inaccessible ici. La duplication est volontaire :
  //  la seule alternative serait d'élargir l'API publique de DataRefreshService,
  //  ce qui est hors du périmètre autorisé de cette correction. Le préfixe est
  //  une constante de persistance, pas une règle métier : il ne doit pas varier.
  static const String _prefsCacheReunionsPrefix = 'cache_reunions_';

  static List<String> get _toutesLesCles => [
        ..._keysIA,
        ..._keysConfigIA,
        ..._keysELO, // ★ B5 : les 5 cles ELO/Cote etaient OMISES — elles
        //   survivaient a un reset « complet » alors qu'elles
        //   sont bel et bien sauvegardees dans le backup.
        //   ★ A7 (3.1) : le groupe compte desormais 6 cles,
        //   `elo_registre_v3` ayant rejoint le perimetre.
        ..._keysParis,
        ..._keysAlertes,
        ..._keysProfil,
        ..._keysWidget,
        ..._keysLaboIA,
        ..._keysAuditCache,
        ..._keysGrosParis,
        ..._keysNotificationsEnAttente, // ★ B5c R-13
      ];

  /// ★ CHANTIER 2/3 — LE PÉRIMÈTRE RÉELLEMENT SAUVEGARDÉ, POUR LES TESTS.
  ///
  /// Rend la liste EXACTE utilisée par la sauvegarde et par la réinitialisation
  /// complète (`_toutesLesCles`), sans la recopier. Un test qui recopierait la
  /// liste ne prouverait rien : il vérifierait sa propre copie.
  ///
  /// ⚠️ Lecture seule : aucune écriture, aucune modification du périmètre.
  @visibleForTesting
  static List<String> clesSauvegardeesPourTest() =>
      List<String>.unmodifiable(_toutesLesCles);

  // ════════════════════════════════════════════════════════════════════════
  //  LECTURE UNIVERSELLE — supporte StringList, String, int, double, bool
  // ════════════════════════════════════════════════════════════════════════

  /// Lit une cle SharedPreferences en detectant automatiquement son type.
  /// Retourne null si la cle n'existe pas.
  Map<String, dynamic>? _lireEntree(SharedPreferences prefs, String key) {
    // Priority 1 : StringList (ia_pronostics_v2, ia_journal_v2, etc.)
    try {
      final list = prefs.getStringList(key);
      if (list != null) return {'type': 'StringList', 'value': list};
    } catch (_) {}

    // Priority 2 : Scalaire via prefs.get()
    final v = prefs.get(key);
    if (v == null) return null;
    if (v is String) return {'type': 'String', 'value': v};
    if (v is int) return {'type': 'int', 'value': v};
    if (v is double) return {'type': 'double', 'value': v};
    if (v is bool) return {'type': 'bool', 'value': v};
    if (v is List) {
      return {
        'type': 'StringList',
        'value': List<String>.from(v.map((e) => e.toString()))
      };
    }
    return null;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  COLLECTE — lit TOUTES les donnees de l'app
  // ════════════════════════════════════════════════════════════════════════

  Future<({Map<String, dynamic> data, List<String> avertissements})>
      _collecterDonnees() async {
    final prefs = await SharedPreferences.getInstance();

    // ★ A7 (3.3-C11) — CANAL D'AVERTISSEMENTS DE LA COLLECTE.
    //
    // ⚠️ POURQUOI UN ENREGISTREMENT ET NON UNE CLÉ DANS `data`
    //   Une clé `_avertissements` serait écrite DANS le fichier sauvegardé :
    //   elle polluerait le format et serait relue par les versions futures.
    //   Une liste locale ne sort de la méthode que par le type de retour.
    //
    // ⚠️ CE CANAL N'EST PAS UTILISÉ PAR TOUS LES GROUPES, ET C'EST VOULU.
    //   Les quatre groupes GRO / REP / ARC / ARR gardent leur `catch` muet
    //   historique (règle « local préservé » à la restauration). Les y verser
    //   dans ce lot changerait le comportement d'export de groupes qui ne sont
    //   pas dans le périmètre autorisé de C11.
    final avertissements = <String>[];

    final data = <String, dynamic>{
      'version': _backupVersion,
      'appName': 'Pronostic Hippique',
      'dateBackup': DateTime.now().toIso8601String(),
      'ia': <String, dynamic>{},
      'configIA': <String, dynamic>{},
      'paris': <String, dynamic>{},
      'alertes': <String, dynamic>{},
      'profil': <String, dynamic>{},
      'widget': <String, dynamic>{},
      'laboIA': <String, dynamic>{}, // ★ v10.35 : Pistes Labo IA
      'auditCache': <String, dynamic>{}, // ★ v10.35 : Cache Audit
      'grosParis': <String, dynamic>{}, // ★ v10.72 : Gros Paris à surveiller
    };

    // ── 🧠 Memoire IA ────────────────────────────────────────────────────
    for (final key in _keysIA) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['ia'][key] = entry;
        if (kDebugMode) {
          final val = entry['value'];
          final info =
              val is List ? '${val.length} entrees' : 'ok (${entry['type']})';
          debugPrint('[Backup] IA  $key -> $info');
        }
      } else {
        if (kDebugMode) debugPrint('[Backup] IA  $key -> ABSENT (ok)');
      }
    }

    // ── 🎯 Config Fusion BestBet ─────────────────────────────────────────
    // fusion_poids_* : double | fusion_seuil_min : int
    for (final key in _keysConfigIA) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['configIA'][key] = entry;
        if (kDebugMode) debugPrint('[Backup] CFG $key -> ${entry['value']}');
      }
    }

    // ── 📋 Paris utilisateur ─────────────────────────────────────────────
    for (final key in _keysParis) {
      final list = prefs.getStringList(key) ?? [];
      data['paris'][key] = {'type': 'StringList', 'value': list};
      if (kDebugMode) debugPrint('[Backup] PAR $key -> ${list.length} paris');
    }

    // ── 🔔 Alertes ────────────────────────────────────────────────────────
    for (final key in _keysAlertes) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['alertes'][key] = entry;
        if (kDebugMode) {
          final val = entry['value'];
          final info = val is List ? '${val.length} entrees' : 'ok';
          debugPrint('[Backup] ALT $key -> $info');
        }
      }
    }

    // ── 👤 Profil ─────────────────────────────────────────────────────────
    for (final key in _keysProfil) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['profil'][key] = entry;
        if (kDebugMode) debugPrint('[Backup] PRF $key -> ok');
      }
    }

    // ── 📱 Widget Android ─────────────────────────────────────────────────
    for (final key in _keysWidget) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['widget'][key] = entry;
        if (kDebugMode) debugPrint('[Backup] WGT $key -> ok');
      }
    }

    // ── 🧪 Labo IA — pistes de simulation ★ v10.35 ───────────────────────
    for (final key in _keysLaboIA) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['laboIA'][key] = entry;
        if (kDebugMode) {
          final val = entry['value'];
          final info =
              val is List ? '${val.length} pistes' : 'ok (${entry['type']})';
          debugPrint('[Backup] LAB $key -> $info');
        }
      } else {
        if (kDebugMode) debugPrint('[Backup] LAB $key -> ABSENT (ok)');
      }
    }

    // ── 📊 Cache Audit — ★ v10.35 ────────────────────────────────────────
    for (final key in _keysAuditCache) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['auditCache'][key] = entry;
        if (kDebugMode) debugPrint('[Backup] AUD $key -> ok');
      } else {
        if (kDebugMode) debugPrint('[Backup] AUD $key -> ABSENT (ok)');
      }
    }

    // ── ⚠️ Gros Paris ★ v10.72 / v10.75b ──────────────────────────────────────
    // Les données sont gérées par QuasiGrosParisService (pas des SharedPreferences
    // classiques) — on les exporte via la méthode dédiée du service.
    // ★ v10.75b : inclut maintenant grosParisGagnants (ia_gros_paris_resultats_v1)
    try {
      final grosParisData = QuasiGrosParisService.instance.exporterPourBackup();
      if (grosParisData.isNotEmpty) {
        data['grosParis'] = grosParisData;
        if (kDebugMode) {
          final nbSignaux = (grosParisData['signaux'] as List? ?? []).length;
          final nbQG = (grosParisData['quasiGagnants'] as List? ?? []).length;
          final nbGagnants =
              (grosParisData['grosParisGagnants'] as List? ?? []).length;
          debugPrint(
              '[Backup] GRO -> $nbSignaux signaux, $nbQG quasi-gagnants, '
              '$nbGagnants gagnants (ia_gros_paris_resultats_v1)');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] GRO export partiel : $e');
    }

    // ── 📊 Résultats des Gros Paris ★ v10.85 — B4 ──────────────────────────
    // `pronostic_resultats_repository_v2` était DÉCLARÉE dans _keysGrosParis
    // mais n'était JAMAIS collectée (aucune boucle _lireEntree ne parcourt
    // cette liste) : résultats gagnants/perdants, ordre exact, numéros
    // trouvés et dates des Gros Paris étaient donc perdus à la restauration.
    // (PronosticResultatUtilisateur ne porte aucun champ monétaire :
    //  ni montant ni mise — seulement gagnant/perdant, ordreExact,
    //  nbTrouves/nbRequis, predictionIA, arriveePMUComplete, source.)
    //
    // Même approche qu'EloService : le repository expose déjà
    // `exporterPourBackup()` / `restaurerDepuisBackup()` — on les utilise.
    // Lecture seule ici : exporterPourBackup() ne fait que sérialiser _items,
    // il ne modifie ni ne recalcule aucune donnée.
    try {
      final repoResultats =
          PronosticResultatsRepository.instance.exporterPourBackup();
      if (repoResultats.isNotEmpty) {
        data['resultatsGrosParis'] = repoResultats;
        if (kDebugMode) {
          debugPrint('[Backup] REP -> '
              '${repoResultats['nbResultats']} résultats '
              '(${repoResultats['nbGagnants']} gagnants)');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] REP export partiel : $e');
    }

    // ── 🗄️ ARCHIVE HISTORIQUE IA ★ E3 ───────────────────────────────────────
    // Archive permanente des pronostics évincés : manifeste + TOUS les shards
    // mensuels (gzip+base64) + fiches détaillées complètes + les évictions dont
    // l'écriture n'a pas encore été confirmée (sinon perdues au changement de
    // téléphone). Lecture seule vis-à-vis de l'apprentissage : ni _poids, ni
    // _seuils, aucun recalcul de pronostic.
    try {
      final archiveData = await IaArchiveService.instance.exporterPourBackup();
      data['archiveIA'] = archiveData;
      if (kDebugMode) {
        debugPrint('[Backup] ARC -> ${archiveData['nbShards']} shard(s), '
            '${archiveData['nbVersions']} version(s), '
            '${archiveData['nbPredictions']} prédiction(s), '
            '${archiveData['nbEnAttente']} en attente');
      }
    } catch (e) {
      // Clé ABSENTE en cas d'échec = règle « local préservé » à la restauration.
      if (kDebugMode) debugPrint('[Backup] ARC export partiel : $e');
    }

    // ── 🏁 ARRIVÉES OFFICIELLES COMPLÈTES ★ L0 ─────────────────────────────
    // Stockage passif des arrivées PMU complètes (`ordreArrivee` de la course,
    // ex æquo conservés). Découverte DYNAMIQUE des clés mensuelles par
    // `exporterPourBackup()` : une liste figée de mois ne pourrait pas couvrir
    // un mois écrit par une version future de l'application.
    //
    // Lecture seule vis-à-vis de l'apprentissage : ce bloc ne lit, ne modifie
    // et ne réécrit AUCUNE donnée de `IaMemoryService`, d'`EloService` ou des
    // statistiques. Il ne fait que recopier des clés de stockage.
    try {
      final arriveesData =
          await ArriveeOfficielleService.instance.exporterPourBackup();
      data['arriveesOfficielles'] = arriveesData;
      if (kDebugMode) {
        debugPrint('[Backup] ARR -> ${arriveesData['nbClefs']} shard(s) '
            'mensuel(s), ${(arriveesData['enAttente'] as List).length} '
            'en attente');
      }
    } catch (e) {
      // Clé ABSENTE en cas d'échec = règle « local préservé » à la restauration.
      if (kDebugMode) debugPrint('[Backup] ARR export partiel : $e');
    }

    // ── 💰 RÉSULTATS OFFICIELS PMU ★ BLOC 1 (périmètre financier) ─────────
    // Persistance PARTAGÉE des résultats officiels complets, indexée par
    // identité de course (date + réunion + course) : arrivées groupées,
    // caractère définitif / provisoire / inconnu, rapports officiels, statuts
    // des partants.
    //
    // Pourquoi une entrée PAR COURSE et non des rapports dans chaque
    // `IaPronostic` : dupliquer tous les rapports dans chaque pronostic
    // gonflerait la mémoire et rendrait toute mise à jour incohérente. Une
    // entrée, partagée par tous les paris de la course.
    //
    // Lecture seule vis-à-vis de l'apprentissage : ce bloc ne déclenche AUCUN
    // apprentissage, ne recalcule AUCUN score historique et ne réécrit aucune
    // donnée de `IaMemoryService`.
    try {
      final resultatsData =
          await ResultatOfficielRepository.instance.exporterPourBackup();
      data['resultatsOfficielsPmu'] = resultatsData;
      if (kDebugMode) {
        debugPrint('[Backup] ROP -> ${resultatsData['nbEntrees']} entrée(s), '
            '${(resultatsData['moisConnus'] as List).length} mois');
      }
    } catch (e) {
      // Clé ABSENTE en cas d'échec = règle « local préservé » à la restauration.
      if (kDebugMode) debugPrint('[Backup] ROP export partiel : $e');
    }

    // ── 🏇 ELO SERVICE ★ A7 (3.3-C11) ──────────────────────────────────────
    // `exporterPourBackupEnrichi()` rend un STATUT en plus des données. C'est
    // ce qui permet de distinguer trois situations que l'ancien code
    // confondait toutes en une seule : « pas de données ELO ».
    //
    //   • `complet`              → registre présent, interprétable et cohérent.
    //   • `sansRegistre`         → absence RÉELLE du registre, diagnostic établi.
    //                              Ratings exportés, registre JAMAIS inventé.
    //   • `refuse`               → registre corrompu / incompatible / divergent,
    //                              ou RAM divergente du disque.
    //   • `diagnosticImpossible` → état ELO illisible.
    //
    // ⚠️ DÉCISION DE SÉCURITÉ — `refuse` ET `diagnosticImpossible` N'ÉCRIVENT
    //    AUCUN groupe, pas même un groupe vide.
    //      Écrire `'elo_service': {}` reviendrait, à la restauration, à
    //      ÉCRASER les ratings d'un appareil par une écurie vide. L'absence
    //      de clé est traitée par l'importeur comme « pas de volet ELO »
    //      (règle « local préservé »), donc l'absence est PLUS SÛRE qu'un
    //      groupe vide. Le refus n'est pas masqué : il est SIGNALÉ.
    //
    // ⚠️ EXCEPTION INATTENDUE — COMPORTEMENT HISTORIQUE CONSERVÉ.
    //    Avant C11, `exporterPourBackup()` n'était dans AUCUN `try` : une
    //    exception faisait échouer TOUT l'export. Ce lot ne la transforme
    //    pas en simple avertissement : sans `try` autour, elle remonte à
    //    `exporterDonnees()`, qui rend `succes: false`. C'est l'arbitrage
    //    « échec global » retenu.
    final ResultatExportElo eloEnrichi =
        await EloService.instance.exporterPourBackupEnrichi();

    switch (eloEnrichi.statut) {
      case StatutExportElo.complet:
        data['elo_service'] = eloEnrichi.groupe;
        if (kDebugMode) {
          debugPrint('[Backup] ELO -> ${eloEnrichi.groupe.length} clefs '
              '(complet, registre inclus)');
        }
      case StatutExportElo.sansRegistre:
        data['elo_service'] = eloEnrichi.groupe;
        if (kDebugMode) {
          debugPrint('[Backup] ELO -> ${eloEnrichi.groupe.length} clefs '
              '(sansRegistre)');
        }
        avertissements.add(
            'ELO : ratings sauvegardés SANS le registre d\'historique '
            '(registre absent sur cet appareil). Aucune protection '
            'anti-double-application n\'est revendiquée par cette sauvegarde.');
      case StatutExportElo.refuse:
        avertissements.add(
            'ELO NON SAUVEGARDÉ : ${eloEnrichi.motif ?? "motif non renseigné"}. '
            'Les ratings ELO ne figurent PAS dans cette sauvegarde.');
        if (kDebugMode) {
          debugPrint(
              '[Backup] ⚠️ ELO REFUSÉ — aucune clé `elo_service` écrite : '
              '${eloEnrichi.motif}');
        }
      case StatutExportElo.diagnosticImpossible:
        avertissements.add('ELO NON SAUVEGARDÉ : état ELO illisible '
            '(${eloEnrichi.motif ?? "motif non renseigné"}). '
            'Les ratings ELO ne figurent PAS dans cette sauvegarde.');
        if (kDebugMode) {
          debugPrint('[Backup] ⚠️ ELO INDISPONIBLE — aucune clé `elo_service` '
              'écrite : ${eloEnrichi.motif}');
        }
    }

    // ── 📡 CoteTracker ★ v9.97 ─────────────────────────────────────────────
    // Mouvements de cote en temps réel + sync Flutter→Kotlin Worker
    data['cote'] = <String, dynamic>{};
    for (final key in _keysELO.where((k) => k.startsWith('cote_'))) {
      final entry = _lireEntree(prefs, key);
      if (entry != null) {
        data['cote'][key] = entry;
        if (kDebugMode) debugPrint('[Backup] COT $key -> ok');
      }
    }

    return (data: data, avertissements: avertissements);
  }

  // ════════════════════════════════════════════════════════════════════════
  //  RESTAURATION UNIVERSELLE d'un groupe de cles
  // ════════════════════════════════════════════════════════════════════════

  Future<int> _restaurerGroupe(
    SharedPreferences prefs,
    Map<String, dynamic>? groupe, {
    List<String>? refus,
  }) async {
    if (groupe == null) return 0;
    int nbRestaurees = 0;

    for (final entry in groupe.entries) {
      final key = entry.key;
      final raw = entry.value;

      try {
        // Format v4.0/v5.0 : {'type': '...', 'value': ...}
        if (raw is Map<String, dynamic> &&
            raw.containsKey('type') &&
            raw.containsKey('value')) {
          final type = raw['type'] as String;
          final val = raw['value'];

          // ★★ MANDAT 23/12 — TG68 : LE BOOLÉEN DE `prefs.setXxx` EST CONSULTÉ.
          //
          //   DÉFAUT MESURÉ : les douze écritures de cette méthode jetaient le
          //   booléen rendu par `SharedPreferences.setXxx` (`false` = le magasin
          //   a REFUSÉ, sans lever), puis `nbRestaurees++` était exécuté
          //   inconditionnellement. La clé n'était donc pas écrite, comptée
          //   comme restaurée, et le verdict global `succes` — qui ne dépend
          //   que de `echecOperationsInternes` — ne pouvait pas voir le refus.
          //   Mesuré AVANT correction : `succes=true | nbClesRestaurees=1 |
          //   nbProfil=1 | valeur disque=null`.
          //
          //   Traitement : un refus n'incrémente PAS le compteur et il est
          //   remonté à l'appelant par `refus`, qui alimente l'accumulateur
          //   EXISTANT `echecOperationsInternes` (backup_service.dart:2619) —
          //   aucun mécanisme nouveau n'est introduit.
          bool ecrite;
          switch (type) {
            case 'StringList':
              final list =
                  List<String>.from((val as List).map((e) => e.toString()));
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setStringList(key, list));
            case 'String':
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setString(key, val as String));
            case 'int':
              // Robustesse : val peut etre int ou double selon JSON parse
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setInt(key, (val as num).toInt()));
            case 'double':
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setDouble(key, (val as num).toDouble()));
            case 'bool':
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setBool(key, val as bool));
            default:
              // Fallback : si type inconnu, tenter String
              ecrite = await PrefsCoherence.instance.ecrire(() => prefs.setString(key, val.toString()));
          }
          if (ecrite) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key '
                  '(non comptée comme restaurée)');
            }
          }
        }
        // Retrocompatibilite v1–v3 : valeur brute sans enveloppe 'type'
        else if (raw is List) {
          final list = List<String>.from(raw.map((e) => e.toString()));
          if (await PrefsCoherence.instance.ecrire(() => prefs.setStringList(key, list))) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key');
            }
          }
        } else if (raw is String) {
          if (await PrefsCoherence.instance.ecrire(() => prefs.setString(key, raw))) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key');
            }
          }
        } else if (raw is int) {
          if (await PrefsCoherence.instance.ecrire(() => prefs.setInt(key, raw))) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key');
            }
          }
        } else if (raw is double) {
          if (await PrefsCoherence.instance.ecrire(() => prefs.setDouble(key, raw))) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key');
            }
          }
        } else if (raw is bool) {
          if (await PrefsCoherence.instance.ecrire(() => prefs.setBool(key, raw))) {
            nbRestaurees++;
          } else {
            refus?.add(key);
            if (kDebugMode) {
              debugPrint('[Backup] ⛔ écriture REFUSÉE par le magasin : $key');
            }
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint('[Backup] Restauration $key : $e');
      }
    }
    return nbRestaurees;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ★ v10.84 — B1/B3 : choix de l'UNIQUE format de pronostics à conserver
  //
  //  Contexte du défaut (V5/T3, V5/T4b, V5/T11)
  //  ────────────────────────────────────────────────────────────────────
  //  Les pronostics sont stockés sous DEUX clés possibles :
  //    • ia_pronostics_v2      → StringList JSON (format ancien)
  //    • ia_pronostics_v2_gz   → String base64(gzip(json)) (format actuel)
  //  `_save()` n'en laisse jamais qu'une, mais `_restaurerGroupe()` écrit
  //  ce que contient le backup SANS supprimer la clé du format OPPOSÉ déjà
  //  présente sur l'appareil. Résultat : les deux clés coexistent, et
  //  `_load()` donnant la priorité au gzip (ia_memory_service.dart:1325),
  //  la mémoire IA rechargeait l'ANCIEN jeu local au lieu de celui du
  //  backup. Le résidu JSON pouvait aussi ressusciter via le `catch` de
  //  `_load()` (l.1338) si le gzip devenait illisible.
  //
  //  Règle appliquée ici — une seule version, jamais de mélange :
  //    • backup avec une seule clé        → cette clé gagne, l'autre est purgée
  //    • backup avec les deux clés        → la PLUS RICHE gagne (nb pronostics),
  //                                         à égalité le gzip (format actuel)
  //    • backup sans aucune clé exploitable → on ne touche à RIEN
  //      (restauration invalide ⇒ données locales préservées)
  //
  //  Aucune donnée de pronostic n'est lue, modifiée ou réécrite ici :
  //  scores IA, 19 critères, résultats réels restent ceux du backup.
  //  Ne touche ni aux poids, ni aux seuils, ni à l'apprentissage.
  // ════════════════════════════════════════════════════════════════════════

  /// Compte les pronostics contenus dans un groupe `ia` de backup.
  /// Retourne null si le groupe ne contient aucune version exploitable.
  int? _compterPronosticsBackup(Map<String, dynamic>? groupeIA) {
    if (groupeIA == null) return null;

    int? lire(String cle) {
      final raw = groupeIA[cle];
      if (raw is! Map) return null;
      final val = raw['value'];
      if (val is List) return val.length;
      if (val is String) {
        // gzip+base64 : on décompresse réellement pour compter exactement.
        if (cle.endsWith('_gz')) {
          if (val.isEmpty) return null;
          try {
            final bytes = GZipCodec().decode(base64Decode(val));
            final list = json.decode(utf8.decode(bytes));
            return list is List ? list.length : null;
          } catch (_) {
            return null;
          }
        }
        // StringList sérialisée en String (anciens formats)
        try {
          final list = json.decode(val);
          return list is List ? list.length : null;
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    final nbJson = lire('ia_pronostics_v2');
    final nbGz = lire('ia_pronostics_v2_gz');

    if (nbJson == null && nbGz == null) return null;
    if (nbJson == null) return nbGz;
    if (nbGz == null) return nbJson;
    return nbJson > nbGz ? nbJson : nbGz;
  }

  /// Purge la clé de pronostics NON retenue, uniquement si le backup
  /// contient un jeu exploitable. Retourne la clé conservée, ou null.
  Future<String?> _choisirFormatPronostics(
    SharedPreferences prefs,
    Map<String, dynamic>? groupeIA,
  ) async {
    if (groupeIA == null) return null;

    final aJson = groupeIA.containsKey('ia_pronostics_v2');
    final aGz = groupeIA.containsKey('ia_pronostics_v2_gz');

    // Backup sans pronostics → ne jamais purger les données locales
    if (!aJson && !aGz) {
      if (kDebugMode) {
        debugPrint(
            '[Backup] Pronostics : aucun dans le backup → local préservé');
      }
      return null;
    }

    // Une seule version dans le backup → elle gagne sans ambiguïté
    if (aGz && !aJson) {
      await PrefsCoherence.instance.ecrire(() => prefs.remove('ia_pronostics_v2'));
      if (kDebugMode) {
        debugPrint('[Backup] Pronostics : gzip retenu, résidu JSON purgé');
      }
      return 'ia_pronostics_v2_gz';
    }
    if (aJson && !aGz) {
      await PrefsCoherence.instance.ecrire(() => prefs.remove('ia_pronostics_v2_gz'));
      if (kDebugMode) {
        debugPrint('[Backup] Pronostics : JSON retenu, résidu gzip purgé');
      }
      return 'ia_pronostics_v2';
    }

    // ★ Backup HYBRIDE (les deux clés) → la plus riche gagne
    final nbJson = _compterPronosticsBackup(
        {'ia_pronostics_v2': groupeIA['ia_pronostics_v2']});
    final nbGz = _compterPronosticsBackup(
        {'ia_pronostics_v2_gz': groupeIA['ia_pronostics_v2_gz']});

    if (nbJson == null && nbGz == null) {
      // Les deux versions sont illisibles → restaurer tel quel serait ambigu,
      // et purger reviendrait à détruire les données locales.
      if (kDebugMode) {
        debugPrint(
            '[Backup] Pronostics : 2 formats illisibles → local préservé');
      }
      return null;
    }

    final garderGz = nbGz != null && (nbJson == null || nbGz >= nbJson);
    if (kDebugMode) {
      debugPrint('[Backup] Pronostics : backup hybride '
          '(JSON=${nbJson ?? 0}, gzip=${nbGz ?? 0}) → '
          '${garderGz ? 'gzip' : 'JSON'} retenu');
    }
    return garderGz ? 'ia_pronostics_v2_gz' : 'ia_pronostics_v2';
  }

  /// Applique le choix : restaure uniquement la version retenue.
  Future<int> _restaurerPronostics(
    SharedPreferences prefs,
    Map<String, dynamic>? groupeIA, {
    List<String>? refus,
  }) async {
    final conservee = await _choisirFormatPronostics(prefs, groupeIA);
    if (conservee == null) return 0;

    final autre = conservee == 'ia_pronostics_v2_gz'
        ? 'ia_pronostics_v2'
        : 'ia_pronostics_v2_gz';

    final nb = await _restaurerGroupe(prefs, {conservee: groupeIA![conservee]},
        refus: refus);
    // Sécurité : ne purger qu'APRÈS avoir écrit la version retenue
    //
    // ★ AUDIT 24/12 — n°19 : LE BOOLÉEN DE CE RETRAIT EST CONSULTÉ.
    //
    //   DÉFAUT MESURÉ : `await prefs.remove(autre);` jetait le booléen. Un
    //   refus du magasin (`false`, sans exception) laissait donc la clé du
    //   format NON retenu sur le disque, et la restauration s'annonçait
    //   réussie. Au chargement suivant, les deux formats coexistent : le
    //   format écarté (potentiellement périmé) redevient candidat, ce qui
    //   peut faire exploiter des pronostics qui ne sont pas ceux restaurés.
    //
    //   Traitement : le refus est remonté par `refus` (accumulateur EXISTANT
    //   de `restaurerDepuisContenu`, qui alimente `echecOperationsInternes`,
    //   donc `succes: false` et `integriteIndeterminee`) — aucun mécanisme
    //   nouveau n'est introduit. La restauration de la version retenue n'est
    //   PAS annulée : elle a bien eu lieu, seule la purge a échoué.
    final bool autreRetiree = await PrefsCoherence.instance.ecrire(() => prefs.remove(autre));
    if (!autreRetiree) {
      refus?.add(autre);
      if (kDebugMode) {
        debugPrint('[Backup] ⛔ purge du format écarté REFUSÉE : $autre '
            '(les deux formats coexistent désormais)');
      }
    }
    return nb;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ★ ENSEMBLE 4 — EXPORT AU FORMAT `.ptg` (multi-blocs, vérifiable)
  //
  //  Le format historique reste produit par [exporterDonnees] : il est conservé
  //  parce que les anciennes sauvegardes doivent rester lisibles, et parce que
  //  les tests de non-régression le verrouillent. Ce nouveau chemin s'ajoute.
  //
  //  Ce qu'il apporte, et que le JSON unique ne peut pas apporter :
  //   • manifeste lisible sans décompresser aucun bloc ;
  //   • empreinte par bloc ET empreinte globale couvrant l'inventaire ;
  //   • provenance et nombre d'enregistrements par bloc ;
  //   • exclusions justifiées ;
  //   • écriture atomique (fichier temporaire + vérification de relecture +
  //     renommage) : une interruption ne détruit pas la sauvegarde précédente.
  //
  //  ⚠️ EXHAUSTIVITÉ. Le bloc `prefs_complet` couvre **toutes** les clés
  //  SharedPreferences réellement présentes, et non une liste recopiée à la
  //  main. C'est la seule façon de garantir qu'une clé ajoutée plus tard soit
  //  sauvegardée sans qu'on ait à y penser — et donc de ne pas reproduire le
  //  défaut de la liste historique, qui n'a cessé de dériver.
  // ════════════════════════════════════════════════════════════════════════

  /// Produit une sauvegarde au format `.ptg`, couvrant tous les supports.
  ///
  /// Prend un instantané cohérent : SharedPreferences **intégralement**, SQLite
  /// via `VACUUM INTO` (sans chargement en RAM), et les fichiers permanents de
  /// `archives/` et `config/`.
  ///
  /// Retourne un [ExportResult] dont `fileName` porte l'extension `.ptg`. En cas
  /// d'indisponibilité du dépôt structuré (par exemple sur une installation qui
  /// n'a jamais ouvert la base), le bloc SQLite est déclaré en EXCLUSION
  /// JUSTIFIÉE au lieu d'être omis en silence : le manifeste dit alors
  /// exactement ce qui manque.
  Future<ExportResult> exporterDonneesStructurees() async {
    try {
      final now = DateTime.now();
      final fileName = nomFichierBackup(now).replaceFirst('.json', '.ptg');
      final tmpDir = await getTemporaryDirectory();
      final chemin = '${tmpDir.path}/$fileName';

      const format = FormatSauvegarde();
      final prefs = await SharedPreferences.getInstance();
      const magasin = MagasinPrefs();

      // ── Bloc 1 : SharedPreferences INTÉGRAL ──────────────────────────────
      // Aucun filtre : une clé écrite par un module oublié doit être
      // sauvegardée. Les seules exclusions admises sont les caches
      // reconstructibles, et elles sont déclarées au manifeste.
      //
      // ★ COHÉRENCE PREFS : `capturer()` énumère par `getKeys()`, qui lit le
      //   CACHE du greffon. Ce cache peut être amputé (reload concurrent) ou
      //   porter une valeur REFUSÉE (le greffon écrit le cache avant le
      //   magasin). Une sauvegarde construite sur ce cache peut donc manquer
      //   des clés réellement présentes sur le disque. On relit donc le
      //   STOCKAGE avant de capturer — une sauvegarde est l'endroit où cette
      //   lecture est la plus justifiée.
      await PrefsCoherence.instance.reload();
      final prefsComplet = magasin.capturer(prefs);

      // ── Bloc 2 : SQLite, si le dépôt est ouvert ──────────────────────────
      final blocs = <Map<String, Object?>>[
        FormatSauvegarde.bloc(
          nom: 'prefs_complet',
          categorie: 'parametres_et_memoire',
          nature: NatureBloc.permanente,
          contenu: prefsComplet,
          provenance: 'SharedPreferences intégral',
          nbEnregistrements: prefsComplet.length,
        ),
      ];
      final exclusions = <Map<String, String>>[];
      final avertissements = <String>[];

      final depot = PontElo.instance.depotPourSauvegarde;
      if (depot != null) {
        final sqliteDir = await getTemporaryDirectory();
        final cheminDb = '${sqliteDir.path}/_snap_'
            '${now.millisecondsSinceEpoch}.db';
        try {
          final inventaire = await depot.instantaneVers(cheminDb);
          final octets = await File(cheminDb).readAsBytes();
          blocs.add(FormatSauvegarde.bloc(
            nom: 'sqlite_complet',
            categorie: 'base_structuree',
            nature: NatureBloc.permanente,
            contenu: <String, Object?>{
              'base64': base64Encode(octets),
              'inventaire': inventaire,
              'octets': octets.length,
            },
            provenance: 'VACUUM INTO (copie cohérente produit par le moteur)',
            nbEnregistrements: inventaire.values.fold<int>(0, (s, n) => s + n),
          ));
        } finally {
          final f = File(cheminDb);
          if (await f.exists()) await f.delete();
        }
      } else {
        // Exclusion DÉCLARÉE, pas omission silencieuse. Le manifeste porte la
        // raison, et la restauration saura que ce bloc n'existait pas.
        exclusions.add(<String, String>{
          'bloc': 'sqlite_complet',
          'justification': 'dépôt structuré non ouvert à cet instant : aucune '
              'base à copier. Les données restent intégralement dans '
              'prefs_complet.',
        });
      }

      // ── Bloc 3 : fichiers permanents (archives/ et config/) ──────────────
      final racine = PontElo.instance.racine;
      if (racine.isNotEmpty) {
        final fichiers = await capturerFichiersPermanents(racine);
        blocs.add(FormatSauvegarde.bloc(
          nom: 'fichiers_permanents',
          categorie: 'fichiers',
          nature: NatureBloc.permanente,
          contenu: fichiers,
          provenance: 'archives/ et config/',
          nbEnregistrements: fichiers.length,
        ));
      }

      final conteneur = format.construire(
        blocs: blocs,
        appVersion: _backupVersion,
        exclusions: exclusions,
      );
      await format.ecrireAtomiquement(conteneur, chemin);

      // Relecture obligatoire : une sauvegarde dont on n'a pas vérifié
      // l'intégrité ne doit pas être annoncée comme réussie.
      final verif = format.verifier(await File(chemin).readAsString());
      if (!verif.utilisable) {
        return ExportResult(
          succes: false,
          erreur: 'sauvegarde produite mais non vérifiable : '
              '${verif.messages.join(" ; ")}',
        );
      }

      final taille = await File(chemin).length();
      if (kDebugMode) {
        debugPrint('[Backup] Export .ptg OK -> $chemin '
            '(${(taille / 1024).toStringAsFixed(1)} Ko, '
            '${blocs.length} bloc(s), empreinte '
            '${verif.manifeste!.empreinteGlobale.substring(0, 12)}…, '
            'ratio ${format.tauxCompression(verif.manifeste!).toStringAsFixed(2)}x)');
      }
      return ExportResult(
        succes: true,
        filePath: chemin,
        fileName: fileName,
        tailleOctets: taille,
        avertissements: avertissements,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Export .ptg ERREUR : $e');
      return ExportResult(succes: false, erreur: e.toString());
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  EXPORT — Genere le fichier JSON de sauvegarde
  // ════════════════════════════════════════════════════════════════════════

  Future<ExportResult> exporterDonnees() async {
    try {
      // ★ A7 (3.3-C11) : `_collecterDonnees()` rend desormais les donnees ET
      // les avertissements de collecte. Le corps de l'export est INCHANGE.
      final collecte = await _collecterDonnees();
      final data = collecte.data;
      final jsonStr = const JsonEncoder.withIndent('  ').convert(data);
      final bytes = utf8.encode(jsonStr);

      final now = DateTime.now();
      // ★ X6 : date + heure + millisecondes — deux exports le même jour ne
      // peuvent plus porter le même nom, donc le second n'écrase plus le
      // premier. Voir [nomFichierBackup] pour la garantie et sa justification.
      final fileName = nomFichierBackup(now);

      final tmpDir = await getTemporaryDirectory();
      final file = File('${tmpDir.path}/$fileName');
      await file.writeAsBytes(bytes);

      if (kDebugMode) {
        debugPrint(
            '[Backup] Export OK -> ${file.path} (${(bytes.length / 1024).toStringAsFixed(1)} Ko)'
            '${collecte.avertissements.isEmpty ? "" : " | ${collecte.avertissements.length} avertissement(s)"}');
      }
      return ExportResult(
        succes: true,
        filePath: file.path,
        fileName: fileName,
        tailleOctets: bytes.length,
        avertissements: collecte.avertissements,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Export ERREUR : $e');
      return ExportResult(succes: false, erreur: e.toString());
    }
  }

  /// Ouvre le menu de partage natif pour un fichier DÉJÀ produit.
  ///
  /// ★ A7 (3.3-C12) — EXTRACTION MINIMALE, comportement IDENTIQUE à l'ancien
  /// corps en ligne de [partagerBackup] : mêmes `ShareParams`, même ordre,
  /// même `dateStr` calculée au moment de l'appel.
  ///
  /// ⚠️ CETTE MÉTHODE NE COLLECTE RIEN. Elle reçoit le résultat d'un export
  ///    déjà effectué, précisément pour que l'appelant sache QUEL fichier est
  ///    proposé au partage. C'est ce qui interdit qu'un avertissement décrive
  ///    une autre collecte que le fichier réellement présenté.
  ///
  /// Lève si l'ouverture échoue : c'est à l'appelant de décider si cet échec
  /// est une erreur globale ou un simple avertissement.
  Future<void> _ouvrirPartage(ExportResult result) async {
    final now = DateTime.now();
    final dateStr =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(result.filePath!, mimeType: 'application/json')],
        text: 'Sauvegarde Pronostic Hippique du $dateStr\n'
            'Contient : IA (19 critères + ELO + terrain + progression + mémoire + PoidsIndices) + Paris + Alertes + Profil + Widget v2.0',
        subject: 'Sauvegarde Pronostic Hippique $dateStr',
      ),
    );
  }

  /// Partage le fichier backup via le menu natif Android
  ///
  /// Conservée STRICTEMENT pour ses appelants historiques :
  /// `sauvegarderSurDrive()` (l.1013) et tout code lisant un `bool`. Elle
  /// effectue sa PROPRE collecte et **jette** les avertissements — c'est
  /// pourquoi les écrans qui veulent les afficher doivent utiliser
  /// [partagerBackupAvecResultat].
  Future<bool> partagerBackup() async {
    try {
      final result = await exporterDonnees();
      if (!result.succes) return false;

      await _ouvrirPartage(result);
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Partage ERREUR : $e');
      return false;
    }
  }

  /// ★ A7 (3.3-C12) — PARTAGE QUI REND LE RÉSULTAT DE **SA** COLLECTE.
  ///
  /// ── LE DÉFAUT QUE CETTE MÉTHODE SUPPRIME ────────────────────────────────
  /// `_exporter()` appelait `exporterDonnees()` **puis** `partagerBackup()`,
  /// qui refaisait une seconde collecte. Le nom de fichier étant horodaté au
  /// JOUR, la seconde collecte réécrivait le MÊME chemin : le fichier présenté
  /// au partage n'était pas celui que le premier résultat décrivait. Mesuré
  /// en C12 : `[X6-3] MEME CHEMIN reutilise=true | contenu identique a la 1re
  /// collecte=false`, et `[X6-4] r1 annonçait complet=true MAIS fichier reel
  /// elo_service=false`.
  ///
  /// ── CE QUE CETTE MÉTHODE GARANTIT ───────────────────────────────────────
  ///   • **un seul** appel à [exporterDonnees] — jamais deux ;
  ///   • le [ExportResult] retourné est CELUI de cet appel unique : ses
  ///     `avertissements` décrivent exactement le fichier passé au partage ;
  ///   • le même fichier (`result.filePath`) sert à ouvrir le menu natif.
  ///
  /// ── DISTINCTION DES DEUX ÉCHECS ────────────────────────────────────────
  ///   • échec de CRÉATION du fichier → `succes == false` (rendu par
  ///     [exporterDonnees] lui-même), `erreur` renseignée ;
  ///   • échec d'OUVERTURE du partage   → `succes == true` (le fichier EXISTE
  ///     bel et bien) **plus un avertissement dédié**. On ne dégrade pas en
  ///     `succes == false` : le fichier est réellement sur le disque, et
  ///     l'effacer du compte rendrait la sauvegarde indisponible au prochain
  ///     essai. On ne le transforme pas non plus en succès muet.
  ///
  /// ⚠️ AUCUNE PRÉTENTION D'ENVOI. `SharePlus.share` rend la main quand le
  ///    menu natif a été SOLLICITÉ — pas quand le destinataire a reçu quoi que
  ///    ce soit. Ni cette méthode ni l'interface n'affirment une réception.
  Future<ExportResult> partagerBackupAvecResultat() async {
    // ⚠️ UN SEUL APPEL. C'est l'invariant central du lot.
    final ExportResult result = await exporterDonnees();
    if (!result.succes) return result; // échec de CRÉATION : rendu tel quel

    try {
      await _ouvrirPartage(result);
      // Le fichier présenté est celui que `result` décrit : ses avertissements
      // sont donc, par construction, ceux du fichier réellement proposé.
      return ExportResult(
        succes: true,
        filePath: result.filePath,
        fileName: result.fileName,
        tailleOctets: result.tailleOctets,
        avertissements: result.avertissements,
        partageOuvert: true,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Partage ERREUR (fichier créé) : $e');
      return ExportResult(
        succes: true,
        filePath: result.filePath,
        fileName: result.fileName,
        tailleOctets: result.tailleOctets,
        // ⚠️ ÉCHEC D'OUVERTURE, PAS UN ÉCHEC DE SAUVEGARDE. Le fichier existe.
        partageOuvert: false,
        avertissements: <String>[
          ...result.avertissements,
          'Le fichier de sauvegarde a bien été créé '
              '(${result.fileName}), mais le menu de partage n\'a pas pu '
              's\'ouvrir ($e). Aucun envoi n\'est confirmé : le fichier reste '
              'disponible sur cet appareil.',
        ],
      );
    }
  }

  /// Ouvre Google Drive avec le fichier backup (via le menu de partage)
  Future<bool> sauvegarderSurDrive() async => partagerBackup();

  /// Copie le fichier backup dans le dossier Telechargements du telephone
  Future<ExportResult> telechargerSurTelephone() async {
    try {
      final result = await exporterDonnees();
      if (!result.succes) return result;

      final downloadsDir = await getExternalStorageDirectory();
      String downloadPath;

      if (downloadsDir != null) {
        final parts = downloadsDir.path.split('/');
        final androidIdx = parts.indexOf('Android');
        downloadPath = androidIdx > 0
            ? '${parts.take(androidIdx).join('/')}/Download'
            : '${downloadsDir.path}/backup';
      } else {
        return ExportResult(
            succes: false, erreur: 'Stockage externe inaccessible');
      }

      final destDir = Directory(downloadPath);
      if (!await destDir.exists()) await destDir.create(recursive: true);

      final destFile = File('$downloadPath/${result.fileName}');
      await File(result.filePath!).copy(destFile.path);

      if (kDebugMode) debugPrint('[Backup] Telecharge -> ${destFile.path}');
      return ExportResult(
        succes: true,
        filePath: destFile.path,
        fileName: result.fileName,
        tailleOctets: result.tailleOctets,
        // ★ A7 (3.3-C11) — PROPAGATION EXPLICITE.
        //   Ce chemin produit un ExportResult NEUF : sans cette ligne, les
        //   avertissements de `exporterDonnees()` seraient PERDUS, et le
        //   fichier copie serait annonce complet alors qu'il ne l'est pas.
        avertissements: result.avertissements,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Telechargement ERREUR : $e');
      return ExportResult(succes: false, erreur: e.toString());
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  IMPORT — Restaure depuis un fichier JSON selectionne par l'utilisateur
  // ════════════════════════════════════════════════════════════════════════

  Future<ImportResult> importerDepuisFichier() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        // ★ ENSEMBLE 4 : `.ptg` (nouveau conteneur vérifiable) accepté à côté
        // de `.json` (format historique). Aucun ancien fichier ne devient
        // illisible : `.json` est toujours listé et toujours pris en charge.
        allowedExtensions: ['json', 'ptg'],
        withData: true,
      );

      if (picked == null || picked.files.isEmpty) {
        return ImportResult(succes: false, erreur: 'Aucun fichier selectionne');
      }

      final file = picked.files.first;
      String contenu;

      if (file.bytes != null) {
        contenu = utf8.decode(file.bytes!);
      } else if (file.path != null) {
        contenu = await File(file.path!).readAsString();
      } else {
        return ImportResult(
            succes: false, erreur: 'Impossible de lire le fichier');
      }

      // Le FORMAT est déterminé par le CONTENU, pas par l'extension : un
      // fichier renommé à la main doit quand même être traité correctement.
      //
      // ★ ARB-40 §3 — TOUTE RESTAURATION PASSE PAR LE MÊME POINT D'ENTRÉE.
      //   DÉFAUT MESURÉ AVANT CORRECTION : `importerDepuisFichier()` appelait
      //   les deux chemins privés DIRECTEMENT (ici même), en court-circuitant
      //   `restaurerDepuisContenu()`. Toute période critique ouverte dans ce
      //   dernier aurait donc été ignorée par la production — le raccordement
      //   aurait existé pour les tests seulement. Il n'existe plus qu'un seul
      //   aiguillage, celui de `restaurerDepuisContenu()`.
      return await restaurerDepuisContenu(contenu);
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Import ERREUR : $e');
      return ImportResult(succes: false, erreur: e.toString());
    }
  }

  /// Point d'entrée de restauration à partir d'un CONTENU déjà lu.
  ///
  /// Existe pour que les tests et un futur import par lien puissent exercer
  /// EXACTEMENT le même aiguillage que [importerDepuisFichier] (format déterminé
  /// par le contenu, `.ptg` ou JSON historique), sans passer par le sélecteur de
  /// fichiers natif — indisponible en test. Aucune logique n'est dupliquée ici :
  /// la méthode appelle les mêmes chemins privés que la production.
  ///
  /// ★ ARB-40 — C'EST ICI QUE LA PROTECTION EST ACQUISE ET RELÂCHÉE.
  ///
  ///   POURQUOI CE POINT PRÉCIS, ET PAS UN AUTRE :
  ///     · c'est le SEUL chemin d'entrée de restauration par contenu — que
  ///       `importerDepuisFichier()` y passe désormais le rend exclusif ;
  ///     · il englobe TOUTE la séquence exigée par ARB-40 §3 : capture de
  ///       l'état de récupération, application, contrôles, retour arrière
  ///       éventuel, resynchronisation RAM, validation finale. Aucune de ces
  ///       étapes n'est hors période.
  ///
  ///   ⚠️ LA PÉRIODE CRITIQUE EST TOUJOURS REFERMÉE (ressource technique), MAIS
  ///      ELLE N'AUTORISE AUCUNE REPRISE : la décision de lever la protection
  ///      est prise SÉPARÉMENT, sur le verdict d'intégrité, après que la
  ///      resynchronisation s'est prononcée. Voir `_deciderProtection`.
  Future<ImportResult> restaurerDepuisContenu(String contenu) async {
    final coordination = CoordinationRestauration.instance;

    // ══════════════════════════════════════════════════════════════════════
    //  ★ ARB-55 §3 — FERMER LA PORTE T−10 AVANT TOUTE ÉCRITURE.
    //
    //  ── L'ORDRE, ET POURQUOI IL EST CELUI-LÀ ──────────────────────────────
    //
    //  Contrairement au reset (qui n'ouvre AUCUNE période critique globale —
    //  en ouvrir une produit l'interblocage mesuré V27-2/V27-3), la
    //  restauration OUVRE la sienne par construction : c'est
    //  `CoordinationRestauration.suspendre()` qui attend les écritures en vol.
    //
    //  L'ordre est donc : PÉRIODE CRITIQUE D'ABORD (`suspendre` attend que les
    //  écritures de producteurs retombent à zéro), PUIS fermeture de la porte
    //  T−10. L'inverse serait incorrect : une clôture pourrait naître entre la
    //  fermeture de la porte et l'ouverture de la période, et `suspendre()`
    //  attendrait alors une écriture dont plus personne ne veut.
    //
    //  ⚠️ FERMER LA PORTE NE SUFFIT PAS À PROTÉGER L'ÉCRITURE, et ce n'est pas
    //     elle qui le prétend : c'est `executerEcriture` de la coordination
    //     qui refuse — la clôture T−10 y passe déjà. La porte ferme la
    //     SURVEILLANCE (aucun minuteur ne doit survivre à un remplacement de
    //     l'état, puis écrire sur le nouveau avec une cible de l'ancien).
    // ══════════════════════════════════════════════════════════════════════
    final JetonSuspension jeton;
    try {
      jeton = await coordination.suspendre(motif: 'restauration par contenu');
    } on StateError catch (e) {
      // Une période est DÉJÀ ouverte : une autre restauration est en cours.
      // Deux restaurations simultanées ne peuvent pas partager la même
      // mémoire — refuser est le seul comportement non destructif.
      //
      // ⚠️ LA PORTE N'A PAS ÉTÉ FERMÉE, donc rien à réarmer : on n'a
      //    strictement rien touché.
      return ImportResult(
        succes: false,
        erreur: 'restauration impossible : une autre opération est déjà en '
            'cours sur les données de l\'application ($e)',
        protectionMaintenue: coordination.suspenduDurablement,
      );
    } on TimeoutException catch (e) {
      // Des écritures ne se sont pas terminées dans le délai borné. Écrire
      // maintenant reviendrait à écraser un état que ces écritures modifient.
      //
      // ⚠️ MÊME REMARQUE : la porte n'a pas été fermée.
      return ImportResult(
        succes: false,
        erreur: 'restauration impossible : des écritures étaient toujours en '
            'cours après le délai d\'attente ($e). Aucune donnée n\'a été '
            'modifiée.',
        protectionMaintenue: coordination.suspenduDurablement,
      );
    }

    // ── 1 bis. FERMER LA PORTE T−10, MINUTEURS ANNULÉS ────────────────────
    // La période critique est acquise : plus aucune écriture de producteur ne
    // peut aboutir. On ferme la surveillance et on attend que les clôtures
    // ÉNGAGÉES retombent — un `Timer` déjà échu n'est atteignable par aucun
    // `arreter()`, et c'est précisément lui qui écrirait sur l'ancien état.
    //
    // ⚠️ NE LÈVE JAMAIS. Un échec de fermeture n'annule pas la restauration :
    //    l'écriture reste refusée par la coordination, et le défaut est TRACÉ
    //    plutôt que masqué.
    bool porteEtaitOuverte = false;
    if (_suspendreDeclencheurT10 != null) {
      try {
        // `suspendrePourReset` est ici utilisée comme la primitive MÉCANIQUE
        // qu'elle est devenue : fermer la porte et annuler les minuteurs. Elle
        // ne décide rien du verdict.
        final bool degage = await _suspendreDeclencheurT10!();
        porteEtaitOuverte = true;
        if (!degage && kDebugMode) {
          debugPrint('[Backup] ⚠️ restauration : une clôture T−10 était encore '
              'ENGAGÉE au-delà du délai. Elle sera REFUSÉE par la période '
              'critique (aucune écriture ne peut aboutir), mais l\'isolation '
              'n\'est pas parfaite.');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[Backup] ⚠️ restauration : fermeture de la porte T−10 '
              'IMPOSSIBLE ($e). Les minuteurs ne sont pas annulés ; les '
              'écritures restent refusées par la coordination.');
        }
      }
    }

    ImportResult resultat;
    try {
      // ── 2. EXÉCUTION ─────────────────────────────────────────────────────
      // ★ ARB-40 §5 / T13 — LE JETON EST PORTÉ PAR LA ZONE PENDANT TOUTE
      //   L'EXÉCUTION. Sans cela, les restaurations internes du chemin JSON
      //   (`QGP.importerDepuisBackup`, `Repo.restaurerDepuisBackup`) étaient
      //   refusées par la porte `executerOperationInterne` — période ouverte,
      //   aucun jeton transmis — et leurs mutations n'avaient pas lieu. Le
      //   refus étant silencieux, la resynchronisation RAM relisait ensuite un
      //   stockage jamais réécrit : disque et mémoire concordaient, la
      //   restauration était déclarée réussie, les données étaient perdues.
      //   Mesuré par T13 (`1e9343c` : passe ; `d958533` : échoue).
      resultat = await coordination.ouvrirPerimetreDeRestauration(
        jeton: jeton,
        action: () async {
          const format = FormatSauvegarde();
          final verif = format.verifier(contenu);
          if (verif.formatReconnu && !verif.legacy) {
            return _restaurerDepuisConteneur(verif, contenu);
          } else if (!verif.lisible) {
            return ImportResult(
              succes: false,
              erreur: 'contenu illisible : ${verif.messages.join(" ; ")}',
            );
          } else {
            return _restaurerDepuisJson(contenu);
          }
        },
      );
    } finally {
      // ⚠️ CE `finally` NE REND PAS LA MAIN À L'APPLICATION. Il libère la
      //    période critique — une ressource technique qui doit l'être quoi
      //    qu'il arrive, sinon plus aucune nouvelle tentative ne serait
      //    possible. La suspension durable, elle, est un VERDICT et n'est pas
      //    touchée ici (ARB-40 §3).
      coordination.reparer(jeton);
    }

    // ── 3. DÉCISION DE PROTECTION, SUR LE VERDICT ──────────────────────────
    // `_appliquerVerdictIntegrite` reste PUR et INCHANGÉ : c'est la logique
    // ARB-40 validée, et elle ne doit pas se voir ajouter une responsabilité
    // de cycle de vie. Le réarmement est donc décidé ICI, sur le verdict
    // qu'elle vient de rendre.
    final ImportResult verdict = _appliquerVerdictIntegrite(resultat);

    // ── 4. ★ ARB-55 §3 — RÉARMEMENT SUR LES DONNÉES RESTAURÉES ─────────────
    // Exclusivement sur un état CONFIRMÉ : refus avant écriture (rien n'a
    // bougé) ou intégrité saine. Jamais sur une intégrité indéterminée ni sur
    // un retour arrière ÉCHOUÉ — une suspension durable vient alors d'être
    // posée, et un réarmement la contournerait.
    await _rearmerSurDonneesRestaurees(
      porteEtaitOuverte: porteEtaitOuverte,
      resultat: verdict,
    );

    // ★★ G.69 — ANOMALIE 6 (A6-6) : LE GESTIONNAIRE RELIT L'ÉTAT RESTAURÉ.
    //
    //  ⚠️ Sur un état CONFIRMÉ seulement (`integriteSaine`) : restaurer puis
    //     recharger sur une intégrité indéterminée ferait décrire au gestionnaire
    //     un état que le verdict vient justement de déclarer non fiable.
    //
    //  ⚠️ Ce rechargement ne restaure rien et n'écrit rien : il fait RELIRE au
    //     gestionnaire ce que le stockage contient désormais. Sans lui, la
    //     mémoire portait encore l'empreinte d'AVANT la restauration, et la
    //     décision « faut-il réestimer ? » se prenait sur une empreinte qui
    //     n'était plus celle du corpus restauré.
    if (verdict.integriteSaine) {
      await _rechargerDeclencheurApresOperation('restauration');
    }
    return verdict;
  }

  /// ★ ARB-55 §3 — RÉARME LA SURVEILLANCE T−10 **SUR LES DONNÉES RESTAURÉES**.
  ///
  /// ── CE QUE CETTE MÉTHODE N'EST PAS, ET POURQUOI C'EST DÉCISIF ─────────────
  ///
  ///   Ce n'est PAS un réarmement inconditionnel. Trois garde-fous, et chacun
  ///   correspond à une situation que le contrat nomme séparément :
  ///
  ///   1. **La porte n'était pas fermée par nous** → on ne rouvre rien. Une
  ///      restauration qui n'a pas pu acquérir la période critique (autre
  ///      opération en cours) n'a jamais touché à la surveillance : la
  ///      réarmer reviendrait à revendiquer un acte qui n'a pas eu lieu.
  ///
  ///   2. **Aucune donnée n'a été écrite** (`issueRefusAvantEcriture`) → on
  ///      rouvre SEULEMENT parce que nous l'avions fermée nous-mêmes. L'état
  ///      est exactement celui d'avant : le laisser fermé transformerait un
  ///      fichier invalide en arrêt définitif de la surveillance. C'est
  ///      exactement « une restauration échouée ne doit pas invalider
  ///      artificiellement des données restées intactes ».
  ///
  ///   3. **Intégrité non saine** → on n'appelle MÊME PAS le réarmement. Une
  ///      suspension durable vient d'être posée par `_appliquerVerdictIntegrite`,
  ///      et le contrat interdit qu'un réarmement la contourne. Le refus est
  ///      donc structurel, pas seulement une garde interne.
  ///
  /// ⚠️ ET SI LA PORTE ÉTAIT DÉJÀ FERMÉE AVANT LA RESTAURATION — par une
  ///    suspension durable antérieure, par exemple ? La réactivation reste
  ///    soumise aux trois refus de `leverLaPorteSiAutorise` : la suspension
  ///    durable n'est jamais levée par un réarmement, quel qu'il soit.
  Future<void> _rearmerSurDonneesRestaurees({
    required bool porteEtaitOuverte,
    required ImportResult resultat,
  }) async {
    final Future<bool> Function()? rearmer = _rearmerDeclencheurT10;
    if (rearmer == null || !porteEtaitOuverte) return;

    if (!resultat.integriteSaine) {
      if (kDebugMode) {
        debugPrint('[Backup] ARB-55 §3 — réarmement T−10 NON demandé : '
            'l\'intégrité n\'est pas saine (${resultat.issueIntegrite.name}). '
            'La surveillance reste fermée ; une suspension durable ne se '
            'contourne pas.');
      }
      return;
    }

    try {
      final bool rearme = await rearmer();
      if (kDebugMode) {
        debugPrint(rearme
            ? '[Backup] ARB-55 §3 — déclencheur T−10 RÉARMÉ sur les données '
                'restaurées et validées'
            : '[Backup] ARB-55 §3 — réarmement T−10 REFUSÉ par le '
                'déclencheur (suspension durable, écritures encore '
                'suspendues, ou programme vide). La porte reste fermée.');
      }
    } catch (e) {
      // Un échec de réarmement ne transforme pas une restauration réussie en
      // échec : la surveillance reste fermée et le défaut est TRACÉ.
      debugPrint('[Backup] ⚠️ ARB-55 §3 — réarmement T−10 IMPOSSIBLE : $e. '
          'Les minuteurs ne sont pas réarmés ; aucune écriture de l\'ancienne '
          'génération ne peut aboutir pour autant.');
    }
  }

  /// ★ ARB-40 §1/§4/§5 — LA PROTECTION EST DÉCIDÉE PAR LE VERDICT, PAS PAR UN
  /// `finally`.
  ///
  /// Les quatre issues d'ARB-40 §1, et ce qu'elles déclenchent :
  ///
  ///   A. **Refus avant écriture** (catégorie A) → rien à maintenir. Un fichier
  ///      simplement invalide ne doit JAMAIS condamner l'application.
  ///   B. **Restauration réussie** (catégorie B) → si la resynchronisation RAM
  ///      a réussi, la suspension durable précédente est LEVÉE : l'état est
  ///      sain et cohérent. Si elle a échoué, catégorie D s'applique.
  ///   C. **Échec + retour arrière réussi** (catégorie C) → les données sont
  ///      revenues à leur état antérieur, donc l'intégrité persistante est
  ///      rétablie : rien à maintenir. ⚠️ Mais la RAM ne l'est pas
  ///      automatiquement (mesuré : après un retour arrière, la RAM portait
  ///      encore les valeurs écrites par la restauration défaite) — la
  ///      resynchronisation ci-dessous s'en charge.
  ///   D. **Intégrité indéterminée ou resynchronisation partielle** →
  ///      suspension durable POSÉE. C'est le seul cas où l'application ne doit
  ///      pas reprendre un fonctionnement normal.
  ///
  /// ⚠️ LE CAS D COUVRE AUSSI « restauration persistante réussie MAIS
  ///    resynchronisation échouée », exigé explicitement par ARB-40 §4 : la
  ///    validation définitive ne doit pas intervenir avant confirmation de la
  ///    cohérence requise. Les données sont saines, la MÉMOIRE ne l'est pas —
  ///    et c'est la mémoire que les services exploitent.
  ImportResult _appliquerVerdictIntegrite(ImportResult resultat) {
    final coordination = CoordinationRestauration.instance;

    // ── Sauvegarde AVANT le verdict : une restauration qui échoue AVANT toute
    //    écriture (fichier invalide, conteneur altéré, instantané impossible)
    //    n'améliore ni ne dégrade un état antérieur déjà incohérent. Lever la
    //    protection dans ce cas reviendrait à blanchir un état qu'aucune
    //    opération n'a réparé.
    if (resultat.issueRefusAvantEcriture) {
      if (kDebugMode) {
        debugPrint('[Backup] ARB-40 A — refus avant écriture : l\'application '
            'reste opérationnelle'
            '${coordination.suspenduDurablement ? " (protection antérieure "
                "CONSERVÉE : aucun état n'a été réparé)" : ""}');
      }
      return resultat;
    }

    // ── Catégorie D : intégrité indéterminée, ou mémoire non resynchronisée.
    if (!resultat.integriteSaine) {
      // ★ ARB-40 §1 — LE MOTIF NOMME LA CAUSE RÉELLE, IL NE LA DEVINE PAS.
      //
      //   Trois causes distinctes mènent ici, et les confondre rendrait le
      //   diagnostic inutilisable — pire, un test ne pourrait plus démontrer
      //   laquelle s'est produite. L'issue vient du restaurateur, qui l'a
      //   mesurée ; la couche de service ne fait que la TRADUIRE.
      final String motif;
      if (resultat.echecRetourArriere) {
        motif = 'le retour arrière a ÉCHOUÉ : des écritures de la restauration '
            'sont appliquées et n\'ont pas été défaites';
      } else if (resultat.echecResynchronisation) {
        motif = 'la resynchronisation des mémoires RAM a ÉCHOUÉ après une '
            'restauration persistante réussie';
      } else {
        motif = 'l\'état des données n\'est pas établi (opération non '
            'qualifiée, contrôle impossible)';
      }
      coordination.suspendreDurablement(
        motif: motif,
        origine: 'BackupService.restaurerDepuisContenu',
      );
      _journaliserProtection(
        etape: 'protection_maintenue',
        statut: 'suspendu',
        detail: 'ARB-40 D — $motif. Aucune mutation RAM ni écriture '
            'persistante de producteur n\'est autorisée ; la récupération doit '
            'confirmer la cohérence avant toute reprise.',
      );
      return resultat.copieAvecProtection(protectionMaintenue: true);
    }

    // ── Catégories B et C : l'état est sain ET la mémoire est en accord.
    //    La protection est levée — mais SEULEMENT si elle avait été posée. Le
    //    retour dit explicitement si une levée a eu lieu : présenter une
    //    absence de suspension comme une validation serait un faux succès.
    final levee = coordination.leverSuspensionDurable(
      par: 'BackupService (restauration validée)',
    );
    if (levee) {
      _journaliserProtection(
        etape: 'protection_levee',
        statut: 'termine',
        detail: 'ARB-40 §5 — cohérence persistante ET mémoire confirmées : la '
            'suspension durable est levée, le fonctionnement normal peut '
            'reprendre.',
      );
    }

    // ── ★ ARB-40 §4 — ACQUITTEMENT DE LA VALIDATION PERSISTANTE ───────────
    //
    //   Le restaurateur a posé `restauration_a_valider` en clôture, parce que
    //   la cohérence mémoire n'était pas connue à cet instant. C'est ICI, et
    //   seulement ici, que ce marqueur peut être effacé : on vient d'établir
    //   les DEUX constats qu'il exige.
    //
    //   ⚠️ SUR UN ÉTAT NON SAIN, ON N'ACQUITTE RIEN. Le marqueur reste, donc la
    //      protection survit à la fermeture de l'application — c'est tout
    //      l'objet d'ARB-40 §4.
    _acquitterValidationPersistante();
    return resultat;
  }

  /// Efface le marqueur de validation différée, sur constat des deux
  /// cohérences. Ne lève jamais : un journal indisponible ne change pas un
  /// verdict de sécurité.
  void _acquitterValidationPersistante() {
    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) return;
    unawaited(
      const Restaurateur()
          .validerPersistance(
            depot,
            persistanceConstatee: true,
            memoireConfirmee: true,
          )
          .catchError((Object e) {
        if (kDebugMode) {
          debugPrint('[Backup] ARB-40 §4 — acquittement de validation non '
              'écrit : $e');
        }
        return false;
      }),
    );
  }

  /// Journalise une décision de protection. Ne lève jamais : un journal
  /// indisponible ne doit pas changer un verdict de sécurité.
  void _journaliserProtection({
    required String etape,
    required String statut,
    required String detail,
  }) {
    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) return;
    // Volontairement non attendu : cette trace ne doit jamais retarder ni
    // faire échouer la décision qui vient d'être prise.
    unawaited(
      depot
          .journaliser(
            operation: 'restauration_protection',
            etape: etape,
            statut: statut,
            detail: detail,
          )
          .catchError((Object e) {
        if (kDebugMode) {
          debugPrint('[Backup] journal de protection non écrit : $e');
        }
      }),
    );
  }

  @visibleForTesting
  Future<ImportResult> restaurerDepuisContenuPourTest(String contenu) =>
      restaurerDepuisContenu(contenu);

  // ════════════════════════════════════════════════════════════════════════
  //  ★ ENSEMBLE 4 — AVANCÉE DU MAGASIN STRUCTURÉ APRÈS RESTAURATION JSON
  //
  //  Pourquoi cette méthode existe :
  //
  //  La restauration JSON écrit dans SharedPreferences puis s'arrête là. Le
  //  dépôt SQLite reste alors figé sur l'état d'avant la restauration. Deux
  //  magasins, deux états : exactement la situation que §4 interdit
  //  (« ne laisse pas subsister deux magasins concurrents susceptibles de
  //  produire des états divergents »).
  //
  //  Cette méthode reporte l'état restauré vers le dépôt, en réutilisant le
  //  migreur ELO déjà validé (1 934 et 9 001 clés, zéro écart mesuré). Elle ne
  //  recalcule AUCUN rating : elle recopie, et vérifie.
  //
  //  ⚠️ ELLE NE LÈVE JAMAIS. Un échec de report est journalisé et compté : la
  //  restauration SharedPreferences, elle, a bien eu lieu, et prétendre le
  //  contraire tromperait l'utilisateur. L'écart est ensuite visible dans le
  //  journal du dépôt.
  // ════════════════════════════════════════════════════════════════════════

  Future<void> _avancerMagasinStructure(SharedPreferences prefs) async {
    final depot = PontElo.instance.depotPourSauvegarde;
    if (depot == null) {
      if (kDebugMode) {
        debugPrint('[Backup] dépôt structuré non ouvert : report sauté '
            '(SharedPreferences reste la référence, aucune donnée perdue)');
      }
      return;
    }
    try {
      // ── 1. ELO : report des ratings restaurés ──────────────────────────
      final ratings = EloService.instance.exporterPourBackup();
      if (ratings.isNotEmpty) {
        final resultat = await const MigrateurElo().migrer(
          depot,
          ratings,
          operation: 'report_apres_restauration_json',
        );
        if (kDebugMode) {
          debugPrint('[Backup] ELO reporté au dépôt : '
              '${resultat.clesEcrites} clé(s), '
              'écarts=${resultat.ecartsValeur}, conforme=${resultat.conforme}');
        }
        if (!resultat.conforme) {
          // Un écart de valeur après report signale un défaut de transport.
          // Il est journalisé comme conflit, jamais corrigé d'office.
          await depot.enregistrerConflit(
            categorie: 'report_elo',
            description: 'Report ELO non conforme après restauration JSON : '
                '${resultat.ecartsValeur} écart(s) de valeur, '
                '${resultat.ecartsChamp} écart(s) de champ',
            valeurLocale: '${resultat.clesLues}',
            valeurDistante: '${resultat.clesEcrites}',
          );
        }
      }

      // ── 2. Rapports et bilans : reconstruction du corpus ───────────────
      //     `enregistrer` est idempotent (empreinte de contenu) : rejouer ne
      //     duplique rien. Aucune donnée historique n'est supprimée.
      const recup = RecuperateurRapports();
      // ★ COHÉRENCE PREFS : la reconstruction du corpus lit TOUTES les clés.
      //   `getKeys()` énumère le cache du greffon, qu'un `reload()` concurrent
      //   peut amputer (défaut mesuré R01c-B) : des rapports réellement
      //   présents sur le disque seraient alors absents du corpus reconstruit.
      //   On relit donc le stockage avant de constituer la racine.
      await PrefsCoherence.instance.reload();
      final racine = <String, Object?>{
        for (final cle in prefs.getKeys()) cle: prefs.get(cle),
      };
      final copies = recup.extraire(racine);
      await recup.enregistrer(depot, copies);
      final avant = await depot.compterRapports();
      if (kDebugMode) {
        debugPrint('[Backup] corpus reporté : ${copies.length} copie(s), '
            '$avant contenu(s) distinct(s) en base');
      }

      await depot.journaliser(
        operation: 'report_apres_restauration_json',
        etape: 'application',
        statut: 'termine',
        detail: 'elo=${ratings.length} copies=${copies.length} '
            'rapports=$avant',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] report au dépôt ERREUR : $e');
      try {
        await depot.journaliser(
          operation: 'report_apres_restauration_json',
          etape: 'application',
          statut: 'echec',
          detail: '$e',
        );
      } catch (_) {
        // Le journal lui-même peut échouer si le dépôt s'est fermé : ce n'est
        // pas une raison de faire échouer la restauration déjà appliquée.
      }
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ★ ENSEMBLE 4 — RESTAURATION TRANSACTIONNELLE (tous les supports)
  //
  //  Garanties effectives, et leurs limites réelles :
  //
  //  1. **Vérification AVANT toute écriture.** Un conteneur dont un bloc est
  //     altéré est refusé, sans qu'aucune donnée ne soit touchée.
  //  2. **Instantané global vérifié.** Les quatre supports sont capturés dans
  //     un `.ptg` avant la première écriture. Si l'instantané échoue (disque
  //     plein, permission), la restauration est refusée : c'est là que
  //     l'espace insuffisant devient inoffensif.
  //  3. **Retour arrière automatique.** Si une étape échoue après le début des
  //     écritures, `TransactionGlobale.annuler()` rétablit l'état antérieur des
  //     quatre supports. Une transaction SQLite seule ne protégerait pas les
  //     SharedPreferences ni les fichiers — c'est précisément pourquoi ce
  //     mécanisme existe séparément.
  //  4. **Aucun double apprentissage.** Les poids, seuils, rapports et journal
  //     sont ÉCRITS tels quels, jamais recalculés. Aucun `enregistrerPronostics`
  //     ni calcul de gradient n'est déclenché ici.
  //  5. **Conflits ELO explicites.** Aucun rating divergent n'est remplacé
  //     silencieusement : chaque divergence produit une ligne de conflit (D-24).
  // ════════════════════════════════════════════════════════════════════════

  /// Traduit une restauration multi-supports en `ImportResult`.
  ///
  /// ⚠️ CETTE MÉTHODE NE CONTIENT PLUS AUCUNE RÈGLE MÉTIER.
  ///
  /// Avant unification, elle réimplémentait ici la comparaison ELO, la trace
  /// des conflits (D-24) et l'ordre des écritures — en parallèle de
  /// `Restaurateur`, qui faisait la même chose autrement. Deux logiques pour un
  /// même acte, c'est deux comportements possibles selon le chemin emprunté.
  ///
  /// Désormais, tout est dans `Restaurateur.restaurer()` : aiguillage par
  /// layout, instantané vérifié, intention, application, contrôles, retour
  /// arrière, reprise. Ici, on ne fait que traduire le résultat.
  Future<ImportResult> _restaurerDepuisConteneur(
    VerificationSauvegarde verif,
    String contenu,
  ) async {
    final depot = PontElo.instance.depotPourSauvegarde;
    final racine = PontElo.instance.racine;
    if (depot == null || racine.isEmpty) {
      // Sans dépôt structuré, la restauration concernerait SharedPreferences
      // seule. Elle est refusée plutôt que d'être appliquée partiellement : une
      // restauration partielle non annoncée est exactement ce que §16 interdit.
      return ImportResult(
        succes: false,
        version: 'ptg/${verif.manifeste?.versionFormat ?? "?"}',
        erreur: 'dépôt structuré indisponible : restauration refusée pour ne '
            'pas appliquer un état partiel',
      );
    }

    final resultat = await const Restaurateur().restaurer(
      depot: depot,
      contenuSauvegarde: contenu,
      mode: ModeRestauration.complet,
      dossierTemp: '$racine/temp',
      dossierBase: racine,
      versionLocale: _backupVersion,
    );

    if (!resultat.reussie) {
      return ImportResult(
        succes: false,
        version: 'ptg/${verif.manifeste?.versionFormat ?? "?"}',
        erreur: resultat.erreur,
        // ★ ARB-40 §1 — L'ISSUE MESURÉE PAR LE RESTAURATEUR EST PUBLIÉE TELLE
        //   QUELLE. La déduire ici de `succes: false` serait une supposition :
        //   un refus avant écriture et un retour arrière échoué ont le même
        //   `succes`, et des conséquences opposées sur la protection.
        issueIntegrite: resultat.issueIntegrite,
      );
    }

    // ── Les services en mémoire doivent relire l'état restauré (§4) ───────
    // Sans cela, l'application continuerait d'afficher l'ancien état jusqu'au
    // redémarrage : l'utilisateur croirait à un échec et retenterait, ce qui
    // risquerait de produire un second apprentissage.
    //
    // ★ ARB-28 §1 / ARB-29 §3 — COORDINATEUR CENTRAL.
    //
    //   AVANT : seuls `IaMemoryService` et `EloService` étaient rechargés.
    //   MESURÉ : après une restauration RÉUSSIE, deux services restaient sur
    //   l'ancien état —
    //       ELO    : RAM A=1500.0 -> RAM B=1500.0 (attendu 1700)  → écart
    //       BADGES : RAM A=1      -> RAM B=1      disque={}       → écart
    //   L'application affichait donc l'ancien état alors que le stockage
    //   portait le nouveau.
    //
    //   MAINTENANT : un seul point d'appel resynchronise TOUS les services
    //   vérifiés comme concernés. Il RÉUTILISE les deux rechargements qui
    //   étaient ici (`recharger()` et `rechargerDepuisStockage()` sont
    //   exactement les mêmes appels, déplacés dans le coordinateur) et
    //   COMPLÈTE ce qui manquait : Alertes, Badges, Préférences, Personnalité.
    //   Aucun mécanisme de rechargement n'est dupliqué.
    final bilanRam =
        await CoordinateurResynchronisationRam.instance.resynchroniser(
      motif: 'restauration conteneur .ptg',
    );

    // ★ ARB-28 §6 / ARB-29 §3 — UN ÉCHEC DE RESYNCHRONISATION N'EST JAMAIS
    //   PRÉSENTÉ COMME UNE RESTAURATION PLEINEMENT RÉUSSIE.
    //
    //   MESURÉ : `IaBadgesService.init()` et `IaUserPrefsService.init()`
    //   avalent leurs exceptions (`catch (_) {}`) et ne rendent aucun verdict.
    //   Une clé restaurée corrompue produisait donc un succès SILENCIEUX avec
    //   une mémoire vide. Le bilan du coordinateur rend cet échec visible.
    //
    //   ⚠️ CE QUE CE BLOC NE FAIT PAS : il n'annule PAS la restauration. Les
    //   données persistantes sont déjà remplacées et cohérentes ; les annuler
    //   reviendrait à détruire un état sain à cause d'une mémoire en retard.
    //   Il refuse seulement de prétendre que tout s'est bien passé, et donne
    //   à l'appelant le moyen de le savoir.
    if (!bilanRam.reussi) {
      if (kDebugMode) {
        debugPrint('[Backup] ⛔ §6 resynchronisation RAM INCOMPLÈTE : $bilanRam');
      }
    }

    // ★ R21 §10.1 — LA SURVEILLANCE EST RESYNCHRONISÉE APRÈS RESTAURATION.
    //
    //  ⚠️ SANS CET APPEL, une surveillance plus ANCIENNE que les ratings
    //     restaurés subsistait : la liste est sauvegardée, donc elle revient
    //     telle qu'elle était au moment de l'export, alors que les ratings
    //     restaurés peuvent être différents (une sauvegarde plus ancienne, ou
    //     un état ELO modifié depuis). Un cheval dont les données ELO ont
    //     changé au point de ne plus satisfaire les critères resterait affiché
    //     et notifié.
    //
    //  ⚠️ CE N'EST PAS UNE MODIFICATION DES DONNÉES ELO : la synchronisation
    //     LIT les ratings et n'écrit que `surveillance_elo_v1`. Aucune valeur
    //     ELO n'est créée, corrigée ni supprimée (§9, §14).
    try {
      final bilan =
          await CoordinationSurveillanceElo.instance.resynchroniserStrictement();
      if (kDebugMode) {
        debugPrint('[Backup] §10.1 surveillance resynchronisée : $bilan');
      }
    } catch (e) {
      // Une resynchronisation impossible ne doit jamais faire échouer une
      // restauration déjà réussie : on signale, la liste reste celle restaurée.
      if (kDebugMode) {
        debugPrint('[Backup] ⚠️ §10.1 resynchronisation surveillance : $e');
      }
    }

    final prefs = await SharedPreferences.getInstance();
    return ImportResult(
      succes: true,
      version: 'ptg/${verif.manifeste!.versionFormat}',
      nbClesRestaurees: resultat.nbPrefsEcrites + resultat.nbFichiersRestaures,
      nbIA: resultat.nbPrefsEcrites,
      nbPronosticsIA: (prefs.getStringList('ia_pronostics_v2') ?? []).length,
      nbParis: (prefs.getStringList('user_predictions_v2') ?? []).length,
      nbAlertes: (prefs.getStringList('alert_history_v1') ?? []).length,
      nbEloRestaures: resultat.eloIdentiques + resultat.eloConflits +
          resultat.eloRestaures,
      dateBackup: verif.manifeste!.dateCreation,
      avertissementElo: resultat.eloConflits > 0
          ? '${resultat.eloConflits} rating(s) divergent(s) : tracés en '
              'conflit, aucune fusion (D-24)'
          : null,
      // ★ ARB-28 §6 — la mémoire n'est PAS déclarée en accord si elle ne
      // l'est pas. `succes` reste `true` : les données persistantes SONT
      // restaurées. Ce champ empêche seulement de présenter l'ensemble comme
      // pleinement cohérent.
      avertissementMemoire: bilanRam.reussi
          ? (bilanRam.avertissements.isEmpty
              ? null
              : bilanRam.avertissements.join(' ; '))
          : '${bilanRam.toString()} | ${bilanRam.avertissements.join(" ; ")}',
      // ★ ARB-32 §4 — LES DEUX NOTIONS SONT DESORMAIS ALIMENTEES SEPAREMENT.
      //   Sans ces deux lignes, `memoireResynchronisee` repondait `true` meme
      //   sur un echec : le getter lit `_memoireEnEchec`, pas le texte.
      avertissementsMemoire: bilanRam.avertissements,
      memoireEnEchec: !bilanRam.reussi,
      // ★ ARB-40 §1 — restauré et contrôlé : catégorie B, sous réserve de la
      //   resynchronisation (dont l'échec fait basculer en catégorie D).
      issueIntegrite: resultat.issueIntegrite,
    );
  }

  Future<ImportResult> _restaurerDepuisJson(String jsonStr) async {
    try {
      final Map<String, dynamic> data =
          json.decode(jsonStr) as Map<String, dynamic>;

      if (data['appName'] != 'Pronostic Hippique') {
        return ImportResult(
            succes: false, erreur: 'Fichier invalide ou incompatible');
      }

      final prefs = await SharedPreferences.getInstance();
      int total = 0;

      // ★ ARB-40 §5 (T13, enseignement) — ACCUMULATEUR DES OPÉRATIONS
      //   INTERNES NÉCESSAIRES QUI N'ONT PAS ABOUTI.
      //
      //   ⚠️ `null` = toutes les opérations nécessaires ont été VÉRIFIÉES
      //      appliquées. Non nul = au moins une ne l'a pas été, et le message
      //      dit laquelle et pourquoi.
      //
      //   ⚠️ CE N'EST PAS UN SECOND SYSTÈME DE VERDICT : il alimente le verdict
      //      DÉJÀ UTILISÉ par le chemin `.ptg` (`_appliquerVerdictIntegrite`) en
      //      forçant `integriteIndeterminee` — l'état où l'on ne peut affirmer
      //      ni que tout a été appliqué, ni que rien n'a été touché. C'est
      //      exactement la catégorie D d'ARB-40 §1.
      String? echecOperationsInternes;

      // ★★ MANDAT 23/12 — TG68 : CLÉS DONT L'ÉCRITURE A ÉTÉ REFUSÉE PAR LE
      //    MAGASIN (`prefs.setXxx` → `false`, sans exception).
      //
      //    Ce n'est PAS un second verdict : ces clés alimentent l'accumulateur
      //    EXISTANT `echecOperationsInternes`, qui force `integriteIndeterminee`
      //    et `succes: false` par le chemin déjà en place.
      final List<String> refusEcriture = <String>[];

      // 🧠 Memoire IA
      // ★ v10.84 — B1/B3 : les pronostics sont restaurés à part, avec choix
      // d'UN SEUL format (JSON ou gzip). Les autres clés IA continuent de
      // passer par `_restaurerGroupe()` sans changement.
      final groupeIA = data['ia'] as Map<String, dynamic>?;
      Map<String, dynamic>? groupeIASansPronostics;
      if (groupeIA != null) {
        groupeIASansPronostics = Map<String, dynamic>.from(groupeIA);
        groupeIASansPronostics.remove('ia_pronostics_v2');
        groupeIASansPronostics.remove('ia_pronostics_v2_gz');
      }

      final nbIA = await _restaurerGroupe(prefs, groupeIASansPronostics,
          refus: refusEcriture);
      total += nbIA;
      final nbPronosticsRestaures = await _restaurerPronostics(prefs, groupeIA,
          refus: refusEcriture);
      total += nbPronosticsRestaures;
      if (kDebugMode) {
        debugPrint('[Backup] IA restauree : $nbIA cles '
            '(+ pronostics : $nbPronosticsRestaures)');
      }

      // 🎯 Config Fusion — 4 cles heritees (BL1-A16). Restauration silencieuse :
      //    aucune ecriture ne les relit, mais une sauvegarde ancienne qui les
      //    contient doit s'appliquer sans erreur.
      final nbCfg = await _restaurerGroupe(
          prefs, data['configIA'] as Map<String, dynamic>?,
          refus: refusEcriture);
      total += nbCfg;
      if (kDebugMode) debugPrint('[Backup] Config IA restauree : $nbCfg cles');

      // 📋 Paris
      final nbParisCles = await _restaurerGroupe(
          prefs, data['paris'] as Map<String, dynamic>?,
          refus: refusEcriture);
      total += nbParisCles;
      // Compter le nombre reel de paris restaures
      int nbParisCount = 0;
      try {
        final list = prefs.getStringList('user_predictions_v2') ?? [];
        nbParisCount = list.length;
      } catch (_) {}
      if (kDebugMode) {
        debugPrint('[Backup] Paris restaures : $nbParisCount paris');
      }

      // 🔔 Alertes
      final nbAlertesCles = await _restaurerGroupe(
          prefs, data['alertes'] as Map<String, dynamic>?,
          refus: refusEcriture);
      total += nbAlertesCles;
      // Compter le nombre reel d'alertes
      int nbAlertesCount = 0;
      try {
        final list = prefs.getStringList('alert_history_v1') ?? [];
        nbAlertesCount = list.length;
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(
            '[Backup] Alertes restaurees : $nbAlertesCount alertes ($nbAlertesCles cles)');
      }

      // 👤 Profil
      final nbProfil = await _restaurerGroupe(
          prefs, data['profil'] as Map<String, dynamic>?,
          refus: refusEcriture);
      total += nbProfil;
      if (kDebugMode) debugPrint('[Backup] Profil restaure : $nbProfil cles');

      // 📱 Widget
      final nbWidget = await _restaurerGroupe(
          prefs, data['widget'] as Map<String, dynamic>?,
          refus: refusEcriture);
      total += nbWidget;
      if (kDebugMode) debugPrint('[Backup] Widget restaure : $nbWidget cles');

      // ── ★ ENSEMBLE 4 : AVANCÉE DU MAGASIN STRUCTURÉ ──────────────────────
      //
      // La restauration JSON historique écrit dans SharedPreferences. Le dépôt
      // SQLite de production doit refléter ce même état, sinon deux magasins
      // concurrents produiraient des états divergents — ce que §4 interdit.
      //
      // Ce bloc est donc exécuté APRÈS les écritures SharedPreferences, et
      // seulement si un dépôt est ouvert. Il est IDEMPOTENT : `enregistrer` et
      // `migrer` reposent sur des clés déterministes, donc un rejeu ne duplique
      // rien (§14).
      await _avancerMagasinStructure(prefs);

      // ── 🏇 ELO SERVICE ★ v8.0 ────────────────────────────────────────────
      // Restaurer les ratings ELO depuis le backup si présents
      //
      // ★ A7 (3.2) — CE BLOC NE JETAIT RIEN MOINS QUE L'ISSUE DE L'ÉCRITURE.
      //   `importerDepuisBackup()` rend un `EtatPersistanceElo` depuis 3.2 ;
      //   il était consommé par un `await` muet, et le tampon « ELO restaure »
      //   s'imprimait même quand `setString` avait répondu `false`.
      //
      //   ⚠️ CE QUI N'EST **PAS** FAIT ICI, VOLONTAIREMENT :
      //   • `succes` n'est JAMAIS dégradé — un échec du volet ELO n'est pas un
      //     échec de la restauration : les autres groupes sont restaurés ;
      //   • `total` / `nbClesRestaurees` ne reçoivent RIEN — l'ELO n'écrit pas
      //     via `_restaurerGroupe`, il compte séparément depuis toujours ;
      //   • aucune exception ne s'échappe : le `catch` reste en place pour le
      //     seul cas encore atteignable, une charge `elo_service` malformée
      //     (le cast ci-dessous lève alors AVANT l'appel).
      int nbEloRestaures = 0;
      String? avertissementElo;
      if (data.containsKey('elo_service')) {
        try {
          final EtatPersistanceElo etatElo = await EloService.instance
              .importerDepuisBackup(
                  data['elo_service'] as Map<String, dynamic>);
          // Ratings réellement détenus en RAM après l'import. Ne prouve
          // AUCUNE persistance disque — voir la doc du champ.
          nbEloRestaures = EloService.instance.nbChevauxSuivis;
          switch (etatElo) {
            case EtatPersistanceElo.persistee:
              if (kDebugMode) {
                debugPrint('[Backup] ELO restaure — '
                    '$nbEloRestaures ratings en RAM, persistance CONFIRMEE');
              }
            case EtatPersistanceElo.refusee:
            case EtatPersistanceElo.echouee:
              // Persistance NON CONFIRMÉE. On ne dit surtout pas que le
              // disque est resté intact : il peut avoir écrit puis répondu
              // `false`, ou avoir levé après une écriture partielle.
              avertissementElo =
                  'Ratings ELO chargés en mémoire ($nbEloRestaures), mais '
                  'leur écriture disque n\'est PAS confirmée '
                  '(${etatElo.name}). L\'état du stockage ELO n\'est pas '
                  'connu et n\'est pas prouvé inchangé.';
              debugPrint('[Backup] ⚠️ ELO persistance NON confirmée : '
                  '${etatElo.name}');
            case EtatPersistanceElo.abandonneeParReset:
              avertissementElo =
                  'Restauration ELO ABANDONNÉE : un reset complet est en '
                  'cours ou est intervenu. Aucune écriture ELO n\'a été '
                  'tentée ; les ratings lus ne sont pas persistés.';
              debugPrint('[Backup] ⚠️ ELO abandonné par un reset concurrent');
            case EtatPersistanceElo.nonTentee:
              // ★ A7-39 — CETTE BRANCHE EST ATTEIGNABLE, ET ELLE EST MÊME LE
              //   CAS NOMINAL D'UN REFUS ANTICIPÉ.
              //
              //   `importerDepuisBackup()` rend `nonTentee` lorsqu'une
              //   sauvegarde ENRICHIE porte un registre illisible,
              //   incompatible ou incohérent : la décision est prise AVANT
              //   toute mutation, donc avant `_sauvegarder()`. Les ratings de
              //   l'appareil sont restés INTACTS et aucune écriture n'a été
              //   tentée.
              //
              //   ⚠️ `nbEloRestaures` EST REMIS À ZÉRO ICI, VOLONTAIREMENT.
              //      Il a été renseigné plus haut par `nbChevauxSuivis`, qui
              //      compte les ratings DÉJÀ PRÉSENTS en RAM. Les présenter
              //      comme « restaurés » serait un mensonge : rien n'a été
              //      restauré, l'appareil garde son état antérieur. Ce n'est
              //      pas un échec non plus — c'est un refus délibéré, et le
              //      message le dit.
              nbEloRestaures = 0;
              avertissementElo =
                  'Restauration ELO non tentée : le registre ELO contenu dans '
                  'la sauvegarde est inutilisable (illisible, incompatible ou '
                  'incohérent avec ses propres ratings). Aucun rating n\'a été '
                  'modifié et aucune écriture n\'a été tentée ; les données ELO '
                  'de l\'appareil sont restées telles quelles.';
              debugPrint('[Backup] ⛔ Refus anticipé du registre ELO — '
                  'ratings intacts, aucune écriture tentée');
          }
        } catch (e) {
          // Seul cas atteignable : le cast de `data['elo_service']` a levé.
          // On le SIGNALE au lieu de le noyer dans un `debugPrint`.
          avertissementElo = 'Donnée ELO illisible dans la sauvegarde : $e. '
              'Les ratings ELO n\'ont pas été restaurés.';
          debugPrint('[Backup] ⚠️ ELO restauration impossible : $e');
        }
      }

      // ── 📡 COTE TRACKER ★ v9.97 ──────────────────────────────────────────
      // Restaurer les mouvements de cote en temps réel
      if (data.containsKey('cote')) {
        final nbCote = await _restaurerGroupe(
            prefs, data['cote'] as Map<String, dynamic>?,
            refus: refusEcriture);
        total += nbCote;
        if (kDebugMode) {
          debugPrint('[Backup] CoteTracker restaure : $nbCote cles');
        }
      }

      // ── 🧪 LABO IA ★ v10.35 ──────────────────────────────────────────────
      // Restaurer les pistes de simulation (obligatoire — non recalculable)
      if (data.containsKey('laboIA')) {
        final nbLabo = await _restaurerGroupe(
            prefs, data['laboIA'] as Map<String, dynamic>?,
            refus: refusEcriture);
        total += nbLabo;
        if (kDebugMode) debugPrint('[Backup] LaboIA restaure : $nbLabo cles');
      }

      // ── 📊 CACHE AUDIT ★ v10.35 ──────────────────────────────────────────
      // Restaurer le cache Audit (optionnel — recalculable si absent)
      if (data.containsKey('auditCache')) {
        final nbAudit = await _restaurerGroupe(
            prefs, data['auditCache'] as Map<String, dynamic>?,
            refus: refusEcriture);
        total += nbAudit;
        if (kDebugMode) {
          debugPrint('[Backup] AuditCache restaure : $nbAudit cles');
        }
      }

      // ── ⚠️ GROS PARIS ★ v10.72 ───────────────────────────────────────────
      // Restaurer les signaux Gros Paris + Quasi Gagnants (obligatoire — non recalculable)
      // Rétrocompat : clé absente dans un ancien backup → reset à vide, jamais crash
      //
      // ★ ARB-40 §5 (T13, enseignement) — L'ISSUE EST MAINTENANT CONSOMMÉE.
      //
      //   ⚠️ CE QUI ÉTAIT FAUX AVANT, ET QUI EST MESURABLE : `importerDepuisBackup`
      //      rendait `Future<void>`. Son résultat n'existait donc pas, et le
      //      `catch` ci-dessous ne pouvait attraper qu'une exception — laquelle
      //      ne remontait jamais, le corps du service avalant la sienne. Une
      //      importation REFUSÉE par la porte (période critique sans jeton) ou
      //      une application PARTIELLE laissaient donc ce bloc se terminer
      //      normalement, et la méthode rendait ensuite `succes: true`.
      //
      //   ⚠️ UNE OPÉRATION NÉCESSAIRE NON ABOUTIE INTERDIT DÉSORMAIS LE SUCCÈS
      //      GLOBAL. « Nécessaire » = la clé est PRÉSENTE dans la sauvegarde :
      //      ces données ne sont pas recalculables, ne pas les restaurer est une
      //      perte. Une clé ABSENTE reste un cas légitime (rétrocompatibilité),
      //      elle n'est donc jamais comptée comme un échec.
      //
      //   ⚠️ LE VERDICT EST `integriteIndeterminee`, ET C'EST LE MÉCANISME
      //      EXISTANT : des écritures SharedPreferences ont déjà eu lieu, donc
      //      on ne peut pas affirmer « rien n'a été touché ». `_appliquerVerdict`
      //      `Integrite` en tire la suspension durable et la récupération
      //      exigées par ARB-40 §1 catégorie D. Aucun mécanisme n'est ajouté.
      try {
        if (data.containsKey('grosParis')) {
          final grosParisRaw = data['grosParis'];
          if (grosParisRaw is Map<String, dynamic>) {
            final res = await QuasiGrosParisService.instance
                .importerDepuisBackup(grosParisRaw);
            if (!res.appliquee) {
              echecOperationsInternes ??=
                  'les signaux Gros Paris/Quasi gagnants de la sauvegarde '
                  'n\'ont PAS été appliqués (${res.issue.name}'
                  '${res.absorbee ? ', exception absorbée dans le service' : ''}'
                  '${res.ecart == null ? '' : ' — ${res.ecart}'}); ces données '
                  'ne sont pas recalculables : les annoncer restaurées serait '
                  'faux';
            }
            if (kDebugMode) {
              final nbS = (grosParisRaw['signaux'] as List? ?? []).length;
              final nbQ = (grosParisRaw['quasiGagnants'] as List? ?? []).length;
              final nbG =
                  (grosParisRaw['grosParisGagnants'] as List? ?? []).length;
              debugPrint(
                  '[Backup] GrosParis ${res.appliquee ? "restaure" : "NON applique"} '
                  ': $nbS signaux, $nbQ quasi-gagnants, '
                  '$nbG gagnants (ia_gros_paris_resultats_v1)');
            }
          }
        } else {
          // Rétrocompat : absent dans un ancien backup → reset propre à vide
          await QuasiGrosParisService.instance
              .importerDepuisBackup({'signaux': [], 'quasiGagnants': []});
          if (kDebugMode) {
            debugPrint(
                '[Backup] grosParis absent → reset à vide (compat v<9.0)');
          }
        }
      } catch (e) {
        // Clé corrompue : reset uniquement cette clé, ne jamais bloquer la restauration
        if (kDebugMode) {
          debugPrint('[Backup] GrosParis restauration partielle (reset) : $e');
        }
        echecOperationsInternes ??= 'les signaux Gros Paris de la sauvegarde '
            'sont illisibles ($e) : la clé locale a été remise à vide, les '
            'données de la sauvegarde ne sont PAS restaurées';
        try {
          await QuasiGrosParisService.instance
              .importerDepuisBackup({'signaux': [], 'quasiGagnants': []});
        } catch (_) {}
      }

      // ── 📊 RÉSULTATS GROS PARIS ★ v10.85 — B4 ─────────────────────────────
      // Rétrocompat : clé ABSENTE dans une ancienne sauvegarde → on ne touche
      // à RIEN sur l'appareil (les résultats locaux sont préservés).
      // Clé présente → le repository remplace sa liste par celle du backup,
      // sans dédoublonnage ni recalcul (restaurerDepuisBackup fait clear+add).
      //
      // ★ ARB-40 §5 — MÊME RÈGLE : le résultat est CONSOMMÉ, pas ignoré.
      if (data.containsKey('resultatsGrosParis')) {
        try {
          final brut = data['resultatsGrosParis'];
          if (brut is Map<String, dynamic>) {
            final res = await PronosticResultatsRepository.instance
                .restaurerDepuisBackup(brut);
            if (!res.appliquee) {
              echecOperationsInternes ??=
                  'les résultats Gros Paris de la sauvegarde n\'ont PAS été '
                  'appliqués (${res.issue.name}'
                  '${res.absorbee ? ', exception absorbée dans le service' : ''}'
                  '${res.ecart == null ? '' : ' — ${res.ecart}'}) : la liste '
                  'locale ne correspond pas au contrat de restauration';
            }
            if (kDebugMode) {
              debugPrint('[Backup] REP -> '
                  '${PronosticResultatsRepository.instance.tous.length} '
                  'résultats en mémoire (${res.appliquee ? "appliqués" : "NON appliqués"})');
            }
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[Backup] REP restauration partielle : $e');
          }
          echecOperationsInternes ??= 'les résultats Gros Paris de la '
              'sauvegarde n\'ont pas pu être restaurés ($e)';
        }
      } else {
        if (kDebugMode) {
          debugPrint('[Backup] resultatsGrosParis absent → local préservé '
              '(compat v<10.85)');
        }
      }

      // ── 🗄️ ARCHIVE HISTORIQUE IA ★ E3 ─────────────────────────────────────
      // EXIGENCES 3 et 4 :
      //   • `archiveIA` PRÉSENTE  → FUSION PROTECTRICE (union par empreinte,
      //     aucune suppression locale, aucune rétrogradation des fiches
      //     complètes : voir IaArchiveService.restaurerDepuisBackup).
      //   • `archiveIA` ABSENTE   → on ne touche À RIEN : archive locale intacte
      //     (toutes les sauvegardes v ≤ 9.0 restent compatibles).
      //   • clé mal typée         → même règle : local préservé.
      if (data.containsKey('archiveIA')) {
        try {
          final brut = data['archiveIA'];
          if (brut is Map<String, dynamic>) {
            final res =
                await IaArchiveService.instance.restaurerDepuisBackup(brut);
            if (kDebugMode) {
              debugPrint('[Backup] ARC restauration -> '
                  '${res.shardsLus} shard(s) lus, '
                  '${res.versionsAjoutees} version(s) ajoutée(s), '
                  '${res.versionsDejaPresentes} doublon(s) évité(s), '
                  '${res.predictionsAmelioreesLabel}');
            }
          } else if (kDebugMode) {
            debugPrint('[Backup] archiveIA mal typée → local préservé');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[Backup] ARC restauration partielle : $e');
          }
        }
      } else if (kDebugMode) {
        debugPrint('[Backup] archiveIA absent → archive locale préservée '
            '(compat v<9.1)');
      }

      // ── 🏁 ARRIVÉES OFFICIELLES COMPLÈTES ★ L0 ───────────────────────────
      // EXIGENCES :
      //   • `arriveesOfficielles` PRÉSENTE → FUSION ADDITIVE : on n'ajoute que
      //     les courses absentes localement. Une arrivée officielle est un
      //     FAIT : en cas de divergence, on ne réécrit pas l'histoire.
      //   • `arriveesOfficielles` ABSENTE → on ne touche À RIEN : le stockage
      //     local reste intact (toutes les sauvegardes antérieures à L0
      //     restent compatibles).
      //   • clé mal typée → même règle : local préservé.
      //
      // Aucune réinjection dans la mémoire active : ce bloc n'écrit que dans
      // les clés `arrivee_officielle_complete_v1_*`.
      if (data.containsKey('arriveesOfficielles')) {
        try {
          final brut = data['arriveesOfficielles'];
          if (brut is Map<String, dynamic>) {
            final res = await ArriveeOfficielleService.instance
                .restaurerDepuisBackup(brut);
            if (kDebugMode) {
              debugPrint('[Backup] ARR restauration -> '
                  '${res.shardsLus} shard(s) lu(s), '
                  '${res.shardsIllisibles} illisible(s), '
                  '${res.entreesAjoutees} arrivée(s) ajoutée(s), '
                  '${res.entreesDejaPresentes} doublon(s) évité(s)'
                  '${res.aDesConflits ? ', ⚠️ ${res.conflits.length} CONFLIT(S) '
                      'NON RÉSOLU(S) — local conservé : ${res.conflits.join(", ")}' : ''}'
                  '${res.moisNonEcrits > 0 ? ', ${res.moisNonEcrits} mois non écrit(s)' : ''}');
            }
          } else if (kDebugMode) {
            debugPrint(
                '[Backup] arriveesOfficielles mal typée → local préservé');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[Backup] ARR restauration partielle : $e');
          }
        }
      } else if (kDebugMode) {
        debugPrint('[Backup] arriveesOfficielles absent → stockage local '
            'préservé (compat sauvegardes < L0)');
      }

      // ── 💰 RÉSULTATS OFFICIELS PMU ★ BLOC 1 ──────────────────────────────
      // Mêmes règles que le bloc des arrivées, volontairement :
      //   • clé ABSENTE  → on ne touche À RIEN : les sauvegardes antérieures
      //                    restent compatibles, le stockage local est intact ;
      //   • clé MAL TYPÉE → local préservé ;
      //   • clé présente → restauration ADDITIVE : une entrée locale plus
      //                    complète n'est jamais écrasée par une plus pauvre,
      //                    et un conflit d'arrivées définitives divergentes est
      //                    signalé en conservant la version LOCALE.
      // Aucune réinjection dans la mémoire active, aucun apprentissage.
      if (data.containsKey('resultatsOfficielsPmu')) {
        try {
          final brut = data['resultatsOfficielsPmu'];
          if (brut is Map<String, dynamic>) {
            final res = await ResultatOfficielRepository.instance
                .restaurerDepuisBackup(brut);
            if (kDebugMode) {
              debugPrint('[Backup] ROP restauration -> '
                  '${res.shardsLus} shard(s) lu(s), '
                  '${res.shardsIllisibles} illisible(s), '
                  '${res.entreesAjoutees} entrée(s) ajoutée(s), '
                  '${res.entreesDejaPresentes} doublon(s) évité(s)'
                  '${res.aDesConflits ? ', ⚠️ ${res.conflits.length} CONFLIT(S) NON RÉSOLU(S) — local conservé : ${res.conflits.join(", ")}' : ''}'
                  '${res.moisNonEcrits > 0 ? ', ${res.moisNonEcrits} mois non écrit(s)' : ''}');
            }
          } else if (kDebugMode) {
            debugPrint(
                '[Backup] resultatsOfficielsPmu mal typée → local préservé');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[Backup] ROP restauration partielle : $e');
          }
        }
      } else if (kDebugMode) {
        debugPrint('[Backup] resultatsOfficielsPmu absent → stockage local '
            'préservé (compat sauvegardes antérieures au BLOC 1)');
      }

      // Retrocompatibilite : anciens formats v1/v2/v3 sans certains groupes
      final backupVer = data['version'] as String? ?? '1.0';
      final dateBackup = data['dateBackup'] as String? ?? '';

      // Compter les pronostics IA restaurés (version compressée ou non)
      int nbPronosticsIA = 0;
      try {
        // D'abord chercher la version compressée (Lot 4)
        final gz = prefs.getString('ia_pronostics_v2_gz') ?? '';
        if (gz.isNotEmpty) {
          // Estimation : ~1 pronostic = ~200 octets JSON = ~100 octets gzip base64
          nbPronosticsIA = (gz.length / 130).round();
        } else {
          final list = prefs.getStringList('ia_pronostics_v2') ?? [];
          nbPronosticsIA = list.length;
        }
      } catch (_) {}

      if (kDebugMode) {
        debugPrint('[Backup] Import complet — $total cles restaurees '
            '($nbParisCount paris, $nbPronosticsIA pronostics) — format v$backupVer');
      }

      // ★ v10.65 — Compatibilité mémoire narrative (secondaire)
      // Si ia_narrative_memory_v1 est absente dans un ancien backup :
      //   → supprimer la clé existante pour repartir proprement sur mémoire vide
      //   → ne jamais crasher — la narration est secondaire
      try {
        final configGroupe = data['configIA'] as Map<String, dynamic>?;
        final hasNarrativeMemory = configGroupe != null &&
            configGroupe.containsKey('ia_narrative_memory_v1');
        if (!hasNarrativeMemory) {
          await PrefsCoherence.instance.ecrire(() => prefs.remove('ia_narrative_memory_v1'));
          if (kDebugMode) {
            debugPrint(
                '[Backup] ia_narrative_memory_v1 absente → mémoire narrative vide (compat)');
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[Backup] ia_narrative_memory_v1 compat (ignoré) : $e');
        }
      }

      // ★ v10.66 — Compatibilité cache narratif journalier (secondaire — recréable)
      // Si ia_narrative_daily_cache_v1 est absente dans un ancien backup :
      //   → reset du cache uniquement → régénération normale au prochain affichage du Journal IA
      //   → ne jamais bloquer la restauration principale
      try {
        final configGroupe = data['configIA'] as Map<String, dynamic>?;
        final hasDailyCache = configGroupe != null &&
            configGroupe.containsKey('ia_narrative_daily_cache_v1');
        if (!hasDailyCache) {
          await PrefsCoherence.instance.ecrire(() => prefs.remove('ia_narrative_daily_cache_v1'));
          if (kDebugMode) {
            debugPrint(
                '[Backup] ia_narrative_daily_cache_v1 absente → cache narratif reset (compat)');
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              '[Backup] ia_narrative_daily_cache_v1 compat (ignoré) : $e');
        }
      }

      // ★ v10.26c / v10.26d — RECHARGEMENT DES MEMOIRES RAM.
      //
      // ★ ARB-28 §1 / ARB-29 §3 — COORDINATEUR CENTRAL, MÊME CHEMIN QUE LE
      //   CONTENEUR `.ptg`.
      //
      //   AVANT : seuls `IaMemoryService` et `AlertService` étaient rechargés
      //   ici. ELO, Badges, Préférences et Personnalité ne l'étaient PAS —
      //   alors que la restauration JSON écrit bien `elo_ratings_v2`,
      //   `ia_badges_v1`, `ia_user_prefs_v1`, `ia_prenom`, etc.
      //
      //   ⚠️ CE N'EST PAS UNE DUPLICATION : les deux appels qui se trouvaient
      //      ici sont DÉPLACÉS dans le coordinateur (mêmes méthodes, mêmes
      //      effets), pas recopiés. Il ne reste qu'un seul point d'appel.
      final bilanRam =
          await CoordinateurResynchronisationRam.instance.resynchroniser(
        motif: 'restauration JSON historique',
      );
      if (!bilanRam.reussi && kDebugMode) {
        debugPrint('[Backup] ⛔ §6 resynchronisation RAM INCOMPLÈTE : $bilanRam');
      }

      // ★★ MANDAT 23/12 — TG68 : LES ÉCRITURES REFUSÉES PAR LE MAGASIN
      //    INTERDISENT LE FAUX SUCCÈS.
      //
      //    AVANT : `_restaurerGroupe()` jetait le booléen de `prefs.setXxx` et
      //    comptait la clé comme restaurée ; le verdict `succes` ne dépendait
      //    pas de ces groupes. Une clé REFUSÉE n'était donc pas écrite et la
      //    restauration annonçait quand même `succes: true`.
      //    Mesuré avant correction : `succes=true | nbClesRestaurees=1 |
      //    nbProfil=1 | valeur disque=null`.
      //
      //    Ici le refus alimente l'accumulateur EXISTANT, avec la même règle
      //    qu'ARB-40 §5 : des écritures ont eu lieu, l'état n'est pas établi
      //    ⇒ `integriteIndeterminee` + `succes: false`. Aucun mécanisme
      //    nouveau, aucune écriture annulée.
      if (refusEcriture.isNotEmpty) {
        echecOperationsInternes ??=
            '${refusEcriture.length} clé(s) de la sauvegarde n\'ont PAS été '
            'écrites : le magasin a REFUSÉ l\'écriture (${refusEcriture.join(", ")})';
        if (kDebugMode) {
          debugPrint('[Backup] ⛔ refus d\'écriture pendant la restauration : '
              '${refusEcriture.join(", ")}');
        }
      }

      return ImportResult(
        // ★ ARB-40 §5 (T13, enseignement) — UNE OPÉRATION NÉCESSAIRE NON
        //   ABOUTIE INTERDIT LE SUCCÈS GLOBAL.
        //
        //   ⚠️ `succes` reste faux dès qu'une donnée NON RECALCULABLE de la
        //      sauvegarde n'a pas été vérifiée appliquée. Ce n'est pas une
        //      sévérité ajoutée par confort : présenter comme restaurées des
        //      données qui ne le sont pas est exactement le faux succès que
        //      T13 a mesuré. L'écart est décrit dans `erreur`.
        succes: echecOperationsInternes == null,
        nbClesRestaurees: total,
        nbParis: nbParisCount,
        nbPronosticsIA: nbPronosticsIA,
        nbIA: nbIA,
        nbAlertes: nbAlertesCount,
        nbAlertesCles: nbAlertesCles,
        nbWidget: nbWidget,
        nbConfigIA: nbCfg,
        nbProfil: nbProfil,
        dateBackup:
            dateBackup.isNotEmpty ? DateTime.tryParse(dateBackup) : null,
        version: backupVer,
        nbEloRestaures: nbEloRestaures,
        avertissementElo: avertissementElo,
        avertissementMemoire: bilanRam.reussi
            ? (bilanRam.avertissements.isEmpty
                ? null
                : bilanRam.avertissements.join(' ; '))
            : '${bilanRam.toString()} | ${bilanRam.avertissements.join(" ; ")}',
        // ★ ARB-32 §4 — idem chemin JSON : les deux notions sont separees.
        avertissementsMemoire: bilanRam.avertissements,
        memoireEnEchec: !bilanRam.reussi,
        // ★ ARB-40 §1 — le chemin JSON a écrit en SharedPreferences puis a
        //   resynchronisé : si l'écriture a été atteinte, l'état est `applique`
        //   (catégorie B). Un échec AVANT la première écriture sort par le
        //   `catch` plus bas, qui rend `refusAvantEcriture`.
        //
        //   ★ ARB-40 §5 — MAIS SEULEMENT SI TOUTES LES OPÉRATIONS NÉCESSAIRES
        //     ONT ÉTÉ CONSTATÉES APPLIQUÉES. Des écritures SharedPreferences
        //     ont bien eu lieu (les groupes précédents), donc on ne peut pas
        //     prétendre « rien n'a été touché » : l'issue publiée est
        //     `integriteIndeterminee`, qui déclenche la suspension durable et la
        //     récupération par le mécanisme existant.
        issueIntegrite: echecOperationsInternes == null
            ? IssueIntegrite.applique
            : IssueIntegrite.integriteIndeterminee,
        erreur: echecOperationsInternes,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] Parsing JSON : $e');
      return ImportResult(
        succes: false,
        erreur: 'Fichier corrompu : $e',
        // ★ ARB-40 §1 — une exception peut survenir APRÈS des écritures
        //   SharedPreferences (une clé mal typée, par exemple). On ne peut donc
        //   pas affirmer « rien n'a été touché ». L'issue sûre est
        //   `integriteIndeterminee` : elle posera la suspension durable, ce qui
        //   est le comportement exigé par ARB-40 §1 pour un état NON ÉTABLI
        //   (« un état indéterminé ne doit jamais être présumé sain »).
        issueIntegrite: IssueIntegrite.integriteIndeterminee,
      );
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  GMAIL — Acces direct a l'email de l'utilisateur
  // ════════════════════════════════════════════════════════════════════════

  Future<String?> lireGmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('profil_gmail');
  }

  Future<void> sauvegarderGmail(String gmail) async {
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.setString('profil_gmail', gmail.trim().toLowerCase()));
  }

  Future<void> supprimerGmail() async {
    final prefs = await SharedPreferences.getInstance();
    await PrefsCoherence.instance.ecrire(() => prefs.remove('profil_gmail'));
  }

  // ════════════════════════════════════════════════════════════════════════
  //  INFOS — Resume du contenu actuel pour affichage dans l'UI
  // ════════════════════════════════════════════════════════════════════════

  /// Octets du texte réellement enregistré sous une clé, QUEL QUE SOIT son type.
  ///
  /// ★ MANDAT 23/12 — remplace `prefs.getString(key) ?? getStringList(key)`,
  ///   qui LÈVE dès que la clé est une `List<String>` (le getter `getString`
  ///   fait `_cache[key] as String?`). Ne présume donc rien du type : un
  ///   `String` est mesuré tel quel, une liste est mesurée jointe par `,`
  ///   (forme historique de cette estimation), une valeur absente ne compte
  ///   rien. Aucun zéro de repli n'est fabriqué ici : une clé absente vaut
  ///   bien zéro octet.
  static int _octetsEnregistres(Object? valeur) {
    if (valeur == null) return 0;
    if (valeur is String) return utf8.encode(valeur).length;
    if (valeur is List) {
      return utf8.encode(valeur.map((e) => '$e').join(',')).length;
    }
    return utf8.encode('$valeur').length;
  }

  /// Nombre de lignes de l'agrégat `ia_stats_types_v1`.
  ///
  /// ★ MANDAT 23/12 — `prefs.getStringList` LÈVE si la clé n'est pas une
  ///   liste de chaînes. Ici, la lecture ne présume rien : une liste est
  ///   comptée, un format inattendu est SIGNALÉ et non compté comme zéro
  ///   silencieux (voir [_anomaliesLectureInfos]).
  static int _nbStatsTypesLu(SharedPreferences prefs) {
    final Object? brut = prefs.get('ia_stats_types_v1');
    if (brut == null) return 0; // clé absente = aucune statistique
    if (brut is List) return brut.length;
    _anomaliesLectureInfos.add(
        'ia_stats_types_v1 : type inattendu ${brut.runtimeType} (liste '
        'attendue) — nbStatsTypes non compté');
    return 0;
  }

  /// Anomalies de LECTURE rencontrées par le dernier [obtenirInfos].
  ///
  /// ★ MANDAT 23/12 — un zéro peut être VRAI (clé absente) ou FAUX (valeur
  ///   illisible). Ce champ rend la différence observable : il est vidé au
  ///   début de chaque [obtenirInfos] et rempli au fil des lectures. Aucune
  ///   interface ne le lit encore ; il existe pour qu'aucune erreur de lecture
  ///   ne soit confondue avec une absence de données.
  static final List<String> _anomaliesLectureInfos = <String>[];

  /// Copie des anomalies de lecture relevées par le dernier [obtenirInfos].
  static List<String> get anomaliesLectureInfos =>
      List<String>.unmodifiable(_anomaliesLectureInfos);

  /// Nombre d'entrées d'une clé enregistrée en LISTE, sans présumer du type.
  ///
  /// ★ MANDAT 23/12 — `prefs.getStringList(clé)` lève si la valeur n'est pas
  ///   une liste de chaînes. Ici : liste → sa longueur ; clé absente → 0
  ///   (vrai zéro) ; type inattendu → signalé dans [_anomaliesLectureInfos]
  ///   et non compté, jamais confondu avec une absence de données.
  static int _nbEntreesListe(SharedPreferences prefs, String cle) {
    final Object? brut = prefs.get(cle);
    if (brut == null) return 0;
    if (brut is List) return brut.length;
    _anomaliesLectureInfos.add(
        '$cle : type inattendu ${brut.runtimeType} (liste attendue) — '
        'comptage non effectué');
    return 0;
  }

  /// Texte d'une clé, sans présumer du type : `null` si absente, signalée si
  /// la valeur n'est pas une chaîne (jamais de cast aveugle).
  static String? _texteLu(SharedPreferences prefs, String cle) {
    final Object? brut = prefs.get(cle);
    if (brut == null) return null;
    if (brut is String) return brut;
    _anomaliesLectureInfos.add(
        '$cle : type inattendu ${brut.runtimeType} (texte attendu) — '
        'valeur ignorée');
    return null;
  }

  Future<BackupInfo> obtenirInfos() async {
    _anomaliesLectureInfos.clear();
    try {
      final prefs = await SharedPreferences.getInstance();

      // ── Paris utilisateur ────────────────────────────────────────────────
      final nbParis = _nbEntreesListe(prefs, 'user_predictions_v2');

      // ── Memoire IA ───────────────────────────────────────────────────────
      final nbPronostics = _nbEntreesListe(prefs, 'ia_pronostics_v2');
      final nbJournal = _nbEntreesListe(prefs, 'ia_journal_v2');
      final nbRapports = _nbEntreesListe(prefs, 'ia_rapports_v1');

      // Poids IA — nb de mises a jour (indique si l'IA a appris)
      bool iaApprise = false;
      int nbAjustements = 0;
      Map<String, double> poidsActuels = {};
      PoidsIndicesResume? poidsIndices;
      final poidsStr = _texteLu(prefs, 'ia_poids_v3');
      if (poidsStr != null) {
        try {
          final p = json.decode(poidsStr) as Map<String, dynamic>;
          nbAjustements = (p['nbMisesAJour'] as num?)?.toInt() ?? 0;
          iaApprise = nbAjustements > 0;
          // Extraire les 19 poids adaptatifs pour affichage (v9.93)
          for (final key in [
            'forme', 'gains', 'record', 'cote', 'constance', 'victoires',
            'discipline', 'distSpec', 'jockey', 'repos', 'hippo',
            'entraineur', 'elo', // v8.0
            'terrain', 'divergence', 'poidsRel', 'progression', // v9.0
            'mouvCote', 'placeDepart'
          ]) {
            // v9.92/v9.93
            final val = (p[key] as num?)?.toDouble();
            if (val != null) poidsActuels[key] = val;
          }
          // Extraire PoidsIndices (pc/pco/pr)
          final piMap = p['poidsIndices'] as Map<String, dynamic>?;
          if (piMap != null) {
            poidsIndices = PoidsIndicesResume(
              criteres: (piMap['pc'] as num?)?.toDouble() ?? 0.40,
              confiance: (piMap['pco'] as num?)?.toDouble() ?? 0.35,
              reussite: (piMap['pr'] as num?)?.toDouble() ?? 0.25,
            );
          }
        } catch (_) {}
      }

      // Seuils adaptatifs
      final aSeuilsAdaptatifs = _texteLu(prefs, 'ia_seuils_v1') != null;

      // Precision IA par type de pari
      int nbTypesPrecision = 0;
      final precStr = _texteLu(prefs, 'ia_precision_v2');
      if (precStr != null) {
        try {
          final pMap = json.decode(precStr) as Map<String, dynamic>;
          nbTypesPrecision = pMap.length;
        } catch (_) {}
      }

      // ★ v9.0 : Stats par label IA
      int nbStatsLabels = 0;
      final labelsStr = _texteLu(prefs, 'ia_stats_labels_v1');
      if (labelsStr != null) {
        try {
          final lMap = json.decode(labelsStr) as Map<String, dynamic>;
          nbStatsLabels = lMap.length;
        } catch (_) {}
      }

      // Stats par type de pari
      // ★ MANDAT 23/12 — `nbStatsTypes` est le nombre de LIGNES de l'agrégat
      //   `ia_stats_types_v1` (une liste de lignes JSON, une par type de pari).
      //   Jusqu'ici ce nombre était lu APRÈS la boucle de taille qui levait sur
      //   une clé `List<String>` : le `catch` rendait alors un `BackupInfo`
      //   nul, et `nbStatsTypes` valait 0 en toutes circonstances. Le calcul
      //   est conservé TEL QUEL (même clé, même définition), mais il passe par
      //   un comptage qui ne présume pas du type enregistré et qui n'invente
      //   pas de zéro quand la valeur n'est pas lisible.
      // ★★ MANDAT 23/12 (suite) — §4.3 : UN AGRÉGAT IDENTIFIÉ COMME PÉRIMÉ
      //    N'EST JAMAIS SERVI COMME UNE VALEUR VALIDE.
      //
      //    DÉFAUT MESURÉ : `nbStatsTypes` était compté sur la clé disque
      //    `ia_stats_types_v1` EN TOUTES CIRCONSTANCES. Or deux états rendent
      //    cette clé non exploitable :
      //      · `paireStatsDivergente` — la paire ventilation/agrégat diverge et
      //        ni la réparation ni le retrait n'ont abouti (l'agrégat disque
      //        porte alors une valeur PÉRIMÉE) ;
      //      · `agregatReconciliationEchouee` — la réparation de l'agrégat a
      //        échoué au chargement.
      //    Le comptage continuait alors de présenter la valeur périmée comme
      //    une information saine, et — l'agrégat ayant été retiré — rendait
      //    `0`, un FAUX ZÉRO alors que la ventilation valide portait 1 type.
      //    Une simple ligne d'alerte ne corrigeait pas la valeur servie.
      //
      //    REMÈDE, dans l'ordre du contrat :
      //      1) agrégat sain ............... comptage disque, inchangé ;
      //      2) agrégat périmé MAIS ventilation valide (source autoritaire
      //         établie par `_load()`) ..... on sert le comptage CALCULÉ depuis
      //         la ventilation (`statsParType`, reconstruit depuis elle) ;
      //      3) aucune source fiable ....... la donnée est déclarée INDISPONIBLE
      //         (`null`), jamais remplacée par un zéro.
      final bool agregatPerime = IaMemoryService.instance.paireStatsDivergente ||
          IaMemoryService.instance.agregatReconciliationEchouee;
      int? nbStatsTypes;
      if (!agregatPerime) {
        nbStatsTypes = _nbStatsTypesLu(prefs);
      } else if (IaMemoryService.instance.statsDepuisVentilationValide) {
        nbStatsTypes = IaMemoryService.instance.statsParType.length;
        _anomaliesLectureInfos.add(
            'ia_stats_types_v1 : agrégat disque PÉRIMÉ (réparation '
            'impossible) — nbStatsTypes servi depuis la VENTILATION '
            'autoritaire (${IaMemoryService.instance.statsParType.length} '
            'type(s))');
      } else {
        nbStatsTypes = null;
        _anomaliesLectureInfos.add(
            'ia_stats_types_v1 : agrégat disque PÉRIMÉ (réparation '
            'impossible) et AUCUNE ventilation valide — nbStatsTypes '
            'INDISPONIBLE');
      }

      // ★ MANDAT 23/12 — un agrégat connu comme DIVERGENT (réparation et
      //   retrait impossibles, cf. `_reconcilierAgregatDepuisLaVentilation`)
      //   ou dont la réparation a échoué ne doit pas être présenté comme une
      //   information saine : l'anomalie est remontée au consommateur.
      if (IaMemoryService.instance.paireStatsDivergente) {
        _anomaliesLectureInfos.add(
            'ia_stats_types_v1 : paire ventilation/agrégat DIVERGENTE — '
            'nbStatsTypes peut refléter un état périmé');
      } else if (IaMemoryService.instance.agregatReconciliationEchouee) {
        _anomaliesLectureInfos.add(
            'ia_stats_types_v1 : réparation de l\'agrégat en échec au '
            'chargement — nbStatsTypes peut être incomplet');
      }

      // ── Alertes ──────────────────────────────────────────────────────────
      final nbAlertes = _nbEntreesListe(prefs, 'alert_history_v1');
      final nbCoursesTrack = _nbEntreesListe(prefs, 'tracked_courses_v1');

      // ── Profil ────────────────────────────────────────────────────────────
      final nomProfil = _texteLu(prefs, 'profil_nom');
      final gmail = _texteLu(prefs, 'profil_gmail');

      // ── Config Fusion — RETIRÉE DE L'ÉTAT AFFICHÉ (BL1-A16) ──────────────
      //
      //   Les clés `fusion_poids_*` restent SAUVEGARDÉES et RESTAURÉES (voir
      //   `_keysConfigIA` et le bloc « Config Fusion BestBet » de `_exporter`),
      //   mais elles ne sont plus LUES ici : le module qui leur donnait un sens
      //   a été supprimé (BL1-A16), donc plus aucun consommateur ne peut les
      //   produire, et `BackupInfo.aConfigFusion` / `.fusionConfiance` /
      //   `.fusionSeuil` n'avaient AUCUN lecteur d'interface (mesuré :
      //   `grep -rn "aConfigFusion\|fusionConfiance\|fusionSeuil" lib/` → les
      //   seules occurrences étaient dans ce fichier).
      //
      //   ⚠️ NE PAS CONFONDRE « plus affiché » et « plus sauvegardé » : la
      //      compatibilité des anciennes sauvegardes exige que les 4 clés
      //      restent dans les listes de collecte ET de restauration.

      // ── Widget ────────────────────────────────────────────────────────────
      final widgetUpdatedAt = _texteLu(prefs, 'widget_updated_at');
      final aWidget = widgetUpdatedAt != null;

      // ── Taille estimee ────────────────────────────────────────────────────
      // ★ fix #6 : estimation rapide sans sérialiser tout le JSON
      // On additionne les tailles brutes des clés SharedPreferences (≈ même ordre de grandeur)
      // ★ MANDAT 23/12 — DÉFAUT MESURÉ : `prefs.getString(key)` LÈVE sur une clé
      //   enregistrée en `List<String>` (`getString` fait `_cache[key] as
      //   String?`, shared_preferences_legacy.dart l.136). Or la moitié de ces
      //   clés SONT des listes (files de pronostics, de paris, d'alertes…).
      //   Dès qu'une seule d'entre elles existait, l'exception remontait au
      //   `catch` de cette méthode, qui rendait un `BackupInfo` ENTIÈREMENT
      //   nul — donc un `nbStatsTypes` à 0, un `nbParis` à 0, et la taille à
      //   0 : un zéro TROMPEUR, qui décrivait comme vide un magasin plein.
      //
      //   REMÈDE : on lit la valeur BRUTE (`prefs.get`), sans présumer son
      //   type, et on mesure les octets du texte réellement enregistré.
      //   Aucun cast aveugle, aucun zéro de repli.
      int taille = 0;
      for (final key in [
        'user_predictions_v2',
        'ia_pronostics_v2',
        'ia_journal_v2',
        'ia_rapports_v1',
        'alert_history_v1',
        'tracked_courses_v1',
        'ia_poids_v3',
        'ia_seuils_v1',
        'ia_precision_v2',
        'ia_stats_labels_v1',
        'ia_stats_types_v1',
        'ia_stats_types_sources_v1'
      ]) {
        taille += _octetsEnregistres(prefs.get(key));
      }

      return BackupInfo(
        tailleOctets: taille,
        nbParis: nbParis,
        nbPronostics: nbPronostics,
        nbJournal: nbJournal,
        nbRapports: nbRapports,
        nbAlertes: nbAlertes,
        nbCoursesTrack: nbCoursesTrack,
        iaApprise: iaApprise,
        nbAjustements: nbAjustements,
        poidsActuels: poidsActuels,
        poidsIndices: poidsIndices,
        aSeuilsAdaptatifs: aSeuilsAdaptatifs,
        nbTypesPrecision: nbTypesPrecision,
        nbStatsTypes: nbStatsTypes,
        nbStatsLabels: nbStatsLabels, // ★ v9.0
        gmail: gmail,
        nomProfil: nomProfil,
        aWidget: aWidget,
        widgetUpdatedAt: widgetUpdatedAt,
        anomaliesLecture: List<String>.unmodifiable(_anomaliesLectureInfos),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Backup] obtenirInfos : $e');
      // ★ MANDAT 23/12 — même en cas d'échec global, l'anomalie est SIGNALÉE
      //   dans l'info rendue : les zéros ci-dessous ne peuvent pas être
      //   confondus avec une base réellement vide.
      return BackupInfo(
        tailleOctets: 0,
        nbParis: 0,
        nbPronostics: 0,
        nbJournal: 0,
        nbRapports: 0,
        nbAlertes: 0,
        anomaliesLecture: List<String>.unmodifiable(<String>[
          ..._anomaliesLectureInfos,
          'lecture des informations de sauvegarde en échec : $e',
        ]),
      );
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  REINITIALISATION — efface des donnees selectivement
  // ════════════════════════════════════════════════════════════════════════

  /// Efface uniquement la memoire IA (conserve les paris et le profil)
  ///
  /// ⚠️ L'archive historique n'est VOLONTAIREMENT PAS effacée ici.
  /// La décision « un reset de la mémoire IA doit-il détruire l'archive ? »
  /// est reportée à l'étape E4 : elle exige un inventaire complet de ce qui
  /// est supprimé et une confirmation explicite de l'utilisateur.
  /// En attendant cette décision, l'archive est préservée par tout reset.
  Future<void> reinitialiserIA() async {
    final prefs = await SharedPreferences.getInstance();
    // ★ AUDIT 24/12 — n°22 : LE BOOLÉEN DE CHAQUE `remove` EST CONSULTÉ.
    //
    //   DÉFAUT MESURÉ : la boucle `await prefs.remove(key);` jetait le booléen
    //   rendu par le magasin. Un refus (`false`, SANS exception) produisait donc
    //   un reset PARTIEL SILENCIEUX : les clés refusées SURVIVAIENT sur le
    //   disque pendant que le service annonçait « IA réinitialisée ».
    //
    //   Traitement : même contrat que `reinitialiserComplet()` (déjà en place
    //   dans ce fichier) — la boucle reste UNIQUE et parcourt TOUTES les clés
    //   pour donner un diagnostic complet, puis l'échec est LEVÉ en nommant
    //   les clés encore présentes. Aucune clé, aucun ordre n'est modifié.
    await _retirerClesOuSignaler(prefs, _keysIA, 'reinitialiserIA');
    if (kDebugMode) {
      debugPrint('[Backup] IA reinitialisee (${_keysIA.length} cles effacees) '
          '— archive historique préservée (décision reportée à E4)');
    }
  }

  /// Dernières clés dont le retrait a été REFUSÉ par le magasin.
  /// Vide quand la dernière opération a abouti.
  List<String> _dernieresClesRefusees = const <String>[];
  List<String> get dernieresClesRefusees => _dernieresClesRefusees;

  /// Retire [cles] en CONSULTANT le booléen de chaque `remove`.
  ///
  /// Les refus ne sont jamais avalés : ils sont mémorisés dans
  /// [dernieresClesRefusees] puis l'échec est levé (même contrat que
  /// `reinitialiserComplet()`, qui lève une `StateError` en nommant les clés
  /// survivantes). La boucle reste UNIQUE et ne s'arrête pas au premier refus :
  /// le diagnostic porte sur l'ensemble des clés.
  Future<void> _retirerClesOuSignaler(
      SharedPreferences prefs, List<String> cles, String operation) async {
    final echecs = <String>[];
    for (final key in cles) {
      final bool ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(key));
      if (!ok) echecs.add(key);
    }
    _dernieresClesRefusees = List<String>.unmodifiable(echecs);
    if (echecs.isNotEmpty) {
      if (kDebugMode) {
        debugPrint('[Backup] ⛔ $operation INCOMPLET : ${echecs.length} '
            'suppression(s) refusée(s) sur ${cles.length} — ${echecs.join(', ')}');
      }
      throw StateError('$operation INCOMPLET : ${echecs.length} '
          'suppression(s) refusée(s) par le stockage sur ${cles.length} — '
          'clés encore présentes sur le disque : ${echecs.join(', ')}. '
          'Les suppressions déjà réussies ne sont PAS annulées.');
    }
  }

  /// Efface TOUTES les donnees de l'application (remise a zero complete)
  ///
  /// ⚠️ Même réserve que [reinitialiserIA] : l'archive historique survit.
  ///
  /// ── ★ AUD3-A01 / AUD5-A01 — POINTS D'INJECTION DU CYCLE DE VIE T−10 ──────
  ///
  /// Le propriétaire du déclencheur (`main.dart`) câble ici trois
  /// comportements. Ce service ne connaît RIEN du déclencheur : il ne le
  /// référence pas, ne l'importe pas, n'en suppose pas l'existence.
  ///
  /// ⚠️ **UN CALLBACK ABSENT N'AUTORISE AUCUNE ÉCRITURE DANGEREUSE.**
  ///    Deux mécanismes le garantissent, et AUCUN des deux ne dépend de ce
  ///    câblage :
  ///      1. les barrières d'écriture par service (`AlertService`,
  ///         `IaMemoryService`, `EloService`, `DataRefreshService`), qui
  ///         encadrent l'effacement et retiennent leurs propres écritures ;
  ///      2. la neutralisation par GÉNÉRATION DE DONNÉES (§ AUD5-A02), qui
  ///         rend inexploitable toute référence T₀ antérieure à l'effacement.
  ///    ⚠️ Il n'existe AUCUNE période critique globale dans ce reset, et c'est
  ///       volontaire : en ouvrir une avant les barrières ci-dessus produit un
  ///       INTERBLOCAGE mesuré (V27-2/V27-3). Voir le commentaire détaillé
  ///       au point d'appel, plus bas.
  ///
  /// ⚠️ Les deux fonctions doivent être IDEMPOTENTES et ne jamais lever : le
  ///    reset ne doit pas échouer parce que le déclencheur est indisponible.
  ///
  /// ⚠️ Elles sont STATIQUES ET INJECTABLES (comme les autres points
  ///    d'injection de ce fichier) afin qu'une contre-épreuve puisse les
  ///    remplacer sans instancier `main.dart`.
  ///
  /// ★ ARB-55 §3 — CES DEUX CALLBACKS NE SONT PLUS RÉSERVÉS AU RESET.
  ///
  ///   ── LE DÉFAUT MESURÉ QUE CETTE EXTENSION CORRIGE ─────────────────────
  ///
  ///   Ils n'étaient sollicités QUE par `reinitialiserComplet()`. Mesuré par
  ///   contre-épreuve différentielle, MÊME câblage posé :
  ///
  ///       restaurerDepuisContenu(...)  →  suspendre = 0,  réarmer = 0
  ///       reinitialiserComplet()       →  suspendre = 1,  réarmer = 1
  ///
  ///   Conséquence mesurée (`/home/user/preuves_tests/diag_rest_w.log`) : un
  ///   minuteur armé SURVIVAIT à la restauration (`armes APRÈS = 1`),
  ///   expirait ensuite, et POSAIT UN VERROU à partir d'une cible calculée sur
  ///   l'ANCIEN état (`c56_verrou` 0 → 1). L'ancienne génération écrivait donc
  ///   après que la restauration avait remplacé le stockage.
  ///
  ///   Le nom `DeclencheurT10` des champs est conservé : il désigne l'objet
  ///   mécanique (un déclencheur temporel), pas l'opération qui le ferme.
  static Future<bool> Function()? _suspendreDeclencheurT10;

  static Future<bool> Function()? _rearmerDeclencheurT10;

  /// Câble le cycle de vie du déclencheur T−10 pour le reset complet.
  ///
  /// Appelée UNE fois par `main.dart`, après construction du raccordement.
  /// Passer `null` débranche (utile au `dispose` : le propriétaire est
  /// détruit et ne doit plus être appelé).
  ///
  /// ⚠️ Débrancher ne réduit PAS la protection des DONNÉES : elle est portée
  ///    par les barrières par service et par la génération de données, jamais
  ///    par ce câblage. En revanche, un propriétaire détruit ne peut
  ///    évidemment plus annuler ses propres minuteurs — c'est pourquoi
  ///    `main.dart` appelle `arreter()` AVANT de débrancher.
  static void cablerCycleDeVieDeclencheurT10({
    Future<bool> Function()? suspendre,
    Future<bool> Function()? rearmer,
  }) {
    _suspendreDeclencheurT10 = suspendre;
    _rearmerDeclencheurT10 = rearmer;
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★★ G.69 — ANOMALIE 6 (A6-6) : L'ÉTAT EN MÉMOIRE DU DÉCLENCHEUR DE
  //  RECALIBRATION APRÈS UNE RÉINITIALISATION OU UNE RESTAURATION.
  //
  //  ── LE DÉFAUT MESURÉ QUE CE CÂBLAGE FERME ──────────────────────────────
  //
  //  `DeclenchementRecalibrationProduction.rechargerEtat()` existait, était
  //  correctement écrit — et n'avait **AUCUN APPELANT** (mesuré : zéro).
  //
  //  Conséquence, dans les deux sens :
  //
  //   · APRÈS UNE RÉINITIALISATION COMPLÈTE, la clé
  //     `ia_recalibration_declencheur_v1` est effacée du disque (elle figure
  //     dans `_toutesLesCles`), mais le gestionnaire gardait en MÉMOIRE ses
  //     `clesVues` et son `empreinteCorpus`. Une publication ultérieure
  //     concluait donc `corpusInchange` sur des clés appartenant à un état
  //     ABOLI, et la première recalibration légitime après reset ne partait
  //     jamais.
  //
  //   · APRÈS UNE RESTAURATION, la mémoire portait encore l'état d'AVANT, tandis
  //     que le stockage portait l'état RESTAURÉ. Le gestionnaire décidait donc
  //     sur une empreinte qui n'était plus celle du corpus restauré.
  //
  //  ── POURQUOI UN CALLBACK, ET NON UNE RÉFÉRENCE DIRECTE ────────────────
  //
  //  Même raisonnement que pour le déclencheur T−10 : ce service ne doit pas
  //  connaître `DeclenchementRecalibrationProduction`. Le propriétaire du
  //  gestionnaire (`main.dart`) câble une fonction, et c'est tout. Le défaut
  //  symétrique — un callback `null` — n'AUTORISE rien de dangereux : la
  //  barrière de génération du magasin (G.69/A6-5) et la génération de données
  //  protègent les DONNÉES indépendamment de ce câblage.
  //
  //  ⚠️ Ce callback ne DÉCIDE rien, ne réécrit rien et n'invente aucun état :
  //     il fait RELIRE au gestionnaire ce que le stockage contient réellement.
  // ══════════════════════════════════════════════════════════════════════
  static Future<void> Function()? _rechargerDeclencheurRecalibration;

  /// Câble le rechargement de l'état du gestionnaire de déclenchement.
  ///
  /// Appelé UNE fois par `main.dart`. Passer `null` débranche.
  static void cablerRechargementDeclencheurRecalibration(
      Future<void> Function()? recharger) {
    _rechargerDeclencheurRecalibration = recharger;
  }

  /// Vrai si le rechargement du déclencheur de recalibration est CÂBLÉ.
  ///
  /// ⚠️ Lecture seule, pour la MESURE : ce booléen ne dit rien de la
  ///    protection des données, qui ne dépend pas de ce câblage.
  static bool get declencheurRecalibrationCable =>
      _rechargerDeclencheurRecalibration != null;

  /// Exécute le rechargement, sans jamais transformer une opération réussie en
  /// échec : un échec est TRACÉ, pas propagé.
  Future<void> _rechargerDeclencheurApresOperation(String origine) async {
    final Future<void> Function()? recharger =
        _rechargerDeclencheurRecalibration;
    if (recharger == null) return;
    try {
      await recharger();
      if (kDebugMode) {
        debugPrint('[Backup] déclencheur de recalibration : état RELU du '
            'stockage après $origine');
      }
    } catch (e) {
      debugPrint('[Backup] ⚠️ rechargement du déclencheur de recalibration '
          'IMPOSSIBLE après $origine : $e. L\'état en mémoire peut décrire un '
          'état aboli ; aucune protection de données n\'en dépend.');
    }
  }

  /// ★ AUD5-A02 — POSE LA GÉNÉRATION DE DONNÉES COURANTE.
  ///
  /// Écrit UNE ligne `meta` (`c56_generation_reset = <instant ISO UTC>`).
  /// Aucune purge, aucun changement de schéma, aucun historique détruit.
  ///
  /// ⚠️ Un échec n'interrompt PAS le reset : la protection du disque ne
  ///    dépend pas de cette ligne, et un reset partiellement réussi ne doit
  ///    pas se transformer en reset échoué. L'échec est TRACÉ.
  static Future<void> _poserGenerationDonnees() async {
    try {
      final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
      if (depot == null) {
        debugPrint('[Backup] ⚠️ génération de données NON posée : dépôt '
            'structuré indisponible (aucune référence T₀ ne peut être relue '
            'sans lui, donc aucune réutilisation n\'est possible)');
        return;
      }
      final DateTime? pose =
          await RaccordementCycleT0(depot: depot).poserGenerationReset(depot);
      if (pose == null) {
        debugPrint('[Backup] ⚠️ génération de données NON posée : l\'écriture '
            'de `meta` a échoué. Les références T₀ antérieures resteront '
            'relisibles telles quelles.');
      } else if (kDebugMode) {
        debugPrint('[Backup] Génération de données posée : '
            '${pose.toIso8601String()}');
      }
    } catch (e) {
      debugPrint('[Backup] ⚠️ génération de données NON posée : $e');
    }
  }

  /// Vrai si un cycle de vie T−10 est actuellement CÂBLÉ. Lecture seule.
  ///
  /// ★ AUD3-A01 — CE QUE CETTE VALEUR NE DIT PAS : elle ne dit PAS si le
  ///   disque est protégé. La protection du disque vient de la période
  ///   critique, posée inconditionnellement, et elle existe aussi quand ce
  ///   booléen est faux. Ce getter sert uniquement à démontrer, dans une
  ///   contre-épreuve, qu'un câblage a bien été posé ou retiré.
  static bool get declencheurTCable =>
      _suspendreDeclencheurT10 != null && _rearmerDeclencheurT10 != null;

  Future<void> reinitialiserComplet() async {
    final prefs = await SharedPreferences.getInstance();

    // ══════════════════════════════════════════════════════════════════════
    //  ★ AUD3-A01 / AUD5-A01 — CYCLE DE VIE DU DÉCLENCHEUR T−10.
    //
    //  ── LE DÉFAUT MESURÉ ─────────────────────────────────────────────────
    //
    //  `reinitialiserComplet()` effaçait le disque et la mémoire sans jamais
    //  toucher aux minuteurs T−10. Aucun service de la chaîne ne pouvait le
    //  faire : l'instance unique vit dans `main.dart` (l.916-922), et
    //  `DataRefreshService` — qui possède la barrière d'écriture — ne la
    //  possède pas. Deux conséquences mesurées :
    //    · des minuteurs restaient ARMÉS après le reset, sur des courses dont
    //      la mémoire applicative venait d'être vidée ;
    //    · un minuteur expirant APRÈS l'effacement trouvait
    //      `_resetEnCours == false`, donc `ClotureTemporellePronostic`
    //      écrivait dans SQLite un état d'avant le reset.
    //
    //  ── POURQUOI DES CALLBACKS, ET NON UNE RÉFÉRENCE DIRECTE ─────────────
    //
    //  Ce service ne doit pas connaître `RaccordementDeclencheurT10` : ce
    //  serait une dépendance de service à service, une seconde vérité sur le
    //  cycle de vie, et l'obligation de traiter l'absence d'instance. Le
    //  propriétaire du déclencheur câble trois fonctions, et c'est tout.
    //
    //  ⚠️ **L'ABSENCE DE CALLBACK N'AUTORISE AUCUNE ÉCRITURE DANGEREUSE.**
    //     Ce n'est PAS la période critique qui le garantit ici — il n'y en a
    //     pas (voir le point d'appel : en ouvrir une provoque un interblocage
    //     mesuré). Ce sont les DEUX mécanismes qui existent déjà :
    //       · les barrières par service, qui retiennent leurs écritures
    //         pendant tout l'effacement, câblage présent ou non ;
    //       · la génération de données, qui neutralise toute référence T₀
    //         antérieure à un effacement réellement effectué (R13 l'établit
    //         sans aucun câblage).
    //     Un propriétaire détruit ne peut plus annuler ses minuteurs : c'est
    //     pourquoi `main.dart` appelle `arreter()` AVANT de débrancher.
    // ══════════════════════════════════════════════════════════════════════
    final Future<bool> Function()? suspendre = _suspendreDeclencheurT10;
    final Future<bool> Function()? rearmer = _rearmerDeclencheurT10;

    // ── 1. SUSPENDRE ET ANNULER LES MINUTEURS ────────────────────────────
    // ★ AUD3-A01 — L'ORDRE EST : fermer la porte du déclencheur, annuler les
    //   minuteurs, PUIS attendre que la clôture éventuellement engaGée
    //   retombe. C'est ce qui garantit qu'aucun minuteur de l'ancienne
    //   génération ne peut écrire pendant ou après l'effacement.
    //
    // ⚠️ POURQUOI ON N'OUVRE **PAS** DE PÉRIODE CRITIQUE ICI.
    //
    //   `CoordinationRestauration.suspendre()` ATTEND que toutes les
    //   écritures de producteurs retombent. Or l'effacement lui-même
    //   s'exécute derrière des barrières par service (`AlertService`,
    //   `IaMemoryService`, `EloService`, `DataRefreshService`) qui retiennent
    //   délibérément leurs écritures pour les drainer proprement. Ouvrir une
    //   période critique AVANT ces barrières produit donc un INTERBLOCAGE mesuré
    //   (V27-2/V27-3 : `suspendre()` attend une écriture que le reset retient
    //   lui-même, expire au délai, et le reset est refusé).
    //
    //   Le mécanisme existant est donc réutilisé TEL QUEL, sans en ajouter un
    //   second : chaque service possède sa barrière et son drain (R21 §2/§3),
    //   et la clôture T−10 passe déjà par `executerEcriture`, qui la refuse si
    //   une période venait à être ouverte par une restauration.
    //
    // ⚠️ L'ABSENCE DE CALLBACK RESTE SÛRE : sans déclencheur câblé, il n'y a
    //   aucun minuteur T−10 à annuler, et les barrières par service protègent
    //   le reste exactement comme avant.
    bool declencheurDegage = true;

    // ★ AUD5-A02 — LA GÉNÉRATION N'EST POSÉE QUE SI L'EFFACEMENT A EU LIEU.
    //
    //   ── LE DÉFAUT MESURÉ QUE CE DRAPEAU FERME (contre-épreuve R12) ───────
    //
    //   `_poserGenerationDonnees()` était appelée dans le `finally`, donc
    //   INCONDITIONNELLEMENT. Or ce `finally` s'exécute aussi quand le reset
    //   LÈVE parce qu'une clôture T−10 est restée ENGAGÉE au-delà du délai :
    //   la génération était alors écrite alors que RIEN n'avait été effacé.
    //   Conséquence : toutes les références T₀ légitimes, nées avant ce
    //   refus, devenaient inexploitables (`referenceInvalideeParReset`) au
    //   motif qu'elles appartenaient à un « état aboli » — un état qui
    //   n'avait jamais été aboli. Le refus détruisait la traçabilité qu'il
    //   prétendait protéger.
    //
    //   ⇒ Le marqueur d'abolition décrit un FAIT : l'effacement a eu lieu et
    //     a abouti. Il est donc conditionné à ce fait, et à lui seul. Le
    //     `finally` conserve son autre rôle, INCONDITIONNEL celui-là, qui est
    //     de réarmer la surveillance : un refus ne doit pas tuer la
    //     surveillance T−10.
    bool effacementEffectue = false;

    try {
      // ── 2. ANNULER LES MINUTEURS ET ATTENDRE LES CLÔTURES ENGAGÉES ─────
      // Le callback fait : fermeture de la porte, `arreter()` (annulation des
      // minuteurs et du balayage), puis attente des clôtures ENGAGÉES.
      if (suspendre != null) {
        declencheurDegage = await suspendre();
        if (!declencheurDegage) {
          throw StateError(
            'reset complet REFUSÉ : une clôture T−10 est encore ENGAGÉE et '
            'n\'est pas retombée dans le délai. L\'effacement écraserait '
            'l\'état qu\'elle est en train d\'écrire.',
          );
        }
      }

      // ══════════════════════════════════════════════════════════════════
      //  ★ B5c — AlertService encadre TOUTE la phase d'effacement
    //
    //  C'est le SEUL service appelé AVANT la boucle `remove()`, et c'est
    //  volontaire : `executerResetComplet()` installe une barrière d'écriture
    //  (`_resetEnCours` + `_generationCache`), draine les écritures déjà
    //  engagées, puis exécute le callback d'effacement — le tout dans le même
    //  `try/finally`.
    //
    //  Appelé APRÈS la boucle, comme les cinq autres services, le drain
    //  serait trop tardif : une écriture suspendue dans `prefs.setString()`
    //  se terminerait après l'effacement et réécrirait les clés avec les
    //  anciennes données. AlertService possède 8 chemins d'écriture, dont un
    //  déclenché par le watchdog de 60 s sans action utilisateur.
    //
    //  Les cinq autres services n'ont pas de barrière : leur `_sauvegarder()`
    //  écrirait, ils doivent donc rester APRÈS l'effacement (ordre validé en
    //  B5, B5b et B5c-1..4).
    //
    //  ★ B5c-P3 — IaMemoryService est désormais IMBRIQUÉ à l'intérieur, pas
    //  ajouté à la liste des six services d'après-effacement. Raison : il
    //  possède 26 chemins d'écriture (25 `_save()` + 7 unités directes) et un
    //  `_load()` qui ÉCRIT lui-même (flag de migration l.1596, `_save()`
    //  l.4280). Appelé après la boucle, son vidage RAM serait trop tardif et
    //  ses écritures suspendues réécriraient les clés effacées.
    //
    //  La boucle des 108 clés reste UNIQUE : elle est passée en callback à la
    //  barrière INTERNE, qui s'exécute elle-même dans la barrière EXTERNE.
    //  Les deux barrières sont donc actives pendant tout l'effacement.
    //
    //  ★ B5c-C1-a — CONTRÔLE DU RÉSULTAT DE CHAQUE SUPPRESSION
    //
    //  `SharedPreferences.remove()` a DEUX modes d'échec :
    //    1. exception → visible, donc déjà correctement remontée ;
    //    2. retour `false` → SILENCIEUX. Le contrat (shared_preferences_legacy
    //       .dart:173-177) est : `_preferenceCache.remove(key)` d'abord, PUIS
    //       `_store.remove(prefixedKey)` dont le booléen est rendu tel quel.
    //       Le cache est donc déjà vidé même quand la suppression disque a
    //       échoué : la clé SURVIT sur le disque alors que la RAM croit le
    //       contraire. Avant C1-a, ce booléen était ignoré et le reset
    //       s'annonçait réussi avec des clés encore présentes.
    //
    //  On collecte les échecs au lieu de lever immédiatement : la boucle reste
    //  UNIQUE et parcourt les 108 clés, ce qui donne un diagnostic COMPLET
    //  (quelles clés ont survécu) plutôt qu'un arrêt à la première. La liste
    //  des clés n'est pas modifiée et l'ordre de parcours est inchangé.
    //
    //  ⚠️ Un reset partiellement effectué n'est PAS une transaction annulée :
    //     les clés déjà supprimées le restent. L'exception le dit explicitement.
    // ══════════════════════════════════════════════════════════════════════
    await AlertService.instance.executerResetComplet(() async {
      await IaMemoryService.instance.executerResetComplet(() async {
        // ★ B5c-RDR-05 — EloService encadre la boucle d'effacement au même
        //   titre que les deux autres. Sa barrière est fermée AVANT, ses
        //   écritures en vol sont DRAINÉES avant, et son vidage RAM a lieu
        //   dans un `finally` : il est donc inconditionnel, y compris quand
        //   la StateError ci-dessous est levée (décision D-M1).
        //
        //   Sans cet encadrement, une écriture ELO encore en vol recréait
        //   `elo_ratings_v2` APRÈS sa suppression (scénarios V29-A/V29-B),
        //   et une écriture née PENDANT l'effacement survivait à la fin du
        //   reset (scénario V29-I).
        //
        // ★ B5c-RDR-01-c — DataRefreshService rejoint les trois services
        //   encadrants. Sa barrière est la SEULE qui puisse couvrir le cache
        //   `cache_reunions_*`, dont l'écriture est faite par `_doRefresh`
        //   via `.ignore()` (donc invisible de l'appelant), sur un cycle
        //   pouvant durer 20 s. Trois défauts mesurés la rendent nécessaire :
        //     • V31b R01-J : reset pendant `setString` → la clé réapparaît ;
        //     • V31b R01-K : suspension entre `setString` et `setInt` → `_ts`
        //       orpheline après un reset pourtant terminé ;
        //     • R01-b l'a montré pour la RAM : un refresh EN VOL repeuplait
        //       `_reunions` après le vidage.
        //   Placé IMBRIQUÉ, comme AlertService et IaMemoryService : sa
        //   barrière est fermée AVANT la boucle et son vidage RAM a lieu dans
        //   son `finally`, donc avant la réouverture.
        await EloService.instance.executerResetComplet(() async {
          await DataRefreshService.instance.executerResetComplet(() async {
            final echecs = <String>[];
            for (final key in _toutesLesCles) {
              // `false` et exception réelle sont deux échecs distincts : le premier
              // est ajouté ici, le second remonte tel quel et interrompt la boucle.
              final ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(key));
              if (!ok) echecs.add(key);
            }

            // ════════════════════════════════════════════════════════════════
            //  ★ B5c-RDR-01-a — BALAYAGE DES CLÉS DE CACHE DYNAMIQUES.
            //
            //  POURQUOI ICI, ET PAS DANS `_toutesLesCles` : la liste est FIXE,
            //  une clé datée ne peut pas y figurer. Le seul moyen de nommer les
            //  clés réellement présentes est de les LIRE sur le stockage.
            //
            //  POURQUOI APRÈS LA BOUCLE FIXE : l'ordre existant n'est pas
            //  modifié, et le balayage voit un stockage déjà nettoyé des 108
            //  clés connues — il ne peut donc pas retomber sur l'une d'elles.
            //
            //  PORTÉE : `getKeys()` rend les clés SANS le préfixe natif
            //  `flutter.` (shared_preferences_legacy.dart l.111 : il expose
            //  `_preferenceCache.keys`). C'est le même niveau de nommage que
            //  `prefs.remove(key)`, qui ajoute lui-même ce préfixe. Le filtre
            //  `startsWith('cache_reunions_')` couvre donc à la fois
            //  `cache_reunions_<ddmmyyyy>` ET `cache_reunions_<ddmmyyyy>_ts` :
            //  les clés `_ts` sont des préfixes valides, y compris ORPHELINES
            //  (une `_ts` sans JSON, laissée par un `setString` en échec —
            //  comportement mesuré V31b R01-L).
            //
            //  ÉCHECS : même logique que la boucle ci-dessus. Un `remove` qui
            //  rend `false` est enregistré dans `echecs`, qui est le MÊME
            //  accumulateur — le diagnostic `StateError` reste donc unique et
            //  complet, et rien n'est avalé silencieusement.
            //
            //  LIMITE ASSUMÉE : une clé écrite APRÈS ce balayage (c'est-à-dire
            //  pendant la suite du reset, ou par une écriture concurrente non
            //  encore terminée) n'est pas vue ici. Ce point relève de R01-c et
            //  n'est PAS traité par cette correction — voir V31 R01-J / R01-K,
            //  qui doivent continuer à démontrer la réapparition jusqu'à R01-c.
            // ════════════════════════════════════════════════════════════════
            //  ★ R01c-B — CAUSE MESURÉE DU DÉFAUT (clé datée survivante).
            //
            //  `SharedPreferences.getKeys()` énumère son CACHE STATIQUE
            //  (`_preferenceCache`, shared_preferences_legacy.dart:111) et NON
            //  le stockage. Ce cache est réécrit INTÉGRALEMENT par
            //  `prefs.reload()` (l.229-231 : `clear()` puis `addAll` de ce que
            //  le store rend). Un `reload()` concurrent VIDE donc le cache le
            //  temps d'un aller-retour asynchrone vers le store.
            //
            //  Ici, `SurveillanceEloService.charger()` (appelé par
            //  `DataRefreshService._doRefresh`) exécute `await prefs.reload()`
            //  pendant que l'écriture drainée du cache est encore suspendue :
            //  le stockage ne contient alors pas le JSON, le cache est
            //  re-rempli SANS lui. L'écriture se termine ensuite et pose le
            //  JSON — dans le stockage ET dans le cache — mais un `reload()`
            //  postérieur (celui du service, ou le nôtre) le fait
            //  DISPARAÎTRE du cache alors qu'il est bien sur le disque.
            //  `getKeys()` ne « voit » plus la clé : le balayage la manque,
            //  alors que la `_ts`, elle, était présente lors du rechargement et
            //  a bien été supprimée — ce qui est exactement le symptôme mesuré
            //  (`cles=[cache_reunions_24122026]`, `_ts` absente).
            //
            //  REMÈDE : énumérer le STOCKAGE RÉEL, jamais le cache. On relit
            //  donc le disque avant l'énumération, puis on CONTRÔLE par une
            //  passe de vérification bornée : toute clé apparue entre-temps (ou
            //  restée invisible) est supprimée à son tour. Une boucle bornée
            //  (et non un `while` sans fin) garantit qu'un stockage qui refuse
            //  en boucle ne fige pas le reset : les refus sont de toute façon
            //  accumulés dans `echecs` et font échouer le reset bruyamment.
            // Relecture SANS drain : le reset draine déjà lui-même (barrières
            // des services). Attendre ici ses propres écritures ferait
            // interbloquer le reset (mesuré par V29-F).
            await PrefsCoherence.instance.reloadSansDrain();
            final clesCacheDynamiques = prefs
                .getKeys()
                .where((k) => k.startsWith(_prefsCacheReunionsPrefix))
                .toList();
            for (final key in clesCacheDynamiques) {
              final ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(key));
              if (!ok && !echecs.contains(key)) echecs.add(key);
            }
            // Passe de CONTRÔLE : ce que le balayage vient de supprimer est
            // relu sur le stockage. Toute clé encore visible est traitée.
            for (var passe = 0; passe < 5; passe++) {
              await PrefsCoherence.instance.reloadSansDrain();
              final restantes = prefs
                  .getKeys()
                  .where((k) => k.startsWith(_prefsCacheReunionsPrefix))
                  .toList();
              if (restantes.isEmpty) break;
              for (final key in restantes) {
                final ok = await PrefsCoherence.instance.ecrire(() => prefs.remove(key));
                if (!ok && !echecs.contains(key)) echecs.add(key);
              }
            }

            // ════════════════════════════════════════════════════════════════
            //  ★ R21 §3 — LA FILE DE NOTIFICATIONS EST EFFACÉE PAR SON
            //  PROPRIÉTAIRE NATIF, SOUS SON VERROU.
            //
            //  POURQUOI CE N'EST PAS REDONDANT AVEC LA BOUCLE CI-DESSUS :
            //  `_keysNotificationsEnAttente` contient la clé LOGIQUE
            //  `hippique_pending_notifs` (→ physique `flutter.hippique_…`) ET la
            //  clé logique historique `flutter.hippique_pending_notifs` (→
            //  physique `flutter.flutter.hippique_…`). La boucle les efface donc
            //  bien toutes les deux, MAIS par des `remove` Dart SÉPARÉS et SANS
            //  VERROU, alors que le Worker Kotlin peut écrire la file au même
            //  instant. L'effacement natif, lui, tient le verrou commun : il est
            //  donc sérialisé avec les écritures du Worker.
            //
            //  CONSÉQUENCE FONCTIONNELLE RECHERCHÉE : après un reset, la clé
            //  fautive NE DOIT PAS survivre. Si elle survivait, la migration
            //  rejouerait d'anciennes notifications au démarrage suivant, ce qui
            //  serait une RÉINTRODUCTION de données de génération antérieure —
            //  exactement ce que D18 interdit.
            //
            //  Un refus natif est PROPAGÉ dans `echecs` : le reset ne peut pas
            //  être annoncé réussi si l'effacement natif a échoué.
            // ════════════════════════════════════════════════════════════════
            final ResultatFileNative effacementFile =
                await FileNotifsDart.effacer();
            if (!effacementFile.ok && !effacementFile.estIndisponible) {
              echecs.add('file_notifs:${effacementFile.motif}');
            }

            if (echecs.isNotEmpty) {
              throw StateError(
                  'Reset complet INCOMPLET : ${echecs.length} suppression(s) '
                  'refusée(s) par le stockage sur ${_toutesLesCles.length} '
                  'clés fixes + ${clesCacheDynamiques.length} clés de cache '
                  'dynamiques — '
                  'clés encore présentes sur le disque : ${echecs.join(', ')}. '
                  'Les suppressions déjà réussies ne sont PAS annulées.');
            }
          });
        });
      });
    });

    // ★ B5 : les clés sont effacées du disque, mais EloService garde ses
    //   ratings EN MÉMOIRE. Sans ce vidage, la prochaine mise à jour ELO
    //   (mettreAJourApresArrivee → _sauvegarder) réécrirait les anciennes
    //   valeurs et le reset serait annulé. On vide donc la RAM — sans
    //   passer par reinitialiser(), qui recréerait 'elo_ratings_v2' = '{}'.
    //
    // ★ B5c-RDR-05 : CET APPEL A ÉTÉ SUPPRIMÉ. Le vidage est désormais fait
    //   par `EloService.executerResetComplet()`, DANS SON `finally`, donc
    //   AVANT la fermeture des barrières et AVANT ce point. Le conserver
    //   serait redondant — et nuisible : exécuté après coup, il masquerait
    //   l'écart entre « vidé parce que le reset a réussi » et « vidé parce
    //   qu'un échec partiel a été rattrapé ».
    //   La méthode `viderMemoirePourResetComplet()` est CONSERVÉE sur
    //   EloService : elle sert d'utilitaire de vidage RAM à v18 et reste le
    //   moyen sûr de jeter la mémoire sans recréer les clés.
    // ★ B5b : même défaut pour le suivi de cote. Le disque est effacé, mais
    //   `_mouvements` alimentait encore les alertes « cotes qui chutent » et
    //   les écritures différées pouvaient recréer les clés après coup.
    //   Le vidage attend les écritures en vol et invalide les opérations
    //   asynchrones déjà démarrées.
    await CoteTrackerService.instance.viderCachePourResetComplet();
    // ★ B5c : même défaut pour le repository de résultats. Le disque est
    //   effacé, mais `_items` restait peuplé en RAM et `_charge` restait à
    //   `true`. Comme `charger()` sort immédiatement quand `_charge` est vrai
    //   (`if (_charge) return`), le prochain `ajouterOuRemplacer()` réécrivait
    //   toutes les anciennes entrées et annulait le reset.
    //   On ne passe pas par `restaurerDepuisBackup({})` : elle appelle
    //   `_sauvegarder()` et recréerait la clé effacée avec `[]`.
    PronosticResultatsRepository.instance.viderMemoirePourResetComplet();
    // ★ B5c : même défaut pour les gros paris. Le disque est effacé, mais les
    //   trois listes restaient peuplées et `_charge` restait à `true`.
    //   `charger()` sortant immédiatement (`if (_charge) return`), le prochain
    //   `ajouterSignauxBatch()` — appelé à chaque ouverture de BestBetScreen —
    //   réécrivait les anciennes entrées et annulait le reset.
    //   On ne passe pas par `importerDepuisBackup({})` : elle appelle
    //   `_sauvegarder()` et recréerait les deux clés effacées, vides.
    QuasiGrosParisService.instance.viderMemoirePourResetComplet();
    // ★ B5c : même défaut pour les badges. Le disque est effacé, mais
    //   `_debloques` restait peuplé en RAM. `_sauvegarder()` écrivant la map
    //   ENTIÈRE (l.203), le prochain `debloquer()` — déclenché par le bouton
    //   « Analyser la journée » — réécrivait tous les anciens badges avec
    //   leurs dates d'origine, annulant le reset.
    //   Contrairement aux étapes 1 et 2, aucun flag `_charge` à réarmer :
    //   `init()` n'est appelé qu'au démarrage (main.dart:73).
    IaBadgesService.instance.viderMemoirePourResetComplet();
    // ★ B5c : idem pour les préférences utilisateur. Le disque est effacé,
    //   mais `_prefs` gardait les habitudes détectées (hippodrome favori,
    //   mise habituelle, suggestions de mise), affichées par 3 widgets.
    //   Contrairement aux étapes 1 à 3, ce service ne fusionne jamais avec
    //   l'ancien état : `_sauvegarder()` n'a qu'un appelant, qui remplace
    //   `_prefs` par un recalcul complet. Pas de résurrection disque possible.
    IaUserPrefsService.instance.viderMemoirePourResetComplet();
    // ★ B5c-RDR-01-b — même défaut, mesuré cette fois : le disque est effacé
    //   (108 clés fixes + balayage dynamique R01-a), mais DEUX caches RAM
    //   conservaient l'état d'AVANT le reset et le réservaient à l'UI.
    //
    //   • DataRefreshService : `_reunions` gardait les réunions
    //     (V31 R01-H : `lieu=RAM-SURVIT` avant ET après reset), et
    //     `_partantsParCourse` / `_nonPartantsNotifies` / `_lastRefresh` /
    //     `_lastError` restaient peuplés. `_lastError` était affiché
    //     directement par l'UI : une erreur d'avant le reset serait restée
    //     visible sans cause.
    //   • ZoneTurfService : `_cache` / `_cacheTime` (statiques, 15 min)
    //     réservaient les réunions d'avant le reset au chemin des écrans,
    //     qui appelle `chargerProgramme()` SANS `forceRefresh`
    //     (V31b R01-N : `reunions=1 appelsRéseau=0`).
    //
    //   ★ B5c-RDR-01-c — LE VIDAGE DATAREFRESH N'EST PLUS ICI.
    //     Il a été DÉPLACÉ dans `DataRefreshService.executerResetComplet()`,
    //     dont le `finally` s'exécute avant la réouverture de la barrière.
    //     Un appel ici serait non seulement redondant, mais TROMPEUR : il
    //     laisserait croire que la protection vient de l'ordre des appels de
    //     `BackupService`, alors qu'elle vient de la barrière du service.
    //     C'est le même raisonnement que R-DR-05 pour EloService.
    //
    //   La purge ZoneTurf, elle, RESTE ICI : ce cache statique n'a pas de
    //   barrière (aucune écriture disque), il n'a donc rien à drainer.
    ZoneTurfService.viderCachePourResetComplet();

    // ★ CHANTIER 56 / LOT 3 / É9 — SOURCE COMMUNE DES PROJECTIONS.
    //
    //   Même raisonnement que pour les caches ci-dessus : la source commune
    //   garde en RAM la projection complète de chaque course. Sans ce vidage,
    //   un écran rouvrirait APRÈS le reset une projection calculée sur l'état
    //   d'AVANT — exactement la résurrection que B5c-RDR-01-b a mesurée sur
    //   `DataRefreshService` et `ZoneTurfService`.
    //
    //   ⚠️ Ce vidage n'efface AUCUNE donnée persistée : la source ne détient
    //      que des objets immuables en mémoire. Les tables `c56_*` et les
    //      compositions nominatives sont HORS du périmètre du reset, et le
    //      restent.
    SourceProjections.instance.invaliderTout();

    // ★ R21 tour 4 — EFFACEMENT DU STOCKAGE NATIF DU WIDGET (décision validée).
    //
    //   POURQUOI ICI : après la boucle des clés EST un emplacement correct,
    //   contrairement aux cas R-DR-01-b/c — ces services-là ont des écritures
    //   ou des caches RAM qui pouvaient RÉSUSCITER les clés effacées, donc il
    //   fallait encadrer l'effacement. Ici il n'y a AUCUNE écriture différée :
    //   le fichier `RacePredictorWidgetData` n'est écrit que par le canal
    //   `updateWidget`, sur action d'un rafraîchissement ou d'un événement de
    //   l'UI. Effacer après la boucle est donc suffisant, et le faire DANS la
    //   boucle serait impossible (la clé n'appartient pas au fichier de
    //   `shared_preferences`).
    //
    //   ORDRE RELATIF : ce nettoyage est le DERNIER, après le vidage de tous
    //   les caches RAM. Ainsi aucun `WidgetService.updateFromReunions()` ne
    //   peut être déclenché entre l'effacement du fichier natif et la fin du
    //   reset pour le repeupler avec l'état aboli.
    //
    //   ÉCHEC NON MASQUÉ : on n'avale pas l'erreur silencieusement. Un échec
    //   laisse le widget afficher d'anciennes données — l'utilisateur doit
    //   pouvoir le constater, et le diagnostic doit le tracer.
    final bool widgetEfface = await _effacerStockageWidgetNatif();
    if (!widgetEfface) {
      debugPrint('[Backup] ⚠️ Widget natif NON effacé — il peut afficher '
          'des données antérieures au reset (canal indisponible ou échec natif)');
    }

    if (kDebugMode) {
      debugPrint('[Backup] Reinitialisation complete '
          '(${_toutesLesCles.length} cles effacees, '
          'widget natif ${widgetEfface ? "efface" : "NON efface"}) '
          '— archive historique préservée (décision reportée à E4)');
    }

    // ★ AUD5-A02 — LE FAIT EST ACQUIS ICI, ET NULLE PART AVANT.
    //   Toute la chaîne d'effacement (AlertService > IaMemoryService >
    //   EloService > DataRefreshService > boucle des clés > file native de
    //   notifications > vidages RAM > stockage du widget) a abouti. C'est
    //   seulement à partir de cette ligne que l'état antérieur peut être
    //   déclaré ABOLI — et pas une ligne plus tôt.
    effacementEffectue = true;

      // ══════════════════════════════════════════════════════════════════
      //  ★ AUD3-A01 / AUD5-A01 — 3. RÉARMEMENT APRÈS LE RESET.
      //
      //  ── POURQUOI SI TARD, ET PAS AVANT ────────────────────────────────
      //
      //  Réarmer avant la fin de l'effacement armerait des minuteurs qui
      //  clôtureraient sur un état en cours d'effacement. Le réarmement est
      //  donc le DERNIER acte.
      //
      //  ⚠️ CORRECTION DE MESURE : ce commentaire affirmait auparavant que le
      //     réarmement s'exécutait « encore SOUS la période critique ». C'est
      //     FAUX depuis le retrait de la suspension globale (interblocage
      //     V27-2/V27-3) : il n'y a aucune période critique ouverte ici. Ce qui
      //     protège la première clôture d'un minuteur réarmé, c'est que
      //     `AlertService` a refermé SA barrière et rendu la main — et que le
      //     réarmement a lieu APRÈS l'effacement complet.
      //
      //  ── POURQUOI LA RÉACTIVATION EST DANS UN `finally` ──────────────────
      //
      //  Un échec d'effacement partiel (`StateError` des clés refusées) ne
      //  doit pas laisser le déclencheur MUET : la surveillance T−10 doit
      //  reprendre son devoir. La réactivation est donc INCONDITIONNELLE, et
      //  c'est le même motif que les barrières de
      //  `AlertService` / `IaMemoryService` / `EloService` / `DataRefreshService`.
      //
      //  ⚠️ `reparer()` ne lève JAMAIS une suspension durable (ARB-40 §3) :
      //     refermer la période ne peut donc pas « réparer » un état
      //     incohérent. Et un jeton périmé est sans effet (ARB-40 §5).
      //
      //  ⚠️ Si `rearmer()` refuse (programme vide, suspension durable), la
      //     porte du raccordement RESTE FERMÉE. C'est voulu : mieux vaut un
      //     déclencheur muet qu'un déclencheur armé sur un état non vérifié.
      //     `retourPremierPlan()` ne l'ouvrira pas non plus — seule la
      //     réactivation conditionnelle le fait.
      // ══════════════════════════════════════════════════════════════════
    } finally {
      // ★ AUD5-A02 — GÉNÉRATION DE DONNÉES : APRÈS l'effacement, AVANT le
      //   réarmement. Une seule ligne de métadonnée dans `meta` (table de la
      //   v1) : aucune table `c56_*` n'est purgée, aucun schéma n'est touché.
      //   C'est ce fait — et non une comparaison de dates — qui rend une
      //   référence antérieure au reset INEXPLOITABLE, tout en laissant
      //   intacte une référence née APRÈS le reset.
      //
      // ⚠️ CONDITIONNÉE À L'EFFACEMENT RÉEL (contre-épreuve R12). Un reset
      //   REFUSÉ (clôture T−10 encore ENGAGÉE) n'a rien effacé : il ne doit
      //   donc RIEN abolir. Poser la génération sur un refus rendrait
      //   inexploitables des références T₀ parfaitement valides, au nom d'un
      //   effacement qui n'a pas eu lieu.
      if (effacementEffectue) {
        await _poserGenerationDonnees();
        // ★★ G.69 — ANOMALIE 6 (A6-6) : L'ÉTAT EN MÉMOIRE DU DÉCLENCHEUR DE
        //    RECALIBRATION EST RENDU À CE QUE LE STOCKAGE CONTIENT — c'est-à-dire
        //    À RIEN, la clé venant d'être effacée. Sans cela, le gestionnaire
        //    conservait ses `clesVues` et son `empreinteCorpus` d'avant le reset,
        //    et la première recalibration légitime après effacement ne partait
        //    jamais (`corpusInchange` sur un corpus dont l'empreinte ne
        //    correspondait plus à rien).
        //
        //    ⚠️ APRÈS `_poserGenerationDonnees()`, et non avant : la génération
        //       est le fait acquis de l'effacement. Un rechargement antérieur
        //       relirait un stockage en cours d'abolition.
        await _rechargerDeclencheurApresOperation('réinitialisation complète');
      } else if (kDebugMode) {
        debugPrint('[Backup] Génération de données NON posée : le reset a été '
            'REFUSÉ, aucun effacement n\'a eu lieu — rien n\'est aboli.');
      }
      if (rearmer != null) {
        final bool rearme = await rearmer();
        if (kDebugMode) {
          debugPrint('[Backup] Déclencheur T−10 ${rearme ? "RÉARMÉ" : "NON réarmé"} '
              'après reset');
        }
      }
    }
  }

  /// Efface le fichier `RacePredictorWidgetData`, c'est-à-dire l'espace de
  /// stockage RÉELLEMENT lu par `RacePredictorWidget.kt`.
  ///
  /// Réutilise le canal MethodChannel existant (`.../widget`, handler
  /// `effacerWidgetData` ajouté à `MainActivity`). Aucun service, aucun
  /// stockage, aucun processus nouveau.
  ///
  /// Rend `true` si le natif a CONFIRMÉ l'effacement, `false` sinon. Sur une
  /// plateforme sans natif (web, test unitaire), rend `false` : l'appelant
  /// trace l'absence de confirmation plutôt que de la présenter comme un succès.
  static const MethodChannel _canalWidget =
      MethodChannel('com.racepredictor.predict/widget');

  Future<bool> _effacerStockageWidgetNatif() async {
    try {
      final Object? reponse =
          await _canalWidget.invokeMethod<Object?>('effacerWidgetData');
      return reponse == true;
    } catch (e) {
      debugPrint('[Backup] widget natif : effacement impossible ($e)');
      return false;
    }
  }

  /// Efface uniquement les paris utilisateur (conserve la memoire IA)
  Future<void> reinitialiserParis() async {
    final prefs = await SharedPreferences.getInstance();
    // ★ AUDIT 24/12 — n°23 : booléen de chaque `remove` CONSULTÉ (même contrat
    //   que `reinitialiserIA`/`reinitialiserComplet` : refus remonté, jamais
    //   un reset partiel annoncé comme réussi). Aucune clé, aucun ordre change.
    await _retirerClesOuSignaler(prefs, _keysParis, 'reinitialiserParis');
    if (kDebugMode) {
      debugPrint(
          '[Backup] Paris reinitialises (${_keysParis.length} cles effacees)');
    }
  }

  /// Efface uniquement les alertes
  Future<void> reinitialiserAlertes() async {
    final prefs = await SharedPreferences.getInstance();
    // ★ B5c R-13 : la file de notifications natives fait partie des données
    //   d'alertes. Elle est traitée ici en plus de `reinitialiserComplet()`.
    //
    // ★ AUDIT 24/12 — n°24 : booléen de chaque `remove` CONSULTÉ. Un refus
    //   laissait survivre alertes et notifications en attente pendant que le
    //   reset s'annonçait réussi (risque de ré-émission d'anciennes
    //   notifications). Le refus est désormais porté par l'exception.
    await _retirerClesOuSignaler(prefs,
        [..._keysAlertes, ..._keysNotificationsEnAttente], 'reinitialiserAlertes');
    if (kDebugMode) {
      debugPrint('[Backup] Alertes reinitialisees '
          '(${_keysAlertes.length + _keysNotificationsEnAttente.length} '
          'cles effacees)');
    }
  }
}

// ── Resume PoidsIndices pour l'affichage ─────────────────────────────────────

class PoidsIndicesResume {
  final double criteres; // Poids du score multicriteres (0-1)
  final double confiance; // Poids de la confiance IA (0-1)
  final double reussite; // Poids du taux de reussite historique (0-1)

  const PoidsIndicesResume({
    required this.criteres,
    required this.confiance,
    required this.reussite,
  });

  String get resume => 'Criteres:${(criteres * 100).toStringAsFixed(0)}% '
      'Confiance:${(confiance * 100).toStringAsFixed(0)}% '
      'Reussite:${(reussite * 100).toStringAsFixed(0)}%';
}

// ── Resultats Export ─────────────────────────────────────────────────────────

class ExportResult {
  final bool succes;
  final String? filePath;
  final String? fileName;
  final int tailleOctets;
  final String? erreur;

  /// ★ A7 (3.3-C11) — AVERTISSEMENTS NON BLOQUANTS.
  ///
  /// Un export peut RÉUSSIR tout en étant INCOMPLET : un groupe a pu être
  /// omis par refus explicite (registre ELO divergent, lecture impossible).
  /// Sans ce champ, `succes == true` était le SEUL signal, et il ne dit
  /// qu'une chose : « le fichier a été écrit ».
  ///
  /// ⚠️ CE CHAMP N'EST **PAS** UN CANAL D'ERREUR.
  ///   • `erreur` reste réservé à l'ÉCHEC TOTAL (`succes == false`) ;
  ///   • `avertissements` accompagne un `succes == true` et signale ce qui
  ///     manque dans le fichier produit.
  ///   Les confondre afficherait une erreur rouge sur une sauvegarde réussie.
  ///
  /// Liste VIDE par défaut : tout appelant historique obtient `[]` sans
  /// changer une ligne. Aucun constructeur existant n'est cassé.
  final List<String> avertissements;

  /// ★ A7 (3.3-C12) — ÉTAT DE L'OUVERTURE DU MENU DE PARTAGE.
  ///
  /// ⚠️ POURQUOI CE CHAMP EXISTE
  ///   Une sauvegarde partielle (avertissement ELO) et un échec d'OUVERTURE du
  ///   menu de partage produisent tous deux des `avertissements`. Sans un
  ///   marqueur distinct, l'interface ne peut pas savoir si elle peut dire
  ///   « le menu de partage a été ouvert » — et elle l'affirmait à tort.
  ///   Distinguer les deux par le TEXTE de l'avertissement serait fragile :
  ///   un changement de formulation casserait silencieusement l'affichage.
  ///
  /// Valeurs :
  ///   • `null`  → sans objet : le parcours n'ouvre pas de menu de partage
  ///               (téléchargement sur l'appareil, export seul) ;
  ///   • `true`  → le menu natif a été SOLLICITÉ sans lever ;
  ///   • `false` → l'ouverture du menu a LEVÉ. Le fichier existe néanmoins.
  ///
  /// ⚠️ `true` ne prouve AUCUN envoi : `SharePlus.share` rend la main quand le
  ///    menu a été sollicité, pas quand un destinataire a reçu le fichier.
  ///
  /// Défaut `null` : aucun appelant historique n'est affecté.
  final bool? partageOuvert;

  ExportResult({
    required this.succes,
    this.filePath,
    this.fileName,
    this.tailleOctets = 0,
    this.erreur,
    this.avertissements = const <String>[],
    this.partageOuvert,
  });

  /// Vrai si le fichier a été écrit ET qu'aucun groupe n'a été omis.
  ///
  /// Distinct de [succes] : `succes` décrit l'écriture du fichier,
  /// [complet] décrit son CONTENU. Un export partiel est `succes == true`
  /// et `complet == false`.
  bool get complet => succes && avertissements.isEmpty;

  String get tailleLisible {
    if (tailleOctets < 1024) return '$tailleOctets o';
    if (tailleOctets < 1024 * 1024) {
      return '${(tailleOctets / 1024).toStringAsFixed(1)} Ko';
    }
    return '${(tailleOctets / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }
}

// ── Resultats Import ─────────────────────────────────────────────────────────

class ImportResult {
  final bool succes;
  final int nbClesRestaurees;
  final int nbParis; // Nombre reel de paris restaures
  final int nbPronosticsIA; // Nombre reel de pronostics IA restaures
  final int nbIA; // Nombre de cles IA restaurees
  final int nbAlertes; // Nombre reel d'alertes restaurees
  final int nbAlertesCles; // Nombre de cles alertes restaurees
  final int nbWidget; // Nombre de cles widget restaurees
  final int nbConfigIA; // Nombre de cles config IA restaurees
  final int nbProfil; // Nombre de cles profil restaurees
  final DateTime? dateBackup;
  final String version;
  final String? erreur;

  // ── ★ A7 (3.2) — VOLET ELO ────────────────────────────────────────────────
  // Avant 3.2, la restauration ELO etait un `await` MUET : l'etat rendu par
  // `EloService.importerDepuisBackup()` etait JETE, et le tampon « ELO
  // restaure » s'imprimait INCONDITIONNELLEMENT — y compris quand le stockage
  // avait repondu `false`. Ces deux champs sont la seule trace lisible de ce
  // qui s'est reellement passe. Ils ne modifient NI `succes`, NI
  // `nbClesRestaurees`, NI aucun autre groupe de restauration.

  /// Nombre de ratings ELO **charges en memoire (RAM)** depuis la sauvegarde.
  ///
  /// ⚠️ Ce nombre ne prouve AUCUNE persistance physique : il compte ce que
  /// [EloService] detient en RAM apres l'import, pas ce qui est ecrit sur le
  /// disque. Vaut 0 si la sauvegarde ne contenait pas de volet ELO.
  final int nbEloRestaures;

  /// Avertissement sur le resultat REEL du volet ELO.
  /// `null` = persistance CONFIRMEE, ou aucun volet ELO dans la sauvegarde.
  ///
  /// Non nul dans deux familles de cas, qu'il ne faut jamais confondre :
  ///  - persistance **NON CONFIRMEE** (`setString` a repondu `false`, ou a
  ///    leve une exception) — l'etat du stockage n'est alors PAS conclu, et
  ///    il n'est surtout PAS prouve inchange ;
  ///  - ecriture **ABANDONNEE** par un reset complet concurrent — aucune
  ///    ecriture n'a ete tentee.
  ///
  /// Ce champ ne doit JAMAIS etre lu comme « rien n'a change sur le disque ».
  final String? avertissementElo;

  // ── ★ ARB-28 §6 / ARB-29 §3 — VOLET RESYNCHRONISATION DES MEMOIRES RAM ───
  //
  // Le stockage persistant a ete remplace avec succes, MAIS les services ne
  // sont pas necessairement parvenus a relire le nouvel etat. MESURE : les
  // `init()` de Badges et UserPrefs avalent leurs exceptions, donc un echec
  // de relecture etait INVISIBLE.
  //
  // Non nul = au moins un service n'a pas pu etre resynchronise. Les donnees
  // persistantes restent, elles, dans l'etat restaure : ce champ ne dit PAS
  // que la restauration a echoue, il dit que la MEMOIRE n'est pas encore en
  // accord avec elle. `succes` reste donc inchange — annuler une restauration
  // reussie a cause d'une memoire en retard detruirait un etat sain.
  final String? avertissementMemoire;

  /// Vrai si toutes les memoires visees ont ete resynchronisees SANS echec.
  ///
  /// ★ ARB-32 §4 — NE PAS CONFONDRE UN AVERTISSEMENT AVEC UN ECHEC.
  ///
  ///   Une premiere version derivait ce getter de `avertissementMemoire ==
  ///   null`. Comme les avertissements (ex. `ia_date_installation` absente)
  ///   sont desormais propages dans ce meme champ, un simple avertissement
  ///   aurait fait repondre `false` a « memoire resynchronisee » sur une
  ///   restauration parfaitement saine.
  ///
  ///   Les deux notions sont donc SEPAREES : ce getter dit si un service a
  ///   ECHOUE ; les avertissements restent lisibles dans
  ///   `avertissementMemoire` et dans `avertissementsMemoire`.
  bool get memoireResynchronisee => !_memoireEnEchec;

  // ── ★ ARB-40 — VOlet INTÉGRITÉ : CE QUE L'OPÉRATION LAISSE DERRIÈRE ELLE ──
  //
  //  ⚠️ POURQUOI `succes` NE SUFFIT PAS, ET POURQUOI LA PROTECTION NE PEUT PAS
  //     SE DÉDUIRE DE CE SEUL BOOLÉEN :
  //
  //    `succes == false` recouvre QUATRE situations que le code doit
  //    distinguer pour décider s'il a le droit de rendre la main à
  //    l'application (ARB-40 §1) :
  //      · contenu illisible ou conteneur altéré → RIEN n'a été touché ;
  //      · instantané impossible                → RIEN n'a été touché ;
  //      · échec + retour arrière réussi        → état antérieur rétabli ;
  //      · échec + retour arrière ÉCHOUÉ        → état MIXTE, intégrité
  //                                               indéterminée.
  //    Condamner l'application sur les deux premières serait une faute : un
  //    fichier simplement invalide figerait l'application à vie.
  //
  //    La distinction est donc portée par `_issueIntegrite`, alimentée par le
  //    restaurateur lui-même, jamais devinée ici.
  final IssueIntegrite _issueIntegrite;

  /// Issue d'intégrité de l'opération. Voir [IssueIntegrite].
  IssueIntegrite get issueIntegrite => _issueIntegrite;

  /// Vrai si l'opération n'a touché à AUCUNE donnée.
  bool get issueRefusAvantEcriture =>
      _issueIntegrite == IssueIntegrite.refusAvantEcriture;

  /// Vrai si l'état laissé derrière est sain ET en accord avec la mémoire.
  ///
  /// ⚠️ CRITÈRE, ET IL EST VOLONTAIREMENT RESTRICTIF : les données doivent
  ///    être soit intactes (refus avant écriture), soit rétablies (retour
  ///    arrière réussi), soit appliquées ET resynchronisées. Tout le reste —
  ///    y compris une restauration persistante réussie dont la mémoire n'a pas
  ///    suivi — n'autorise pas la reprise normale (ARB-40 §4).
  bool get integriteSaine {
    switch (_issueIntegrite) {
      case IssueIntegrite.refusAvantEcriture:
        return true;
      case IssueIntegrite.defait:
        // État antérieur rétabli. La mémoire doit elle aussi avoir suivi :
        // après un retour arrière, elle portait encore les valeurs écrites
        // puis défaites, et c'est un défaut MESURÉ (cf. groupe I).
        return memoireResynchronisee;
      case IssueIntegrite.applique:
        return memoireResynchronisee;
      case IssueIntegrite.integriteIndeterminee:
        return false;
      case IssueIntegrite.retourArriereEchoue:
        // ★ ARB-40 §1 — un état mixte CARACTÉRISÉ n'est jamais sain, quelle que
        //   soit la mémoire : il reste des écritures appliquées et non défaites.
        return false;
    }
  }

  /// ★ ARB-40 §1 — L'ÉCHEC VIENT-IL DU RETOUR ARRIÈRE LUI-MÊME ?
  ///
  /// ⚠️ DISTINCT DE [integriteSaine], ET C'EST LE POINT : les deux situations
  ///    dangereuses ne se démontrent pas de la même façon.
  ///      · retour arrière ÉCHOUÉ        → cause CARACTÉRISÉE (`true` ici) ;
  ///      · intégrité non qualifiée      → `false` ici, `false` en santé aussi.
  ///    Un test qui ne lirait que `integriteSaine` ne pourrait pas distinguer
  ///    « le rollback a échoué » de « l'état n'a pas pu être qualifié ».
  bool get echecRetourArriere =>
      _issueIntegrite == IssueIntegrite.retourArriereEchoue;

  /// ★ ARB-40 §4 — LA MÉMOIRE A-T-ELLE ÉCHOUÉ, ALORS QUE LA PERSISTANCE EST
  /// SAINE ?
  ///
  /// C'est la situation exacte de l'exigence « la validation définitive ne doit
  /// pas intervenir avant la confirmation de la cohérence requise » : les
  /// données ont été appliquées, mais un service n'a pas pu les relire. Elle
  /// n'est ni un échec de restauration, ni un succès — c'est une validation
  /// DIFFÉRÉE.
  bool get echecResynchronisation =>
      _issueIntegrite == IssueIntegrite.applique && _memoireEnEchec;

  /// Vrai si une suspension durable est active APRÈS cette opération.
  ///
  /// ⚠️ Ce champ est renseigné par `BackupService`, APRÈS la décision de
  ///    protection. Il n'est jamais déduit par l'appelant : une valeur
  ///    supposée serait exactement le genre de faux succès qu'ARB-40 interdit.
  final bool protectionMaintenue;

  /// Copie avec le verdict de protection renseigné.
  ///
  /// Sert à publier un résultat dont TOUS les champs mesurés sont conservés :
  /// seule la décision de protection est ajoutée.
  ImportResult copieAvecProtection({required bool protectionMaintenue}) =>
      ImportResult(
        succes: succes,
        nbClesRestaurees: nbClesRestaurees,
        nbParis: nbParis,
        nbPronosticsIA: nbPronosticsIA,
        nbIA: nbIA,
        nbAlertes: nbAlertes,
        nbAlertesCles: nbAlertesCles,
        nbWidget: nbWidget,
        nbConfigIA: nbConfigIA,
        nbProfil: nbProfil,
        dateBackup: dateBackup,
        version: version,
        erreur: erreur,
        nbEloRestaures: nbEloRestaures,
        avertissementElo: avertissementElo,
        avertissementMemoire: avertissementMemoire,
        avertissementsMemoire: avertissementsMemoire,
        memoireEnEchec: _memoireEnEchec,
        issueIntegrite: _issueIntegrite,
        protectionMaintenue: protectionMaintenue,
      );

  /// Avertissements non bloquants (donnee legitimement absente, etc.).
  final List<String> avertissementsMemoire;

  final bool _memoireEnEchec;

  ImportResult({
    required this.succes,
    this.nbClesRestaurees = 0,
    this.nbParis = 0,
    this.nbPronosticsIA = 0,
    this.nbIA = 0,
    this.nbAlertes = 0,
    this.nbAlertesCles = 0,
    this.nbWidget = 0,
    this.nbConfigIA = 0,
    this.nbProfil = 0,
    this.dateBackup,
    this.version = '?',
    this.erreur,
    this.nbEloRestaures = 0,
    this.avertissementElo,
    this.avertissementMemoire,
    this.avertissementsMemoire = const <String>[],
    bool memoireEnEchec = false,
    IssueIntegrite issueIntegrite = IssueIntegrite.refusAvantEcriture,
    this.protectionMaintenue = false,
  })  : _memoireEnEchec = memoireEnEchec,
        _issueIntegrite = issueIntegrite;

  String get dateBackupLisible {
    if (dateBackup == null) return 'inconnue';
    final d = dateBackup!;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} a ${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';
  }

  /// Resume lisible du resultat de l'import
  String get resumeRestauration {
    if (!succes) return 'Echec : ${erreur ?? 'Erreur inconnue'}';
    final parts = <String>[];
    if (nbParis > 0) parts.add('$nbParis paris');
    if (nbPronosticsIA > 0) parts.add('$nbPronosticsIA pronostics IA');
    if (nbIA > 0) parts.add('$nbIA cles IA');
    if (nbAlertes > 0) parts.add('$nbAlertes alertes');
    if (nbWidget > 0) parts.add('widget');
    if (nbProfil > 0) parts.add('profil');
    return 'Restaure : ${parts.isEmpty ? '$nbClesRestaurees cles' : parts.join(', ')}';
  }
}

// ── Informations sur le backup actuel ────────────────────────────────────────

class BackupInfo {
  // Volume de donnees
  final int tailleOctets;
  final int nbParis;
  final int nbPronostics;
  final int nbJournal;
  final int nbRapports;

  // Alertes
  final int nbAlertes;
  final int nbCoursesTrack;

  // IA
  final bool iaApprise;
  final int nbAjustements;
  final Map<String, double>
      poidsActuels; // 19 critères adaptatifs (v10.x : +mouvCote, +placeDepart)
  final PoidsIndicesResume? poidsIndices; // Indices criteres/confiance/reussite
  final bool aSeuilsAdaptatifs;
  final int nbTypesPrecision;
  /// ★★ MANDAT 23/12 (suite) — §4.3 : `null` = donnée INDISPONIBLE (aucune
  ///   source fiable : agrégat identifié périmé ET aucune ventilation valide).
  ///   Un `null` n'est JAMAIS un zéro : il ne peut pas être confondu avec une
  ///   base réellement vide.
  final int? nbStatsTypes;
  final int nbStatsLabels; // ★ v9.0 : Stats par label IA

  // Profil
  final String? gmail;
  final String? nomProfil;

  // Config Fusion — CHAMPS RETIRÉS (BL1-A16)
  //
  //   Ils décrivaient une configuration produite par un module supprimé et
  //   n'étaient lus par AUCUNE interface. Les 4 clés `fusion_poids_*` restent
  //   collectées et restaurées : c'est la COMPATIBILITÉ DE SAUVEGARDE qui est
  //   préservée, pas l'affichage d'un module qui n'existe plus.

  // Widget
  final bool aWidget;
  final String? widgetUpdatedAt;

  /// ★ MANDAT 23/12 — anomalies de lecture rencontrées par `obtenirInfos()`.
  ///
  ///   Vide = toutes les clés ont été lues dans le type attendu. Non vide =
  ///   une valeur n'était pas du type attendu (elle n'est alors PAS comptée)
  ///   ou la lecture a échoué : l'information est SIGNALÉE au consommateur au
  ///   lieu d'être masquée par un zéro. Un zéro accompagné d'une anomalie
  ///   n'est donc jamais confondu avec une base réellement vide.
  final List<String> anomaliesLecture;

  bool get aAnomalieLecture => anomaliesLecture.isNotEmpty;

  BackupInfo({
    required this.tailleOctets,
    required this.nbParis,
    required this.nbPronostics,
    required this.nbJournal,
    required this.nbRapports,
    required this.nbAlertes,
    this.nbCoursesTrack = 0,
    this.iaApprise = false,
    this.nbAjustements = 0,
    this.poidsActuels = const {},
    this.poidsIndices,
    this.aSeuilsAdaptatifs = false,
    this.nbTypesPrecision = 0,
    this.nbStatsTypes,
    this.nbStatsLabels = 0, // ★ v9.0
    this.gmail,
    this.nomProfil,
    this.aWidget = false,
    this.widgetUpdatedAt,
    this.anomaliesLecture = const <String>[],
  });

  String get tailleLisible {
    if (tailleOctets < 1024) return '$tailleOctets o';
    if (tailleOctets < 1024 * 1024) {
      return '${(tailleOctets / 1024).toStringAsFixed(1)} Ko';
    }
    return '${(tailleOctets / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  /// Pourcentage de couverture (indicateur sante du backup)
  /// Compte les 10 categories principales presentant des donnees
  int get couverturePct {
    int couvert = 0;
    if (nbPronostics > 0) couvert++; // Pronostics IA
    if (nbJournal > 0) couvert++; // Journal gradient
    if (nbRapports > 0) couvert++; // Rapports journaliers
    if (nbParis > 0) couvert++; // Paris utilisateur
    if (nbAlertes > 0) couvert++; // Alertes
    if (iaApprise) couvert++; // IA a appris (poids ajustes)
    if (aSeuilsAdaptatifs) couvert++; // Seuils adaptatifs
    if (gmail != null) couvert++; // Profil Gmail
    if (aWidget) couvert++; // Widget Android
    return couvert * 10; // /10 categories = %
  }

  /// Description des poids IA pour l'UI
  String get resumePoidsIA {
    if (poidsActuels.isEmpty) return 'IA non initialisee';
    final parts = <String>[];
    void ajouter(String key, String label) {
      final v = poidsActuels[key];
      if (v != null) parts.add('$label:${(v * 100).toStringAsFixed(0)}%');
    }

    ajouter('forme', 'Forme');
    ajouter('cote', 'Cote');
    ajouter('gains', 'Gains');
    ajouter('jockey', 'Jockey');
    ajouter('hippo', 'Hippo');
    return parts.join(' | ');
  }
}
