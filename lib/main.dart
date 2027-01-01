import 'screens/course_detail_screen.dart';
import 'services/widget_service.dart';
import 'services/source_projections.dart';
import 'package:pronostic_hippique/widgets/adaptation/zoom_global.dart';
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, defaultTargetPlatform, TargetPlatform; // ★ ARB-33
import 'package:flutter/services.dart'; // ★ v9.84 : MethodChannel deep link
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'providers/pmu_provider.dart';
import 'screens/home_screen.dart';
import 'screens/programme_screen.dart';
import 'screens/races_screen.dart';
import 'screens/conseils_screen.dart';
import 'screens/best_bet_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/mes_paris_screen.dart';
import 'screens/ia_performance_screen.dart';
import 'screens/audit_screen.dart';
import 'screens/simulation_screen.dart';
import 'services/alert_service.dart';
// ★ MANDAT IDENTITE (§5.3) : plus d'import de comparaison d'identité ici —
// la cible du deep-link est résolue par `AlertService.resoudreCibleDeepLink`.
import 'services/backup_service.dart'; // ★ AUD3-A01 — câblage du cycle de vie T−10
import 'services/ia_memory_service.dart';
import 'services/elo_service.dart';
import 'services/amorcage_restauration.dart';
import 'services/coordination_restauration.dart'; // ★ ARB-40 §4 — blocage à chaud
import 'screens/ecran_recuperation.dart';
import 'services/data_refresh_service.dart';
import 'services/ia_personality_service.dart';
import 'services/identification_installation.dart'; // ★ v9.85
import 'services/ia_user_prefs_service.dart';  // ★ v9.85
import 'services/ia_badges_service.dart';      // ★ v9.85
import 'services/ia_archive_service.dart';      // ★ A1/R1 — archive des pronostics évincés
import 'services/arrivee_officielle_service.dart'; // ★ L2-1 — arrivées officielles complètes (L0)
import 'data/connaissances/_services/purge_pronostics_sqlite.dart'; // ★ CHANTIER 56 / É1-C — purge (accroche désactivée par défaut)
import 'services/quasi_gros_paris_service.dart' show QuasiGrosParisService; // ★ v10.75b
// ★ BLOC 3 / LOT 6 — A38 : issue nommée des migrations de démarrage.
import 'models/resultat_migration_demarrage.dart';
import 'arriere_plan/raccordement_gains_tardifs.dart'; // ★ LOT 4 — moteur d'arrière-plan
import 'services/planificateur_gains_tardifs.dart'; // ★ CHANTIER 2/3 — déclencheurs du rattrapage
import 'services/service_gains_tardifs.dart';        // ★ CHANTIER 2/3 — orchestrateur du rattrapage
import 'services/gains_tardifs_en_attente.dart'
    show aDesDecisionsEnAttente, decisionsEnAttente; // ★ CHANTIER 2/3
import 'widgets/bloc_decision_gain_tardif.dart'; // ★ CHANTIER 2/3 — Accepter/Refuser
import 'widgets/ia/ia_bubble_widget.dart';      // ★ v9.85
import 'screens/roi_value_screen.dart';          // ★ v10.46 ROI/Value
// ★ R21 §ELO — coordination unique de la surveillance (cache d'affichage,
//   actualisation après évolution ELO, détection dans le programme).
import 'services/surveillance_elo_coordination.dart';

// ★ CHANTIER 56 / LOT 2 / É5 — ARB-53 : coordinateur de rapprochement
//   pronostic initial ↔ informations PMU. Import ADDITIF, réalisé dans
//   l'AMORÇAGE uniquement : `PmuProvider` n'en dépend pas (voir §2).
import 'services/coordinateur_rapprochement_pmu.dart';

// ★ CHANTIER 56 / LOT 2 / É5 — ARB-55 : raccordement du déclencheur T−10 au
//   CYCLE DE VIE RÉEL. Import ADDITIF : le déclencheur existait, testé, mais
//   n'avait AUCUN appelant de production. Ce raccordement est cet appelant.
import 'services/raccordement_declencheur_t10.dart';

// ★ G.53 — RACCORDEMENT DU DÉCLENCHEMENT DE LA RECALIBRATION DYNAMIQUE.
//   Import ADDITIF, réalisé dans l'AMORÇAGE uniquement : ni les écrans, ni les
//   widgets, ni les moteurs de décision n'en dépendent (garde F.2).
import 'data/connaissances/_adapters/depot_sqlite.dart' show DepotSqlite;
import 'data/connaissances/_adapters/pont_elo.dart' show PontElo;
import 'services/declenchement_recalibration_production.dart'
    show
        DeclenchementRecalibrationProduction,
        EmpreinteCorpus,
        ResultatExecutionRecalibration,
        installerDeclenchementRecalibration,
        lireObservationsDeProduction,
        persisterEtatDeclenchement;
// ★★ G.69 — ANOMALIE 6 : LA GÉNÉRATION DE DONNÉES DE LA RECALIBRATION.
//   Import ADDITIF. Ce module est le seul à savoir QUELLE génération fait foi
//   (`DataRefreshService`, `IaMemoryService`, `CoordinationRestauration`) ;
//   `main.dart` ne nomme plus ces compteurs et se contente de passer la
//   fonction. Il n'importe AUCUN module de recherche : R-13.1 reste intacte.
import 'services/generation_donnees_recalibration.dart'
    show generationDonneesRecalibration;
import 'services/laboratoire/lecture_cohorte_probabilites.dart'
    show LectureObservationsConservees;
import 'services/recalibration_dynamique_store.dart' show MagasinCalibration;
// ★ G.58 — RATTRAPAGE AU DÉMARRAGE (résultats officiels déjà persistés).
//   Import ADDITIF, dans l'AMORÇAGE uniquement. Ce module n'importe ni le
//   moteur de recalibration, ni le service qui l'exécute : il ne sait que
//   relire un fait persisté et le signaler au gestionnaire déjà installé.
import 'services/rattrapage_declenchement_recalibration.dart'
    show BilanRattrapageDeclenchement, rattraperDeclenchementsAuDemarrage;
// ⚠️ AUCUN import de `services/recherche/recalibration_dynamique.dart` ici :
//    R-13.1 mesure la liste EXACTE des modules qui importent le moteur. Le type
//    `CourseCalibrable` n'est jamais nommé dans ce fichier — et depuis G.57 il
//    n'est même plus rencontré EN INFÉRENCE : l'empreinte du corpus est
//    calculée par le service, seule partie du dépôt qui a le droit de
//    connaître `CourseCalibrable`. Le `dynamic` autrefois employé a disparu.
import 'services/service_recalibration_dynamique.dart'
    show
        BilanRecalibration,
        empreinteCorpusRecalibration,
        recalibrerDepuisObservationsConservees;
import 'services/statistiques_comparatives.dart'
    show StatistiquesComparatives;

// ─── NavigationNotifier — remplace le GlobalKey fragile ──────────────────────
// Injecté dans le Provider : tout écran peut appeler
//   context.read<NavigationNotifier>().goTo(index)
// sans référence directe à l'état de MainNavigation.
class NavigationNotifier extends ChangeNotifier {
  int _index = 0;
  int get index => _index;

  void goTo(int index) {
    if (_index != index) {
      _index = index;
      notifyListeners();
    }
  }

  /// Raccourcis sémantiques pour les destinations fréquentes
  void goToMesParis()       => goTo(6);
  void goToMesParisSuivi()  => goTo(6); // ★ v9.92 : idem goToMesParis mais signale l'onglet Suivi
  void goToAccueil()        => goTo(0);
  void goToProgramme()      => goTo(2); // ★ v10.26 : Conseils déplacé en index 1 → Prog. passe en 2
  void goToSimulation()     => goTo(7); // ★ Laboratoire IA
  void goToRoiValue()        => goTo(8); // ★ v10.46 ROI/Value analytics
  void goToAudit()          => goTo(9); // ★ Audit IA section principale

