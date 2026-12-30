// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A14 : AFFICHAGE, RECHARGEMENT ET REFUS D'ÉCRITURE
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── POURQUOI CE FICHIER SÈME DES PRONOSTICS ───────────────────────────────
//  La section « Simulateur de stratégie » de l'onglet Progression n'est
//  construite QUE si `BacktestingService.instance.nbCoursesDisponibles > 0`.
//  Cette valeur lit `IaMemoryService.instance.pronostics` et compte ceux qui
//  portent `resultatsReels == true` ET `arriveeReelle != null`
//  (backtesting_service.dart:1027). Sans semis, le `Slider` et les deux
//  rangées de choix n'EXISTENT PAS dans l'arbre — c'est exactement ce qui a
//  fait échouer le montage du témoin précédent (`Bad state: No element` sur
//  `find.byType(Slider).first`).
//
//  ⚠️ AUCUN SEUIL, AUCUN MÉCANISME MÉTIER N'EST TOUCHÉ POUR FAIRE
//     APPARAÎTRE LES WIDGETS : on écrit dans le stockage de test les
//     pronostics que la production écrirait elle-même, au format réel
//     `ia_pronostics_v2` (`IaPronostic.toJson()`), puis on laisse
//     `IaMemoryService.instance.recharger()` faire son travail.
//
//  ── CE QUI EST PROUVÉ ─────────────────────────────────────────────────────
//  T1  l'onglet écrit les trois réglages dans leurs trois clés, avec les
//      VALEURS affichées (relues par SharedPreferences, pas par la RAM) ;
//      les clés `bt_*` de l'onglet IA et le capital de jeu ne sont PAS
//      touchés ;
//  T2  après redémarrage, l'onglet retrouve les trois réglages (le Slider
//      porte la mise réglée, pas 10,0) ;
//  T7  sur refus du magasin, la clé refusée n'est PAS écrite et aucune
//      valeur n'est fabriquée ;
//  T11 une mise hors bornes est ramenée DANS les bornes de l'écran.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/backtesting_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/profile/profile_progression_tab.dart';

import 'package:pronostic_hippique/screens/profile_screen.dart';
import 'package:pronostic_hippique/screens/best_bet_screen.dart';
import 'package:pronostic_hippique/widgets/profile/profile_stats_tab.dart';
import 'support/double_canal_file_notifs.dart';
import 'support/store_refuseur.dart';

// ── Les trois clés A14 de l'onglet Progression ───────────────────────────────
const String kMiseBt = 'progression_mise_bt_v1';
const String kTypePari = 'progression_type_pari_v1';
const String kNbJours = 'progression_nb_jours_v1';
const String kCapitalJeu = 'bankroll_capital_v1';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.chemin);
  final String chemin;
  @override
  Future<String?> getApplicationDocumentsPath() async => chemin;
  @override
  Future<String?> getApplicationSupportPath() async => chemin;
  @override
  Future<String?> getTemporaryPath() async => chemin;
}

// ───────────────────────────────────────────────────────────────────────────
//  Un pronostic RÉSOLU, écrit au format réel de `ia_pronostics_v2`.
//  Un seul suffit : `nbCoursesDisponibles` en compte les éléments.
// ───────────────────────────────────────────────────────────────────────────
IaPronostic _pronosticResolu(int index) {
  final DateTime jour = DateTime(2026, 11, 15);
  return IaPronostic(
    courseKey: 'R${index}C1_15112026',
    nomCourse: 'PRIX A14 N°$index',
    hippodrome: 'Vincennes',
    discipline: 'Trot Attelé',
    datePronostic: jour,
    scoresIA: <String, double>{
      '1': 80.0 + index,
      '2': 70.0 + index,
      '3': 60.0 + index,
    },
    scoresCriteres: <String, ScoresCriteres>{
      '1': ScoresCriteres(
        forme: 70.0, gains: 65.0, record: 68.0, cote: 55.0, constance: 62.0,
        victoires: 60.0, discipline: 66.0, distSpec: 58.0, jockey: 64.0,
        repos: 70.0, hippo: 68.0, entraineur: 66.0, elo: 62.0, terrain: 64.0,
        divergence: 60.0, poidsRel: 66.0, progression: 63.0, mouvCote: 61.0,
        placeDepart: 59.0,
      ),
      '2': ScoresCriteres(
        forme: 60.0, gains: 58.0, record: 62.0, cote: 50.0, constance: 56.0,
        victoires: 54.0, discipline: 60.0, distSpec: 52.0, jockey: 58.0,
        repos: 64.0, hippo: 62.0, entraineur: 60.0, elo: 56.0, terrain: 58.0,
        divergence: 54.0, poidsRel: 60.0, progression: 57.0, mouvCote: 55.0,
        placeDepart: 53.0,
      ),
      '3': ScoresCriteres(
        forme: 52.0, gains: 50.0, record: 54.0, cote: 44.0, constance: 48.0,
        victoires: 46.0, discipline: 52.0, distSpec: 44.0, jockey: 50.0,
        repos: 56.0, hippo: 54.0, entraineur: 52.0, elo: 48.0, terrain: 50.0,
        divergence: 46.0, poidsRel: 52.0, progression: 49.0, mouvCote: 47.0,
        placeDepart: 45.0,
      ),
    },
    varianceScores: 40.0 + index * 2.0,
    arriveeReelle: const <int>[1, 2, 3, 4, 5],
    dateResultat: jour,
    resultatsReels: true,
    rangFavoriIaDansArrivee: 1,
    nbTop3DansArriveeReelle: 3,
    nbTop5DansArriveeReelle: 3,
    scorePerformance: 85.0,
    diagnosticApprentissage: 'Résultat officiel enregistré',
    confiancePredite: 71.5,
    typePariConseille: 'Simple Gagnant',
    tauxReussiteAuMoment: 42.5,
    precisionIA: 64.25,
    favoriIaNom: 'CHEVAL 1',
    coteFavoriPmu: 2.8,
    cotesPmuParNumero: const <String, double>{'1': 2.8, '2': 5.4, '3': 9.1},
  );
}

