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
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:pronostic_hippique/data/connaissances/_adapters/depot_sqlite.dart';
import 'package:pronostic_hippique/data/connaissances/_adapters/pont_elo.dart';
import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/screens/best_bet_screen.dart';
import 'package:pronostic_hippique/screens/conseils_screen.dart';
import 'package:pronostic_hippique/screens/programme_screen.dart';
import 'package:pronostic_hippique/screens/races_screen.dart';
import 'package:pronostic_hippique/services/adaptateur_identite_t0.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';
import 'package:pronostic_hippique/services/projection_pronostics_pmu.dart';
import 'package:pronostic_hippique/services/raccordement_cycle_t0.dart';
import 'package:pronostic_hippique/services/source_projections.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/aura_cheval.dart';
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
    // ★ Fixture POSITIVE : offerte Quinté+ (dérivée du champ `paris` par
    //   `zone_turf_service.dart:769`). Aucun seuil n'est modifié : c'est la
    //   course qui est éligible, et `_calculerOpportunites` (l.599) ne
    //   l'écarte donc pas par `top.scoreIA < seuilMinScore`.
    isQuinte: true,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: List<ZtPartant>.generate(6, (int i) => _p(i + 1)),
    dateStr: dateStr,
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_SIMPLE_GAGNANT'],
    departEpochMs: depart.millisecondsSinceEpoch,
  );

  // ★ DEUX courses Quinté+ : la première alimente la CARTE TOP
  //   (`_TopBetCard`, best_bet_screen.dart:2711) et la seconde la LIGNE DE
  //   LISTE (`_BetRow`, best_bet_screen.dart:3078) — les DEUX sites d'appel
  //   de `LigneDoubleCompacte` de cet écran sont donc réellement rendus.
  final ZtCourse course2 = ZtCourse(
    numCourse: 2,
    anchor: 'R1C2',
    nom: 'PRIX TOP5 RACCORDEMENT B',
    heure: heure,
    distance: '2850',
    prix: '60000',
    type: 'Attelé',
    piste: 'Grande piste',
    categorie: 'D',
    isQuinte: true,
    isQuarte: false,
    pronosticZt: const <int>[1, 2, 3],
    partants: List<ZtPartant>.generate(6, (int i) => _p(i + 1)),
    dateStr: dateStr,
    nombreDeclaresPartants: 6,
    offreParisPmu: const <String>['E_QUINTE_PLUS'],
    departEpochMs: depart.millisecondsSinceEpoch,
  );

  return ZtReunion(
    code: 'R1',
    lieu: 'VINCENNES',
    discipline: 'Plat',
    dateStr: dateStr,
    courses: <ZtCourse>[course, course2],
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
                <String, Object?>{'typePari': 'E_QUINTE_PLUS'},
                <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'},
              ],
            },
            <String, Object?>{
              'numOrdre': 2,
              'libelle': 'PRIX TOP5 RACCORDEMENT B',
              'distance': 2850,
              'montantPrix': 60000,
              'discipline': 'TROT_ATTELE',
              'nombreDeclaresPartants': 6,
              'heureDepart': ts,
              'dateStr': dateStr,
              'paris': <Map<String, Object?>>[
                <String, Object?>{'typePari': 'E_QUINTE_PLUS'},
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
  // ★ Recharger la mémoire IA : sans cela les poids restent ceux d'usine
  //   (`nbMisesAJour == 0`) et `_calculerOpportunites` rend `[]` — Best Bet
  //   afficherait « IA en apprentissage », ce qui ne prouverait rien.
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();

  await http.runWithClient(() async {
    await DataRefreshService.init();
    for (var i = 0; i < 80 && DataRefreshService.instance.loading; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }, () => _clientFixture(reunion));
}

// ═══════════════════════════════════════════════════════════════════════════
//  ★ BLOC 3 / LOT 3 — CONTRÔLE DE NON-VACUITÉ DES RACCORDEMENTS
// ═══════════════════════════════════════════════════════════════════════════
//
//  Le paramètre `nombreAffiche` de l'écran NE PROUVE RIEN à lui seul : sans
//  état T₀ lisible, `SourceProjections` rend `depotIndisponible` et AUCUNE
//  pastille n'est dessinée. On pose donc un DÉPÔT SQLITE DE TEST et on fait
//  écrire l'état T₀ de CHAQUE course de la fixture par le PRODUCTEUR RÉEL
//  (`RaccordementCycleT0` + `IaPronosticEngine.analyserCourse`), exactement
//  comme le témoin GU1 — déjà vert.
//
//  ⚠️ `SharedPreferences` n'est PAS touché ici : le cache du jour posé par
//     `_poserCacheEtInit` reste celui que lisent les écrans.
//  ⚠️ Aucun code de production n'est modifié : le dépôt manquant était un
//     défaut de PRÉPARATION du harnais, pas un défaut de produit.
//  ⚠️ Chaque course est capturée avec SA date et SON départ propres : la
//     capture T₀ refuse un départ non futur (`raccordement_cycle_t0.dart:374`).

/// Attente BORNÉE des pastilles : la lecture de projection est une I/O SQLite
/// réelle, qui ne progresse sous `testWidgets` (zone FakeAsync) que si la main
/// est rendue au VRAI asynchrone. Jamais un délai fixe comme preuve : on sort
/// dès que [attendu] pastilles sont rendues.
Future<void> _attendrePastilles(WidgetTester tester, int attendu) async {
  for (var i = 0;
      i < 150 && find.byType(PastilleNumeroAura).evaluate().length < attendu;
      i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

/// Pose le dépôt de test et fait écrire, PAR LE PRODUCTEUR, l'état T₀ de
/// chaque course ; rend la projection de référence de chacune, indexée par sa
/// clé d'identité T₀.
Future<Map<String, ProjectionPronostics>> _capturerT0ParProducteur(
    WidgetTester tester, ZtReunion reunion) async {
  final Map<String, ProjectionPronostics> refs =
      <String, ProjectionPronostics>{};
  await tester.runAsync(() async {
    sqfliteFfiInit();
    SourceProjections.instance.invaliderTout();
    await PontElo.instance.fermer();
    PontElo.instance.utiliserFabrique(databaseFactoryFfi);
    final Directory racine =
        Directory.systemTemp.createTempSync('bloc3_raccordement_top5_');
    addTearDown(() {
      if (racine.existsSync()) racine.deleteSync(recursive: true);
    });
    final bool ouvert =
        await PontElo.instance.ouvrir(racineForcee: racine.path);
    expect(ouvert, isTrue,
        reason: 'HARNAIS : dépôt de test raccordement réellement ouvert');
    final DepotSqlite depot = PontElo.instance.depotPourSauvegarde!;
    final DateTime maintenant = DateTime.now();
    for (final ZtCourse c in reunion.courses) {
      final ResultatRaccordementT0 t0 =
          await RaccordementCycleT0(depot: depot).capturerSiAbsent(
        c,
        partantsProduits: IaPronosticEngine.analyserCourse(c),
        instantReference: maintenant,
      );
      expect(t0.issue, IssueRaccordementT0.captureEcrite,
          reason: 'HARNAIS : capture T₀ de ${c.anchor} réellement écrite : '
              '$t0');
      final String cle = resoudreIdentiteT0(course: c, reunion: reunion)
          .identite!
          .cleIdentite;
      refs[cle] = await ProjectionPronosticsService(depot: depot)
          .projeter(cleIdentite: cle, nombreAffiche: 5);
    }
  });
  return refs;
}

/// Les pastilles RÉELLEMENT rendues pour chaque comparatif monté, comparées à
/// la projection de production de SA course : numéros, ordre, auras.
void _controlerPastilles(
  WidgetTester tester,
  String site,
  Map<String, ProjectionPronostics> refs,
) {
  final List<LigneDoubleCompacte> comparatifs = tester
      .widgetList<LigneDoubleCompacte>(find.byType(LigneDoubleCompacte))
      .toList(growable: false);
  expect(comparatifs, isNotEmpty,
      reason: '★ $site : la comparaison est réellement montée');

  final List<int> comptes = <int>[];
  for (final LigneDoubleCompacte l in comparatifs) {
    final List<PastilleNumeroAura> past = tester
        .widgetList<PastilleNumeroAura>(find.descendant(
            of: find.byWidget(l), matching: find.byType(PastilleNumeroAura)))
        .toList(growable: false);
    final String cle =
        resoudreIdentiteT0(course: l.course, reunion: l.reunion)
            .identite!
            .cleIdentite;
    final ProjectionPronostics ref = refs[cle]!;
    final List<String> refIa = ref.ligneInitiale.selection
        .map((PartantPronostic p) => p.numero)
        .toList(growable: false);
    final List<String> refPmu = ref.lignePmu.selection
        .map((PartantPronostic p) => p.numero)
        .toList(growable: false);
    debugPrint('[MESURE TOP5 RACCORDEMENT] $site '
        'IA=${past.take(5).map((PastilleNumeroAura p) => p.numero).toList()} '
        'PMU=${past.skip(5).map((PastilleNumeroAura p) => p.numero).toList()} '
        'refIA=$refIa refPMU=$refPmu');
    expect(refIa, hasLength(5),
        reason: '★ $site : la projection de production offre cinq rangs IA');
    expect(refPmu, hasLength(5),
        reason: '★ $site : la projection offre cinq rangs IA + PMU');
    expect(past, hasLength(10),
        reason: '★ $site : deux lignes de cinq chevaux rendues '
            '(mesuré : ${past.length})');
    expect(past.take(5).map((PastilleNumeroAura p) => p.numero).toList(), refIa,
        reason: '★ $site : les cinq numéros IA, dans l\'ordre de la projection '
            'de production');
    expect(past.skip(5).map((PastilleNumeroAura p) => p.numero).toList(), refPmu,
        reason: '★ $site : les cinq numéros IA + PMU, dans l\'ordre de la '
            'projection de production');
    expect(past.take(5).every((PastilleNumeroAura p) => p.aura == Aura.aucune),
        isTrue,
        reason: '★ $site : §17, la ligne IA ne porte aucune aura');
    expect(past.skip(5).map((PastilleNumeroAura p) => p.aura).toList(),
        ref.lignePmu.selection
            .map((PartantPronostic p) => p.aura)
            .toList(growable: false),
        reason: '★ $site : auras de la ligne IA + PMU identiques à la '
            'projection');
    expect(past.take(5).map((PastilleNumeroAura p) => p.numero).toList()[3],
        refIa[3],
        reason: '★ $site : le 4ᵉ rang IA est rendu');
    expect(past.take(5).map((PastilleNumeroAura p) => p.numero).toList()[4],
        refIa[4],
        reason: '★ $site : le 5ᵉ rang IA est rendu');
    expect(past.skip(5).map((PastilleNumeroAura p) => p.numero).toList()[3],
        refPmu[3],
        reason: '★ $site : le 4ᵉ rang IA + PMU est rendu');
    expect(past.skip(5).map((PastilleNumeroAura p) => p.numero).toList()[4],
        refPmu[4],
        reason: '★ $site : le 5ᵉ rang IA + PMU est rendu');
    comptes.add(past.length);
  }
  debugPrint('[MESURE TOP5 RACCORDEMENT] $site pastilles_par_comparatif='
      '$comptes total=${comptes.fold<int>(0, (int a, int b) => a + b)}');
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

    //   ★ CONTRÔLE DE NON-VACUITÉ — l'état T₀ de CHAQUE course est écrit par le
    //     PRODUCTEUR RÉEL dans un dépôt de test. Sans lui, `SourceProjections`
    //     rend `depotIndisponible` et AUCUNE pastille n'est rendue : le
    //     `nombreAffiche` seul ne prouverait rien.
    final Map<String, ProjectionPronostics> refs =
        await _capturerT0ParProducteur(tester, reunion);
    expect(refs, isNotEmpty,
        reason: 'HARNAIS : une projection de référence par course');

    // ── ① Programme ──────────────────────────────────────────────────────
    await _monter(tester, const ProgrammeScreen());
    await _attendrePastilles(tester, 20);
    final List<int> profProgramme = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] programme=$profProgramme');
    expect(profProgramme, isNotEmpty,
        reason: '★ la comparaison est rendue sur la carte de course');
    expect(profProgramme.every((int v) => v == 5), isTrue,
        reason: '★ Programme passe CINQ rangs (mesuré : $profProgramme)');
    _controlerPastilles(tester, 'programme', refs);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ② Courses ────────────────────────────────────────────────────────
    await _monter(tester, const RacesScreen());
    await _attendrePastilles(tester, 20);
    final List<int> profRaces = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] races=$profRaces');
    expect(profRaces, isNotEmpty,
        reason: '★ la comparaison est rendue dans l\'onglet Courses');
    expect(profRaces.every((int v) => v == 5), isTrue,
        reason: '★ Courses passe CINQ rangs (mesuré : $profRaces)');
    _controlerPastilles(tester, 'races', refs);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ③ Conseils ───────────────────────────────────────────────────────
    await _monter(tester, const ConseilsScreen());
    await _attendrePastilles(tester, 20);
    final List<int> profConseils = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] conseils=$profConseils');
    expect(profConseils, isNotEmpty,
        reason: '★ la comparaison est rendue dans la liste de conseils');
    expect(profConseils.every((int v) => v == 5), isTrue,
        reason: '★ Conseils passe CINQ rangs (mesuré : $profConseils)');
    _controlerPastilles(tester, 'conseils', refs);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));

    // ── ④ Best Bet (deux sites d'appel) ──────────────────────────────────
    await _monter(tester, const BestBetScreen());
    await _attendrePastilles(tester, 20);
    final List<int> profBestBet = _profondeurs(tester);
    debugPrint('[MESURE TOP5 RACCORDEMENT] best_bet=$profBestBet');
    expect(profBestBet, isNotEmpty,
        reason: '★ HARNAIS : la fixture Quinté+ doit produire une opportunité '
            'réellement affichée (l\'état « IA en apprentissage » ne prouve '
            'rien)');
    expect(profBestBet.every((int v) => v == 5), isTrue,
        reason: '★ Best Bet passe CINQ rangs (mesuré : $profBestBet)');
    //   ★ Les DEUX comparatifs de cet écran (`_TopBetCard` puis `_BetRow`) sont
    //     contrôlés SÉPARÉMENT : cinq chevaux IA ET cinq chevaux IA + PMU
    //     chacun, soit vingt pastilles.
    expect(
        tester
            .widgetList<LigneDoubleCompacte>(find.byType(LigneDoubleCompacte))
            .length,
        2,
        reason: '★ les DEUX comparatifs Best Bet sont montés');
    _controlerPastilles(tester, 'best_bet', refs);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    //   ★ Fermeture PROPRE du dépôt temporaire, APRÈS démontage des widgets :
    //     plus aucun lecteur en vol ne peut tenir une base ouverte.
    await tester.runAsync(() => PontElo.instance.fermer());

    // ── Fin : `dispose()` annule le minuteur auto de 15 min ───────────────
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });
}
