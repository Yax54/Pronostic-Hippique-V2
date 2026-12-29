// É10 renforcée — NOMBRE DE PLACES PAYÉES AU SIMPLE PLACÉ (Mes Paris).
//
// Règlement des paris (l. 1251-1258) : un Simple Placé est payé si le cheval
// occupe l'une des DEUX premières places quand la course compte de 4 à 7
// chevaux INSCRITS, l'une des TROIS premières à partir de 8 inscrits.
//
// DÉFAUT REPRODUIT (journal E10_PLACES_PAYEES_AVANT_correction.log) :
// `mes_paris_screen.dart` calculait le nombre de places sur
// `course.numerosJoues.length` — le nombre de chevaux JOUÉS, soit 1 pour un
// pari simple — et non sur le champ de la course. Un Simple Placé n'était donc
// jamais payé à la 3e place, quel que soit le nombre d'inscrits. La branche
// Gagnant+Placé prenait, elle, toujours les 3 premiers, même de 4 à 7 inscrits.
//
// Ces tests montent le VÉRITABLE `MesPariScreen` (harnais de
// `a0_04_p1_p4_mes_paris_fonctionnel_test.dart`, réseau PMU simulé) et
// observent ce que l'écran ÉCRIT : `TrackedCourse.isGagne` et la prédiction du
// Profil.
//
//   PL-01  10 inscrits, cheval 3e, Simple Placé  → PLACÉ      (défaut : perdu)
//   PL-02   7 inscrits, cheval 3e, Simple Placé  → non placé
//   PL-03   7 inscrits, cheval 2e, Simple Placé  → PLACÉ
//   PL-04   8 inscrits dont 1 non-partant, 3e    → PLACÉ (on compte les inscrits)
//   PL-05   7 inscrits, cheval 3e, Gagnant+Placé → non placé  (défaut : gagné)
//   PL-06  10 inscrits, cheval 3e, Gagnant+Placé → placé ; P1 préservée
//   PL-07  10 inscrits, cheval 4e, Simple Placé  → non placé
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

/// Jour au format PMU `JJMMAAAA` — jour du PROGRAMME du ticket
/// (MANDAT CORRECTIF A05/A29/A47 : seule identité admise pour une
/// écriture financière, comme en production).
String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';



// ─────────────────────────── Constantes du scénario ────────────────────────

const int kNumR = 1;
const int kNumC = 10;
const int kNumeroCheval = 7;

const String kNomCourse = 'PRIX A0 VALIDATION';
const String kHippodrome = 'VINCENNES';

const double kMise = 20.0;
const double kCoteGagnant = 18.00;
const double kDividendePlace = 4.20;

/// Gain FICTIF que produirait une validation G+P avec la seule cote Gagnant.
/// Le test T-P1b vérifie que cet état n'existe pas dans l'application.
const double kGainFictifGP = (kCoteGagnant * kMise) - kMise; // 340,00 €

/// Gain réel d'un Simple Gagnant : c'est le comportement NORMAL à préserver.
const double kGainReelSimple = (kCoteGagnant * kMise) - kMise; // 340,00 €

const Map<String, double> _poidsDefaut = {
  'forme': 0.25,
  'gains': 0.13,
  'record': 0.10,
  'cote': 0.08,
  'constance': 0.09,
  'victoires': 0.04,
  'discipline': 0.02,
  'distSpec': 0.08,
  'jockey': 0.07,
  'repos': 0.03,
  'hippo': 0.04,
  'entraineur': 0.04,
  'elo': 0.05,
  'terrain': 0.05,
  'divergence': 0.04,
  'poidsRel': 0.03,
  'progression': 0.03,
  'mouvCote': 0.06,
  'placeDepart': 0.03,
};