  // ★ v9.92 : onglet interne demandé à l'ouverture de MesParis
  int _mesParisPendingTab = 0;
  int get mesParisPendingTab => _mesParisPendingTab;
  void requestMesParisSuivi() {
    _mesParisPendingTab = 1; // index 1 = Suivi
    goTo(6); // Mes Paris reste à l'index 6
  }
  void clearMesParisPendingTab() {
    if (_mesParisPendingTab != 0) {
      _mesParisPendingTab = 0;
      // pas de notifyListeners ici — évite rebuild inutile
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════
//  ★ LOT 4 — POINT D'ENTRÉE SECONDAIRE DU MOTEUR D'ARRIÈRE-PLAN
//
//  Appelé par `HippiqueWorker` (Kotlin) via
//  `DartExecutor.DartEntrypoint(bundlePath, "entreeArrierePlan")` : le moteur
//  secondaire exécute CE point d'entrée et NON `main()` — donc aucune
//  interface n'est construite.
//
//  ⚠️ IL DOIT VIVRE DANS `main.dart` : `DartEntrypoint` nommé résout la
//     fonction dans la bibliothèque RACINE du bundle. Un point d'entrée placé
//     dans un fichier non importé par `main.dart` n'est pas résoluble de
//     façon garantie (le prototype précédent vivait dans un fichier isolé,
//     précisément parce qu'il n'était pas raccordé).
//
//  Ce point d'entrée ne fait qu'UNE chose : exécuter le cycle de rattrapage
//  et rendre son rapport. Aucune autre tâche, aucune planification.
// ══════════════════════════════════════════════════════════════════════════
@pragma('vm:entry-point')
void entreeArrierePlan() {
  WidgetsFlutterBinding.ensureInitialized();
  const MethodChannel canal =
      MethodChannel('com.racepredictor.predict/gains_tardifs_arriere_plan');
  canal.setMethodCallHandler((MethodCall appel) async {
    if (appel.method != 'executerCycle') return null;
    final RapportCycleArrierePlan rapport = await executerCycleArrierePlan();
    return rapport.toJson();
  });
  // ★ POIGNÉE DE MAIN : le handler est posé, on le dit à Kotlin. C'est Kotlin
  //   qui envoie alors « executerCycle ». Sans cette poignée, un ordre envoyé
  //   trop tôt (avant l'exécution du point d'entrée) serait perdu.
  canal
      .invokeMethod<void>('pret')
      .catchError((Object _) {});
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A36 : aucun consommateur de données avant admission exclusive du moteur.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      final autorise = await const MethodChannel(
              'com.racepredictor.predict/permissions')
          .invokeMethod<bool>('attendreMoteurGains');
      if (autorise != true) throw StateError('Moteur non autorisé');
    } catch (e) {
      debugPrint('[A36] démarrage refusé : $e');
      runApp(const MaterialApp(builder: cadreAdaptatif, home: Scaffold(body: SafeArea(
        child: Center(child: SingleChildScrollView(
          child: Text('Stockage indisponible. Fermez puis rouvrez l’application.')))))));
      return;
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 56 / É4-B4 — LA REPRISE DÉCIDE DU DÉMARRAGE (ARB-19).
  //
  //  ⚠️ DÉFAUT CORRIGÉ ICI, ET IL ÉTAIT RÉEL — MESURÉ AVANT CORRECTION :
  //
  //    `await RepriseRestaurationService.instance.executerAuDemarrage();`
  //    se trouvait APRÈS `AlertService.init()`, `IaMemoryService.init()`,
  //    `IaArchiveService.charger()`, `ArriveeOfficielleService.charger()`,
  //    `EloService.init()` et l'amorçage de la surveillance ELO, et son
  //    RÉSULTAT N'ÉTAIT AFFECTÉ À AUCUNE VARIABLE. Trois conséquences, toutes
  //    vérifiables :
  //
  //      1. la reprise modifiait des données APRÈS que les services les aient
  //         lues et mises en cache — l'application affichait donc un état que
  //         la reprise venait de corriger ;
  //      2. un échec de reprise n'empêchait RIEN : migrations, rafraîchissement
  //         automatique et `runApp()` s'enchaînaient sur un état partiel ;
  //      3. `exigerEtatSain()`, la protection écrite pour ce cas précis,
  //         n'avait AUCUN appelant de production.
  //
  //  ⚠️ CE QUI EST FAIT MAINTENANT, ET RIEN DE PLUS :
  //
  //    `AmorcageRestauration.executer()` ouvre le dépôt SANS charger l'ELO,
  //    exécute la reprise, puis RELIT le marqueur de suspension. Il rend un
  //    verdict. Sur verdict bloquant, AUCUN service consommateur n'est
  //    initialisé et l'application normale n'est pas construite : seul l'écran
  //    de récupération est affiché.
  //
  //  ⚠️ CE QUE CET ORDRE NE FAIT PAS : il ne touche ni aux formules, ni aux
  //  critères IA, ni aux poids, ni aux seuils, ni à l'ELO, ni aux règles
  //  financières, ni à la purge. `Restaurateur.reprendre()` n'est pas modifié :
  //  il décide, comme avant, et la décision est seulement CONSOMMÉE.
  // ══════════════════════════════════════════════════════════════════════
  final VerdictAmorcage verdict = await AmorcageRestauration.instance.executer();
  if (!verdict.autoriseFonctionnementNormal) {
    // Issue « C » de la consigne : récupération impossible, dépôt
    // inaccessible, exception, ou marqueur de suspension toujours présent.
    // Aucune suppression, aucun reset, aucun contournement : l'écran de
    // récupération propose de relancer la MÊME procédure.
    debugPrint('[main] ⛔ amorçage bloqué (${verdict.motif}) : démarrage '
        'normal refusé — écran de récupération affiché');
    runApp(
      EcranRecuperation(
        verdictInitial: verdict,
        // ★ AUDIT §3 — SORTIE DE RÉCUPÉRATION : INITIALISER, PUIS AFFICHER.
        //
        //   DÉFAUT MESURÉ AVANT CORRECTION : ce constructeur rendait
        //   `const PronosticHippiqueApp()` directement. Or sur blocage,
        //   `main()` a DÉJÀ fait `return` : aucun service consommateur n'a été
        //   initialisé. Une récupération réussie construisait donc
        //   l'application normale dont tous les providers pointaient sur des
        //   singletons vides — application inerte, sans aucun message d'erreur.
        //
        //   `_ApplicationApresRecuperation` exécute `_initialiserConsommateurs()`
        //   UNE SEULE FOIS après le premier rendu, c'est-à-dire la MÊME
        //   séquence que le démarrage ordinaire, puis affiche l'application.
        //   En cas d'échec, l'application normale n'est pas affichée.
        construireApplicationNormale: (_) => _ApplicationApresRecuperation(
          verdict: verdict,
        ),
      ),
    );
    return;
  }
  if (verdict.etat == EtatAmorcage.recupere) {
    debugPrint('[main] ✅ restauration interrompue reprise (${verdict.motif}) '
        'AVANT initialisation des services consommateurs');
  }

  await _initialiserConsommateurs();
  // ★ AUDIT §2 — EFFETS DE DÉMARRAGE : EXTRAITS, GARDÉS, ET EXÉCUTÉS PAR LES
  //   DEUX CHEMINS.
  //
  //   DÉFAUT MESURÉ AVANT CORRECTION : ce bloc (migrations one-shot gros paris,
  //   diagnostic différé, `DataRefreshService.init()`) était écrit EN LIGNE
  //   dans `main()`, APRÈS le `return` de l'issue bloquante. L'écran de
  //   récupération construisait donc `PronosticHippiqueApp`, qui enregistre
  //   `ChangeNotifierProvider.value(value: DataRefreshService.instance)`
  //   (l.436) — un service JAMAIS initialisé, présenté comme opérationnel :
  //   aucune minuterie de rafraîchissement, aucun cache local chargé. C'est
  //   littéralement le cas interdit par la consigne.
  //
  //   ⚠️ POURQUOI CE N'EST PAS DANS `_initialiserConsommateurs()` :
  //      `DataRefreshService.init()` crée une minuterie PERMANENTE. Rejouer la
  //      séquence d'initialisation après une nouvelle tentative créerait une
  //      SECONDE minuterie. La garde rend le rejeu sans effet APRÈS SUCCÈS, et
  //      c'est elle que les tests P3 mesurent.
  await _effetsDeDemarrage();
  runApp(const PronosticHippiqueApp());
  // ★ CHANTIER 56 / É1-C — point d'accroche de la purge des pronostics SQLite.
  //
  //   Placé APRÈS `runApp()` : il ne retarde JAMAIS le premier rendu (§7).
  //   Exécution SUPERVISÉE, une seule fois, sans nouveau processus ni nouveau
  //   minuteur permanent. Le service absorbe lui-même ses erreurs.
  //
  //   ⚠️ DÉSACTIVÉ PAR DÉFAUT (§15) : `kPurgeE1CActivee` vaut `false` tant que
  //      vous n'avez pas validé les résultats. Aucune suppression réelle.
  if (kPurgeE1CActivee) {
    PurgePronosticsSqlite.instance
        .executerPassage(mode: ModePurge.execution)
        .ignore();
  }
}

/// ★ AUDIT §2 — EFFETS DE DÉMARRAGE : UNE SEULE EXÉCUTION PAR PROCESSUS.
///
/// POURQUOI CETTE FONCTION EXISTE — DÉFAUT MESURÉ :
///
///   Les migrations one-shot, le diagnostic différé et `DataRefreshService.init()`
///   étaient écrits EN LIGNE dans `main()`, APRÈS le `return` de l'issue
///   bloquante. Sur le chemin de récupération, `PronosticHippiqueApp` était donc
///   construit avec `ChangeNotifierProvider.value(value: DataRefreshService.instance)`
///   alors que `DataRefreshService.init()` n'avait JAMAIS été appelé : un service
///   fourni à l'interface, jamais initialisé, donc présenté comme opérationnel
///   sans l'être (aucune minuterie, aucun cache local).
///
/// CE QUE LA GARDE PROTÈGE — ET POURQUOI ELLE EST OBLIGATOIRE :
///
///   `DataRefreshService.init()` appelle `_startAutoTimer()`, qui crée une
///   minuterie PERMANENTE. Si une nouvelle tentative de récupération rejouait
///   les effets de démarrage, il y aurait DEUX minuteries de rafraîchissement.
///   La garde rend tout rejeu APRÈS SUCCÈS sans effet : les migrations (déjà
///   idempotentes par leur propre drapeau) ne sont pas réémises, le diagnostic
///   différé n'est pas replanifié, et la minuterie n'est pas recréée.
///
/// ⚠️ CE QUI N'EST **PAS** ICI : la purge É1-C reste dans `main()` après
///    `runApp()`. Elle est désactivée par défaut (`kPurgeE1CActivee == false`)
///    et sa place — après le premier rendu — fait partie de la consigne §7.
///
/// ⚠️ DEUX DRAPEAUX, ET LA DISTINCTION EST ESSENTIELLE :
///
///   • `_effetsDemarrageEnCours` est armé AVANT la séquence et relâché à la
///     fin, quoi qu'il arrive. Il empêche une ENTRÉE CONCURRENTE (deux appels
///     simultanés), pas une nouvelle tentative après échec.
///   • `_effetsDemarrageEffectues` n'est armé QU'APRÈS SUCCÈS COMPLET. Il
///     interdit le rejeu.
///
///   `[MESURÉ]` Défaut de la première version : un drapeau unique armé avant la
///   séquence laissait croire que la séquence avait réussi alors qu'elle avait
///   pu échouer au milieu. Une tentative suivante était alors refusée, et
///   l'application restait bloquée sur un état partiel SANS possibilité de
///   réparation — l'inverse exact de ce que la garde doit faire.
///
///   Avec deux drapeaux : une exception en cours de séquence libère
///   `_effetsDemarrageEnCours`, laisse `_effetsDemarrageEffectues` à `false`,
///   donc une nouvelle tentative est POSSIBLE et repart de zéro ; et tant que
///   le succès n'est pas complet, l'application normale n'est jamais affichée.
bool _effetsDemarrageEffectues = false;
bool _effetsDemarrageEnCours = false;

/// ★ BLOC 3 / LOT 6 — A38 : attente PARTAGÉE de la séquence en cours.
///
/// Une entrée concurrente ne rend plus la main immédiatement : elle attend la
/// FIN RÉELLE de la séquence déjà en cours (succès, refus ou échec) et ne la
/// relance jamais. `null` quand aucune séquence n'est en cours.
Completer<void>? _attenteEffetsDemarrage;

Future<void> _effetsDeDemarrage() async {
  if (_effetsDemarrageEffectues) return;
  // Entrée concurrente : on ne rejoue pas une séquence déjà en cours.
  if (_effetsDemarrageEnCours) {
    // ★ A38 : cette entrée SHARE l'attente réelle de la séquence en cours et
    //   ne la relance jamais. `return` immédiat remplacé : il rendait la main
    //   alors que les migrations n'étaient pas encore achevées, donc un
    //   appelant (chemin de récupération, diagnostic) pouvait lire un dépôt
    //   en cours d'écriture et conclure à tort à une disponibilité réelle.
    final Completer<void>? attenteEnCours = _attenteEffetsDemarrage;
    if (attenteEnCours != null) await attenteEnCours.future;
    return;
  }
  _effetsDemarrageEnCours = true;
  final Completer<void> attente = Completer<void>();
  _attenteEffetsDemarrage = attente;
  try {
    // ═══════════════════════════════════════════════════════════════════
    //  ★ BLOC 3 / LOT 6 — A38 : LES QUATRE MIGRATIONS SONT ATTENDUES ET
    //    LEURS ISSUES RÉELLES SONT CONSOMMÉES.
    //
    //  ── CE QUI ÉTAIT FAUX ──────────────────────────────────────────────
    //    Les quatre appels étaient suivis de `.ignore()` : la séquence ne
    //    les attendait pas, et toutes leurs issues (refus de coordination,
    //    refus du magasin, erreur de lecture, fournisseur d'arrivées
    //    indisponible) étaient jetées. Le drapeau de succès
    //    `_effetsDemarrageEffectues` était armé quoi qu'il arrive : une
    //    migration refusée était donc présentée comme terminée, sans aucun
    //    rejeu possible — l'application restait partielle pour toujours.
    //
    //  ── CE QUE LE CORRECTIF FAIT ───────────────────────────────────────
    //    · la séquence ATTEND chaque migration, dans l'ordre historique ;
    //    · chaque issue est NOMMÉE (`ResultatMigrationDemarrage`) et
    //      journalisée — le succès ne se conclut pas sur un compteur, un log
    //      ou un drapeau relu en cache, mais sur l'écriture réellement
    //      acceptée + relecture, telle que la migration la rapporte ;
    //    · le succès n'est armé QUE si les QUATRE migrations ont réellement
    //      abouti. Sinon le drapeau reste faux, la migration concernée a
    //      laissé SON propre drapeau non posé, et une prochaine tentative la
    //      rejouera (les quatre sont idempotentes) ;
    //    · le diagnostic différé (lecture du dépôt) n'est planifié qu'une
    //      fois les migrations réellement disponibles ;
    //    · `DataRefreshService.init()`, les temporisateurs et les
    //      raccordements historiques restent NON BLOQUANTS : aucun `await`
    //      ne leur est ajouté, leur caractère historique est préservé.
    // ═══════════════════════════════════════════════════════════════════
    // ★ v10.76 : Migration one-shot gros paris (idempotente, jamais bloquante)
    // Doit être après IaMemoryService.init() (enregistrement du provider arrivées PMU)
    // Retourne MigrationGrosParisResult avec logs signaux/gagnants/quasiSupprimes
    final QuasiGrosParisService grosParis = QuasiGrosParisService.instance;
    final ResultatMigrationDemarrage migrationDesordre =
        await grosParis.migrerGrosParisDesordreSiBesoin();
    // ★ v10.77 : Migration stats v2 — force réinjection gros paris dans
    // PronosticResultatsRepository pour visibilité dans IA Stats / Calendrier / Précision.
    // Idempotente : protégée par flag 'ia_migration_gros_paris_stats_v2_done'.
    final ResultatMigrationDemarrage migrationStats =
        await grosParis.migrerGrosParisStatsSiBesoin();
    // ★ v10.79 : Migration types dérivés — évalue Tiercé/Quarté+/Quinté+ séparément
    // pour chaque signal Gros Paris. Écrit gagnants ET perdants dans le repository
    // afin que les stats par type soient correctes (Tiercé gagnant même si signal=Quinté+).
    // Idempotente : protégée par flag 'ia_migration_gros_paris_types_derives_v1_done'.
    final ResultatMigrationDemarrage migrationTypes =
        await grosParis.migrerStatsParTypesSiBesoin();
    // ★ v10.80 : Migration suite IA classique — réussites dérivées depuis topNIA figé.
    // Alimente le repository avec Tiercé/Quarté+/Quinté+ gagnants issus des pronostics IA.
    // source = 'suiteIAClassique', utilisableApprentissage = false (jamais gradient).
    // Idempotente : protégée par flag 'ia_migration_suite_ia_classique_v1_done'.
    final ResultatMigrationDemarrage migrationSuiteIA =
        await IaMemoryService.instance.migrerSuiteIAClassiqueSiBesoin();

    // ★ A38 : disponibilité RÉELLE des données migrées — les QUATRE issues.
    final bool migrationsDisponibles = migrationDesordre.aReussi &&
        migrationStats.aReussi &&
        migrationTypes.aReussi &&
        migrationSuiteIA.aReussi;
    if (!migrationsDisponibles) {
      // Jamais silencieux : chaque issue non aboutie est nommée. Le détail
      // (refus de coordination, refus du magasin, exception, lecture
      // impossible) est dans `ResultatMigrationDemarrage.detail`.
      if (kDebugMode) {
        debugPrint('[A38] migrations de démarrage NON toutes abouties — '
            'le succès N\'EST PAS armé, rejeu au prochain démarrage :');
        for (final ResultatMigrationDemarrage r
            in <ResultatMigrationDemarrage>[
          migrationDesordre,
          migrationStats,
          migrationTypes,
          migrationSuiteIA,
        ]) {
          if (!r.aReussi) debugPrint('[A38]   $r');
        }
      }
    }
    // ★ v10.77 : Diagnostic preuve injection — log 4 métriques au démarrage (debug only)
    // [1] chargés repo [2] injectés stats [3] Tiercé (toutes journées) [4] 0 violation gradient
    //
    // ★ BLOC 3 / LOT 2 — A39 : la date figée `DateTime(2026, 5, 21)` est
    //   RETIRÉE. Sans `dateVerif`, le rapport couvre les journées réellement
    //   présentes dans le dépôt au lieu d'un 21 mai arbitraire. Le diagnostic
    //   reste exactement le même par ailleurs ; il n'écrit rien.
    // ★ A38 : le diagnostic LIT le dépôt — il n'est planifié que si les
    //   migrations sont réellement disponibles (aucune lecture dépendante
    //   avant disponibilité réelle).
    if (kDebugMode && migrationsDisponibles) {
      Future.delayed(const Duration(seconds: 3), () {
        IaMemoryService.instance.diagnosticPronosticRepository();
      });
    }
    // Lancement du rafraîchissement automatique (immédiat + toutes les 15 min)
    // Note : on lance sans await pour ne pas bloquer le démarrage de l'UI,
    // mais on s'assure bien que la Future est lancée via un ignore explicite.
    DataRefreshService.init().ignore();

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ CHANTIER 56 / LOT 2 / É5 — ARB-53 : BRANCHEMENT DU COORDINATEUR
    //    DE RAPPROCHEMENT (événement B, §3.B)
    //
    //  ── POURQUOI ICI, ET PAS DANS `PmuProvider` ────────────────────────────
    //
    //    `PmuProvider` publie un fait brut : « une acquisition a été
    //    réellement conservée pour cette course ». Il ne connaît ni T₀, ni le
    //    coordinateur, ni le moteur IA — c'est ce que le §2 exige.
    //
    //    L'amorçage est le SEUL endroit qui connaît les deux mondes : il
    //    installe le branchement, une fois par processus, et le coordinateur
    //    devient alors le seul responsable du rapprochement.
    //
    //  ── CE QUE CE BRANCHEMENT NE FAIT PAS ─────────────────────────────────
    //
    //    · aucun appel réseau supplémentaire : il réagit à une acquisition
    //      DÉJÀ effectuée par le chemin historique ;
    //    · aucune collecte redondante : le rapprochement ne lit que ce qui est
    //      déjà en dépôt ;
    //    · aucune modification du comportement historique si le rapprochement
    //      échoue : la fonction ne lève jamais, et l'erreur est absorbée par
    //      `PmuProvider` lui-même (try/catch autour de la notification).
    //
    //  ── POURQUOI `unawaited` ──────────────────────────────────────────────
    //
    //    Le §7 impose de ne pas transformer les opérations historiques en
    //    opérations bloquantes. `PmuProvider` notifie de façon SYNCHRONE et
    //    rend la main ; c'est la Future du rapprochement qui est abandonnée
    //    ici, avec ses erreurs observées par le coordinateur (qui ne lève pas).
    // ═══════════════════════════════════════════════════════════════════════
    PmuProvider.surConservationConfirmee = (dateIso, reunion, course) {
      unawaited(_rapprocherApresAcquisition(dateIso, reunion, course));
    };

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ G.53 — RACCORDEMENT DU DÉCLENCHEMENT DE LA RECALIBRATION DYNAMIQUE
    //
    //  ── CE QUI MANQUAIT, ET QU'IL FALLAIT COMBLER ─────────────────────────
    //
    //  Le gestionnaire et le travail lourd sont écrits et testés (G.52), mais
    //  PERSONNE NE LES INSTALLAIT : l'écouteur de la notification valait `null`,
    //  donc la publication L0/L1 était INERTE et `executerRecalibration()`
    //  restait sans appelant de production. Ce bloc est cet appelant.
    //
    //  ── POURQUOI ICI, ET PAS AILLEURS ────────────────────────────────────
    //
    //  Même raison que le branchement ARB-53 juste au-dessus : `main.dart` est
    //  le seul endroit qui connaît À LA FOIS le monde de la persistance
    //  officielle (L0/L1) et celui du laboratoire. Les écrans, eux, ne doivent
    //  jamais déclencher une recalibration (garde F.2).
    //
    //  ── POURQUOI APRÈS `IaMemoryService.init()` ET `ArriveeOfficielleService
    //     .charger()` ────────────────────────────────────────────────────────
    //
    //  · `IaMemoryService.init()` prépare le magasin de calibration ; sans lui,
    //    `magasinCalibrationEffectif()` rendrait `null` et la recalibration ne
    //    pourrait rien persister ;
    //  · `ArriveeOfficielleService.charger()` a déjà rejoué la file d'attente
    //    persistée : les arrivées confirmées AVANT ce démarrage sont donc en
    //    mémoire et relisibles — c'est ce qui permet de ne rien perdre après
    //    une interruption ou un redémarrage.
    //
    //  ── CE QUE CE BLOC NE FAIT PAS ────────────────────────────────────────
    //
    //  · AUCUNE double inscription : `surResultatOfficielPersiste` REMPLACE
    //    l'écouteur (voir `resultat_officiel_publie.dart`) — l'affecter deux
    //    fois ne crée jamais deux abonnés ;
    //  · AUCUNE recalibration bloquante : `surPublication` est SYNCHRONE et ne
    //    fait que COMPTER une demande ; le travail lourd part en `unawaited` ;
    //  · AUCUN effet sur l'écriture officielle : la publication ne lève jamais ;
    //  · AUCUNE lecture réseau, AUCUNE écriture de pronostic, AUCUN poids touché.
    // ═══════════════════════════════════════════════════════════════════════
    unawaited(_installerDeclenchementRecalibration());

    // ★ LE SUCCÈS EST ARMÉ ICI, PAS AVANT. Si une exception remonte, ce
    //   drapeau reste `false` et une nouvelle tentative est possible.
    // ★ A38 : il n'est armé QUE si les QUATRE migrations ont réellement
    //   abouti (écriture acceptée + relecture). Une migration refusée ou en
    //   échec laisse ce drapeau faux : elle sera rejouée, sans perte ni
    //   doublon (les quatre sont idempotentes et ne consomment leur drapeau
    //   que sur un succès réel).
    if (migrationsDisponibles) {
      _effetsDemarrageEffectues = true;
    }
  } finally {
    // Quoi qu'il arrive — succès, exception, ou `return` — l'entrée est
    // relâchée. Sans ce `finally`, une exception laisserait
    // `_effetsDemarrageEnCours == true` et bloquerait à jamais toute
    // nouvelle tentative : le défaut serait pire que celui corrigé.
    // ★ A38 : l'attente partagée est libérée ICI, après la séquence réelle :
    //   toute entrée concurrente qui attendait reprend la main MAINTENANT,
    //   et seulement maintenant. Une attente jamais complétée serait un gel.
    _attenteEffetsDemarrage = null;
    _effetsDemarrageEnCours = false;
    if (!attente.isCompleted) attente.complete();
  }
}

/// ★ CHANTIER 56 / LOT 2 / É5 — ARB-53 §3.B : RAPPROCHEMENT APRÈS ACQUISITION.
///
/// ── CE QUE CETTE FONCTION EST, ET CE QU'ELLE N'EST PAS ────────────────────
///
/// Ce n'est PAS le coordinateur : c'est le seul adaptateur entre le fait brut
/// publié par `PmuProvider` (« une acquisition a été réellement conservée,
/// pour le triplet date/réunion/course ») et le coordinateur, qui raisonne sur
/// des objets, pas sur un triplet.
///
///   · `PmuProvider` ne connaît ni T₀ ni le moteur IA (§2) : il publie un
///     triplet de trois types primitifs, et rien de plus ;
///   · le coordinateur a besoin de l'heure de départ APPLICABLE MAINTENANT et
///     du nombre de partants, qu'il ne peut pas déduire d'un triplet ;
///   · cette fonction les résout depuis le PROGRAMME DÉJÀ CHARGÉ, sans aucun
///     appel réseau (§3 : « Aucun nouvel appel réseau. Aucune collecte
///     redondante. »).
///
/// ── CE QU'ELLE NE FABRIQUE JAMAIS (§4) ────────────────────────────────────
///
/// Si la course n'est pas dans le programme en mémoire, ou si son identité est
/// ambiguë, ou si le programme décrit un autre jour, la résolution rend
/// `trouvee == false` et les DEUX valeurs restent `null`. Le verdict T−10
/// correspondant sera alors `indetermine`, et le coordinateur ne persistera
/// aucune référence exploitable. C'est exact : on ne dispose pas de la preuve.
///
/// Un `DateTime.now()` ou un `0` de repli produirait au contraire un verdict
/// « disponible » sur une heure inventée — exactement ce que le §8 interdit
/// (« Ne jamais fabriquer rétroactivement une actualisation prétendument
/// réalisée à T−10 »).
///
/// ── CE QU'ELLE NE PEUT PAS CASSER (§7) ────────────────────────────────────
///
/// `PmuProvider` l'appelle dans un `try/catch` : même si cette fonction levait,
/// l'acquisition PMU ne serait pas interrompue. Elle ne lève pas pour autant —
/// elle observe et nomme, en `debugPrint` uniquement, jamais en exception.
/// Aucune écriture n'est effectuée ici : tout appartient au coordinateur.
///
/// ⚠️ Les données déjà conservées avant que T₀ n'existe ne sont NI perdues NI
///    antidatées : elles restent dans `pronostics`, et l'événement A (§3.A) les
///    retrouvera. C'est le coordinateur qui le garantit, pas cette fonction.
Future<void> _rapprocherApresAcquisition(
  String dateIso,
  int reunion,
  int course,
) async {
  try {
    final ContexteCoursePmu contexte =
        CoordinateurRapprochementPmu.resoudreContexteDepuisProgramme(
      reunions: DataRefreshService.instance.reunions,
      dateIso: dateIso,
      reunion: reunion,
      course: course,
    );

    if (kDebugMode && !contexte.trouvee) {
      debugPrint('[ARB-53/B] R${reunion}C$course du $dateIso : contexte non '
          'établi (${contexte.motif}). Rapprochement tenté avec des preuves '
          'temporelles nulles, jamais inventées.');
    }

    final ResultatRapprochement? r =
        await CoordinateurRapprochementPmu().apresAcquisitionExterne(
      dateIso: dateIso,
      reunion: reunion,
      course: course,
      heureDepartCourante: contexte.heureDepartCourante,
      nombrePartants: contexte.nombrePartants,
    );

    if (kDebugMode) {
      // Compte rendu OBSERVÉ, y compris les issues « rien à faire ». Un
      // `sansReferenceT0` n'est pas un échec : c'est « T₀ n'existe pas encore,
      // la donnée reste conservée ». Le journal doit le dire ainsi.
      debugPrint('[ARB-53/B] R${reunion}C$course du $dateIso → '
          '${r?.issue.name ?? "aucun résultat"}'
          '${r == null ? '' : ' (${r.cleIdentite ?? "identité non résolue"})'}');
    }
  } catch (e) {
    // Défense en profondeur : le coordinateur ne lève pas, mais cette fonction
    // est appelée en `unawaited`. Une exception non observée ici deviendrait
    // une erreur asynchrone non capturée — elle est donc absorbée et nommée.
    // Ni l'acquisition PMU ni le pronostic IA n'en dépendent.
    if (kDebugMode) {
      debugPrint('[ARB-53/B] rapprochement impossible pour '
          'R${reunion}C$course du $dateIso : $e. L\'acquisition PMU et le '
          'pronostic restent inchangés.');
    }
  }
}

/// ✚ G.53 — INSTALLE LE DÉCLENCHEMENT DE LA RECALIBRATION DYNAMIQUE.
///
/// ── CE QU'ELLE LIE, ET POURQUOI ICI ─────────────────────────────────────────
///
/// Le gestionnaire (`declenchement_recalibration_production.dart`) décide QUAND
/// sans savoir COMMENT. Le COMMENT — construire le corpus admissible puis
/// exécuter la recalibration — vit dans `service_recalibration_dynamique.dart`,
/// qui est le seul propriétaire légitime du moteur. Cette fonction est le SEUL
/// endroit du dépôt où les deux se rencontrent.
///
/// ⚠️ Elle n'est PAS un second moteur : toutes les décisions (plancher 2 000,
///    séparation chronologique, déclencheur statistique, cohérence, refus d'une
///    calibration incohérente) restent dans les modules déjà validés. Elle ne
///    fait que fournir des fonctions de lecture et de persistance.
///
/// ── IDEMPOTENCE ────────────────────────────────────────────────────────────
///
/// Un drapeau de processus interdit d'installer deux gestionnaires distincts.
/// Même sans ce drapeau, l'affectation de l'écouteur REMPLACE : il n'existe
/// jamais deux abonnés. Le drapeau sert à ne pas recréer un gestionnaire qui
/// perdrait l'état en mémoire (clés en attente) — c'est la protection réelle.
bool _declenchementRecalibrationInstalle = false;

Future<void> _installerDeclenchementRecalibration() async {
  if (_declenchementRecalibrationInstalle) return;
  try {
    final MagasinCalibration? magasin =
        IaMemoryService.instance.magasinCalibrationEffectif();
    if (magasin == null) {
      // Le magasin n'est pas prêt : on n'installe RIEN plutôt que d'installer
      // un gestionnaire qui échouerait à chaque exécution. L'écriture
      // officielle n'en dépend pas.
      if (kDebugMode) {
        debugPrint('[G.53] magasin de calibration indisponible : '
            'déclenchement NON installé (aucun effet sur les écritures).');
      }
      return;
    }

    final DeclenchementRecalibrationProduction gestionnaire =
        DeclenchementRecalibrationProduction(
      // ── Lire le corpus admissible et son empreinte ──────────────────────
      //    Le lecteur du laboratoire est en LECTURE SEULE ; la résolution de
      //    l'arrivée passe par la chaîne L0 → L1 déjà validée.
      lireCorpus: () async {
        final LectureObservationsConservees lecture =
            await lireObservationsDeProduction();
        if (!lecture.estDisponible) return null;
        final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
        if (depot == null) return null;
        // ✚ G.57 — L'empreinte est calculée par le SERVICE, qui seul connaît
        //    `CourseCalibrable`. `main.dart` ne nomme donc plus le type de la
        //    course et n'itère plus sur le corpus : le `dynamic` qui servait
        //    de contournement a disparu, et avec lui la seule vérification de
        //    type qui manquait sur un chemin d'amorçage.
        final ({String empreinte, int nbCourses}) calcul =
            await empreinteCorpusRecalibration(
          lecture: lecture,
          statistiques: StatistiquesComparatives(depot: depot),
        );
        return EmpreinteCorpus(
          empreinte: calcul.empreinte,
          nbCourses: calcul.nbCourses,
        );
      },
      persister: persisterEtatDeclenchement,
      maintenant: () => DateTime.now(),
      // La barrière est LUE À L'EXÉCUTION : une notification née avant une
      // réinitialisation ne peut pas la traverser.
      resetEnCours: () => DataRefreshService.instance.resetEnCours,
      // ★★ G.69 — ANOMALIE 6 : LA GÉNÉRATION DE DONNÉES, LUE À L'EXÉCUTION.
      //
      //   `resetEnCours` est TEMPORAIRE : il retombe quand le reset se termine.
      //   Un calcul commencé avant un reset et terminé après ne verrait donc
      //   aucune barrière. La génération, elle, ne redescend jamais : la
      //   comparer avant/après le calcul détecte le reset survenu PENDANT.
      //   La liaison vit dans `generation_donnees_recalibration.dart`, qui seul
      //   sait quels compteurs font foi — `main.dart` ne les nomme pas.
      generation: generationDonneesRecalibration,
      // ── Le travail lourd, déjà lié ──────────────────────────────────────
      executer: () async {
        final LectureObservationsConservees lecture =
            await lireObservationsDeProduction();
        if (!lecture.estDisponible) {
          // ⚠️ ÉCHEC TECHNIQUE, et pas « rien à faire » : le corpus n'a pas pu
          //    être lu, donc AUCUN calcul n'a eu lieu. Les trois faits sont
          //    rendus séparément (G.69/A6-3).
          return const ResultatExecutionRecalibration(
            executee: false,
            echecTechnique: true,
          );
        }
        final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
        if (depot == null) {
          return const ResultatExecutionRecalibration(
            executee: false,
            echecTechnique: true,
          );
        }
        final BilanRecalibration? bilan =
            await recalibrerDepuisObservationsConservees(
          lecture: lecture,
          statistiques: StatistiquesComparatives(depot: depot),
          magasin: magasin,
          maintenant: DateTime.now(),
        );
        if (kDebugMode && bilan != null) {
          debugPrint('[G.53] recalibration → ${bilan.libelle} '
              '(effectif ${bilan.effectifDisponible}, '
              'persistée ${bilan.persistee})');
        }
        if (bilan == null) {
          // Le dépôt n'était pas ouvert : rien n'a été tenté. C'est un échec
          // TECHNIQUE, jamais un refus scientifique.
          return const ResultatExecutionRecalibration(
            executee: false,
            echecTechnique: true,
          );
        }
        // ★★ G.69 — ANOMALIE 6 (A6-2) : L'EMPREINTE EST CELLE DES DONNÉES QUI
        //    ONT SERVI AU CALCUL. `bilan.empreinteCorpus` est calculée sur la
        //    liste exacte passée à `executerRecalibration` — pas relue ailleurs,
        //    ni avant, ni après. C'est elle, et elle seule, que le gestionnaire
        //    enregistrera.
        //
        // ★★ G.69 — ANOMALIE 6 (A6-3) : TROIS FAITS DISTINCTS.
        //
        //    · `persistee`     → la recalibration a été calculée ET persistée ;
        //    · `!estReussie`   → le module validé a REFUSÉ, pour un motif de
        //                        fond (plancher 2 000, découpage impossible,
        //                        β non estimable…) ;
        //    · echecEcriture   → armé mais non persisté, à retenter
        //    · sinon           → le calcul a abouti mais n'a RIEN persisté
        //                        (déclencheur statistique non armé). Ce n'est
        //                        pas une panne : le corpus a été examiné.
        final bool refusScientifique =
            bilan.resultat != null && !bilan.resultat!.estReussie;
        return ResultatExecutionRecalibration(
          executee: bilan.persistee,
          empreinteUtilisee: bilan.empreinteCorpus,
          refusScientifique: refusScientifique,
          // Une écriture refusée peut rendre false sans lever d’exception.
          echecTechnique: bilan.echecEcriture,
        );
      },
    );

    await gestionnaire.chargerEtat();
    installerDeclenchementRecalibration(gestionnaire);
    _declenchementRecalibrationInstalle = true;

    // ★★ G.69 — ANOMALIE 6 (A6-6) : LE GESTIONNAIRE EST RENDÚ RECHARGEABLE.
    //
    //   `rechargerEtat()` existait et n'avait AUCUN APPELANT. Sans ce câblage,
    //   après une réinitialisation ou une restauration, le gestionnaire gardait
    //   en MÉMOIRE ses `clesVues` et son `empreinteCorpus` d'avant — donc une
    //   empreinte qui ne correspondait plus à rien, et la première recalibration
    //   légitime ne partait jamais.
    //
    //   ⚠️ Ce n'est PAS un cycle de vie T−10 : le câblage est DISTINCT, et
    //      `BackupService` ne connaît toujours pas le gestionnaire. Il reçoit une
    //      fonction, exactement comme pour le déclencheur T−10.
    BackupService.cablerRechargementDeclencheurRecalibration(
      gestionnaire.rechargerEtat,
    );

    // ═══════════════════════════════════════════════════════════════════════
    //  ★ G.58 — RATTRAPAGE DES RÉSULTATS OFFICIELS DÉJÀ PERSISTÉS
    //
    //  ── LE TROU MESURÉ QUE CE BLOC FERME ──────────────────────────────────
    //
    //  L'écouteur vient d'être installé. Mais `ArriveeOfficielleService
    //  .charger()` — appelé PLUS TÔT dans l'amorçage — a déjà REJOUÉ la file
    //  d'attente persistée, et chaque shard confirmé pendant ce rejeu a
    //  publié un fait au moment où l'écouteur valait encore `null` :
    //  `publierResultatOfficielPersiste` sort immédiatement dans ce cas.
    //  Le même trou couvre toute interruption survenue entre l'écriture
    //  confirmée et le traitement de sa notification.
    //
    //  ── CE QUE CE BLOC FAIT, ET RIEN DE PLUS ─────────────────────────────
    //
    //  Il relit ce qui est DÉJÀ PERSISTÉ (L0 ∪ L1) et le REJOUE au gestionnaire
    //  par le MÊME point d'entrée que la notification. Aucun second moteur,
    //  aucun second stockage, aucune cadence : les décisions (plancher 2 000,
    //  déclencheur statistique, empreinte, cohérence) restent entières au
    //  module validé, et la déduplication reste celle du gestionnaire
    //  (`clesVues`, clé `mois/courseKey` — identique à celle de la publication).
    //
    //  ── AUCUNE FENÊTRE ENTRE L'INSTALLATION ET LE RATTRAPAGE ──────────────
    //
    //  Les deux opérations alimentent le MÊME `Set` et le MÊME verrou : un fait
    //  publié entre elles porte la MÊME clé, donc il est soit rattrapé, soit
    //  déjà compté — jamais perdu, jamais compté deux fois. L'ordre importe
    //  donc peu, et c'est ce qui rend la séquence sûre sans atomicité.
    //
    //  ── CE QU'IL NE FAIT JAMAIS ───────────────────────────────────────────
    //
    //  · il NE BLOQUE PAS le démarrage : `surPublication` est synchrone, et le
    //    travail lourd part en `unawaited` depuis le gestionnaire lui-même ;
    //  · il N'INTERVIENT PAS pendant une réinitialisation ou une restauration
    //    inachevée : la barrière est lue avant ET après l'énumération ;
    //  · il n'ALTÈRE AUCUNE écriture officielle et n'ajuste aucun poids.
    // ═══════════════════════════════════════════════════════════════════════
    unawaited(_rattraperDeclenchementsAuDemarrage(gestionnaire));

    if (kDebugMode) {
      debugPrint('[G.53] déclenchement de la recalibration INSTALLÉ '
          '(${gestionnaire.clesVues.length} clé(s) déjà vues).');
    }
  } catch (e) {
    // L'installation ne doit jamais empêcher l'application de démarrer, et
    // jamais altérer une écriture officielle. Le déclenchement reste alors
    // inerte : c'est le comportement d'avant ce raccordement.
    if (kDebugMode) {
      debugPrint('[G.53] installation impossible : $e. '
          'Le déclenchement reste inerte (aucun effet sur le reste).');
    }
  }
}

/// ★ G.58 — RATTRAPE LES DÉCLENCHEMENTS DU DÉMARRAGE.
///
/// ── CE QU'ELLE EST, ET CE QU'ELLE N'EST PAS ────────────────────────────────
///
/// C'est l'appelant du module de rattrapage (`rattrapage_declenchement_
/// recalibration.dart`). Elle lui fournit la seule chose qu'il ne peut pas
/// connaître seul : le gestionnaire installé et la barrière de
/// réinitialisation/restauration. Elle ne calcule RIEN, ne décide RIEN et
/// n'écrit RIEN.
///
/// ── POURQUOI `unawaited` ET UN `try/catch` TOTAL ──────────────────────────
///
/// Le démarrage ne doit jamais dépendre de ce rattrapage : une lecture L0/L1
/// défaillante, un stockage illisible ou une exception inattendue laisseraient
/// sinon l'application dans un état indéterminé. Le rattrapage est donc
/// abandonné — mais son échec est NOMMÉ en debug, jamais silencieux.
///
/// ⚠️ Aucune horloge n'est lue ici, aucune cadence n'est créée : le rattrapage
///    a lieu UNE fois, à l'amorçage.
Future<void> _rattraperDeclenchementsAuDemarrage(
    DeclenchementRecalibrationProduction gestionnaire) async {
  try {
    final BilanRattrapageDeclenchement bilan =
        await rattraperDeclenchementsAuDemarrage(
      gestionnaire: gestionnaire,
      // La barrière est LUE À L'EXÉCUTION, comme pour le gestionnaire : une
      // réinitialisation née entre-temps ne peut pas être traversée.
      resetEnCours: () => DataRefreshService.instance.resetEnCours,
    );
    if (kDebugMode) {
      debugPrint('[G.58] rattrapage → ${bilan.total} fait(s) persisté(s), '
          '${bilan.rejoues} rejoué(s), ${bilan.dejaConnus} déjà connu(s)'
          '${bilan.refuseBarriere ? ' — REFUSÉ (${bilan.motif})' : ''}.');
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[G.58] rattrapage impossible : $e. '
          'Le déclenchement reste celui des notifications en direct.');
    }
  }
}

/// ★ AUDIT §3 — SÉQUENCE D'INITIALISATION DES SERVICES CONSOMMATEURS.
///
/// ⚠️ DÉFINITION UNIQUE, ET C'EST DÉLIBÉRÉ.
///
///   Avant cette correction, la séquence n'existait qu'À UN endroit : la suite
///   linéaire de `main()`, après la décision d'amorçage. L'écran de récupération
///   construisait `PronosticHippiqueApp` sans la rejouer — et comme `main()` avait
///   déjà fait `return`, une récupération RÉUSSIE rendait la main à une
///   application dont AUCUN service n'avait chargé ses données. L'écran
///   affichait alors une application inerte : c'est précisément le
///   « fonctionnement normal sur un état non établi » que la consigne interdit.
///
///   Extraire la séquence en une fonction unique garantit que les deux chemins
///   — démarrage ordinaire et sortie de récupération — exécutent exactement le même
///   code. Une duplication aurait rendu une divergence probable ; une fonction
///   unique la rend impossible.
///
/// ⚠️ CE QUI N'EST **PAS** ICI, ET POURQUOI : les migrations one-shot
///    (`QuasiGrosParisService`), `DataRefreshService.init()` et le crochet de
///    purge restent dans `main()`. Ce sont des EFFETS DE DÉMARRAGE (réécritures
///    idempotentes, minuterie périodique, purge), pas des initialisations de
///    consommateur. Les rejouer après une récupération créerait une SECONDE
///    minuterie de rafraîchissement — un défaut, pas une réparation.
/// Traduit le verdict d'amorçage en contexte de démarrage pour ARB-36.
///
/// ── CE QUE CETTE FONCTION FAIT, ET RIEN DE PLUS ──────────────────────────
///   Elle LIT `AmorcageRestauration.instance.dernier`, verdict DÉJÀ calculé
///   plus haut dans `main()`, et le traduit en [ContexteDemarrage]. Aucun
///   accès disque, aucune écriture, aucun second appel à la reprise.
///
/// ── POURQUOI CE N'EST PAS UNE HYPOTHÈSE ──────────────────────────────────
///   `EtatAmorcage.recupere` est rendu UNIQUEMENT quand
///   `Restaurateur.reprendre()` a réellement traité un travail interrompu
///   (`amorcage_restauration.dart`, table de décision `_decider`). Ce n'est
///   donc pas une inférence : c'est le résultat mesuré de la reprise.
///
/// ⚠️ Si aucun verdict n'existe (test unitaire, appel hors `main()`),
///    `ordinaire` est rendu — le contexte le MOINS contraignant. Ce n'est pas
///    une conclusion sur l'installation : c'est l'absence de contexte
///    explicite, et le module ARB-36 retombe alors sur les faits matériels
///    puis, à défaut, sur l'incertitude déclarée.
ContexteDemarrage _contexteDepuisAmorcage() {
  final verdict = AmorcageRestauration.instance.dernier;
  if (verdict == null) return ContexteDemarrage.ordinaire;
  if (verdict.etat == EtatAmorcage.recupere) {
    return ContexteDemarrage.repriseApresInterruption;
  }
  if (verdict.suspenduAvant != null || verdict.suspendu != null) {
    return ContexteDemarrage.repriseApresInterruption;
  }
  return ContexteDemarrage.ordinaire;
}

Future<void> _initialiserConsommateurs() async {
  // ════════════════════════════════════════════════════════════════════════
  //  ★ ARB-36 — IDENTIFICATION DE LA PREMIÈRE INSTALLATION.
  //
  //  ⚠️ LE CRITÈRE PRÉCÉDENT (« le magasin SharedPreferences est totalement
  //     vide ») EST DÉFINITIVEMENT ABANDONNÉ. Mesuré, il était faux dans trois
  //     situations : (1) toute écriture antérieure — y compris une migration —
  //     le rendait faux ; (2) une sauvegarde restaurée VIDE DE TOUTE CLÉ était
  //     indiscernable d'une installation neuve ; (3) il ne survivait ni à une
  //     interruption, ni à un rollback.
  //
  //  ⚠️ ORDRE DE CONSULTATION, IMPOSÉ PAR ARB-36 (« préférer d'abord une
  //     information fiable existante : contexte de démarrage, résultat de
  //     reprise ») :
  //       1. contexte de démarrage explicite (`AmorcageRestauration`, déjà
  //          exécuté plus haut dans `main()`) ;
  //       2. résultat de reprise (verdict d'amorçage : reprise effectuée,
  //          instantané suspendu avant ou après) ;
  //       3. faits matériels observables (marqueur local, clés présentes,
  //          base/archives/config/sauvegardes) — utilisés comme EXISTENCE,
  //          jamais convertis en date ;
  //       4. incertitude déclarée : l'âge reste INDÉTERMINÉ et RIEN n'est
  //          écrit.
  //
  //  ⚠️ LE MODE TRANSMIS N'EST `premiereInstallation` QUE si l'issue est
  //     réellement `premiereInstallation`. Le défaut reste donc prudent.
  //
  //  ⚠️ CE QUE CECI NE FAIT PAS : aucune formule, aucun niveau, aucune forme,
  //     aucune progression, aucun apprentissage, aucun rating ELO, aucun seuil,
  //     aucun badge. Seul le MODE transmis à `init()` en dépend.
  // ════════════════════════════════════════════════════════════════════════
  final DiagnosticInstallation diagnosticInstallation =
      await IdentificationInstallation.identifier(
    contexte: _contexteDepuisAmorcage(),
  );
  final ModeInitPersonnalite modePersonnalite =
      diagnosticInstallation.issue == IssueInstallation.premiereInstallation
          ? ModeInitPersonnalite.premiereInstallation
          : ModeInitPersonnalite.rechargement;
  if (kDebugMode) {
    debugPrint('[main] ARB-36 installation : '
        '${diagnosticInstallation.issue.name} → mode ${modePersonnalite.name}');
    debugPrint('[main] ARB-36 raison : ${diagnosticInstallation.raison}');
    for (final f in diagnosticInstallation.faitsObservables) {
      debugPrint('[main] ARB-36 fait : $f');
    }
  }

  await AlertService.init();
  await IaMemoryService.init();
  // ★ A1/R1 — L'archive est chargée AVANT `runApp()` afin que les séries
  //   Premium (Home, Best Bet) retrouvent les pronostics évincés dès le
  //   PREMIER rendu. Sans ce chargement, le repli d'A1 reste sans effet
  //   (`versionRetenue` renvoie null) : le calendrier était le seul écran à
  //   déclencher `charger()`, et seulement à son ouverture.
  //   • `charger()` est idempotent : l'appel du calendrier devient un no-op.
  //   • Aucun chargement disque répétitif (mesuré : 2e appel ≈ 0,1 ms).
  //   • Il absorbe ses erreurs : une panne de stockage ne bloque pas le
  //     démarrage, le comportement redevient celui d'avant A1.
  //   • Lecture seule : rien n'est réinjecté dans les 600 pronostics actifs.
  await IaArchiveService.instance.charger();
  // ★ L2-1 — Initialisation de L0 AVANT `runApp()`.
  //
  //   `ArriveeOfficielleService.arrivee()` lit UNIQUEMENT la RAM (`_shards`)
  //   et ne déclenche AUCUN chargement. Sans cet appel, le service resterait
  //   `_charge == false` tant qu'aucune arrivée n'aurait été capturée dans le
  //   cycle courant (`zone_turf_service.dart:293` sort AVANT `charger()` si
  //   `entrees` est vide). L'affichage L0 retournerait alors `null` en
  //   silence, alors que les arrivées sont bien sur le disque.
  //
  //   • `charger()` est idempotent : l'appel de `zone_turf_service` devient
  //     un no-op (mesuré : retour immédiat si `_charge`).
  //   • Il absorbe ses erreurs : une panne de stockage ne bloque pas le
  //     démarrage.
  //   • Il peut REJOUER la file d'attente déjà persistée (`persisterEnAttente`)
  //     — reprise d'entrées préexistantes, jamais création. Rejeu par
  //     processus, gardé par `_rejeuFileEffectue`.
  //   • AUCUN effet sur l'IA : pas d'apprentissage, pas de poids, pas de
  //     seuil, pas d'ELO, aucun appel réseau, aucune arrivée créée.
  await ArriveeOfficielleService.instance.charger();
  await EloService.init();
  // ══════════════════════════════════════════════════════════════════════
  // ★ ARB-57.2 — RESTAURATION DU JOURNAL DE RÉGULARISATIONS AU DÉMARRAGE.
  //
  //  POURQUOI ICI, ET CE QUE CELA CHANGE RÉELLEMENT : le service est créé par
  //  `PmuProvider` (il ne peut pas exister avant), mais le journal doit être
  //  lu AVANT que l'utilisateur puisse ouvrir un dialogue de régularisation.
  //  `restaurerAuDemarrage()` est IDEMPOTENTE : l'appel du provider devient un
  //  no-op, exactement comme `charger()` pour L0.
  //
  //  ⚠️ ELLE NE RÉAPPLIQUE JAMAIS UNE RÉGULARISATION TERMINÉE. Elle lit le
  //     journal, puis examine les SEULES opérations interrompues (statut non
  //     terminal) en comparant le ticket à `avant` et `apres` — deux valeurs
  //     journalisées AVANT l'écriture. Une opération terminée n'est pas
  //     touchée : la réappliquer écraserait une modification intervenue depuis.
  //
  //  ⚠️ AUCUN APPRENTISSAGE. `service_regularisation_ticket.dart` n'importe ni
  //     `ia_memory_service`, ni `elo_service`, ni calibration : la séparation
  //     est tenue par ABSENCE D'IMPORT. Cet appel ne peut donc ni ajuster un
  //     poids, ni un seuil, ni un ELO.
  //
  //  ⚠️ IL ABSORBE SES ERREURS : une lecture défaillante ne bloque pas le
  //     démarrage — mais elle est SIGNALÉE (`derniereRestaurationEchouee`), et
  //     le service refuse alors toute nouvelle opération plutôt que d'écraser
  //     un historique illisible.
  await PmuProvider.restaurerJournalRegularisations();
  // ══════════════════════════════════════════════════════════════════════
  // ★ R21 §ELO — AMORÇAGE DE LA SURVEILLANCE AU DÉMARRAGE.
  //
  //  DEUX OPÉRATIONS, DANS CET ORDRE, ET LA RAISON DE CHACUNE :
  //
  //  1. `rafraichirCache()` : charge en mémoire la liste persistée
  //     (`surveillance_elo_v1`). SANS cet appel, `indicateurPour()` rendrait
  //     toujours `null` et l'indicateur visuel ne s'afficherait JAMAIS — le
  //     défaut serait silencieux. Placé APRÈS `EloService.init()` pour que les
  //     ratings soient chargés.
  //
  //  2. `actualiserDepuisElo()` : réconcilie la liste avec les ratings réels.
  //     Couvre le cas où une mise à jour ELO est survenue alors que la
  //     surveillance n'était pas encore branchée (installation antérieure), et
  //     le cas d'une restauration de sauvegarde. `actualiserDepuisElo` ne fait
  //     RIEN si `EloService` n'a aucun rating en mémoire : la liste n'est donc
  //     jamais écrasée par un état non chargé.
  //
  //  ⚠️ Les deux sont sous `try/catch` : une surveillance indisponible ne doit
  //     jamais empêcher l'application de démarrer.
  // ══════════════════════════════════════════════════════════════════════
  try {
    await CoordinationSurveillanceElo.instance.rafraichirCache();
    await CoordinationSurveillanceElo.instance.actualiserDepuisElo();
  } catch (e) {
    debugPrint('[main] ⚠️ §ELO amorçage surveillance impossible : $e');
  }
  // ★ Reprise d'une restauration interrompue — DÉPLACÉE EN TÊTE DE `main()`.
  //
  //   Elle s'exécutait ici (après `EloService.init()` et la surveillance ELO)
  //   et son résultat n'était pas consommé. Elle est désormais exécutée par
  //   `AmorcageRestauration.instance.executer()` au tout début de `main()`,
  //   qui ouvre le dépôt sans charger l'ELO, lance la reprise, puis décide si
  //   le fonctionnement normal est autorisé. Voir le commentaire détaillé en
  //   tête de `main()`.
  //
  //   ⚠️ NE PAS LA REMETTRE ICI : à cet endroit, les services consommateurs
  //      ont déjà lu les données que la reprise modifierait.
  await IaPersonalityService.init(mode: modePersonnalite); // ★ ARB-33
  await IaUserPrefsService.init();   // ★ v9.85
  await IaBadgesService.init();      // ★ v9.85
}

/// ★ AUDIT §3 — SORTIE DE RÉCUPÉRATION : INITIALISER, PUIS AFFICHER.
///
/// POURQUOI CE WIDGET EXISTE — DÉFAUT MESURÉ AVANT CORRECTION :
///
///   `EcranRecuperation` recevait `(_) => const PronosticHippiqueApp()`. Or sur
///   blocage, `main()` a déjà fait `return` : AUCUN service consommateur n'a
///   été initialisé. Une récupération réussie construisait donc
///   `PronosticHippiqueApp`, dont les `ChangeNotifierProvider.value` pointent sur
///   des singletons VIDES (`EloService`, `IaMemoryService`, `AlertService`, …).
///   L'utilisateur voyait l'application normale sans données — sans aucune
///   erreur, ce qui est le pire des symptômes.
///
/// CE QUE CE WIDGET GARANTIT :
///   • l'initialisation est exécutée EXACTEMENT UNE FOIS par instance
///     (`_lancee`), même si `build` est rappelé plusieurs fois ;
///   • elle utilise `_initialiserConsommateurs()`, la MÊME fonction que le
///     démarrage ordinaire : aucune divergence possible ;
///   • elle est lancée APRÈS le premier rendu (`addPostFrameCallback`) pour
///     que l'écran de récupération ait cédé la main proprement ;
///   • si elle ÉCHOUE, l'application normale n'est PAS affichée : on reste sur
///     l'écran de récupération avec le message d'erreur. Aucune donnée n'est
///     supprimée, la preuve reste exploitable.
class _ApplicationApresRecuperation extends StatefulWidget {
  const _ApplicationApresRecuperation({required this.verdict});

  final VerdictAmorcage verdict;

  @override
  State<_ApplicationApresRecuperation> createState() =>
      _ApplicationApresRecuperationState();
}

class _ApplicationApresRecuperationState
    extends State<_ApplicationApresRecuperation> {
  bool _lancee = false;
  bool _terminee = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialiser());
  }

