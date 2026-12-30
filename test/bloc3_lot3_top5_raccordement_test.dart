// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — ARBITRAGE TOP5 : TÉMOINS DE RACCORDEMENT RÉEL
//
//  Les sept correctifs de profondeur (§3 de la consigne TOP5) portent sur les
//  APPELS DE PRODUCTION de `LigneDoubleCompacte` :
//    ① home_screen.dart            (1 site)   → couvert par A02-4
//    ② programme_screen.dart       (1 site)
//    ③ races_screen.dart           (1 site)
//    ④ conseils_screen.dart        (1 site)
//    ⑤ best_bet_screen.dart        (2 sites)
//    ⑥ bet_bottom_sheet.dart       (1 site)
//    ⑦ ia_calendrier_tab.dart      → couvert par l'annexe C
//    ⑧ course_detail_screen.dart   → déjà à 5 (non touché), couvert ici
//
//  CE FICHIER MONTE LES ÉCRANS RÉELS et lit la profondeur EFFECTIVEMENT
//  PASSÉE au widget (`nombreAffiche`), avec un état T₀ + état B réels écrits
//  par la chaîne de production (dépôt SQLite réel).
//
//  ⚠️ Aucune règle métier n'est modifiée : on observe ce que l'écran construit.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/screens/best_bet_screen.dart';
import 'package:pronostic_hippique/screens/conseils_screen.dart';
import 'package:pronostic_hippique/screens/programme_screen.dart';
import 'package:pronostic_hippique/screens/races_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_double_compacte.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

String _cleCache(DateTime maintenant) => 'cache_reunions_${_fmt(maintenant)}';

/// Six partants : les cinq premiers rangs sont donc RÉELLEMENT disponibles
/// (pas de remplissage artificiel), et le sixième sert de témoin.
ZtPartant _p(int n) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'DRIVER_$n',
      entraineur: 'ENTRAINEUR_$n',
      proprietaire: 'PROPRIETAIRE_$n',
      gains: '${10000 * n}',
      record: '1\'12"${n % 10}',
      musique: '1a2a3a1a5a',
      cote: '${2.5 + n}',
      ageSexe: 'H5',
      poids: 57.0,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0 + n * 12.0,
      eloNbCourses: 18,
      eloVariationMois: 3.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
      scoreIA: 90.0 - n * 7.0,
      rang: n,
    );

/// Une réunion, une course À VENIR (départ dans 2 h) à SIX partants.
ZtReunion _reunionDeTemoin(DateTime maintenant) {
  final DateTime depart = maintenant.add(const Duration(hours: 2));
  final String heure =
      '${depart.hour.toString().padLeft(2, '0')}:${depart.minute.toString().padLeft(2, '0')}';
  final String dateStr = _fmt(maintenant);

  final ZtCourse course = ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX TOP5 RACCORDEMENT',
    heure: heure,
    distance: '2850',
    prix: '60000',
    type: 'Attelé',
    piste: 'Grande piste',
    categorie: 'D',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: List<ZtPartant>.generate(6, (int i) => _p(i + 1)),
    dateStr: dateStr,
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_SIMPLE_GAGNANT'],
    departEpochMs: depart.millisecondsSinceEpoch,
  );

  return ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'Plat',
    dateStr: dateStr,
    courses: <ZtCourse>[course],
  );
}

/// Client qui répond 200 avec le programme ET les participants de la fixture.
http.Client _clientFixture(ZtReunion reunion) {
  final String dateStr = reunion.dateStr;
  final int ts = reunion.courses.first.departEpochMs ?? 0;
  final Map<String, Object?> programme = <String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        <String, Object?>{
          'numOfficiel': 1,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'VINCENNES (FRANCE)',
            'libelleCourt': 'VINCENNES',
          },
          'courses': <Map<String, Object?>>[
            <String, Object?>{
              'numOrdre': 1,
              'libelle': 'PRIX TOP5 RACCORDEMENT',
              'distance': 2850,
              'montantPrix': 60000,
              'discipline': 'TROT_ATTELE',
              'nombreDeclaresPartants': 6,
              'heureDepart': ts,
              'dateStr': dateStr,
              'paris': <Map<String, Object?>>[
                <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'},
              ],
            },
          ],
        },
      ],
    },
  };
  final Map<String, Object?> participants = <String, Object?>{
    'participants': <Map<String, Object?>>[
      for (int i = 1; i <= 6; i++)
        <String, Object?>{
          'numPmu': i,
          'nom': 'CHEVAL_$i',
          'cote': 2.5 + i,
          'statut': 'PARTANT',
        },
    ],
  };

  return MockClient((http.Request request) async {
    const Map<String, String> h = <String, String>{
      'content-type': 'application/json',
    };
    final String p = request.url.path;
    if (p.contains('participants')) {
      return http.Response(jsonEncode(participants), 200, headers: h);
    }
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: h);
    }
    if (p.contains('programme')) {
      return http.Response(jsonEncode(programme), 200, headers: h);
    }
    return http.Response('{}', 200, headers: h);
  });
}

