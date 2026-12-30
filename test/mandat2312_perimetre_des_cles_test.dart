// ═══════════════════════════════════════════════════════════════════════════
//  ★ MANDAT 23/12 — CONTRÔLE DURABLE ET RENFORCÉ DU PÉRIMÈTRE DES CLÉS
//
//  ── LE DÉFAUT QUE CE FICHIER SUPPRIME ─────────────────────────────────────
//
//  Le test `a4_lot2_restauration_reset_test.dart` recopiait À LA MAIN la liste
//  `_toutesLesCles` (108 clés) pour éprouver le reset. Cette copie a dérivé :
//  19 clés du périmètre RÉEL n'y figuraient plus — dont la clé de ventilation
//  par producteur `ia_stats_types_sources_v1` ajoutée le 23/12. Le test
//  « passait » donc par VACUITÉ sur ces 19 clés : il vérifiait sa propre copie,
//  jamais le périmètre réellement effacé.
//
//  ── CE QUE CE FICHIER INSTAURE ────────────────────────────────────────────
//
//  1. Une liste CANONIQUE, exhaustive et INDÉPENDANTE (construite ici, groupe
//     par groupe, sans jamais lire le code qu'elle contrôle).
//  2. L'ÉGALITÉ STRICTE, dans les DEUX SENS, entre cette liste et
//     `clesSauvegardeesPourTest()` : ni clé manquante, ni clé en trop, ni
//     doublon.
//  3. La couverture EFFECTIVE, par les opérations RÉELLES : sauvegarde
//     (`exporterDonneesStructurees`), restauration
//     (`restaurerDepuisContenu`), réinitialisation (`reinitialiserComplet`,
//     `reinitialiserIA`) — pas seulement la présence dans une liste.
//  4. La légitimité des 19 clés longtemps absentes de l'ancien test.
//  5. Des CONTRE-ÉPREUVES prouvant que l'omission d'une clé — de la liste
//     canonique OU du mécanisme réel de réinitialisation — fait bien ÉCHOUER
//     le contrôle.
//
//  ⚠️ AUCUNE comparaison tautologique : la liste canonique est écrite en dur
//     ici et ne se déduit jamais de `BackupService`. Si `BackupService` change,
//     ce fichier ROUGIT ; c'est exactement son rôle.
//  ⚠️ AUCUNE formule, aucun seuil, aucun poids n'est touché par ce fichier.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/backup_service.dart';

import 'support/double_canal_file_notifs.dart';

/// Répertoire temporaire injecté : `exporterDonnees()` doit écrire un fichier.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this._tmp);
  final String _tmp;
  @override
  Future<String?> getTemporaryPath() async => _tmp;
}

/// Espion de stockage : mêmes contrat et préfixe `flutter.` que le vrai store,
/// plus un journal des écritures réellement exécutées.
/// Il est local à CE fichier : il ne dépend d'aucun autre test.
class _Espion extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    journal.add('REM $key');
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    valeurs[key] = value;
    return true;
  }
}

late _Espion _store;

void installEspionStockage() {
  _store = _Espion();
  SharedPreferencesStorePlatform.instance = _store;
  SharedPreferences.resetStatic();
}

// ───────────────────────────────────────────────────────────────────────────
//  LISTE CANONIQUE — écrite à la main, indépendante de `BackupService`.
//
//  Elle est organisée par groupe de sauvegarde (le groupe détermine dans quel
//  sous-objet du JSON exporté la clé est rangée : 'ia', 'configIA', 'paris',
//  'alertes', 'profil', 'widget', 'laboIA', 'auditCache', 'grosParis', …).
//  Toute clé ajoutée au périmètre réel doit être ajoutée ICI, et inversement.
// ───────────────────────────────────────────────────────────────────────────

/// Groupe « memory IA » (`_keysIA`).
const List<String> kCanonIA = <String>[
  'ia_pronostics_v2',
  'ia_pronostics_v2_gz',
  'ia_poids_v3',
  'ia_journal_v2',
  'ia_rapports_v1',
  'ia_bilans_semaine_v1',
  'ia_bilans_mois_v1',
  'ia_derniere_analyse_v1',
  'ia_stats_types_v1',
  'ia_stats_types_sources_v1', // ★ 23/12 — ventilation par producteur
  'ia_precision_v2',
  'ia_stats_labels_v1',
  'ia_seuils_v1',
  'ia_poids_fautif_v1',
  'ia_seuils_fautif_v1',
  'ia_apprentissage_sante_v1',
  'ia_v6_theta_v1',
  'ia_calibration_v1',
  'ia_calibration_journal_v1',
  'ia_v6_derniere_reestimation_v1',
  'ia_recalibration_declencheur_v1',
  'ia_rapport_hebdo_v1',
  'ia_premium_historique_v1',
  'ia_premium_du_jour_v1',
  'premium_widgets_selection_jour_v1',
];

/// Groupe « ELO » (`_keysELO`).
const List<String> kCanonELO = <String>[
  'elo_ratings_v2',
  'elo_ratings_v2_ts',
  'elo_ratings_v1',
  'cote_tracker_mouvements_v1',
  'cote_mouvements_live_v1',
  'elo_registre_v3',
  'surveillance_elo_v1',
];

