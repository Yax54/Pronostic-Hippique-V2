// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §2 A05 / A29 : LES SIX TÉMOINS COMPORTEMENTAUX OBLIGATOIRES
//
//  CHEMIN DE PRODUCTION EXERCÉ (aucun raccourci) :
//     AlertService.trackedCourses  →  MesPariScreen (onglet Suivi)
//        → _TrackedCourseCard.initState
//        → _chargerRapportsPmu()          (rapports officiels PMU réels)
//        → _majGainReelDansProfil(rapports)
//        → provider.getAllPredictionsForCourse(r, c, dateStr: <jour du ticket>)
//        → provider.appliquerVerdictGainPredictionSecurise(...)
//     … puis lecture de l'état PERSISTÉ des UserPrediction (mémoire + disque).
//
//  LES SIX TÉMOINS EXIGÉS PAR LA CONSIGNE (§2) :
//    1. un seul ticket d'un AUTRE jour           → aucune écriture         (T1)
//    2. plusieurs jours                          → seule la bonne journée   (T2)
//    3. date inconnue (ticket non daté)          → aucune écriture         (T3)
//    4. date invalide                            → aucune écriture         (T4)
//    5. plusieurs tickets LÉGITIMES du même jour → tous reçoivent le verdict (T5)
//    6. le résultat officiel est persisté UNIQUEMENT sur le bon ticket      (T6)
//
//  ⚠️ AUCUNE FORMULE, AUCUN SEUIL, AUCUN POIDS N'EST TOUCHÉ. Les rapports
//     officiels servis sont la CAPTURE RÉELLE `R1C6_15112026.json` du dépôt,
//     lue par le DÉCODEUR DE PRODUCTION.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/gain_calculator.dart'
    show RapportPmu;
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/pmu_api_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'fixtures/fixture_paths.dart';
import 'support/double_canal_file_notifs.dart';

// ───────────────────────────────────────────────────────────────────────────
//  1. RAPPORTS OFFICIELS RÉELS (capture du dépôt, décodée par la production)
// ───────────────────────────────────────────────────────────────────────────

final String _kDossier = dossierMulti;
const String _kCapture = 'R1C6_15112026.json';

/// Vérifie que la capture réelle est bien décodable par la PRODUCTION (témoin
/// de-fixture : sans elle, les rapports servis seraient vides et les assertions
/// sur l'écriture ne prouveraient rien).
RapportPmu? _premierRapport() {
  final r = PmuApiService.decoderRapportsDefinitifs(
    File('$_kDossier/$_kCapture').readAsStringSync(),
  );
  return r.isEmpty ? null : r.first;
}

// ───────────────────────────────────────────────────────────────────────────
//  2. TICKET SUIVI + PRÉDICTION, sur la MÊME course R1C6 du 15/11/2026
// ───────────────────────────────────────────────────────────────────────────

const int _kR = 1;
const int _kC = 6;

/// ⚠️ `AlertService._load()` PURGE les tickets de plus de 24 h — mesure
/// directe (`alert_service.dart:1101-1108`). Le ticket suivi doit donc porter
/// le jour COURANT pour être chargé. Les « autres jours » sont construits
/// autour de lui.
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}'
    '-${d.day.toString().padLeft(2, '0')}';

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Heure de départ du ticket suivi : dans le passé (> 20 min) pour que
/// `_TrackedCourseCard.initState` déclenche `_chargerRapportsPmu()` —
/// c'est la CONDITION RÉELLE de production (`diff.inMinutes <= -20`).
final DateTime _jourDuTicket =
    DateTime.now().subtract(const Duration(minutes: 100));
final DateTime _autreJour1 = _jourDuTicket.subtract(const Duration(days: 7));
final DateTime _autreJour2 = _jourDuTicket.add(const Duration(days: 5));