/// Remise à zéro du stockage et des singletons, puis semis de UN pronostic
/// résolu — exactement ce que la production écrirait.
Future<void> _preparer(Directory tmp) async {
  PathProviderPlatform.instance = _FakePathProvider(tmp.path);
  SharedPreferencesStorePlatform.instance = StoreRefuseur(
    initial: <String, Object>{
      'ia_pronostics_v2': <String>[
        json.encode(_pronosticResolu(1).toJson()),
      ],
    },
  );
  SharedPreferences.resetStatic();

  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  IaArchiveService.instance.oublierChargementPourTest();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await ArriveeOfficielleService.instance.charger();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
}

/// Prépare avec un StoreRefuseur (pour le refus d'écriture).
/// Prépare avec un StoreRefuseur : `setMockInitialValues` est appelé AVANT
/// que le store ne devienne le magasin global (il l'écraserait sinon, et
/// `store.valeurs` resterait vide — c'est ce qui faisait échouer T1/T2).
Future<void> _preparerRefuseur(StoreRefuseur store,
    {Map<String, Object>? initial, List<String>? refuser}) async {
  // Le store devient LE magasin, avec l'état initial (pronostic résolu).
  store.valeurs.addAll(<String, Object>{
    'flutter.ia_pronostics_v2': <String>[
      json.encode(_pronosticResolu(1).toJson()),
    ],
    if (initial != null)
      for (final MapEntry<String, Object> e in initial.entries)
        'flutter.${e.key}': e.value,
  });
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
  if (refuser != null) store.refuser(refuser);

  // ★ LES SINGLETONS DOIVENT ÊTRE REMIS À ZÉRO COMME DANS `_preparer` :
  //   sans cela `nbCoursesDisponibles` lit un état de mémoire IA périmé
  //   (0 course résolue) et la section « Simulateur de stratégie » n'est pas
  //   construite — le Slider n'existe pas et `drag` lève « Bad state: No
  //   element ». Mesuré : c'est exactement ce qui faisait échouer T1/T2.
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  IaArchiveService.instance.oublierChargementPourTest();
  ArriveeOfficielleService.instance.viderMemoireSeulement();
  await ArriveeOfficielleService.instance.charger();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
}