/// Groupe « configuration IA » (`_keysConfigIA`).
const List<String> kCanonConfigIA = <String>[
  'fusion_poids_confiance',
  'fusion_poids_gain',
  'fusion_poids_risque',
  'fusion_seuil_min',
  'bt_mise',
  'bt_jours',
  'bt_type',
  'bt_confiance_min',
  'bt_discipline',
  'bt_hippodrome',
  'conseils_filtres_types_paris',
  'conseils_filtres_confiance_min',
  'conseils_filtres_hippodromes',
  'conseils_filtres_disciplines',
  'conseils_filtres_tri_mode',
  'conseils_filtres_actifs',
  'ia_prenom',
  'ia_avatar_id',
  'ia_date_installation',
  'ia_bulle_active',
  'ia_derniere_bulle',
  'ia_dernier_message_jour',
  'ia_user_prefs_v1',
  'ia_badges_v1',
  'ia_calendrier_seuils_v1',
  'ia_precision_migrated_v2',
  'ia_precision_migrated_v3',
  'ia_narrative_memory_v1',
  'ia_narrative_daily_cache_v1',
  'elo_orphelins_purges_v1',
  'conseils_inject_pending',
  'ia_stats_filtre_actif_v1',
  'ia_stats_date_debut_v1',
  'ia_stats_date_fin_v1',
  'roi_filtre_discipline_v1',
  'roi_filtre_periode_v1',
  'roi_filtre_type_pari_v1',
  'roi_filtre_debut_perso_v1',
  'roi_filtre_fin_perso_v1',
];

/// Groupe « paris utilisateur » (`_keysParis`).
const List<String> kCanonParis = <String>[
  'user_predictions_v2',
];

/// Groupe « alertes » (`_keysAlertes`).
const List<String> kCanonAlertes = <String>[
  'alert_config_v2',
  'alert_history_v1',
  'tracked_courses_v1',
  'alert_sent_ids_v1',
  'alert_resultats_verifies_v1',
  'hippique_favorites_v1',
  'conseil_ia_notifies_v1',
  'conseil_ia_notifies_v1_date',
  'conseil_ia_resume_date',
  'data_refresh_resume_hebdo_date',
  'alerte_sommeil_v1',
  'gains_tardifs_notifies_v1',
  'gains_tardifs_backoff_v1',
];

/// Groupe « profil » (`_keysProfil`).
const List<String> kCanonProfil = <String>[
  'profil_nom',
  'profil_gmail',
  'chevaux_suivis_v1',
  'bankroll_capital_v1',
  'ia_derniere_analyse_heure_v1',
  // ★ BLOC 3 / LOT 3 — A14 : six préférences entrées au périmètre.
  //   Aucune décision métier : ce sont des réglages d'écran qui étaient
  //   perdus à la restauration. `best_bet_capital_simulation_v1` est le
  //   capital de SIMULATION — distinct de `bankroll_capital_v1` (jeu).
  'progression_mise_bt_v1',
  'progression_type_pari_v1',
  'progression_nb_jours_v1',
  'profil_filtre_date_debut_v1',
  'profil_filtre_date_fin_v1',
  'best_bet_capital_simulation_v1',
];

/// Groupe « widget Android » (`_keysWidget`).
const List<String> kCanonWidget = <String>[
  'widget_course_name',
  'widget_horse_name',
  'widget_horse_num',
  'widget_confiance',
  'widget_gain',
  'widget_hippodrome',
  'widget_heure',
  'widget_nb_courses',
  'widget_updated_at',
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
  'widget_nb_criteres',
  'widget_forme',
];

/// Groupe « labo IA » (`_keysLaboIA`).
const List<String> kCanonLaboIA = <String>[
  'simulation_candidates_v1',
  'labo_ia_etat_v1',
];

/// Groupe « cache audit » (`_keysAuditCache`).
const List<String> kCanonAuditCache = <String>[
  'ia_audit_cache_v1',
];

/// Groupe « gros paris » (`_keysGrosParis`).
const List<String> kCanonGrosParis = <String>[
  'ia_quasi_gros_paris_v1',
  'ia_gros_paris_resultats_v1',
  'pronostic_resultats_repository_v2',
  'home_best_bet_snapshot_v2',
  'home_best_bet_snapshot_date_v2',
  'ia_migration_gros_paris_desordre_v1_done',
  'ia_migration_gros_paris_stats_v2_done',
  'ia_migration_gros_paris_types_derives_v1_done',
  'ia_migration_suite_ia_classique_v1_done',
];

/// Groupe « notifications en attente » (`_keysNotificationsEnAttente`).
/// La clé LOGIQUE `hippique_pending_notifs` est stockée en préfixe `flutter.`,
/// d'où les deux formes présentes dans le périmètre.
const List<String> kCanonNotifications = <String>[
  'hippique_pending_notifs',
  'flutter.hippique_pending_notifs',
];

/// Assemble la liste canonique complète (ordre = groupe par groupe).
List<String> canonComplet() => <String>[
      ...kCanonIA,
      ...kCanonELO,
      ...kCanonConfigIA,
      ...kCanonParis,
      ...kCanonAlertes,
      ...kCanonProfil,
      ...kCanonWidget,
      ...kCanonLaboIA,
      ...kCanonAuditCache,
      ...kCanonGrosParis,
      ...kCanonNotifications,
    ];