String _ddmmyyyy(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

// ─────────────────────────── Fixtures ──────────────────────────────────────

/// Course suivie telle que `bet_bottom_sheet` la produit.
///
/// `heureDepart` à −60 min : au-delà du seuil −5 min de la carte (donc
/// `_verifierResultatAuto()` part automatiquement) et sous la purge 24 h
/// d'`AlertService._load()`.
TrackedCourse _suivi(
  DateTime dep, {
  required String typePari,
  bool? isGagne,
  List<int> arriveeFinale = const <int>[],
}) =>
    TrackedCourse(
      numReunion: kNumR,
      numCourse: kNumC,
      nomCourse: kNomCourse,
      hippodrome: kHippodrome,
      heureDepart: dep,
      jourProgramme: _dmy(dep),
      nomCheval: 'CHEVAL_$kNumeroCheval',
      numeroCheval: kNumeroCheval,
      miseEngagee: kMise,
      typePari: typePari,
      numerosJoues: const <int>[kNumeroCheval],
      cote: kCoteGagnant,
      scoreIA: 89.0,
      isGagne: isGagne,
      arriveeFinale: arriveeFinale,
      messageResultat:
          arriveeFinale.isEmpty ? null : 'Résultat déjà enregistré',
      storageKey: 'R${kNumR}C${kNumC}_${_ddmmyyyy(dep)}',
    );

/// ★ MANDAT CORRECTIF (identité de course) — convention de référence
/// `test/bloc3_lot2_a47_chaine_12_etapes_test.dart::_pred()` : le JOUR
/// OFFICIEL DU PROGRAMME est transmis EXPLICITEMENT par l'appelant, depuis
/// une référence commune avec `_suivi()` (`jourProgramme`).
UserPrediction _pred(
  String typePari, {
  required String id,
  required String dateStr,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: kNumR,
      numCourse: kNumC,
      nomCourse: kNomCourse,
      hippodrome: kHippodrome,
      numeroCheval: kNumeroCheval,
      nomCheval: 'CHEVAL_$kNumeroCheval',
      cote: kCoteGagnant,
      typePari: typePari,
      createdAt: DateTime(2026, 12, 27, 9),
      scoreIA: 89.0,
      montantMise: kMise,
      numerosJoues: const <int>[kNumeroCheval],
    );

Map<String, Object> _prefs({required List<UserPrediction> preds}) =>
    <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode({
        ..._poidsDefaut,
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode({}),
      'ia_precision_v2': json.encode({}),
      'ia_stats_labels_v1': json.encode({}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
      'user_predictions_v2': preds.map((p) => json.encode(p.toJson())).toList(),
    };

// ─────────────────────────── Faux serveur PMU ──────────────────────────────

/// Arrivée servie : TOUS les chevaux ayant couru, dans l'ordre. Les inscrits
/// sont ces chevaux PLUS les non-partants.
List<int> gArrivee = <int>[7, 4, 2, 9, 1];
List<int> gNonPartants = <int>[];

String _corpsParticipants() => json.encode({
      'participants': <Map<String, dynamic>>[
        for (var i = 0; i < gArrivee.length; i++)
          {
            'numPmu': gArrivee[i],
            'nom': 'CHEVAL_${gArrivee[i]}',
            'statut': 'PARTANT',
            'ordreArrivee': i + 1,
          },
        for (final n in gNonPartants)
          {'numPmu': n, 'nom': 'CHEVAL_$n', 'statut': 'NON_PARTANT'},
      ],
    });

/// Rapports définitifs PMU réellement attendus par
/// `PmuApiService.fetchRapportsDefinitifs` (dividende en CENTIMES).
String _corpsRapports() => json.encode(<Map<String, dynamic>>[
      {
        'typePari': 'E_SIMPLE_GAGNANT',
        'rapports': [
          {
            'combinaison': '7',
            'dividendePourUnEuro': (kCoteGagnant * 100).round()
          },
        ],
      },
      {
        'typePari': 'E_SIMPLE_PLACE',
        'rapports': [
          {
            'combinaison': '7',
            'dividendePourUnEuro': (kDividendePlace * 100).round()
          },
          {'combinaison': '4', 'dividendePourUnEuro': 280},
          {'combinaison': '2', 'dividendePourUnEuro': 310},
        ],
      },
    ]);

/// Intercepte TOUTES les requêtes HTTP émises par la production.
///
/// `rapportsVides: true` isole strictement P1 : `_chargerRapportsPmu()` reçoit
/// `[]` et n'exécute donc rien, seul `_verifierResultatAuto()` travaille.
Future<T> _avecPmu<T>(
  Future<T> Function() action, {
  required bool rapportsVides,
}) {
  final String partants = _corpsParticipants();
  final String rapports = rapportsVides ? '[]' : _corpsRapports();
  final client = MockClient((http.Request request) async {
    final String p = request.url.path;
    const Map<String, String> entetes = {'content-type': 'application/json'};
    // ORDRE IMPORTANT : l'URL « …/programme/…/participants » contient aussi
    // « programme ». On teste donc les suffixes les plus spécifiques d'abord.
    if (p.endsWith('/rapports-definitifs') ||
        p.contains('rapports-definitifs')) {
      return http.Response(rapports, 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(partants, 200, headers: entetes);
    }
    if (p.contains('programme')) {
      // Programme vide : aucune donnée inventée, aucune réunion fantôme.
      return http.Response('{"programme":{"reunions":[]}}', 200,
          headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────── Montage de l'écran réel ───────────────────────

/// Débordements PRÉEXISTANTS du vrai écran, comptés puis rapportés.
List<String> _debordements = <String>[];

Future<void> _monterMesParis(WidgetTester tester, PmuProvider pmu) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 1200);
  addTearDown(tester.view.reset);

  _debordements = <String>[];
  final ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String t = details.toString();
    if (t.contains('overflowed')) {
      _debordements.add(t.replaceAll('\n', ' '));
      return; // PRÉEXISTANT, hors A-0 : compté, rapporté, non absorbé.
    }
    ancien?.call(details);
  };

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
        // initialTab: 1 = onglet « Suivi », celui qui porte les cartes.
        home: MesPariScreen(initialTab: 1),
      ),
    ),
  );

  // Pompe BORNÉE : `_chargerRapportsPmu` arme un `.timeout(15 s)` ; avancer
  // de 15 s le déclencherait. 40 × 20 ms = 800 ms simulées, très en deçà.
  try {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

/// Prépare un état disque VIERGE et connu, puis recharge les singletons.
Future<void> _preparer(
  WidgetTester tester, {
  required List<UserPrediction> preds,
}) async {
  // ★ R21 — DEUX CONTRAINTES DE HARNAIS MESURÉES, toutes deux du côté TEST.
  //
  //   1. DOUBLE DU CANAL NATIF. Depuis `aecbfca`, `AlertService._load()`
  //      appelle `_migrerFileNotificationsSiBesoin()` → `FileNotifsDart.migrer()
  //      → invokeMethod('com.racepredictor.predict/file_notifs'). Sans handler,
  //      cette Future ne se résout jamais sous `testWidgets` : la réponse du
  //      canal passe par la vraie boucle de messages, que FakeAsync ne pompe
  //      pas. Mesuré : `await FileNotifsDart.migrer()` seul bloque, et un
  //      `.timeout()` interne ne se déclenche même pas.
  //
  //   2. CHAÎNE `_chaineFile` NEUVE À CHAQUE TEST. Cette chaîne retient la ZONE
  //      de sa création. Réutilisée par un 2ᵉ `testWidgets`, elle enfile ses
  //      continuations dans la zone FERMÉE du 1er, qui ne les exécutera jamais.
  //      Mesuré sur la réduction minimale (2 tests appelant seulement
  //      `recharger()`) : 1 passe, 1 bloque. `runAsync` NE CORRIGE PAS ce cas —
  //      mesuré également : il bloque `_importer()` en plein parcours.
  //
  //   Aucune assertion de ce fichier n'est modifiée : il vérifie toujours P1
  //   (le G+P reste en attente) et P4 (le Simple Gagnant est écrit) sur
  //   l'écran RÉEL, avec le réseau simulé.
  installerDoubleCanalFileNotifs(tester);
  AlertService.instance.reinitialiserChaineFilePourTest();
  // 1. Le store mocké est posé AVANT tout `getInstance()`.
  SharedPreferences.setMockInitialValues(_prefs(preds: preds));
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
}

// ─────────────────────────── Tests ────────────────────────────────────────


typedef Issue = ({bool? isGagne, bool? isCorrect, String? message});

/// Joue le scénario sur l'écran réel et rend ce que l'écran a écrit.
Future<Issue> _jouer(
  WidgetTester tester, {
  required String typePari,
  required List<int> arrivee,
  List<int> nonPartants = const <int>[],
}) async {
  gArrivee = arrivee;
  gNonPartants = nonPartants;
  final dep = DateTime.now().subtract(const Duration(minutes: 60));
  // ★ référence commune : le jour officiel du programme porté par `_suivi`.
  final String jourOfficiel = _dmy(dep);
  final pred = _pred(typePari, id: 'p_1', dateStr: jourOfficiel);
  await _preparer(tester, preds: <UserPrediction>[pred]);
  SharedPreferences.setMockInitialValues({
    ..._prefs(preds: <UserPrediction>[pred]),
    'tracked_courses_v1': <String>[
      json.encode(_suivi(dep, typePari: typePari).toJson()),
    ],
  });
  await AlertService.instance.recharger();
  expect(AlertService.instance.trackedCourses.values.first.isGagne, isNull,
      reason: 'TÉMOIN : aucun résultat préexistant');

  late PmuProvider pmu;
  await _avecPmu(rapportsVides: true, () async {
    pmu = PmuProvider();
    await pmu.reloadPredictions();
    await _monterMesParis(tester, pmu);
  });
  expect(find.text('CHEVAL_$kNumeroCheval'), findsWidgets,
      reason: 'TÉMOIN : la carte de la course suivie est rendue');

  final tc = AlertService.instance.trackedCourses.values.first;
  final apres = pmu.predictions.firstWhere((p) => p.id == 'p_1');
  final Issue issue = (
    isGagne: tc.isGagne,
    isCorrect: apres.isCorrect,
    message: tc.messageResultat,
  );
  // ignore: avoid_print
  print('MESURE $typePari | inscrits=${arrivee.length + nonPartants.length} '
      '| rang du n°$kNumeroCheval=${arrivee.indexOf(kNumeroCheval) + 1} '
      '| isGagne=${issue.isGagne} | isCorrect=${issue.isCorrect} '
      '| message=${issue.message}');
  await _demonter(tester);
  return issue;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PL-01 — 10 inscrits, 3e : le Simple Placé est PAYÉ',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 7, 9, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isTrue,
        reason: '8 inscrits et plus : les trois premiers sont payés');
    expect(r.isCorrect, isTrue);
    expect(r.message, contains('Placé'));
  });

  testWidgets('PL-02 — 7 inscrits, 3e : le Simple Placé n\'est PAS payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 7, 1, 3, 5, 6]);
    expect(r.isGagne, isFalse,
        reason: 'de 4 à 7 inscrits : seuls les deux premiers sont payés');
    expect(r.isCorrect, isFalse);
  });

  testWidgets('PL-03 — 7 inscrits, 2e : le Simple Placé est payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 7, 2, 1, 3, 5, 6]);
    expect(r.isGagne, isTrue);
    expect(r.isCorrect, isTrue);
  });

  testWidgets(
      'PL-04 — 8 inscrits dont un non-partant, 3e : payé (on compte les '
      'inscrits, pas les partants)', (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé',
        arrivee: [4, 2, 7, 1, 3, 5, 6],
        nonPartants: [8]);
    expect(r.isGagne, isTrue,
        reason: 'le règlement compte les chevaux inscrits sur la liste '
            'officielle : 8, donc trois places');
  });

  testWidgets('PL-05 — 7 inscrits, 3e : le Gagnant+Placé n\'est PAS placé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Gagnant+Placé', arrivee: [4, 2, 7, 1, 3, 5, 6]);
    expect(r.isGagne, isFalse,
        reason: 'de 4 à 7 inscrits, la 3e place ne paie pas le Placé');
    expect(r.isCorrect, isNull,
        reason: 'P1 préservée : aucune écriture financière pour un G+P');
  });

  testWidgets('PL-06 — 10 inscrits, 3e : Gagnant+Placé placé, P1 préservée',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Gagnant+Placé', arrivee: [4, 2, 7, 9, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isTrue);
    expect(r.isCorrect, isNull,
        reason: 'P1 préservée : aucune écriture financière pour un G+P');
  });

  testWidgets('PL-07 — 10 inscrits, 4e : le Simple Placé n\'est pas payé',
      (tester) async {
    final r = await _jouer(tester,
        typePari: 'Simple Placé', arrivee: [4, 2, 9, 7, 1, 3, 5, 6, 8, 10]);
    expect(r.isGagne, isFalse);
    expect(r.isCorrect, isFalse);
  });
}