  Future<void> _initialiser() async {
    if (_lancee || !mounted) return;
    _lancee = true;
    try {
      await _initialiserConsommateurs();
      // ★ AUDIT §2 — LES EFFETS DE DÉMARRAGE AUSSI.
      //
      //   Sans cet appel, `DataRefreshService.instance` était fourni par
      //   `PronosticHippiqueApp` sans avoir jamais été initialisé : aucun cache
      //   local, aucune minuterie, donc un service présenté comme opérationnel
      //   alors qu'il ne l'était pas. `_effetsDeDemarrage()` porte sa propre
      //   garde : une nouvelle tentative ne peut pas créer une seconde
      //   minuterie ni rejouer les migrations.
      await _effetsDeDemarrage();
      if (!mounted) return;
      setState(() => _terminee = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_terminee) return const PronosticHippiqueApp();

    final theme = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF1B5E20),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: cadreAdaptatif,
      navigatorObservers: [ObservateurZoom()],
      theme: theme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    _erreur == null
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    size: 56,
                    color: _erreur == null
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _erreur == null
                        ? 'Vos données sont récupérées.\n'
                            'Chargement de l\'application…'
                        : 'Le chargement des services a échoué.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (_erreur != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      _erreur!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aucune donnée n\'a été supprimée.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (_erreur == null) ...<Widget>[
                    const SizedBox(height: 20),
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                  ],
                ],
              ),
            )),
          ),
        ),
      ),
    );
  }
}