/// Ticket suivi, dont `heureDepart` porte le JOUR VOULU (c'est lui qui donne
/// `course.key` = `R1C6_<jour>` dans `_majGainReelDansProfil`).
TrackedCourse _suivi({
  required DateTime jour,
  required int numero,
  required String storageKey,
  String? jourProgramme,
}) =>
    TrackedCourse(
      numReunion: _kR,
      numCourse: _kC,
      nomCourse: 'PRIX TEST A05',
      hippodrome: 'TESTIPPODROME',
      heureDepart: jour,
      // ★ MANDAT CORRECTIF (2ᵉ passe) : `jourProgramme` est désormais la SEULE
      //   source d'identité admise pour une écriture financière. La fixture de
      //   production le porte toujours (les producteurs l'écrivent) : on le
      //   fournit ici, sans quoi les témoins ne testeraient plus la production.
      //   Défaut : le jour même que `heureDepart` (course du jour, cas ordinaire).
      jourProgramme: jourProgramme ?? _dmy(jour),
      numeroCheval: numero,
      nomCheval: 'CHEVAL_$numero',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: <int>[numero],
      numerosDansOrdre: <int>[numero],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      scoreIA: 70.0,
      cote: 7.5,
      isGagne: false,
      messageResultat: 'Résultat officiel enregistré',
      // ★ L'ARRIVÉE OFFICIELLE est la CONDITION de production :
      //   `_majGainReelDansProfil` exige `_arriveeGroupesOfficiels != null`
      //   (arrivée groupée + drapeau définitif). Sans elle, aucune écriture
      //   n'est tentée et le témoin serait muet.
      arriveeFinale: const <int>[9, 4, 15, 10, 1, 7, 12],
      arriveeGroupes: const <List<int>>[
        <int>[9],
        <int>[4],
        <int>[15],
        <int>[10],
        <int>[1],
        <int>[7],
        <int>[12],
      ],
      arriveeDefinitive: true,
      storageKey: storageKey,
    );

/// Prédiction du provider sur la même course. `dateStr` est le JOUR DÉCLARÉ
/// de la prédiction — c'est l'identité que la garde A29 confronte au ticket.
/// On utilise le format `AAAA-MM-JJ` pour le cas « date invalide ».
UserPrediction _pred({
  required String id,
  required String dateStr,
  int numero = 9,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: _kR,
      numCourse: _kC,
      nomCourse: 'PRIX TEST A05',
      hippodrome: 'TESTIPPODROME',
      numeroCheval: numero,
      nomCheval: 'CHEVAL_$numero',
      cote: 7.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 11, 15, 9),
      numerosJoues: <int>[numero],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
    );

// ───────────────────────────────────────────────────────────────────────────
//  3. STORE ENREGISTREUR : on lit ce qui a été ÉCRIT sur disque
// ───────────────────────────────────────────────────────────────────────────

const String _kPredictionsKey = 'user_predictions_v2';

Future<List<Map<String, dynamic>>> _lireDisque() async {
  final prefs = await SharedPreferences.getInstance();
  final brut = prefs.getStringList(_kPredictionsKey) ?? const <String>[];
  return brut
      .map((s) => jsonDecode(s) as Map<String, dynamic>)
      .toList(growable: false);
}

Map<String, dynamic>? _disqueParId(
    List<Map<String, dynamic>> disque, String id) {
  for (final m in disque) {
    if (m['id'] == id) return m;
  }
  return null;
}

// ───────────────────────────────────────────────────────────────────────────
//  4. RÉSEAU SIMULÉ : seul l'endpoint des rapports officiels répond
// ───────────────────────────────────────────────────────────────────────────

String _corpsProgramme() => json.encode({
      'programme': {
        'reunions': <Map<String, dynamic>>[
          {
            'numOfficiel': _kR,
            'hippodrome': {
              'libelleLong': 'TESTIPPODROME (FRANCE)',
              'libelleCourt': 'TESTIPPODROME',
            },
            'courses': <Map<String, dynamic>>[
              {
                'numOrdre': _kC,
                'libelle': 'PRIX TEST A05',
                'distance': 2000,
                'montantPrix': 25900,
                'discipline': 'PLAT',
                'heureDepart': DateTime.now()
                    .subtract(const Duration(minutes: 90))
                    .millisecondsSinceEpoch,
                'paris': <Map<String, dynamic>>[],
              },
            ],
          },
        ],
      },
    });

String _corpsPartants() => json.encode({
      'participants': <Map<String, dynamic>>[
        for (final n in <int>[9, 4, 15, 10, 1, 7, 12])
          {'numPmu': n, 'nom': 'CHEVAL_$n', 'age': 5, 'sexe': 'H'},
      ],
    });