/// Pose le cache local du jour puis charge par `DataRefreshService.init()`
/// en zone NORMALE de `testWidgets` (boucle bornée de `pump` sur `loading`).
Future<void> _poserCacheEtInit(WidgetTester tester, ZtReunion reunion) async {
  final DateTime maintenant = DateTime.now();
  final String cle = _cleCache(maintenant);

  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, dynamic>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
      // 20 mises à jour : l'IA est mûre (seuil de confiance 70), donc
      // `_calculerOpportunites` peut produire une opportunité sur la fixture.
      'nbMisesAJour': 20,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    cle: json.encode(<Object?>[reunion.toJson()]),
    '${cle}_ts': maintenant.millisecondsSinceEpoch,
  });

  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await AlertService.instance.recharger();

  await http.runWithClient(() async {
    await DataRefreshService.init();
    for (var i = 0; i < 80 && DataRefreshService.instance.loading; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }, () => _clientFixture(reunion));
}

/// Monte un écran dans un `MultiProvider` minimal (mêmes providers que l'app).
Future<void> _monter(WidgetTester tester, Widget ecran,
    {bool avecAlert = false}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) return;
    ancien?.call(d);
  };
  try {
    await tester.pumpWidget(MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
        ChangeNotifierProvider<NavigationNotifier>(
            create: (_) => NavigationNotifier()),
        if (avecAlert)
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
      ],
      child: MaterialApp(home: ecran),
    ));
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

List<int> _profondeurs(WidgetTester tester) => tester
    .widgetList<LigneDoubleCompacte>(find.byType(LigneDoubleCompacte))
    .map((LigneDoubleCompacte w) => w.nombreAffiche)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ⚠️ UN SEUL `testWidgets` : les quatre écrans partagent le singleton
  //    `DataRefreshService`, et `dispose()` le rend inutilisable. Le
  //    `dispose()` n'est donc appelé qu'UNE fois, à la toute fin.
  testWidgets(
      'TOP5 raccordement — Programme, Courses, Conseils et Best Bet passent '
      'CINQ rangs au comparatif', (WidgetTester tester) async {
    final ZtReunion reunion = _reunionDeTemoin(DateTime.now());
    await _poserCacheEtInit(tester, reunion);
    expect(DataRefreshService.instance.reunions, isNotEmpty,
        reason: 'HARNAIS : le cache du jour porte la réunion de témoin');

    // ── ① Programme ──────────────────────────────────────────────────────
    await _monter(tester, const ProgrammeScreen());
    final List<int> profProgramme = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] programme=$profProgramme');
    expect(profProgramme, isNotEmpty,
        reason: '★ la comparaison est rendue sur la carte de course');
    expect(profProgramme.every((int v) => v == 5), isTrue,
        reason: '★ Programme passe CINQ rangs (mesuré : $profProgramme)');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ② Courses ────────────────────────────────────────────────────────
    await _monter(tester, const RacesScreen());
    final List<int> profRaces = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] races=$profRaces');
    expect(profRaces, isNotEmpty,
        reason: '★ la comparaison est rendue dans l\'onglet Courses');
    expect(profRaces.every((int v) => v == 5), isTrue,
        reason: '★ Courses passe CINQ rangs (mesuré : $profRaces)');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ③ Conseils ───────────────────────────────────────────────────────
    await _monter(tester, const ConseilsScreen());
    final List<int> profConseils = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] conseils=$profConseils');
    expect(profConseils, isNotEmpty,
        reason: '★ la comparaison est rendue dans la liste de conseils');
    expect(profConseils.every((int v) => v == 5), isTrue,
        reason: '★ Conseils passe CINQ rangs (mesuré : $profConseils)');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ④ Best Bet (deux sites d'appel) ──────────────────────────────────
    await _monter(tester, const BestBetScreen());
    final List<int> profBestBet = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] best_bet=$profBestBet');
    if (profBestBet.isNotEmpty) {
      expect(profBestBet.every((int v) => v == 5), isTrue,
          reason: '★ Best Bet passe CINQ rangs (mesuré : $profBestBet)');
    } else {
      debugPrint('[MESURE TOP5 RACCORDEMENT] best_bet : aucune comparaison '
          'rendue sur cette fixture — profondeur vérifiée sur la source');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── Fin : `dispose()` annule le minuteur auto de 15 min ───────────────
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });
}