class PronosticHippiqueApp extends StatelessWidget {
  const PronosticHippiqueApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PmuProvider()),
        ChangeNotifierProvider(create: (_) => NavigationNotifier()),
        ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ChangeNotifierProvider.value(value: AlertService.instance),         // ★ v10.40 : fix crash — context.watch<AlertService>()
        ChangeNotifierProvider.value(value: IaPersonalityService.instance), // ★ v9.85
        ChangeNotifierProvider.value(value: IaUserPrefsService.instance),   // ★ v9.85
        ChangeNotifierProvider.value(value: IaBadgesService.instance),      // ★ v9.85
        ChangeNotifierProvider.value(value: IaMemoryService.instance),      // ★ v10.7 : notif temps réel profil + IA
      ],
      child: MaterialApp(
        builder: cadreAdaptatif,
      navigatorObservers: [ObservateurZoom()],
        title: 'Pronostic Hippique',
        debugShowCheckedModeBanner: false,
        locale: const Locale('fr', 'FR'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('fr', 'FR'),
          Locale('en', 'US'),
        ],
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2E7D52),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF0D2818),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF0D2818),
            foregroundColor: Colors.white,
            elevation: 0,
            titleTextStyle: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          // ── Tailles de texte globales légèrement augmentées ──────────────
          textTheme: const TextTheme(
            // Titres principaux
            headlineLarge:  TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
            headlineMedium: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: Colors.white),
            headlineSmall:  TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.white),
            // Titres de section
            titleLarge:  TextStyle(fontSize: 18, fontWeight: FontWeight.bold,   color: Colors.white),
            titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,   color: Colors.white),
            titleSmall:  TextStyle(fontSize: 14, fontWeight: FontWeight.w600,   color: Colors.white),
            // Corps de texte
            bodyLarge:   TextStyle(fontSize: 16, color: Colors.white),
            bodyMedium:  TextStyle(fontSize: 14, color: Colors.white),
            bodySmall:   TextStyle(fontSize: 13, color: Colors.white70),
            // Labels / captions
            labelLarge:  TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
            labelMedium: TextStyle(fontSize: 13, color: Colors.white70),
            labelSmall:  TextStyle(fontSize: 12, color: Colors.white54),
          ),
        ),
        home: IaBubbleOverlay(child: const MainNavigation()),
      ),
    );
  }
}