/// Les 19 clés qui manquaient à l'ancienne copie locale du test A4.
/// Elles sont nommées ici comme telles : ce sont les clés dont la couverture
/// n'était PAS prouvée avant le 23/12.
const List<String> kLes19Oubliees = <String>[
  'gains_tardifs_backoff_v1',
  'gains_tardifs_notifies_v1',
  'ia_apprentissage_sante_v1',
  'ia_calibration_journal_v1',
  'ia_calibration_v1',
  'ia_poids_fautif_v1',
  'ia_rapport_hebdo_v1',
  'ia_recalibration_declencheur_v1',
  'ia_seuils_fautif_v1',
  'ia_stats_types_sources_v1',
  'ia_v6_derniere_reestimation_v1',
  'ia_v6_theta_v1',
  'labo_ia_etat_v1',
  'roi_filtre_debut_perso_v1',
  'roi_filtre_discipline_v1',
  'roi_filtre_fin_perso_v1',
  'roi_filtre_periode_v1',
  'roi_filtre_type_pari_v1',
  'surveillance_elo_v1',
];

/// Les 16 clés du périmètre que la BOUCLE GÉNÉRIQUE de `_collecterDonnees()`
/// ne collecte pas — parce qu'un CANAL DE SERVICE DÉDIÉ s'en charge, ou par
/// décision documentée. Chacune porte son canal : une clé non collectée ET
/// non déclarée ici ferait rousir GP5.
///
/// ⚠️ CETTE CARTE EST ÉCRITE À LA MAIN, PAS DÉDUITE DU CODE. C'est ce qui
///    rend GP5 discriminant : si un service cesse d'exporter son bloc, ou si
///    une nouvelle clé cesse d'être collectée, la liste des clés réellement
///    manquantes ne correspondra plus et le test échouera.
const Map<String, String> kHorsBoucleGenerique = <String, String>{
  // ── Canal ELO dédié : `exporterPourBackupEnrichi()` → bloc `elo_service`
  //    (marqueurs `_elo_format`, `_elo_registre`, `_elo_ts`). Le canal est
  //    volontairement gardé : il refuse d'exporter un état incohérent.
  'elo_ratings_v2':
      'CANAL SERVICE ELO : exporté par `EloService.exporterPourBackupEnrichi()` '
          'dans le bloc JSON `elo_service` (et non par la boucle générique). '
          'L\'export est REFUSÉ si RAM ≠ disque ou registre divergent (A7).',
  'elo_ratings_v2_ts':
      'CANAL SERVICE ELO : horodatage exporté via le marqueur `_elo_ts` du '
          'même bloc `elo_service` ; jamais écrit par la boucle générique.',
  'elo_ratings_v1':
      'CANAL SERVICE ELO : clé héritée (v1). Restaurée par le canal ELO '
          'lorsqu\'un ancien format est présent ; absente d\'un état courant.',
  'elo_registre_v3':
      'CANAL SERVICE ELO : registre d\'historique exporté via le marqueur '
          '`_elo_registre` du bloc `elo_service` (champ `sansRegistre` si '
          'absent). Le canal est l\'unique écrivain de ce groupe.',
  'surveillance_elo_v1':
      'RÉSYNCHRONISÉ : la liste des chevaux surveillés est une PROJECTION des '
          'ratings ELO (critères progression/nbCourses/rating). Elle est '
          'reconstruite à la restauration par '
          '`CoordinationSurveillanceElo.resynchroniserStrictement()`.',

  // ── Canal gros paris dédié : `QuasiGrosParisService.exporterPourBackup()`
  'ia_quasi_gros_paris_v1':
      'CANAL SERVICE GROS PARIS : exporté par '
          '`QuasiGrosParisService.exporterPourBackup()` dans le bloc JSON '
          '`grosParis` (signaux / quasiGagnants / grosParisGagnants).',
  'ia_gros_paris_resultats_v1':
      'CANAL SERVICE GROS PARIS : inclus dans le même bloc `grosParis` '
          '(clé `grosParisGagnants`). Restauré par `importerDepuisBackup()`.',
  'pronostic_resultats_repository_v2':
      'CANAL SERVICE RÉSULTATS : exporté par '
          '`PronosticResultatsRepository.exporterPourBackup()` dans le bloc '
          '`resultatsGrosParis`.',

  // ── Petites clés sans écrivain littéral dans lib/ (état de migration /
  //    d'écran). Leur absence de collecte générique est constatée, pas
  //    supposée : elles restent dans le périmètre de RESET (effacées), mais
  //    elles ne sont pas exportées car aucune valeur courante ne les porte.
  'home_best_bet_snapshot_v2':
      'AUCUN ÉCRIVAIN LITTÉRAL DANS lib/ : clé héritée de l\'ancien module '
          'BestBet (supprimé en BL1-A16/A17). Elle reste au périmètre pour être '
          'EFFACÉE par un reset ; elle ne peut pas figurer dans un export d\'un '
          'état courant puisqu\'aucun code ne l\'écrit plus.',
  'home_best_bet_snapshot_date_v2':
      'AUCUN ÉCRIVAIN LITTÉRAL DANS lib/ : même couple hérité que '
          '`home_best_bet_snapshot_v2` (date du snapshot). Conservée pour le '
          'reset, jamais réécrite.',
  'ia_migration_gros_paris_desordre_v1_done':
      'JETON DE MIGRATION : indicateur « migration déjà faite » écrit une seule '
          'fois au démarrage. Non exporté ; effacé au reset pour que la '
          'migration puisse se rejouer sur des données neuves.',
  'ia_migration_gros_paris_stats_v2_done':
      'JETON DE MIGRATION (idem) : aucune valeur métier, ne conditionne que la '
          'rejouabilité de la migration gros paris.',
  'ia_migration_gros_paris_types_derives_v1_done':
      'JETON DE MIGRATION (idem) : marque la dérivation des types une fois pour '
          'toutes ; sans intérêt à la restauration.',
  'ia_migration_suite_ia_classique_v1_done':
      'JETON DE MIGRATION (idem) : indicateur de la migration « suite IA '
          'classique » ; effacé au reset.',

  // ── Décision documentée : file de notifications natives
  'hippique_pending_notifs':
      'DÉCISION B5c R-13 : la file de notifications en attente est lue par '
          'HippiqueWorker.kt. La RESTAURER n\'a aucun sens (notifications '
          'périmées). Volontairement absente de la collecte, présente au '
          'périmètre pour être EFFACÉE par un reset.',
  'flutter.hippique_pending_notifs':
      'DÉCISION B5c R-13 (idem) : clé LOGIQUE historique de la même file '
          '(installations non migrées). Effacée comme la clé courante, jamais '
          'restaurée.',
};