Future<T> _avecPmu<T>(Future<T> Function() action) {
  final programme = _corpsProgramme();
  final partants = _corpsPartants();
  final rapports = File('$_kDossier/$_kCapture').readAsStringSync();
  final client = MockClient((request) async {
    const entetes = {'content-type': 'application/json'};
    final p = request.url.path;
    if (p.contains('rapports-definitifs')) {
      return http.Response(rapports, 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(partants, 200, headers: entetes);
    }
    if (p.contains('programme')) {
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ───────────────────────────────────────────────────────────────────────────
//  5. MONTAGE
// ───────────────────────────────────────────────────────────────────────────

Map<String, Object> _prefs(List<TrackedCourse> suivis) => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'tracked_courses_v1':
          suivis.map((t) => json.encode(t.toJson())).toList(),
    };

Future<void> _preparer(
    List<TrackedCourse> suivis, List<UserPrediction> preds) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    ..._prefs(suivis),
    _kPredictionsKey: preds.map((p) => json.encode(p.toJson())).toList(),
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
  expect(AlertService.instance.trackedCourses.length, suivis.length,
      reason: 'TÉMOIN : les ${suivis.length} ticket(s) sont chargés');
}

Future<void> _monter(WidgetTester tester, PmuProvider pmu) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);

  final ancien = FlutterError.onError;
  FlutterError.onError = (details) {
    final t = details.toString();
    if (t.contains('overflowed')) return; // débordements préexistants comptés
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PmuProvider>.value(value: pmu),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider.value(value: DataRefreshService.instance),
          ChangeNotifierProvider.value(value: AlertService.instance),
          ChangeNotifierProvider.value(value: IaPersonalityService.instance),
          ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
          ChangeNotifierProvider.value(value: IaBadgesService.instance),
          ChangeNotifierProvider.value(value: IaMemoryService.instance),
        ],
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(900, 3000)),
            child: MesPariScreen(initialTab: 1),
          ),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Map<String, dynamic> _etat(PmuProvider pmu, String id) =>
    pmu.predictions.firstWhere((p) => p.id == id).toJson();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── 1 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T1 un SEUL ticket d\'un AUTRE jour ⇒ aucune écriture',
      (tester) async {
    // TÉMOIN DE FIXTURE : les rapports officiels réels sont bien servis et
    // décodés par la PRODUCTION — sinon le harnais ne prouverait rien.
    expect(_premierRapport(), isNotNull,
        reason: 'TÉMOIN : la capture réelle est décodable par PmuApiService');

    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        // La prédiction DIT un autre jour : c'est une autre course.
        _pred(id: 'p1', dateStr: _iso(_autreJour1), numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final etat = _etat(pmu, 'p1');
    final disque = _disqueParId(await _lireDisque(), 'p1');
    // ignore: avoid_print
    print('[MESURE A05-T1] etatGain=${etat['etatGain']} '
        'isCorrect=${etat['isCorrect']} disqueEtatGain=${disque?['etatGain']}');

    expect(etat['etatGain'], isNull,
        reason: '★ le verdict d\'une course du 15/11 ne s\'écrit pas sur le '
            'pari d\'une course du 20/11');
    expect(etat['isCorrect'], isNull);
    expect(disque?['etatGain'], isNull,
        reason: '★ et rien n\'est écrit sur le disque');

    await _demonter(tester);
  });

  // ── 2 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T2 PLUSIEURS jours ⇒ seule la journée de la course reçoit '
      'le verdict', (tester) async {
    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        _pred(id: 'bon', dateStr: _iso(_jourDuTicket), numero: 9),
        _pred(id: 'autre1', dateStr: _iso(_autreJour1), numero: 9),
        _pred(id: 'autre2', dateStr: _iso(_autreJour2), numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final bon = _etat(pmu, 'bon');
    final a1 = _etat(pmu, 'autre1');
    final a2 = _etat(pmu, 'autre2');
    // ignore: avoid_print
    print('[MESURE A05-T2] bon=${bon['etatGain']} autre1=${a1['etatGain']} '
        'autre2=${a2['etatGain']}');

    expect(bon['etatGain'], isNotNull,
        reason: '★ la course du 15/11 reçoit bien SON verdict officiel');
    expect(a1['etatGain'], isNull,
        reason: '★ le 20/11 ne reçoit rien');
    expect(a2['etatGain'], isNull,
        reason: '★ le 01/12 ne reçoit rien');

    await _demonter(tester);
  });

  // ── 3 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T3 date INCONNUE (ticket non daté) ⇒ aucune écriture',
      (tester) async {
    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        _pred(id: 'sansdate', dateStr: '', numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final etat = _etat(pmu, 'sansdate');
    // ignore: avoid_print
    print('[MESURE A05-T3] etatGain=${etat['etatGain']} '
        'isCorrect=${etat['isCorrect']}');

    expect(etat['etatGain'], isNull,
        reason: '★ un jour inconnu ne démontre AUCUNE identité : '
            '« l\'absence d\'ambiguïté ne démontre pas l\'identité »');

    await _demonter(tester);
  });

  // ── 4 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T4 date INVALIDE ⇒ aucune écriture', (tester) async {
    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        _pred(id: 'invalide', dateStr: '31022026', numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final etat = _etat(pmu, 'invalide');
    // ignore: avoid_print
    print('[MESURE A05-T4] etatGain=${etat['etatGain']}');

    expect(etat['etatGain'], isNull,
        reason: '★ une date calendairement impossible ne prouve rien');

    await _demonter(tester);
  });

  // ── 5 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T5 PLUSIEURS tickets légitimes du MÊME jour ⇒ tous '
      'reçoivent leur verdict propre', (tester) async {
    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        _pred(id: 'gagnant', dateStr: _iso(_jourDuTicket), numero: 9),
        _pred(id: 'perdant', dateStr: _iso(_jourDuTicket), numero: 4),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final g = _etat(pmu, 'gagnant');
    final p = _etat(pmu, 'perdant');
    // ignore: avoid_print
    print('[MESURE A05-T5] gagnant=${g['etatGain']} isCorrect=${g['isCorrect']} '
        'perdant=${p['etatGain']} isCorrect=${p['isCorrect']}');

    expect(g['etatGain'], isNotNull,
        reason: '★ le ticket gagnant (n°9, 1er de l\'arrivée) est résolu');
    expect(p['etatGain'], isNotNull,
        reason: '★ le ticket perdant (n°4, 2e) L\'EST AUSSI — la garde A29 '
            'filtre par JOUR, elle n\'exclut pas un second ticket légitime '
            'du même jour');

    await _demonter(tester);
  });

  // ── 6 ────────────────────────────────────────────────────────────────────
  testWidgets('A05-T6 le résultat officiel n\'est persisté QUE sur le bon '
      'ticket — mémoire ET disque', (tester) async {
    await _preparer(
      <TrackedCourse>[
        _suivi(
            jour: _jourDuTicket,
            numero: 9,
            storageKey: 'R1C6_${_dmy(_jourDuTicket)}'),
      ],
      <UserPrediction>[
        _pred(id: 'bon', dateStr: _iso(_jourDuTicket), numero: 9),
        _pred(id: 'mauvais', dateStr: _iso(_autreJour1), numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });
    await pmu.sauvegardeTerminee();

    final disque = await _lireDisque();
    final dBon = _disqueParId(disque, 'bon');
    final dMauvais = _disqueParId(disque, 'mauvais');
    // ignore: avoid_print
    print('[MESURE A05-T6] disqueBon=${dBon?['etatGain']} '
        'disqueMauvais=${dMauvais?['etatGain']}');

    expect(dBon, isNotNull, reason: 'TÉMOIN : la prédiction est sur le disque');
    expect(dBon!['etatGain'], isNotNull,
        reason: '★ le bon ticket porte le verdict, PERSISTÉ');
    expect(dMauvais, isNotNull,
        reason: 'TÉMOIN : l\'autre prédiction est aussi sur le disque');
    expect(dMauvais!['etatGain'], isNull,
        reason: '★ l\'autre journée ne porte AUCUN état : le résultat officiel '
            'n\'est persisté que sur le bon ticket');

    await _demonter(tester);
  });
}