class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with WidgetsBindingObserver {
  List<Widget> _screens = [];
  static const _deepLinkChannel = MethodChannel('com.racepredictor.predict/deep_link');

  /// ★ CHANTIER 2/3 — déclencheurs du rattrapage des gains officiels tardifs.
  /// Construit paresseusement : `SharedPreferences` n'est pas encore ouvert au
  /// premier `initState`, la fabrique s'en charge donc à l'appel.
  PlanificateurGainsTardifs? _planificateur;

  /// ★ CHANTIER 56 / LOT 2 / É5 — ARB-55 : déclencheur temporel T−10.
  ///
  /// POSSÉDÉ PAR CE `State`, ET C'EST DÉLIBÉRÉ : `_MainNavigationState` est le
  /// propriétaire de cycle de vie déjà utilisé par `PlanificateurGainsTardifs`
  /// — il vit aussi longtemps que l'application, observe `resumed`, et son
  /// `dispose()` est réellement atteint. Le placer dans une fiche course ou un
  /// écran l'aurait fait recréer à chaque navigation, avec deux conséquences
  /// mesurables : minuteurs dupliqués, et arrêt prématuré des cours.
  RaccordementDeclencheurT10? _declencheurT10;

  void _rafraichirWidget() {
    final dr = DataRefreshService.instance;
    if (mounted && !dr.resetEnCours && dr.reunions.isNotEmpty &&
        !CoordinationRestauration.instance.ecritureRefusee) {
      unawaited(WidgetService.instance.actualiserProgramme());
    }
  }