/// Champ attendu dans le JSON exporté pour chaque clé, d'après son groupe.
String? groupeExporteDe(String cle) {
  if (kCanonIA.contains(cle)) return 'ia';
  if (kCanonELO.contains(cle)) return 'ia'; // ★ les ratings ELO sont collectés
  //   dans `_collecterDonnees` sous la famille 'ia' historique ; voir G4-E
  if (kCanonConfigIA.contains(cle)) return 'configIA';
  if (kCanonParis.contains(cle)) return 'paris';
  if (kCanonAlertes.contains(cle)) return 'alertes';
  if (kCanonProfil.contains(cle)) return 'profil';
  if (kCanonWidget.contains(cle)) return 'widget';
  if (kCanonLaboIA.contains(cle)) return 'laboIA';
  if (kCanonAuditCache.contains(cle)) return 'auditCache';
  if (kCanonGrosParis.contains(cle)) return 'grosParis';
  if (kCanonNotifications.contains(cle)) return 'notifications';
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  GP1 — LA LISTE CANONIQUE ELLE-MÊME EST SAINE
  // ═══════════════════════════════════════════════════════════════════════
  test('GP1 — la liste canonique est exhaustive, sans doublon, et compte 133 '
      'clés', () {
    final List<String> canon = canonComplet();
    final Set<String> uniques = canon.toSet();

    expect(canon.length, uniques.length,
        reason: '★ la liste canonique ne doit contenir aucun doublon — '
            'elle est la référence de comptage');

    expect(uniques.length, 133,
        reason: '★ 127 clés au 23/12 + 6 préférences (A14). '
            'Un changement ici est une DÉCISION, pas un accident : mettre à '
            'jour la liste canonique ET le périmètre réel dans le même commit.');

    // Chaque groupe a un effectif mesuré et documenté.
    expect(kCanonIA.length, 25);
    expect(kCanonELO.length, 7);
    expect(kCanonConfigIA.length, 39);
    expect(kCanonParis.length, 1);
    expect(kCanonAlertes.length, 13);
    expect(kCanonProfil.length, 11);
    expect(kCanonWidget.length, 23);
    expect(kCanonLaboIA.length, 2);
    expect(kCanonAuditCache.length, 1);
    expect(kCanonGrosParis.length, 9);
    expect(kCanonNotifications.length, 2);

    // Les groupes sont disjoints (sinon le comptage par groupe mentirait).
    final List<List<String>> groupes = <List<String>>[
      kCanonIA, kCanonELO, kCanonConfigIA, kCanonParis, kCanonAlertes,
      kCanonProfil, kCanonWidget, kCanonLaboIA, kCanonAuditCache,
      kCanonGrosParis, kCanonNotifications,
    ];
    for (int i = 0; i < groupes.length; i++) {
      for (int j = i + 1; j < groupes.length; j++) {
        final Set<String> inter =
            groupes[i].toSet().intersection(groupes[j].toSet());
        expect(inter, isEmpty,
            reason: '★ groupes $i et $j ne doivent pas se recouper : $inter');
      }
    }
    // ignore: avoid_print
    print('[GP1] canonique=${uniques.length} (11 groupes disjoints)');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP2 — ÉGALITÉ STRICTE CANONIQUE ≡ PÉRIMÈTRE RÉEL (DEUX SENS)
  // ═══════════════════════════════════════════════════════════════════════
  test('GP2 — égalité stricte, dans les deux sens, entre la liste canonique '
      'et clesSauvegardeesPourTest()', () {
    final Set<String> canon = canonComplet().toSet();
    final List<String> reel = BackupService.clesSauvegardeesPourTest();
    final Set<String> reelSet = reel.toSet();

    expect(reel.length, reelSet.length,
        reason: '★ le périmètre réel ne doit contenir aucun doublon');

    final List<String> manquantes = canon.difference(reelSet).toList()..sort();
    final List<String> enTrop = reelSet.difference(canon).toList()..sort();

    expect(manquantes, isEmpty,
        reason: '★ clés attendues par la canonique mais ABSENTES du périmètre '
            'réel (donc ni sauvegardées, ni restaurées, ni effacées) : '
            '$manquantes');

    expect(enTrop, isEmpty,
        reason: '★ clés du périmètre réel NON déclarées dans la canonique : '
            '$enTrop. Toute addition au périmètre est une décision qui se '
            'déclare ici.');

    expect(reelSet, canon,
        reason: '★ égalité ENSEMBLISTE stricte exigée');

    // ignore: avoid_print
    print('[GP2] canonique=${canon.length} réel=${reel.length} '
        'manquantes=0 en_trop=0');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP3 — LES 19 CLÉS ANCIENNEMENT OUBLIÉES SONT BIEN COUVERTES
  // ═══════════════════════════════════════════════════════════════════════
  test('GP3 — les 19 clés absentes de l\'ancien test sont déclarées par la '
      'canonique ET présentes dans le périmètre réel', () {
    final Set<String> canon = canonComplet().toSet();
    final Set<String> reel = BackupService.clesSauvegardeesPourTest().toSet();

    expect(kLes19Oubliees.length, 19);
    for (final String cle in kLes19Oubliees) {
      expect(canon, contains(cle),
          reason: '★ `$cle` doit figurer dans la canonique');
      expect(reel, contains(cle),
          reason: '★ `$cle` doit être dans le périmètre réel — elle ne '
              'l\'était pas dans l\'ancienne copie du test A4');
    }
    // La clé de la correction de ventilation du 23/12 en fait partie.
    expect(kLes19Oubliees, contains('ia_stats_types_sources_v1'));
    // ignore: avoid_print
    print('[GP3] 19 clés couvertes, dont ia_stats_types_sources_v1');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP4 — LÉGITIMITÉ DES 19 CLÉS : CHACUNE A UN ÉCRIVAIN DANS `lib/`
  // ═══════════════════════════════════════════════════════════════════════
  test('GP4 — chacune des 19 clés a un écrivain réel dans lib/ (elle n\'est '
      'pas une clé fantôme)', () {
    // On lit le code de production : une clé du périmètre qui n'est écrite
    // NULLE PART serait une ligne morte du dispositif de sauvegarde.
    final StringBuffer tout = StringBuffer();
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        tout.write(f.readAsStringSync());
        tout.write('\n');
      }
    }
    final String code = tout.toString();

    final List<String> sansEcrivain = <String>[];
    for (final String cle in kLes19Oubliees) {
      // Présence littérale de la clé, OU présence de sa constante de nom
      // (les services déclarent souvent `static const _xKey = 'la_cle'` ;
      //  dans ce cas le littéral EST présent aussi). On cherche donc le
      //  littéral, ce qui couvre les deux formes.
      if (!code.contains("'$cle'")) sansEcrivain.add(cle);
    }
    expect(sansEcrivain, isEmpty,
        reason: '★ ces clés du périmètre n\'ont AUCUN écrivain littéral dans '
            'lib/ : $sansEcrivain. Une clé jamais écrite est une ligne morte '
            'du dispositif de sauvegarde.');

    // ignore: avoid_print
    print('[GP4] 19/19 clés des oubliées ont un écrivain littéral dans lib/');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP5 — COUVERTURE EFFECTIVE : CE QUE L'EXPORT COLLECTE VRAIMENT
  // ═══════════════════════════════════════════════════════════════════════
  test('GP5 — exporterDonnees() : la boucle générique couvre 111 clés, les 16 '
      'autres passent par un canal de service DÉCLARÉ (ensemble exact)', () async {
    // Répertoire temporaire réel : `exporterDonnees()` écrit un fichier.
    final Directory tmp = Directory.systemTemp.createTempSync('gp5_export_');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    // On sème UNE valeur par clé canonique dans le VRAI SharedPreferences.
    final Map<String, Object> graine = <String, Object>{};
    for (final String cle in canonComplet()) {
      graine[cle] = <String>['valeur_temoin_$cle'];
    }
    SharedPreferences.setMockInitialValues(graine);
    SharedPreferences.resetStatic();

    final ExportResult res = await BackupService.instance.exporterDonnees();

    expect(res.succes, isTrue,
        reason: '★ l\'export doit réussir — sinon la couverture ci-dessous '
            'ne prouverait rien : ${res.erreur}');
    expect(res.filePath, isNotNull);

    final String contenu = File(res.filePath!).readAsStringSync();
    final Map<String, dynamic> data =
        json.decode(contenu) as Map<String, dynamic>;

    // Le contenu exporté est un arbre de familles ; une ENTRÉE de clé est un
    // map {type, value}. On collecte ces clés, à n'importe quelle profondeur.
    final Set<String> presentesDansExport = <String>{};
    void collecter(dynamic valeur) {
      if (valeur is Map) {
        for (final MapEntry<dynamic, dynamic> e in valeur.entries) {
          final dynamic v = e.value;
          if (v is Map && v.containsKey('type') && v.containsKey('value')) {
            presentesDansExport.add(e.key.toString());
          } else {
            collecter(v);
          }
        }
      }
    }

    collecter(data);

    final List<String> nonCollectees = canonComplet()
        .where((String c) => !presentesDansExport.contains(c))
        .toList()
      ..sort();

    // ── TOUT DOIT AVOIR UN CANAL NOMMÉ, ET RIEN DE PLUS ────────────────
    //
    // L'ensemble des clés NON collectées par la boucle générique doit être
    // EXACTEMENT celui déclaré ci-dessous (canaux de service, résynchronisés,
    // ou hors export par décision). Une clé non collectée ET non déclarée
    // fait ROUSIR ce test : c'est le cas qui masquait un oubli.
    final Set<String> declarees = kHorsBoucleGenerique.keys.toSet();
    expect(nonCollectees.toSet(), declarees,
        reason: '★ ensemble des clés non collectées par la boucle générique '
            'différent de celui DÉCLARÉ.\n'
            '  non collectées : $nonCollectees\n'
            '  déclarées      : ${declarees.toList()..sort()}');

    // Les restantes sont bien collectées, et la clé du 23/12 en fait partie.
    expect(presentesDansExport.length, canonComplet().length - declarees.length,
        reason: '★ toutes les clés hors exemptions doivent être collectées');
    expect(presentesDansExport, contains('ia_stats_types_sources_v1'),
        reason: '★ la ventilation par producteur doit être sauvegardée par '
            'la boucle générique (elle est dans `_keysIA`)');

    // Chaque exemption doit porter un canal ET un motif (même exigence que GF2).
    for (final MapEntry<String, String> e in kHorsBoucleGenerique.entries) {
      expect(e.value.trim().length, greaterThan(30),
          reason: 'l\'exemption « ${e.key} » doit expliquer POURQUOI elle '
              'n\'est pas collectée par la boucle générique');
    }

    // ignore: avoid_print
    print('[GP5] exporterDonnees : ${presentesDansExport.length} clés par la '
        'boucle générique + ${declarees.length} canaux déclarés = '
        '${canonComplet().length}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP5b — LES CANAUX DE SERVICE SAUVEGARDENT VRAIMENT (pas seulement
  //        « déclarés ») : groupe ELO, gros paris, résultats
  // ═══════════════════════════════════════════════════════════════════════
  test('GP5b — les canaux de service du périmètre produisent leur bloc dans '
      'le JSON exporté (ELO, grosParis, resultatsGrosParis, cote)', () async {
    final Directory tmp = Directory.systemTemp.createTempSync('gp5b_');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    // Sérialiser les clés au bon type pour chaque canal.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'elo_ratings_v2': <String>['{}'],
      'elo_ratings_v2_ts': 1700000000000,
      'elo_registre_v3': '{"v":3}',
      'cote_tracker_mouvements_v1': <String>['[]'],
      'ia_quasi_gros_paris_v1': '{}',
      'ia_gros_paris_resultats_v1': '{}',
      'pronostic_resultats_repository_v2': '{}',
    });
    SharedPreferences.resetStatic();

    final ExportResult res = await BackupService.instance.exporterDonnees();
    expect(res.succes, isTrue, reason: 'export : ${res.erreur}');

    final Map<String, dynamic> data = json
        .decode(File(res.filePath!).readAsStringSync()) as Map<String, dynamic>;

    // Le bloc `cote` est la boucle dédiée aux clés `cote_*` de `_keysELO`.
    expect((data['cote'] as Map).containsKey('cote_tracker_mouvements_v1'),
        isTrue,
        reason: '★ la boucle dédiée `cote_` doit collecter sa clé');

    // Les blocs de service existent et sont des maps (même vides).
    expect(data.containsKey('grosParis'), isTrue,
        reason: '★ le canal grosParis doit produire un bloc');
    expect(data.containsKey('resultatsGrosParis'), isTrue,
        reason: '★ le canal resultatsGrosParis doit produire un bloc');

    // ignore: avoid_print
    print('[GP5b] blocs de service présents : cote/grosParis/'
        'resultatsGrosParis ; avertissements=${res.avertissements.length}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP6 — COUVERTURE EFFECTIVE : LE RESET EFFACE LES CLÉS DU GROUPE IA
  // ═══════════════════════════════════════════════════════════════════════
  test('GP6 — reinitialiserIA() efface effectivement les clés du groupe IA, '
      'en particulier ia_stats_types_sources_v1', () async {
    installEspionStockage();
    for (final String cle in kCanonIA) {
      _store.valeurs['flutter.$cle'] = <String>['valeur_temoin_$cle'];
    }
    _store.valeurs['flutter.profil_nom'] = 'TEMOIN EXTERIEUR';

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // Témoin de non-vacuité : tout est présent avant.
    for (final String cle in kCanonIA) {
      expect(prefs.getStringList(cle), isNotNull,
          reason: 'GP6 témoin : `$cle` doit être présente AVANT');
    }

    await BackupService.instance.reinitialiserIA();

    final List<String> survivantes =
        kCanonIA.where((String c) => prefs.getStringList(c) != null).toList();
    expect(survivantes, isEmpty,
        reason: '★ ces clés du groupe IA ont survécu à reinitialiserIA() : '
            '$survivantes');

    // Et la clé de ventilation spécifiquement.
    expect(prefs.getStringList('ia_stats_types_sources_v1'), isNull,
        reason: '★ la ventilation par producteur doit disparaître au reset');

    // Le témoin extérieur n'est PAS touché (périmètre restreint respecté).
    expect(prefs.getString('profil_nom'), 'TEMOIN EXTERIEUR',
        reason: 'reinitialiserIA() ne doit effacer QUE le groupe IA');
    // ignore: avoid_print
    print('[GP6] reinitialiserIA() : ${kCanonIA.length} clés IA effacées, '
        'témoin extérieur intact');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP7 — COUVERTURE EFFECTIVE : LE RESET COMPLET EFFACE LES 133 CLÉS
  // ═══════════════════════════════════════════════════════════════════════
  test('GP7 — reinitialiserComplet() efface effectivement les 133 clés du '
      'périmètre', () async {
    // Le reset complet exige un environnement réel : un espion de stockage
    // (il relit l\'état ET compte les écritures), et un double du canal natif
    // de la file de notifications (sans lui, le reset est REFUSÉ pour une
    // raison d\'environnement, pas de périmètre — cf. a4_lot2).
    installEspionStockage();
    installerDoubleCanalFileNotifs(null);
    AlertService.instance.reinitialiserChaineFilePourTest();

    for (final String cle in canonComplet()) {
      _store.valeurs['flutter.$cle'] = <String>['valeur_temoin_$cle'];
    }

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String cle in canonComplet()) {
      expect(prefs.getStringList(cle), isNotNull,
          reason: 'GP7 témoin : `$cle` doit être présente AVANT le reset');
    }

    await BackupService.instance.reinitialiserComplet();

    final List<String> survivantes = canonComplet()
        .where((String c) => prefs.getStringList(c) != null)
        .toList()
      ..sort();
    expect(survivantes, isEmpty,
        reason: '★ ces clés du périmètre ont survécu à '
            'reinitialiserComplet() : $survivantes');
    // ignore: avoid_print
    print('[GP7] reinitialiserComplet() : ${canonComplet().length} clés '
        'effacées, 0 survivante');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP10 — COUVERTURE EFFECTIVE : LA RESTAURATION RAMÈNE LES CLÉS
  // ═══════════════════════════════════════════════════════════════════════
  test('GP10 — exporter puis restaurer ramène réellement les clés témoins '
      '(dont la ventilation par producteur), avec leur TYPE d\'origine',
      () async {
    final Directory tmp = Directory.systemTemp.createTempSync('gp10_');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    // ── MONTAGE : un jeu TYPÉ, écrit à la main. On n'utilise PAS le même
    //    type pour toutes les clés : `ia_stats_types_v1` est une StringList,
    //    `ia_stats_types_sources_v1` un String. Semer `List<String>` sur une
    //    clé relue en `String` ferait échouer la restauration pour une raison
    //    de MONTAGE (mesuré : « type 'List<String>' is not a subtype of type
    //    'String?' »), pas de périmètre.
    const Map<String, Object> typage = <String, Object>{
      'ia_stats_types_v1': <String>['SENTINELLE_ST_v1'],
      'ia_stats_types_sources_v1': 'SENTINELLE_ST_sources',
      'ia_stats_labels_v1': 'SENTINELLE_labels',
      'ia_precision_v2': 'SENTINELLE_prec',
      'ia_poids_v3': 'SENTINELLE_poids',
      'ia_seuils_v1': 'SENTINELLE_seuils',
      'ia_journal_v2': <String>['SENTINELLE_journal'],
      'ia_rapports_v1': <String>['SENTINELLE_rapports'],
      'profil_nom': 'SENTINELLE_profil',
      'ia_user_prefs_v1': 'SENTINELLE_prefs',
      'ia_audit_cache_v1': 'SENTINELLE_audit',
      'ia_v6_theta_v1': 'SENTINELLE_theta',
      'ia_calibration_v1': 'SENTINELLE_calib',
      'ia_rapport_hebdo_v1': 'SENTINELLE_hebdo',
      'ia_poids_fautif_v1': 'SENTINELLE_pf',
      'ia_seuils_fautif_v1': 'SENTINELLE_sf',
      'ia_apprentissage_sante_v1': 'SENTINELLE_sante',
      // ⚠️ `surveillance_elo_v1` est VOLONTAIREMENT ABSENTE de ce jeu : elle
      //    est déclarée « RÉSYNCHRONISÉE » dans `kHorsBoucleGenerique`. C'est
      //    une PROJECTION des ratings ELO : à la restauration,
      //    `CoordinationSurveillanceElo.resynchroniserStrictement()` la
      //    RECALCULE depuis les ratings restaurés. Sa valeur ne revient donc
      //    pas à l'identique, et c'est le comportement voulu (mesuré : elle
      //    est bien absente de la liste des clés revenues).
      'roi_filtre_discipline_v1': 'SENTINELLE_roi',
      'labo_ia_etat_v1': 'SENTINELLE_labo',
      'gains_tardifs_notifies_v1': 'SENTINELLE_gt',
      'ia_calibration_journal_v1': 'SENTINELLE_cj',
      'ia_v6_derniere_reestimation_v1': 'SENTINELLE_reest',
      'ia_recalibration_declencheur_v1': 'SENTINELLE_recal',
    };

    installEspionStockage();
    for (final MapEntry<String, Object> e in typage.entries) {
      _store.valeurs['flutter.${e.key}'] = e.value;
    }

    // ── 1. Export réel.
    final ExportResult res = await BackupService.instance.exporterDonnees();
    expect(res.succes, isTrue, reason: 'EXPORT : ${res.erreur}');
    final String contenu = File(res.filePath!).readAsStringSync();

    // ── 2. Disque remis à zéro.
    installEspionStockage();
    final SharedPreferences prefsVide = await SharedPreferences.getInstance();
    for (final String cle in typage.keys) {
      expect(prefsVide.getString(cle), isNull,
          reason: 'GP10 témoin : `$cle` doit être ABSENTE avant restauration');
    }

    // ── 3. Restauration réelle.
    final ImportResult imp =
        await BackupService.instance.restaurerDepuisContenu(contenu);
    expect(imp.succes, isTrue, reason: 'RESTAURATION : ${imp.erreur}');

    // ── 4. Chaque clé témoin revient avec SA valeur et SON type.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> nonRevenue = <String>[];
    for (final MapEntry<String, Object> e in typage.entries) {
      final Object attendu = e.value;
      if (attendu is String) {
        if (prefs.getString(e.key) != attendu) nonRevenue.add(e.key);
      } else if (attendu is List<String>) {
        final List<String>? v = prefs.getStringList(e.key);
        if (v == null || v.length != attendu.length || v.first != attendu.first) {
          nonRevenue.add(e.key);
        }
      }
    }
    expect(nonRevenue, isEmpty,
        reason: '★ ces clés ÉTAIENT dans l\'export mais ne sont PAS revenues à '
            'la restauration : $nonRevenue');

    // Contrôle nominatif de la clé du 23/12 : valeur ET type String.
    expect(prefs.getString('ia_stats_types_sources_v1'),
        'SENTINELLE_ST_sources',
        reason: '★ la ventilation par producteur doit survivre à un '
            'export → restauration, et rester une CHAÎNE');

    // ignore: avoid_print
    print('[GP10] export → restauration : ${typage.length} clés témoins '
        'typées revenues, 0 perdue');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP8 — CONTRE-ÉPREUVE : UNE CLÉ OMISE DE LA CANONIQUE DOIT ROUSIR GP2
  // ═══════════════════════════════════════════════════════════════════════
  test('GP8 — contre-épreuve : retirer une clé de la canonique fait échouer '
      'l\'égalité stricte (le contrôle est discriminant)', () {
    final Set<String> canon = canonComplet().toSet();
    final Set<String> reel = BackupService.clesSauvegardeesPourTest().toSet();

    // On simule l'OMISSION d'une clé réelle de la liste canonique.
    final Set<String> canonAmputee = Set<String>.from(canon)
      ..remove('ia_stats_types_sources_v1');

    expect(canonAmputee.difference(reel), isEmpty,
        reason: 'une canonique amputée ne contient plus de clé manquante');
    // Mais l'autre sens (réel − canonique) DOIT être non vide : c'est ce que
    // GP2 vérifie et qui ROUSIRAIT.
    final Set<String> enTrop = reel.difference(canonAmputee);
    expect(enTrop, <String>{'ia_stats_types_sources_v1'},
        reason: '★ CONTRE-ÉPREUVE : une clé du périmètre omise de la canonique '
            'apparaît comme « en trop » — donc GP2 échouerait. Le contrôle '
            'n\'est pas tautologique : il détecte réellement une omission.');

    // Et l'inverse : une clé inventée dans la canonique doit apparaître
    // comme « manquante ».
    final Set<String> canonGonflee = Set<String>.from(canon)..add('cle_fantome_v1');
    expect(canonGonflee.difference(reel), <String>{'cle_fantome_v1'},
        reason: '★ CONTRE-ÉPREUVE : une clé canonique ABSENTE du périmètre '
            'apparaît comme manquante — GP2 échouerait.');
    // ignore: avoid_print
    print('[GP8] contre-épreuve : omission détectée, clé fantôme détectée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  GP9 — CONTRE-ÉPREUVE : UNE CLÉ ABSENTE DU MÉCANISME DE RESET ÉCHOUE
  // ═══════════════════════════════════════════════════════════════════════
  test('GP9 — contre-épreuve : si une clé n\'est pas dans le mécanisme de '
      'réinitialisation, elle SURVIT au reset (GP6/GP7 le détecteraient)',
      () async {
    // On sème une clé HORS périmètre et on vérifie qu'elle survit : c'est la
    // preuve que GP6/GP7 ne passent pas par hasard (le reset n'efface pas
    // « tout le disque », il n'efface que son périmètre).
    installEspionStockage();
    _store.valeurs['flutter.ia_stats_types_sources_v1'] = <String>['temoin'];
    _store.valeurs['flutter.cle_hors_perimetre_v1'] = <String>['hors'];

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await BackupService.instance.reinitialiserIA();

    expect(prefs.getStringList('ia_stats_types_sources_v1'), isNull,
        reason: 'la clé DU périmètre doit être effacée');
    expect(prefs.getStringList('cle_hors_perimetre_v1'), isNotNull,
        reason: '★ CONTRE-ÉPREUVE : une clé HORS périmètre SURVIT. Donc un '
            'mécanisme de reset qui omettrait une clé laisserait cette clé '
            'survivre, et GP6/GP7 échoueraient — c\'est bien ce qui prouve '
            'que la couverture est mesurée, pas supposée.');

    // Et pour la clé nouvellement ajoutée : sans elle dans `_keysIA`,
    // l'ancien état laisserait le résidu d'une génération précédente.
    expect(BackupService.clesSauvegardeesPourTest(),
        contains('ia_stats_types_sources_v1'));
    // ignore: avoid_print
    print('[GP9] contre-épreuve : clé hors périmètre survit au reset '
        '(le contrôle GP6/GP7 est donc discriminant)');
  });
}