Future<void> _monterProgression(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 6000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) return;
    ancien?.call(d);
  };
  try {
    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<PmuProvider>(create: (_) => PmuProvider()),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ProfileProgressionTab(
            provider: PmuProvider(),
            predictionsFiltrees: const <UserPrediction>[],
          ),
        ),
      ),
    ));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('a14_affichage_');
  });
  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T0 — TÉMOIN DE MONTAGE : le simulateur est bien constructible
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('T0 — avec un pronostic résolu semé, le simulateur de stratégie '
      'existe (Slider + stratégies + périodes)', (WidgetTester tester) async {
    await _preparer(tmp);
    expect(BacktestingService.instance.nbCoursesDisponibles, greaterThan(0),
        reason: 'TÉMOIN : la source de disponibilité est non vide');

    await _monterProgression(tester);

    expect(find.byType(Slider), findsWidgets,
        reason: '★ le Slider de mise est construit');
    expect(find.text('Tiercé'), findsWidgets,
        reason: '★ les stratégies sont construites');
    expect(find.text('60j'), findsWidgets,
        reason: '★ les périodes sont construites');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T1 — LES TROIS RÉGLAGES SONT ÉCRITS AU DISQUE, AVEC LA VALEUR AFFICHÉE
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('T1 — l\'onglet Progression écrit mise / stratégie / période '
      'dans ses trois clés', (WidgetTester tester) async {
    final StoreRefuseur store = StoreRefuseur();
    await _preparerRefuseur(store);
    await _monterProgression(tester);

    // Témoin de non-vacuité : aucune clé n'est écrite avant l'action.
    expect(store.contient(kMiseBt), isFalse,
        reason: 'TÉMOIN : aucune clé A14 écrite avant l\'action');
    expect(store.contient(kTypePari), isFalse,
        reason: 'TÉMOIN : aucune clé A14 écrite avant l\'action');
    expect(store.contient(kNbJours), isFalse,
        reason: 'TÉMOIN : aucune clé A14 écrite avant l\'action');

    // ── ① la mise : le Slider est déplacé ────────────────────────────────
    await tester.drag(find.byType(Slider).first, const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 80));
    // ② la stratégie
    await tester.ensureVisible(find.text('Tiercé').first);
    await tester.tap(find.text('Tiercé').first);
    await tester.pump(const Duration(milliseconds: 80));
    // ③ la période
    await tester.ensureVisible(find.text('60j').first);
    await tester.tap(find.text('60j').first);
    await tester.pump(const Duration(milliseconds: 80));

    // ── Les trois clés sont AU DISQUE ─────────────────────────────────────
    expect(store.contient(kMiseBt), isTrue,
        reason: '★ la mise doit être écrite dans `$kMiseBt`');
    expect(store.contient(kTypePari), isTrue,
        reason: '★ la stratégie doit être écrite dans `$kTypePari`');
    expect(store.contient(kNbJours), isTrue,
        reason: '★ la période doit être écrite dans `$kNbJours`');

    // ── Les valeurs écrites SONT celles choisies ──────────────────────────
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kTypePari), 'Tiercé',
        reason: '★ la stratégie écrite est exactement celle choisie');
    expect(prefs.getInt(kNbJours), 60,
        reason: '★ la période écrite est exactement celle choisie');
    final double? mise = prefs.getDouble(kMiseBt);
    expect(mise, isNotNull, reason: '★ la mise est écrite comme double');
    expect(mise!, inInclusiveRange(2.0, 100.0),
        reason: '★ la mise écrite reste dans les bornes de l\'écran');
    expect(mise, isNot(10.0),
        reason: '★ la mise écrite s\'écarte réellement du défaut');

    // ── Témoins de périmètre : rien d'autre n'a été écrit ────────────────
    expect(store.contient('bt_type'), isFalse,
        reason: '★ A14 n\'écrit PAS `bt_type` (onglet IA, autre backtest)');
    expect(store.contient('bt_mise'), isFalse,
        reason: '★ A14 n\'écrit PAS `bt_mise`');
    expect(store.contient('bt_jours'), isFalse,
        reason: '★ A14 n\'écrit PAS `bt_jours`');
    expect(store.contient(kCapitalJeu), isFalse,
        reason: '★ A14 n\'écrit PAS le capital de JEU depuis Progression');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T2 — LES TROIS RÉGLAGES SONT RELUS APRÈS REDÉMARRAGE
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('T2 — après redémarrage, l\'onglet retrouve la mise / '
      'stratégie / période écrites', (WidgetTester tester) async {
    final StoreRefuseur store = StoreRefuseur();
    await _preparerRefuseur(store);

    // ── Première vie : on règle les trois ────────────────────────────────
    await _monterProgression(tester);
    await tester.drag(find.byType(Slider).first, const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.ensureVisible(find.text('Tiercé').first);
    await tester.tap(find.text('Tiercé').first);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.ensureVisible(find.text('60j').first);
    await tester.tap(find.text('60j').first);
    await tester.pump(const Duration(milliseconds: 80));

    final double miseVoulue = store.valeurs['flutter.$kMiseBt']! as double;
    expect(miseVoulue, isNot(10.0),
        reason: 'TÉMOIN : la mise réglée n\'est PAS la valeur d\'usine');

    // ── Redémarrage ──────────────────────────────────────────────────────
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 80));
    simulerRedemarrage();

    // ── Seconde vie ──────────────────────────────────────────────────────
    await _monterProgression(tester);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kTypePari), 'Tiercé');
    expect(prefs.getInt(kNbJours), 60);
    expect(prefs.getDouble(kMiseBt), miseVoulue);

    // Le Slider relu porte la valeur de la première vie.
    final Slider slider = tester.widget<Slider>(find.byType(Slider).first);
    expect(slider.value, miseVoulue,
        reason: '★ le Slider relu porte la mise de la première vie, pas 10.0');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T7 — SUR REFUS, LA CLÉ N'EST PAS ÉCRITE ET RIEN N'EST FABRIQUÉ
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('T7 — sur refus du magasin, la mise n\'est PAS écrite et aucune '
      'valeur n\'est fabriquée', (WidgetTester tester) async {
    final StoreRefuseur store = StoreRefuseur();
    await _preparerRefuseur(store, refuser: <String>[kMiseBt]);
    await _monterProgression(tester);

    await tester.drag(find.byType(Slider).first, const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 80));

    // La clé refusée n'est PAS au magasin.
    expect(store.contient(kMiseBt), isFalse,
        reason: '★ le magasin a refusé : la clé ne doit pas être écrite');

    // Et au redémarrage, aucune valeur ne surgit pour autant.
    simulerRedemarrage();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble(kMiseBt), isNull,
        reason: '★ aucune valeur n\'est fabriquée quand le magasin refuse');

    // Les deux autres clés, elles, ont été acceptées : le refus est LOCAL.
    expect(store.contient(kTypePari), isTrue,
        reason: 'TÉMOIN : les écritures non refusées sont bien passées');
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  T11 — UNE VALEUR HORS BARÈME EST RAMENÉE DANS LES BORNES DE L'ÉCRAN
  // ═════════════════════════════════════════════════════════════════════════
  testWidgets('T11 — une mise hors bornes relue est ramenée dans les bornes '
      'de l\'écran (jamais une valeur inventée)', (WidgetTester tester) async {
    final StoreRefuseur store = StoreRefuseur();
    // Valeur hors barème, écrite par un autre appareil ou une version future.
    await _preparerRefuseur(store,
        initial: <String, Object>{kMiseBt: 99999.0});

    await _monterProgression(tester);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble(kMiseBt), 99999.0,
        reason: 'TÉMOIN : la valeur brute est bien au disque telle quelle');

    final Slider slider = tester.widget<Slider>(find.byType(Slider).first);
    expect(slider.value, inInclusiveRange(2.0, 100.0),
        reason: '★ la mise relue est ramenée dans les bornes de l\'écran '
            '(mesuré : ${slider.value})');
  });

  for (final entry in <String, Object>{
    kMiseBt: 'corrompu',
    kTypePari: 42,
    kNbJours: 'corrompu',
  }.entries) {
    testWidgets('A14 CE — mauvais type ${entry.key}', (tester) async {
      final store = StoreRefuseur();
      await _preparerRefuseur(store, initial: {entry.key: entry.value});
      await _monterProgression(tester);
      expect(tester.takeException(), isNull);
      expect(tester.widget<Slider>(find.byType(Slider).first).value, 10.0);
      expect(find.text('Conseil IA'), findsWidgets);
      expect(find.text('30j'), findsWidgets);
      expect(store.valeurs['flutter.${entry.key}'], entry.value);
    });
  }

  for (final cle in ['profil_filtre_date_debut_v1', 'profil_filtre_date_fin_v1',
                    'best_bet_capital_simulation_v1']) {
    testWidgets('A14 ECRAN — mauvais type $cle', (tester) async {
      final store = StoreRefuseur();
      await _preparerRefuseur(store, initial: {
        'profil_filtre_date_debut_v1': '2026-11-01',
        'profil_filtre_date_fin_v1': '2026-11-30',
        cle: true,
      });
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(900, 2000);
      addTearDown(tester.view.reset);
      final isBestBet = cle == 'best_bet_capital_simulation_v1';
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<PmuProvider>(create: (_) => PmuProvider()),
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
        ],
        child: MaterialApp(home: isBestBet
            ? const BestBetScreen() : const ProfileScreen()),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(tester.takeException(), isNull);
      if (isBestBet) {
        expect(find.text('Meilleur Pari du Jour'), findsOneWidget);
      } else {
        final tab = tester.widget<ProfileStatsTab>(find.byType(ProfileStatsTab));
        expect(tab.dateDebut, isNull);
        expect(tab.dateFin, isNull);
      }
      expect(store.valeurs['flutter.$cle'], true);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