  void _projectionWidget() {
    final cle = SourceProjections.instance.actualisations.value?.cle;
    if (cle != null && WidgetService.instance.cible == cle) {
      _rafraichirWidget();
    }
  }

  void _ouvrirWidget(String cle) {
    final dr = DataRefreshService.instance;
    if (!mounted || dr.resetEnCours ||
        CoordinationRestauration.instance.ecritureRefusee) {
      return;
    }
    final cible = WidgetService.resoudreCible(dr.reunions, cle);
    if (cible == null || cible.course.instantDepartEtabli == null) {
      context.read<NavigationNotifier>().goToProgramme();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Course indisponible. Consultez le programme actualisé.')));
      return;
    }
    // Une ouverture de widget ne doit jamais valider de pari ni de gain.
    Navigator.of(context).push(MaterialPageRoute<void>(
      settings: RouteSettings(name: 'widget/$cle'),
      builder: (_) => CourseDetailScreen(course: cible.course,
          reunion: cible.reunion, lectureSeule: true),
    ));
  }

  @override
  void initState() {
    super.initState();
    SourceProjections.instance.actualisations.addListener(_projectionWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _rafraichirWidget());
    final alertSvc = AlertService.instance;
    _screens = [
      const HomeScreen(),       // 0 — Accueil
      const ConseilsScreen(),   // 1 — Conseils (★ v10.26 : déplacé après Accueil)
      const ProgrammeScreen(),  // 2 — Prog.
      const RacesScreen(),      // 3 — Courses
      const BestBetScreen(),    // 4 — Best Bet
      IaPerformanceScreen(alertService: alertSvc), // 5 — IA Stats
      const MesPariScreen(),      // 6 — Mes Paris
      const SimulationScreen(),    // 7 — Labo IA Simulation
      const RoiValueScreen(),        // 8 — ROI/Value ★ v10.46
      const AuditScreen(),         // 9 — Audit IA
      const ProfileScreen(),       // 10 — Profil
    ];
    Future.microtask(() {
      if (mounted) {
        final pmuProvider = context.read<PmuProvider>();
        AlertService.instance.setPmuProvider(pmuProvider);
      }
    });

    // ★ CHANTIER 2/3 — DÉCLENCHEURS DU RATTRAPAGE DES GAINS TARDIFS.
    //
    // ① OUVERTURE DE L'APPLICATION : un cycle part dès que le provider est
    //    disponible, puis le minuteur périodique (③) est armé.
    // ② RETOUR AU PREMIER PLAN : traité dans [didChangeAppLifecycleState].
    //
    // ⚠️ POURQUOI UN `microtask` ET NON UN APPEL DIRECT :
    //    `Provider.of`/`context.read` n'est pas lisible avant que le premier
    //    build n'ait eu lieu. Le `microtask` laisse passer le build courant.
    //
    // ⚠️ AUCUNE EXCEPTION NE REMONTE : `demarrer()` capture tout. Une panne
    //    de rattrapage ne doit jamais empêcher l'application de démarrer.
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      if (!mounted) return;
      final pmuProvider = context.read<PmuProvider>();
      final planificateur = PlanificateurGainsTardifs(
        fabrique: () => ServiceGainsTardifs.creer(pmuProvider),
      );
      _planificateur = planificateur;
      await planificateur.demarrer();
      // ★ CHANTIER 2/3 — présentation des décisions en attente APRÈS le premier
      //   cycle : une décision peut avoir été découverte pendant ce cycle.
      //   `_presenterDecisionsEnAttenteSiBesoin` est idempotente par session et
      //   ne fait rien s'il n'y a rien à décider.
      _presenterDecisionsEnAttenteSiBesoin();
    });

    // ══════════════════════════════════════════════════════════════════════
    //  ★ CHANTIER 56 / LOT 2 / É5 — ARB-55 : BRANCHEMENT DU DÉCLENCHEUR T−10
    // ══════════════════════════════════════════════════════════════════════
    //
    //  ── POURQUOI CE N'EST PAS DANS LE `microtask` CI-DESSUS ───────────────
    //
    //    Le `microtask` attend le premier build pour lire `PmuProvider`. Le
    //    déclencheur, lui, ne dépend PAS du provider : il ne lit que le
    //    PROGRAMME en mémoire et n'écrit rien à l'installation. Le brancher
    //    ici, immédiatement, évite de retarder l'armement des courses de la
    //    journée — c'est précisément ce retard qui laissait T−10 sans
    //    minuteur.
    //
    //  ── CE QU'IL FAIT, ET RIEN DE PLUS ────────────────────────────────────
    //
    //    · il possède l'instance UNIQUE ;
    //    · il s'abonne à `DataRefreshService.instance` (le propriétaire
    //      légitime du programme) ;
    //    · il planifie TOUT DE SUITE avec les réunions DÉJÀ chargées — sans
    //      attendre une notification supplémentaire, car `init()` a pu
    //      terminer avant ce point ;
    //    · il ne démarre AUCUN balayage périodique : le cycle de 15 minutes de
    //      `DataRefreshService` reste le mécanisme de récupération, et le
    //      retour au premier plan couvre la reprise. Ajouter un second
    //      balayage créerait une seconde horloge, donc une seconde vérité.
    //
    //  ⚠️ AUCUNE EXCEPTION NE REMONTE : `installer()` ne lève pas, et la
    //     planification qu'il déclenche est en `unawaited`. Une panne du
    //     déclencheur ne doit jamais empêcher l'application de démarrer.
    //  ⚠️ AUCUNE REQUÊTE RÉSEAU : `reunions` est lu en mémoire.
    final RaccordementDeclencheurT10 declencheurT10 =
        RaccordementDeclencheurT10(
      source: DataRefreshService.instance,
      programme: () => DataRefreshService.instance.reunions,
      resetEnCours: () => DataRefreshService.instance.resetEnCours,
    );
    _declencheurT10 = declencheurT10;
    declencheurT10.installer();

    // ★ AUD3-A01 / AUD5-A01 — CÂBLAGE DU CYCLE DE VIE DU DÉCLENCHEUR AU RESET.
    //
    //  Le reset complet doit pouvoir, DANS CET ORDRE :
    //    · suspendre la porte du déclencheur,
    //    · annuler les minuteurs et le balayage,
    //    · attendre que la clôture éventuellement ENGAGÉE retombe,
    //    · réarmer APRÈS l'effacement, et uniquement sur un programme non vide.
    //
    //  ⚠️ POURQUOI ICI, ET NULLE PART AILLEURS : `main.dart` est le seul
    //     propriétaire de cette instance. L'option retenue est l'injection de
    //     callbacks — aucune instance statique, aucun déplacement du
    //     déclencheur, aucune dépendance de service à service.
    //
    //  ⚠️ LE DÉBRANCHEMENT EST DANS `dispose()` : un propriétaire détruit ne
    //     doit plus être appelé. La protection des DONNÉES reste intacte sans
    //     lui — elle est portée par les barrières d'écriture par service et par
    //     la génération de données de `BackupService` (contre-épreuve R13 :
    //     sans aucun câblage, une référence T₀ de l'état aboli reste
    //     neutralisée). Ce qui est perdu sans lui, c'est l'annulation de SES
    //     PROPRES minuteurs — d'où l'appel à `arreter()` AVANT de débrancher.
    BackupService.cablerCycleDeVieDeclencheurT10(
      suspendre: declencheurT10.suspendrePourReset,
      rearmer: declencheurT10.rearmerApresReset,
    );

    // ★ v10.1 : Deep link — naviguer vers le pari concerné depuis une notification
    // Ouvre l'onglet Suivi (index 1) ET scrolle vers le paris concerné
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'openCourse') {
        final tab       = call.arguments['tab']       as String? ?? '';
        final courseKey = call.arguments['courseKey'] as String? ?? '';
        if (!mounted) return;
        if (tab == 'widget_course') {
          _ouvrirWidget(courseKey);
          return;
        }
        if (tab == 'mes_paris') {
          final navNotifier = context.read<NavigationNotifier>();
          // ★ MANDAT IDENTITE (§5.3) — RÉSOLUTION DE LA CIBLE AVANT NAVIGATION.
          //
          //   AVANT (3ᵉ défaut mesuré) : `identitesCompatibles` (jour inconnu
          //   ⇒ `true`) puis repli `keys.any((k) => k.contains(courseKey))` ;
          //   et `_scrollToCourse` retombait sur la PREMIÈRE carte. Le payload
          //   natif porte un `id` d'alerte, pas une identité officielle : un
          //   tap sur une notification d'hier ouvrait le suivi d'aujourd'hui.
          //
          //   DÉSORMAIS : `AlertService.resoudreCibleDeepLink` confronte le
          //   payload aux DONNÉES RÉELLES des suivis (identifiant durable
          //   exact, sinon identité officielle démontrée jour+R+C ; jour de
          //   programme inconnu du ticket ⇒ aucune cible). Aucune comparaison
          //   permissive, aucun fallback vers la première carte.
          // ★ MANDAT CORRECTIF R1 (§1.5) — le payload natif est un IDENTIFIANT
          //   D'ALERTE (courseKey = alert.id), pas une identité officielle de
          //   course. `depuisNotification: true` interdit le repli « clé de
          //   course canonique » qui, pour un payload nu R/C/date sans alerte
          //   ni provenance, fabriquait une cible par simple ressemblance.
          final cible = AlertService.instance.resoudreCibleDeepLink(
            courseKey,
            depuisNotification: true,
          );
          if (cible.ouvrirSuivi) {
            navNotifier.requestMesParisSuivi(); // index 6 + onglet Suivi (1)
          } else {
            navNotifier.goTo(6); // Mes Paris sans scroll sélectif
          }
          // 2. Scroll sélectif UNIQUEMENT vers un ticket DÉMONTRÉ (délai pour
          //    laisser la nav s'établir). Jamais vers une carte supposée.
          final cibleKey = cible.storageKey;
          if (cibleKey != null && cibleKey.isNotEmpty) {
            Future.delayed(const Duration(milliseconds: 500), () {
              deepLinkCourseKeyNotifier.value = cibleKey;
            });
          }
        }
      }
    });
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // Ne demander l'identité native en attente qu'une fois le véritable
      // consommateur installé. Le reset/la restauration ont déjà fini.
      const MethodChannel('com.racepredictor.predict/permissions')
          .invokeMethod<bool>('deepLinkGainPret')
          .then<void>((_) {}, onError: (Object e) {
        debugPrint('[A36] canal deep link indisponible : $e');
      });
    }
  }

  // ★ v10.26 : Onglets reordonnés + couleurs uniques par destination
  // ★ v10.46 : ROI/Value inséré en index 8 — Audit→9, Profil→10
  // Ordre : 0=Accueil | 1=Conseils | 2=Programme | 3=Courses | 4=BestBet | 5=IAStats | 6=MesParis | 7=LaboIA | 8=ROI/Value | 9=Audit | 10=Profil
  static const List<_NavDef> _navItems = [
    _NavDef(icon: Icons.home_outlined,           activeIcon: Icons.home,             label: 'Accueil',   color: Color(0xFF4CAF7D)), // Vert app
    _NavDef(icon: Icons.auto_awesome_outlined,   activeIcon: Icons.auto_awesome,     label: 'Conseils',  color: Color(0xFF7C4DFF)), // Violet IA
    _NavDef(icon: Icons.calendar_today_outlined, activeIcon: Icons.calendar_today,   label: 'Prog.',     color: Color(0xFF29B6F6)), // Bleu ciel
    _NavDef(icon: Icons.sports_outlined,         activeIcon: Icons.sports,           label: 'Courses',   color: Color(0xFFFF7043)), // Orange sport
    _NavDef(icon: Icons.emoji_events_outlined,   activeIcon: Icons.emoji_events,     label: 'Best Bet',  color: Color(0xFFFFD700)), // Or trophée
    _NavDef(icon: Icons.psychology_outlined,     activeIcon: Icons.psychology,       label: 'IA Stats',  color: Color(0xFFE040FB)), // Rose/Magenta cerveau
    _NavDef(icon: Icons.track_changes_outlined,  activeIcon: Icons.track_changes,    label: 'Mes Paris', color: Color(0xFF00BCD4)), // Cyan suivi
    _NavDef(icon: Icons.science_outlined,        activeIcon: Icons.science,          label: 'Labo IA',   color: Color(0xFF00E5FF)), // Cyan — Labo Simulation
    _NavDef(icon: Icons.trending_up_outlined,    activeIcon: Icons.trending_up,      label: 'ROI/Value', color: Color(0xFF4CAF50)), // Vert ROI ★ v10.46
    _NavDef(icon: Icons.find_in_page_outlined,   activeIcon: Icons.find_in_page,     label: 'Audit',     color: Color(0xFFFFD700)), // Or — Audit IA
    _NavDef(icon: Icons.person_outline,          activeIcon: Icons.person,           label: 'Profil',    color: Color(0xFFB0BEC5)), // Argent neutre
  ];

  // ★ CHANTIER 2/3 — DÉCLENCHEUR ② : RETOUR AU PREMIER PLAN.
  //
  // `resumed` est le seul état où l'utilisateur REGARDE l'application : c'est
  // donc le seul moment où un gain officiel arrivé pendant l'absence a un sens
  // à être remonté. On ne relance rien en `inactive`/`paused`/`hidden`, ce qui
  // évite des cycles dans le dos de l'utilisateur.
  //
  // ⚠️ Le planificateur applique sa propre distance minimale : un aller-retour
  //    rapide entre deux applications ne produit pas deux cycles.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state != AppLifecycleState.resumed) return;
    _rafraichirWidget();

    // ★ ARB-55 — LE RETOUR AU PREMIER PLAN VÉRIFIE AUSSI LES ÉCHÉANCES T−10.
    //
    //   POURQUOI ICI, ET PAS SEULEMENT POUR LES GAINS TARDIFS : pendant une
    //   suspension, les minuteurs Dart ne sont PAS garantis de s'exécuter —
    //   Android peut geler le processus. Un T−10 franchi pendant l'absence
    //   n'est donc rattrapé qu'au retour. `replanifier` constate la cible
    //   dépassée et clôt IMMÉDIATEMENT, en publiant le retard mesuré.
    //
    //   ⚠️ On ne prétend PAS qu'un minuteur s'exécute quand l'application est
    //      suspendue : c'est justement ce contrôle qui le rattrape.
    //
    //   ⚠️ Aucun `await` : le cycle de vie ne doit pas être bloqué. Les deux
    //      appels capturent leurs erreurs et ne lèvent pas.
    unawaited(_declencheurT10?.retourPremierPlan() ??
        Future<void>.value());
    // ↑ volontairement sans `await` : voir le commentaire ci-dessus.

    final planificateur = _planificateur;
    if (planificateur == null) return;
    // Aucun `await` : on ne bloque pas le cycle de vie. Les erreurs sont déjà
    // capturées à l'intérieur du planificateur.
    unawaited(planificateur.retourPremierPlan());
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ★ CHANTIER 2/3 — PRÉSENTATION DES DÉCISIONS EN ATTENTE À L'OUVERTURE
  // ══════════════════════════════════════════════════════════════════════════
  //
  //  Exigence : « Une présentation initiale peut être fermée sans imposer une
  //  décision immédiate ; le ticket reste accessible ensuite. »
  //
  //  ⚠️ FERMER CETTE FEUILLE NE DÉCIDE RIEN. Aucun appel d'écriture n'a lieu
  //     ici. Si l'utilisateur ferme, le ticket reste dans la liste des
  //     décisions en attente (`decisionsEnAttente`) et dans Mes Paris.
  //
  //  ⚠️ ELLE NE S'OUVRE QU'UNE FOIS PAR SESSION : un drapeau en mémoire suffit,
  //     car rouvrir la feuille à chaque retour au premier plan serait
  //     harcelant, et persister ce drapeau empêcherait la présentation au
  //     démarrage suivant alors que la décision est toujours en attente.
  bool _decisionsPresentees = false;

  void _presenterDecisionsEnAttenteSiBesoin() {
    if (_decisionsPresentees) return;
    if (!mounted) return;
    final provider = context.read<PmuProvider>();
    final attentes = decisionsEnAttente(provider.predictions);
    if (attentes.isEmpty) return;
    _decisionsPresentees = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: const Color(0xFF0F1E2E),
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          maxChildSize: 0.9,
          builder: (ctx2, scrollController) => ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              Row(children: [
                const Icon(Icons.emoji_events,
                    color: Color(0xFFFFD700), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    attentes.length == 1
                        ? '1 décision vous attend'
                        : '${attentes.length} décisions vous attendent',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  tooltip: 'Fermer (la décision reste disponible)',
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ]),
              const Text(
                'Vous pouvez fermer cette fenêtre : votre choix reste '
                'possible depuis Mes Paris, à tout moment.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 10),
              for (final d in attentes)
                BlocDecisionGainTardif(
                  decision: d,
                  provider: provider,
                  compact: true,
                  onDecisionConfirmee: () {
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    SourceProjections.instance.actualisations.removeListener(_projectionWidget);
    _deepLinkChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    // ★ ARB-55 — LE DÉCLENCHEUR T−10 EST ARRÊTÉ AVANT LES AUTRES SERVICES.
    //
    //   `arreter()` retire le listener PUIS annule les minuteurs, dans cet
    //   ordre : l'inverse laisserait une notification tardive replanifier des
    //   minuteurs juste après leur annulation.
    _declencheurT10?.arreter();
    _declencheurT10 = null;
    // ★ AUD3-A01 — le propriétaire est détruit : on débranche les callbacks
    //   de reset pour qu'aucun appel tardif ne vise un objet disposé.
    //   ⚠️ La protection des DONNÉES ne dépend pas de ce câblage : elle vient
    //      des barrières par service et de la génération de données de
    //      `BackupService` (R13 l'établit sans aucun câblage). L'appel à
    //      `_declencheurT10?.arreter()` ci-dessus a déjà annulé les minuteurs
    //      de CE propriétaire, ce que le débranchement seul ne ferait pas.
    BackupService.cablerCycleDeVieDeclencheurT10();
    _planificateur?.arreter();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ══════════════════════════════════════════════════════════════════════
    //  ★ ARB-40 §4 — LA SUSPENSION DURABLE BLOQUE LE FONCTIONNEMENT NORMAL,
    //  PAS SEULEMENT LES ÉCRITURES.
    //
    //  DÉFAUT MESURÉ AVANT CETTE CORRECTION : la suspension durable refusait
    //  les producteurs (`demanderAutorisationEcriture` → `false`), mais
    //  l'interface normale continuait de s'afficher. L'utilisateur pouvait
    //  donc LIRE et INTERPRÉTER des pronostics, des ratings ELO et des
    //  statistiques dont l'intégrité n'était plus garantie — et déclencher des
    //  écrans qui n'écrivent pas, donc non protégés. Refuser les écritures
    //  n'empêche pas un affichage de produire une conclusion financière.
    //
    //  ⚠️ CE QUE CE BLOC NE FAIT PAS : il ne crée aucun mécanisme nouveau, ne
    //     supprime rien, ne réinitialise rien. Il CONSOMME un signal qui
    //     existait déjà (`CoordinationRestauration.suspensionDurable`) et
    //     réutilise un écran qui existait déjà (`EcranRecuperation`), avec sa
    //     seule action autorisée : relancer la vérification. C'est la même
    //     porte que celle du démarrage bloqué — donc les mêmes contrôles.
    //
    //  ⚠️ LA LEVÉE RESTE DANS LES MAINS DE L'AMORÇAGE : cet écran ne lève rien.
    //     `EcranRecuperation._relancer()` appelle `AmorcageRestauration.executer()`,
    //     seul responsable autorisé (ARB-40 §3/§5). L'interface ne peut donc
    //     pas libérer la protection, même si l'utilisateur insiste.
    //
    //  ⚠️ POURQUOI `ValueListenableBuilder` ET NON UN `watch` DE PROVIDER : la
    //     suspension vit dans un singleton sans `BuildContext` ni `Notifier`
    //     exposé par le `MultiProvider`. Un `ValueListenableBuilder` la suit
    //     sans dépendre d'un service applicatif — précisément parce que, dans
    //     cet état, aucun service n'est fiable.
    // ══════════════════════════════════════════════════════════════════════
    return ValueListenableBuilder<bool>(
      valueListenable: CoordinationRestauration.instance.suspensionDurable,
      builder: (context, suspendu, _) {
        if (suspendu) {
          return EcranRecuperation(
            verdictInitial: VerdictAmorcage(
              etat: EtatAmorcage.bloque,
              motif: 'suspension_durable_a_chaud',
            ),
            construireApplicationNormale: (_) =>
                _ApplicationApresRecuperation(
              verdict: VerdictAmorcage(
                etat: EtatAmorcage.recupere,
                motif: 'recuperation_a_chaud',
              ),
            ),
          );
        }
        // Écoute le NavigationNotifier pour changer d'onglet
        final currentIndex = context.watch<NavigationNotifier>().index;
        if (_dernierOnglet != currentIndex) {
          _dernierOnglet = currentIndex;
          ZoomGlobal.retour(context);
        }
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: IndexedStack(index: currentIndex, children: _screens),
          bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
              ? null : _buildBottomNav(currentIndex),
        );
      },
    );
  }

  int? _dernierOnglet;

  Widget _buildBottomNav(int currentIndex) {
    final scaler = MediaQuery.textScalerOf(context);
    double itemMinWidth = 76;
    double hauteur = 78;
    for (final d in _navItems) {
      final mesure = TextPainter(
        text: TextSpan(text: d.label, style: const TextStyle(
            fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0)),
        textScaler: scaler, textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      if (mesure.width + 26 > itemMinWidth) itemMinWidth = mesure.width + 26;
      if (mesure.height + 66 > hauteur) hauteur = mesure.height + 66;
      mesure.dispose();
    }
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF071510),
        border: Border(
          top: BorderSide(
            color: const Color(0xFF4CAF7D).withValues(alpha: 0.5),
            width: 2,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4CAF7D).withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.8),
            blurRadius: 16,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildScrollIndicator(currentIndex),
            SizedBox(
              height: hauteur,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final screenWidth = constraints.maxWidth;
                  final totalMinWidth = _navItems.length * itemMinWidth;
                  final needsScroll = totalMinWidth > screenWidth;

                  if (!needsScroll) {
                    final itemWidth = screenWidth / _navItems.length;
                    return Row(
                      children: [
                        for (int i = 0; i < _navItems.length; i++)
                          SizedBox(
                            width: itemWidth,
                            child: _NavItem(
                              def: _navItems[i],
                              index: i,
                              current: currentIndex,
                              onTap: (idx) => context.read<NavigationNotifier>().goTo(idx),
                            ),
                          ),
                      ],
                    );
                  }

                  return ScrollConfiguration(
                    behavior: _NoGlowScrollBehavior(),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          for (int i = 0; i < _navItems.length; i++)
                            SizedBox(
                              width: itemMinWidth,
                              child: _NavItem(
                                def: _navItems[i],
                                index: i,
                                current: currentIndex,
                                onTap: (idx) => context.read<NavigationNotifier>().goTo(idx),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollIndicator(int currentIndex) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_navItems.length, (i) {
          final isActive = i == currentIndex;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            width: isActive ? 16 : 4,
            height: 3,
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF4CAF7D)
                  : Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      ),
    );
  }
}

class _NoGlowScrollBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
      BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}

class _NavDef {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Color color; // ★ v10.26 : couleur unique par onglet
  const _NavDef({required this.icon, required this.activeIcon, required this.label, required this.color});
}

class _NavItem extends StatelessWidget {
  final _NavDef def;
  final int index;
  final int current;
  final ValueChanged<int> onTap;

  const _NavItem({
    required this.def,
    required this.index,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = current == index;

    // ★ v10.26 : couleur unique par onglet
    final activeColor = def.color;
    final inactiveColor = const Color(0xFF6B7B8A); // gris bleuté discret

    // Badge orange sur Mes Paris (index 6) — Labo=7, ROI/Value=8, Audit=9, Profil=10 ★ v10.46
    final isMesParis = index == 6;
    // ★ CHANTIER 2/3 — une décision financière en attente compte comme un pari
    //   « en attente » : elle attend effectivement une action de l'utilisateur.
    //   La condition de sélection est la MÊME que celle des écrans
    //   (`attendDecisionGain`), donc la pastille ne peut pas annoncer une
    //   décision que les écrans ne montreraient pas — et inversement.
    final nbParisEnAttente = isMesParis
        ? context.select<PmuProvider, int>((p) =>
            p.predictions.where((pr) => pr.isCorrect == null).length +
            (aDesDecisionsEnAttente(p.predictions) ? 1 : 0))
        : 0;
    final showBadge = isMesParis && !isActive && nbParisEnAttente > 0;

    // Badge rouge sur Mes Paris si alertes non lues
    final nbAlertesNonLues = isMesParis
        ? AlertService.instance.unreadCount
        : 0;
    final showIaBadge = isMesParis && !isActive && nbAlertesNonLues > 0;

    return GestureDetector(
      onTap: () => onTap(index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          // ★ v10.26 : fond teinté de la couleur propre à l'onglet
          color: isActive
              ? activeColor.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isActive
              ? Border.all(color: activeColor.withValues(alpha: 0.75), width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                // ★ v10.26 : icône colorée même à l'état inactif (mais plus sombre)
                Icon(
                  isActive ? def.activeIcon : def.icon,
                  color: isActive
                      ? activeColor
                      : inactiveColor,
                  size: 25,
                ),
                if (showBadge)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF9800),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        nbParisEnAttente > 99 ? '99+' : '$nbParisEnAttente',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                if (showIaBadge)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE53935),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        nbAlertesNonLues > 99 ? '99+' : '$nbAlertesNonLues',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            // La barre réserve la largeur du libellé complet mesuré.
            Text(
              def.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                // ★ v10.26 : label coloré quand actif, gris discret sinon
                color: isActive ? activeColor : inactiveColor,
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


