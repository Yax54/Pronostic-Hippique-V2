// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF A05 / A29 / A47
//  TÉMOINS PERMANENTS : JOUR DU PROGRAMME (identité) vs INSTANT OFFICIEL
//  (décision temporelle)
//
//  DOCTRINE DU MANDAT :
//    « Un test vert ne constitue pas une preuve de conformité lorsque son
//      montage ou son résultat attendu est incorrect. »
//    « Les réponses HTTP simulées doivent être discriminantes : une requête
//      dirigée vers la mauvaise journée doit faire échouer le test, et non
//      recevoir indistinctement les mêmes données. »
//
//  ── DISCRIMINATION HTTP : COMMENT ELLE EST OBTENUE ───────────────────────
//  Le client simulé lit la DATE DANS L'URL (`/programme/<JJMMAAAA>/…`) et ne
//  répond les rapports officiels QUE pour la journée du PROGRAMME de la course
//  testée (`_kJourProgramme`). Toute requête vers une autre journée reçoit
//  404 / une charge vide — et `_journalRequetes` conserve la trace des dates
//  demandées. Un témoin vérifie explicitement que la date demandée EST la
//  journée du programme ; si la production demandait le jour civil du départ
//  (J+1 pour une course partie à 00h15), ce témoin ÉCHOUE.
//
//  CAS DE RÉFÉRENCE (données du mandat) :
//    programme du 27/12/2026 ; départ officiel le 28/12/2026 à 00h15 ;
//    `dateStr = '27122026'` ; `heure = '00:15'` ;
//    `departEpochMs` = instant réel du 28/12/2026 00h15.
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
import 'package:pronostic_hippique/models/zt_models.dart'
    show ZtCourse, ZtPartant, ZtReunion;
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
// `quasi_gros_paris_service.dart` réexporte `TypeGrosPari` : un seul import
// suffit (information `unnecessary_import` corrigée — 88 → 87 diagnostics).
import 'package:pronostic_hippique/services/quasi_gros_paris_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/date_utils.dart'
    show
        IdentiteCourse,
        dateDepuisCourseKey,
        identiteDepuisCourseKey,
        identiteDepuisDateStr,
        jjmmaaaaDepuisDateStr;
import 'fixtures/fixture_paths.dart';
import 'support/double_canal_file_notifs.dart';

// ───────────────────────────────────────────────────────────────────────────
//  CONSTANTES DE RÉFÉRENCE (données du mandat)
// ───────────────────────────────────────────────────────────────────────────

/// Jour du PROGRAMME de la course de référence.
const String _kJourProgramme = '27122026';

/// Instant OFFICIEL du départ : le lendemain, à 00h15 (PC-02).
final DateTime _kDepartOfficiel = DateTime(2026, 12, 28, 0, 15);
final int _kDepartEpochMs = _kDepartOfficiel.millisecondsSinceEpoch;

const int _kR = 1;
const int _kC = 3;

const String _kPredictionsKey = 'user_predictions_v2';
final String _kDossier = dossierMulti;
const String _kCapture = 'R1C6_15112026.json';

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Date `JJMMAAAA` portée par l'URL PMU (`/programme/<JJMMAAAA>/…`), ou `null`.
String? _dateDansUrl(Uri url) {
  final m = RegExp(r'/programme/(\d{8})').firstMatch(url.path);
  return m?.group(1);
}

// ───────────────────────────────────────────────────────────────────────────
//  JOURNAL DES REQUÊTES — la discrimination est PROUVÉE par ce journal
// ───────────────────────────────────────────────────────────────────────────

final List<String> _journalRequetes = <String>[];

void _viderJournal() => _journalRequetes.clear();

List<String> _datesRapportsDemandees() => _journalRequetes
    .where((u) => u.contains('rapports-definitifs'))
    .map((u) => _dateDansUrl(Uri.parse(u)) ?? '?')
    .toList();

// ───────────────────────────────────────────────────────────────────────────
//  CLIENT HTTP SIMULÉ DISCRIMINANT
// ───────────────────────────────────────────────────────────────────────────

/// Répond les rapports officiels **uniquement** pour [jourAutorise].
///
/// Une requête vers une autre journée rend 404 : elle NE reçoit PAS les mêmes
/// données que la bonne journée. C'est la discrimination exigée par le mandat.
Future<T> _avecPmu<T>(
  Future<T> Function() action, {
  required String jourAutorise,
}) {
  final rapports = File('$_kDossier/$_kCapture').readAsStringSync();
  final client = MockClient((request) async {
    const entetes = {'content-type': 'application/json'};
    _journalRequetes.add(request.url.toString());
    final p = request.url.path;
    final demande = _dateDansUrl(request.url);

    if (p.contains('rapports-definitifs')) {
      // ★ DISCRIMINATION : la bonne journée seulement.
      if (demande == jourAutorise) {
        return http.Response(rapports, 200, headers: entetes);
      }
      return http.Response('{"message":"journee sans donnee"}', 404,
          headers: entetes);
    }
    if (p.contains('participants')) {
      if (demande == jourAutorise) {
        return http.Response(
            json.encode(<String, dynamic>{
              'participants': <Map<String, dynamic>>[
                for (final n in <int>[9, 4, 15, 10, 1, 7, 12])
                  {'numPmu': n, 'nom': 'CHEVAL_$n', 'age': 5, 'sexe': 'H'},
              ],
            }),
            200,
            headers: entetes);
      }
      return http.Response('{"participants":[]}', 404, headers: entetes);
    }
    if (p.contains('programme')) {
      if (demande == jourAutorise) {
        return http.Response(json.encode(_corpsProgramme()), 200,
            headers: entetes);
      }
      return http.Response('{"programme":{"reunions":[]}}', 404,
          headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

Map<String, dynamic> _corpsProgramme() => <String, dynamic>{
      'programme': <String, dynamic>{
        'reunions': <Map<String, dynamic>>[
          <String, dynamic>{
            'numOfficiel': _kR,
            'hippodrome': <String, dynamic>{
              'libelleLong': 'TESTIPPODROME (FRANCE)',
              'libelleCourt': 'TESTIPPODROME',
            },
            'courses': <Map<String, dynamic>>[
              <String, dynamic>{
                'numOrdre': _kC,
                'libelle': 'PRIX TEST PC-02',
                'distance': 2700,
                'montantPrix': 50000,
                'discipline': 'TROT_ATTELE',
                // L'instant officiel est publié en epoch ms : c'est LUI qui
                // porte le 28/12 00h15, alors que le programme est du 27/12.
                'heureDepart': _kDepartEpochMs,
                'paris': <dynamic>[],
              },
            ],
          },
        ],
      },
    };

// ───────────────────────────────────────────────────────────────────────────
//  MODÈLES DE FIXTURE
// ───────────────────────────────────────────────────────────────────────────

List<ZtPartant> _partants() => <ZtPartant>[
      for (final e in <List<Object>>[
        <Object>['1', 90.0],
        <Object>['2', 88.0],
        <Object>['3', 80.0],
        <Object>['4', 40.0],
      ])
        ZtPartant(
          numero: e[0] as String,
          nom: 'CHEVAL ${e[0]}',
          driver: 'DRIVER',
          entraineur: 'ENTRAINEUR',
          proprietaire: 'PROPRIETAIRE',
          gains: '1000',
          record: '1a',
          musique: '1a',
          cote: '5.0',
          ageSexe: 'H5',
          scoreIA: e[1] as double,
        ),
    ];

ZtCourse _course({
  required String dateStr,
  required String heure,
  int? departEpochMs,
}) =>
    ZtCourse(
      numCourse: _kC,
      anchor: 'R${_kR}C$_kC',
      nom: 'PRIX TEST PC-02',
      heure: heure,
      distance: '2700m',
      prix: '50000',
      type: 'Trot Attelé',
      piste: '',
      categorie: '',
      isQuinte: false,
      isQuarte: false,
      pronosticZt: const <int>[],
      partants: _partants(),
      dateStr: dateStr,
      departEpochMs: departEpochMs,
    );

ZtReunion _reunion(String dateStr, ZtCourse course) => ZtReunion(
      code: 'R$_kR',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: <ZtCourse>[course],
    );

RapportPmu? _premierRapport() {
  final r = PmuApiService.decoderRapportsDefinitifs(
    File('$_kDossier/$_kCapture').readAsStringSync(),
  );
  return r.isEmpty ? null : r.first;
}

TrackedCourse _suivi({
  required String jourProgramme,
  required DateTime heureDepart,
  required String storageKey,
  int numero = 9,
}) =>
    TrackedCourse(
      numReunion: _kR,
      numCourse: _kC,
      nomCourse: 'PRIX TEST PC-02',
      hippodrome: 'TESTIPPODROME',
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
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
      nomCourse: 'PRIX TEST PC-02',
      hippodrome: 'TESTIPPODROME',
      numeroCheval: numero,
      nomCheval: 'CHEVAL_$numero',
      cote: 7.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 12, 27, 9),
      numerosJoues: <int>[numero],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
    );

// ───────────────────────────────────────────────────────────────────────────
//  MONTAGE
// ───────────────────────────────────────────────────────────────────────────

Map<String, Object> _prefs(List<TrackedCourse> suivis) => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, dynamic>{
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, dynamic>{}),
      'ia_precision_v2': json.encode(<String, dynamic>{}),
      'ia_stats_labels_v1': json.encode(<String, dynamic>{}),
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
    if (details.toString().contains('overflowed')) return;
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

Future<List<Map<String, dynamic>>> _lireDisque() async {
  final prefs = await SharedPreferences.getInstance();
  final brut = prefs.getStringList(_kPredictionsKey) ?? const <String>[];
  return brut
      .map((s) => jsonDecode(s) as Map<String, dynamic>)
      .toList(growable: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  T1 — COURSE ORDINAIRE, DÉPART LE MÊME JOUR
  // ══════════════════════════════════════════════════════════════════════
  test('T1 — course ordinaire : jour du programme == jour civil du départ '
      '⇒ l\'instant établi est le jour même', () {
    final DateTime depart = DateTime(2026, 12, 27, 14, 30);
    final ZtCourse c = _course(
      dateStr: _kJourProgramme,
      heure: '14:30',
      departEpochMs: depart.millisecondsSinceEpoch,
    );
    // ignore: avoid_print
    print('[MESURE T1] depart=${c.instantDepartEtabli} '
        'jourDuProgramme=${c.jourDuProgramme} '
        'jourProgrammeJjmmaaaa=${c.jourProgrammeJjmmaaaa}');
    expect(c.instantDepartEtabli, depart);
    expect(c.jourDuProgramme, DateTime(2026, 12, 27));
    expect(c.jourProgrammeJjmmaaaa, _kJourProgramme);
    expect(c.dateDuProgrammeConnue, isTrue);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T2 — VÉRITABLE DÉPART À MINUIT (00:00), MÊME JOURNÉE
  // ══════════════════════════════════════════════════════════════════════
  test('T2 — départ vrai à 00:00 : instant officiel conservé, identité au '
      'jour du programme', () {
    final DateTime depart = DateTime(2026, 12, 27, 0, 0);
    final ZtCourse c = _course(
      dateStr: _kJourProgramme,
      heure: '00:00',
      departEpochMs: depart.millisecondsSinceEpoch,
    );
    // ignore: avoid_print
    print('[MESURE T2] depart=${c.instantDepartEtabli} '
        'jourDuProgramme=${c.jourDuProgramme}');
    expect(c.instantDepartEtabli, depart);
    expect(c.instantDepartEtabli!.hour, 0);
    expect(c.instantDepartEtabli!.minute, 0);
    // 00:00 est une HEURE LISIBLE : ce n'est jamais « heure inconnue ».
    expect(c.instantDepartEtabli, isNotNull);
    expect(c.jourProgrammeJjmmaaaa, _kJourProgramme);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T3 — PROGRAMME J, DÉPART OFFICIEL J+1 À 00h15 (PC-02) + CONTRÔLES
  // ══════════════════════════════════════════════════════════════════════
  test('T3 — programme 27/12/2026, départ officiel 28/12/2026 00h15 : '
      'l\'identité reste le 27/12, l\'instant est le 28/12 00h15', () {
    final ZtCourse c = _course(
      dateStr: _kJourProgramme,
      heure: '00:15',
      departEpochMs: _kDepartEpochMs,
    );
    final DateTime? depart = c.instantDepartEtabli;
    // ignore: avoid_print
    print('[MESURE T3] departEpochMs=$_kDepartEpochMs '
        'instantDepartEtabli=$depart jourDuProgramme=${c.jourDuProgramme}');
    expect(depart, _kDepartOfficiel);
    expect(depart!.day, 28,
        reason: '★ le départ officiel est bien le 28/12 — pas le 27/12');
    expect(c.jourDuProgramme, DateTime(2026, 12, 27),
        reason: '★ l\'IDENTITÉ reste le jour du PROGRAMME');
    expect(c.jourProgrammeJjmmaaaa, _kJourProgramme);
    expect(c.jourProgrammeJjmmaaaa, isNot(_dmy(depart)),
        reason: '★ jour du programme 27122026 ≠ jour civil du départ 28122026');
  });

  test('T4 — CONTRÔLE À J 23h50 : la course n\'est PAS encore partie', () {
    final ZtCourse c = _course(
      dateStr: _kJourProgramme,
      heure: '00:15',
      departEpochMs: _kDepartEpochMs,
    );
    final ZtReunion r = _reunion(_kJourProgramme, c);
    final signal = QuasiGrosParisService.instance.detecterGrosPariPourCourse(
      course: c,
      reunion: r,
      type: TypeGrosPari.tierce,
    );
    // ignore: avoid_print
    print('[MESURE T4] signal=${signal?.courseKey} '
        'instantDepart=${signal?.instantDepart}');
    expect(signal, isNotNull, reason: 'TÉMOIN : le signal est produit');
    expect(signal!.instantDepart, _kDepartOfficiel);
    expect(signal.courseKey, 'R${_kR}C${_kC}_$_kJourProgramme',
        reason: '★ la clé du signal porte le JOUR DU PROGRAMME');
    expect(signal.estTermineeAu(DateTime(2026, 12, 27, 23, 50)), isFalse,
        reason: '★ à J 23h50 le départ du 28/12 00h15 n\'est PAS atteint — '
            'une reconstruction sur le 27/12 aurait conclu « terminée »');
    expect(signal.estTermineeAu(DateTime(2026, 12, 28, 0, 10)), isFalse);
    expect(signal.estTermineeAu(DateTime(2026, 12, 28, 0, 20)), isTrue);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T5 — HORODATAGE PRÉSENT, HEURE TEXTUELLE ABSENTE / CONTRADICTOIRE
  // ══════════════════════════════════════════════════════════════════════
  test('T5 — horodatage officiel présent + heure textuelle absente ou '
      'contradictoire ⇒ l\'instant officiel fait foi', () {
    // Heure absente
    final ZtCourse sansHeure = _course(
      dateStr: _kJourProgramme,
      heure: '',
      departEpochMs: _kDepartEpochMs,
    );
    expect(sansHeure.instantDepartEtabli, _kDepartOfficiel);

    // Heure illisible
    final ZtCourse illisible = _course(
      dateStr: _kJourProgramme,
      heure: '?',
      departEpochMs: _kDepartEpochMs,
    );
    expect(illisible.instantDepartEtabli, _kDepartOfficiel);

    // Heure CONTRADICTOIRE : le texte dit 14:30, l'horodatage dit 28/12 00h15.
    // La contradiction n'est JAMAIS résolue en faveur d'une reconstruction :
    // l'instant publié par la source fait foi.
    final ZtCourse contradictoire = _course(
      dateStr: _kJourProgramme,
      heure: '14:30',
      departEpochMs: _kDepartEpochMs,
    );
    // ignore: avoid_print
    print('[MESURE T5] contradictoire=${contradictoire.instantDepartEtabli}');
    expect(contradictoire.instantDepartEtabli, _kDepartOfficiel,
        reason: '★ l\'instant OFFICIEL prime sur le texte');
    expect(contradictoire.jourProgrammeJjmmaaaa, _kJourProgramme,
        reason: '★ l\'identité reste le jour du programme');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T6 — HEURE ABSENTE / INVALIDE SANS HORODATAGE OFFICIEL
  // ══════════════════════════════════════════════════════════════════════
  test('T6 — sans horodatage officiel, une heure absente ou invalide ⇒ '
      'aucun instant établi (aucune invention)', () {
    for (final String h in <String>['', '?', '24:00', '99:99', 'xx']) {
      final ZtCourse c = _course(dateStr: _kJourProgramme, heure: h);
      // ignore: avoid_print
      print('[MESURE T6] heure="$h" instant=${c.instantDepartEtabli}');
      expect(c.instantDepartEtabli, isNull,
          reason: '★ heure "$h" : aucun instant n\'est établi');
      // Le JOUR reste connu : la distinction jour/instant est préservée.
      expect(c.jourDuProgramme, DateTime(2026, 12, 27));
      expect(c.dateDuProgrammeConnue, isTrue);
    }

    // Repli légitime : heure lisible, aucune horodatage → jour du programme.
    final ZtCourse repli = _course(dateStr: _kJourProgramme, heure: '16:05');
    expect(repli.instantDepartEtabli, DateTime(2026, 12, 27, 16, 5),
        reason: 'seul repli admis : jour du programme + heure LISIBLE');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T7 — JOUR DU PROGRAMME INCONNU OU INVALIDE
  // ══════════════════════════════════════════════════════════════════════
  test('T7 — jour du programme inconnu/invalide ⇒ aucune identité, '
      'aucune clé forgée', () {
    for (final String ds in <String>['', '31022026', '29022025', 'abcdefgh']) {
      final ZtCourse c =
          _course(dateStr: ds, heure: '14:30', departEpochMs: _kDepartEpochMs);
      // ignore: avoid_print
      print('[MESURE T7] dateStr="$ds" jourDuProgramme=${c.jourDuProgramme} '
          'jourProgrammeJjmmaaaa=${c.jourProgrammeJjmmaaaa}');
      expect(c.dateDuProgrammeConnue, isFalse);
      expect(c.jourDuProgramme, isNull, reason: '★ jamais la sentinelle 2000');
      expect(c.jourProgrammeJjmmaaaa, isNull,
          reason: '★ aucune clé d\'identité ne peut être forgée');
      // L'instant officiel reste, lui, parfaitement établi : la distinction
      // « identité inconnue / instant connu » est préservée.
      expect(c.instantDepartEtabli, _kDepartOfficiel);
    }
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T8 — DEUX COURSES MÊMES NUMÉROS, DEUX JOURS DIFFÉRENTS
  // ══════════════════════════════════════════════════════════════════════
  test('T8 — R1C3 du 27/12 et R1C3 du 28/12 : les identités ne se '
      'confondent jamais', () {
    final IdentiteCourse a = identiteDepuisDateStr(_kR, _kC, _kJourProgramme);
    final IdentiteCourse b =
        identiteDepuisDateStr(_kR, _kC, _dmy(DateTime(2026, 12, 28)));
    final IdentiteCourse inconnue = identiteDepuisDateStr(_kR, _kC, '');

    // ignore: avoid_print
    print('[MESURE T8] a=$a b=$b inconnue=$inconnue');
    expect(a.memeQue(b), isFalse, reason: '★ deux jours ⇒ deux courses');
    expect(a.memeQue(a), isTrue);
    // Un jour inconnu ne démontre RIEN.
    expect(a.memeQue(inconnue), isFalse);
    expect(inconnue.memeQue(inconnue), isFalse);
    // Le défaut PC-02 : la clé du départ (28122026) n'est pas celle du
    // programme (27122026).
    expect(a.memeQue(identiteDepuisDateStr(_kR, _kC, '28122026')), isFalse);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T9 — LA CLÉ HISTORIQUE N'EST PAS UNE PREUVE D'IDENTITÉ
  // ══════════════════════════════════════════════════════════════════════
  test('T9 — la clé bâtie sur l\'instant de départ (28122026) ne démontre '
      'pas le jour du programme', () {
    // Clé HISTORIQUE telle que `TrackedCourse.key` la produisait avant le
    // mandat : construite sur `heureDepart`.
    final String cleHistorique =
        'R${_kR}C${_kC}_${_dmy(_kDepartOfficiel)}'; // R1C3_28122026
    final IdentiteCourse depuisCle = identiteDepuisCourseKey(cleHistorique)!;
    final IdentiteCourse programme =
        identiteDepuisDateStr(_kR, _kC, _kJourProgramme);

    // ignore: avoid_print
    print('[MESURE T9] cle=$cleHistorique depuisCle=$depuisCle '
        'programme=$programme');
    expect(depuisCle.jour, '28122026');
    expect(dateDepuisCourseKey(cleHistorique), '2026-12-28');
    expect(programme.jour, _kJourProgramme);
    expect(depuisCle.memeQue(programme), isFalse,
        reason: '★ la clé porte le jour CIVIL DU DÉPART : elle ne peut pas '
            'servir de preuve du jour du programme');
    // Et une clé sans date ne prouve rien non plus.
    final IdentiteCourse sansDate = identiteDepuisCourseKey('R${_kR}C$_kC')!;
    expect(sansDate.jour, isNull);
    expect(sansDate.memeQue(programme), isFalse);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T10 — FRANCHISSEMENTS DE FRONTIÈRES (jour, mois, année, fuseau)
  // ══════════════════════════════════════════════════════════════════════
  test('T10 — franchissements jour / mois / année : l\'instant officiel '
      'traverse, l\'identité reste au jour du programme', () {
    final List<List<Object>> cas = <List<Object>>[
      // [dateStr programme, heure texte, année, mois, jour, h, m]
      <Object>['31122026', '00:10', 2027, 1, 1, 0, 10], // année
      <Object>['31012026', '00:05', 2026, 2, 1, 0, 5], // mois
      <Object>['28022026', '23:55', 2026, 3, 1, 23, 55], // mois + jour
      <Object>['29122026', '00:05', 2026, 12, 30, 0, 5], // lentille
    ];
    for (final List<Object> k in cas) {
      final String ds = k[0] as String;
      final String? dsValide = jjmmaaaaDepuisDateStr(ds);
      expect(dsValide, isNotNull, reason: 'fixture $ds doit être valide');
      final DateTime attendu =
          DateTime(k[2] as int, k[3] as int, k[4] as int, k[5] as int, k[6] as int);
      final ZtCourse c = _course(
        dateStr: ds,
        heure: k[1] as String,
        departEpochMs: attendu.millisecondsSinceEpoch,
      );
      // ignore: avoid_print
      print('[MESURE T10] ds=$ds depart=${c.instantDepartEtabli} '
          'identite=${c.jourProgrammeJjmmaaaa}');
      expect(c.instantDepartEtabli, attendu,
          reason: '★ l\'instant officiel traverse la frontière sans dérive');
      expect(c.jourProgrammeJjmmaaaa, ds,
          reason: '★ l\'identité reste le jour du PROGRAMME');
      expect(c.jourProgrammeJjmmaaaa, isNot(_dmy(attendu)),
          reason: '★ le jour du programme n\'est jamais celui du départ');
    }
    // Le fuseau n'est pas une reconstruction locale : l'epoch est absolu.
    expect(DateTime.fromMillisecondsSinceEpoch(_kDepartEpochMs),
        _kDepartOfficiel);
    expect(_kDepartOfficiel.millisecondsSinceEpoch, _kDepartEpochMs,
        reason: '★ aller-retour sans perte sur l\'epoch officiel');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T11 — ACQUISITION DES RAPPORTS OFFICIELS SUR LE JOUR DU PROGRAMME
  //        (réponse HTTP DISCRIMINANTE par date)
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T11 — les rapports officiels sont demandés sur le JOUR DU '
      'PROGRAMME (27122026), pas sur le jour civil du départ (28122026)',
      (tester) async {
    _viderJournal();
    expect(_premierRapport(), isNotNull,
        reason: 'TÉMOIN : la capture réelle est décodable par PmuApiService');

    // Course du programme du 27/12, départ officiel le 28/12 à 00h15.
    // `heureDepart` est dans le PASSÉ pour déclencher l'acquisition réelle.
    //
    // ★ MANDAT CORRECTIF (fixture cohérente, tests uniquement) — PC-02 :
    //   J (jour du PROGRAMME) et J+1 (jour CIVIL de l'instant de départ) sont
    //   DÉCLARÉS SÉPARÉMENT, jamais confondus. Le fixture déduisait
    //   `jourProg = _dmy(depart)` : le jour du programme devenait le jour civil
    //   de l'instant de départ, c'est-à-dire exactement ce que le mandat
    //   interdit de faire. Ici : départ = maintenant − 40 min ; J = la VEILLE ;
    //   J+1 = le jour civil du départ, qui est celui que la production ne doit
    //   JAMAIS demander.
    final DateTime depart = DateTime.now().subtract(const Duration(minutes: 40));
    final String jourDepart = _dmy(depart);
    final String jourProg =
        _dmy(depart.subtract(const Duration(days: 1)));
    expect(jourProg, isNot(jourDepart),
        reason: '★ PC-02 : le jour du PROGRAMME (J) et le jour CIVIL du départ '
            '(J+1) sont deux notions DISTINCTES');

    await _preparer(
      <TrackedCourse>[
        _suivi(
          jourProgramme: jourProg,
          heureDepart: depart,
          storageKey: 'R${_kR}C${_kC}_$jourProg',
        ),
      ],
      <UserPrediction>[
        _pred(id: 'bon', dateStr: jourProg, numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(jourAutorise: jourProg, () async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final demandees = _datesRapportsDemandees();
    // ignore: avoid_print
    print('[MESURE T11] dates demandées=$demandees');

    expect(demandees, isNotEmpty,
        reason: 'TÉMOIN : une requête de rapports a bien eu lieu');
    expect(demandees.every((d) => d == jourProg), isTrue,
        reason: '★ DISCRIMINATION : toute requête doit viser la journée du '
            'PROGRAMME — une requête vers le jour civil du départ '
            '($jourDepart) aurait reçu 404 et fait échouer ce témoin');
    expect(demandees.any((d) => d == jourDepart), isFalse,
        reason: '★ jamais le jour civil de l\'instant de départ');

    // La réponse discriminante a produit une écriture sur le BON ticket.
    final etat = _etat(pmu, 'bon');
    // ignore: avoid_print
    print('[MESURE T11] etatGain=${etat['etatGain']}');
    expect(etat['etatGain'], isNotNull,
        reason: '★ les rapports de la bonne journée produisent le verdict');

    await _demonter(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T12 — TICKET CRÉÉ POUR UNE COURSE PARTANT APRÈS MINUIT :
  //        identité au jour du programme, verdict sur le seul ticket légitime
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T12 — départ après minuit : le verdict va au ticket du JOUR '
      'DU PROGRAMME, jamais à celui du jour civil du départ', (tester) async {
    _viderJournal();
    final DateTime depart = DateTime.now().subtract(const Duration(minutes: 40));
    // ★ PC-02 : J (programme) et J+1 (jour civil du départ) déclarés séparément.
    final String jourDepart = _dmy(depart);
    final String jourProg =
        _dmy(depart.subtract(const Duration(days: 1)));
    expect(jourProg, isNot(jourDepart),
        reason: '★ PC-02 : J et J+1 sont DISTINCTS');

    await _preparer(
      <TrackedCourse>[
        _suivi(
          jourProgramme: jourProg,
          heureDepart: depart,
          storageKey: 'R${_kR}C${_kC}_$jourProg',
        ),
      ],
      <UserPrediction>[
        // Le pronostic est enregistré sur le JOUR DU PROGRAMME (producteur).
        _pred(id: 'bon', dateStr: jourProg, numero: 9),
        // Un pronostic du jour CIVIL du départ (J+1) ne doit RIEN recevoir.
        _pred(id: 'lendemain', dateStr: jourDepart, numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(jourAutorise: jourProg, () async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });
    await pmu.sauvegardeTerminee();

    final disque = await _lireDisque();
    Map<String, dynamic>? parId(String id) {
      for (final m in disque) {
        if (m['id'] == id) return m;
      }
      return null;
    }

    final dBon = parId('bon');
    final dLendemain = parId('lendemain');
    // ignore: avoid_print
    print('[MESURE T12] bon=${dBon?['etatGain']} '
        'lendemain=${dLendemain?['etatGain']}');
    expect(dBon, isNotNull);
    expect(dBon!['etatGain'], isNotNull,
        reason: '★ le ticket du JOUR DU PROGRAMME reçoit le verdict');
    expect(dLendemain, isNotNull);
    expect(dLendemain!['etatGain'], isNull,
        reason: '★ le ticket du jour civil du départ ne reçoit RIEN');

    await _demonter(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T13 — PRÉSERVATION DE LA DONNÉE HISTORIQUE ET RELECTURE
  // ══════════════════════════════════════════════════════════════════════
  test('T13 — donnée historique sans jourProgramme : forme conservée, '
      'relecture stable, aucune écriture nouvelle', () async {
    // Ticket HISTORIQUE : `jourProgramme` absent (forme d'avant le mandat).
    final TrackedCourse historique = TrackedCourse(
      numReunion: _kR,
      numCourse: _kC,
      nomCourse: 'PRIX HISTORIQUE',
      hippodrome: 'TESTIPPODROME',
      heureDepart: DateTime(2026, 11, 15, 14, 30),
      numeroCheval: 6,
      nomCheval: 'CHEVAL_6',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[6],
      numerosDansOrdre: const <int>[6],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      scoreIA: 70.0,
      cote: 7.5,
      isGagne: false,
      storageKey: 'R${_kR}C${_kC}_15112026',
    );

    final Map<String, dynamic> json1 = historique.toJson();
    // ignore: avoid_print
    print('[MESURE T13] clés=${json1.length} '
        'jourProgramme=${json1['jourProgramme']} key=${historique.key}');

    // Verrou de forme : aucune clé ajoutée quand `jourProgramme` est absent.
    expect(json1.containsKey('jourProgramme'), isFalse,
        reason: '★ aucune clé ajoutée à une donnée historique');
    expect(json1.length, 28,
        reason: '★ verrou B1 : la forme historique reste à 28 clés');

    // Relecture : la donnée est conservée à l'identique, la clé inchangée.
    final TrackedCourse relu = TrackedCourse.fromJson(json1);
    expect(relu.jourProgramme, isNull);
    expect(relu.key, historique.key);
    expect(relu.key, 'R${_kR}C${_kC}_15112026');
    expect(relu.toJson().length, json1.length,
        reason: '★ la relecture n\'ajoute aucune clé');
    expect(relu.toJson().length, 28);

    // ★ Et sans jour de programme, l'identité est INDÉTERMINÉE : la clé
    //   (bâtie sur heureDepart) n'en tient pas lieu.
    final IdentiteCourse identite =
        identiteDepuisDateStr(relu.numReunion, relu.numCourse, relu.jourProgramme);
    expect(identite.jour, isNull,
        reason: '★ aucune identité démontrée ⇒ aucune écriture financière');
    expect(
      identite.memeQue(
          identiteDepuisDateStr(_kR, _kC, '15112026')),
      isFalse,
    );
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T14 — REJET AVANT / APRÈS : sans jour de programme, aucune écriture
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T14 — ticket SANS jourProgramme : les rapports sont bien '
      'servis pour le jour demandé, mais AUCUNE écriture n\'a lieu',
      (tester) async {
    _viderJournal();
    final DateTime depart = DateTime.now().subtract(const Duration(minutes: 40));
    final String jourCivil = _dmy(depart);

    await _preparer(
      // Ticket historique : `jourProgramme` NON fourni.
      <TrackedCourse>[
        TrackedCourse(
          numReunion: _kR,
          numCourse: _kC,
          nomCourse: 'PRIX SANS JOUR PROGRAMME',
          hippodrome: 'TESTIPPODROME',
          heureDepart: depart,
          numeroCheval: 9,
          nomCheval: 'CHEVAL_9',
          miseEngagee: 10.0,
          typePari: 'Simple Gagnant',
          numerosJoues: const <int>[9],
          numerosDansOrdre: const <int>[9],
          codePmuOfficiel: 'E_SIMPLE_GAGNANT',
          scoreIA: 70.0,
          cote: 7.5,
          isGagne: false,
          messageResultat: 'Résultat officiel enregistré',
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
          storageKey: 'R${_kR}C${_kC}_$jourCivil',
        ),
      ],
      <UserPrediction>[
        _pred(id: 'cible', dateStr: jourCivil, numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(jourAutorise: jourCivil, () async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final etat = _etat(pmu, 'cible');
    // ignore: avoid_print
    print('[MESURE T14] etatGain=${etat['etatGain']} '
        'isCorrect=${etat['isCorrect']}');
    expect(etat['etatGain'], isNull,
        reason: '★ SANS jour de programme démontré, aucune écriture : la clé '
            'bâtie sur heureDepart ne prouve pas l\'identité');
    expect(etat['isCorrect'], isNull);

    await _demonter(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T15 — CONTRE-ÉPREUVE AVANT/APRÈS : le mauvais jour HTTP échoue
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T15 — CONTRE-ÉPREUVE : servir les rapports sur la MAUVAISE '
      'journée ne produit aucune écriture', (tester) async {
    _viderJournal();
    final DateTime depart = DateTime.now().subtract(const Duration(minutes: 40));
    // ★ PC-02 : le jour du PROGRAMME (J) est déclaré ; la mauvaise journée
    //   servie par le serveur est le jour CIVIL du départ (J+1).
    final String jourDepart = _dmy(depart);
    final String jourProg =
        _dmy(depart.subtract(const Duration(days: 1)));
    final String jourFaux = jourDepart;
    expect(jourProg, isNot(jourFaux),
        reason: '★ PC-02 : les deux journées sont DISTINCTES');

    await _preparer(
      <TrackedCourse>[
        _suivi(
          jourProgramme: jourProg,
          heureDepart: depart,
          storageKey: 'R${_kR}C${_kC}_$jourProg',
        ),
      ],
      <UserPrediction>[
        _pred(id: 'bon', dateStr: jourProg, numero: 9),
      ],
    );

    late PmuProvider pmu;
    // ★ Le serveur simulé n'autorise QUE la mauvaise journée : la requête
    //   légitime (jourProg) reçoit donc 404. Si la production demandait malgré
    //   tout la bonne journée, elle obtiendrait une réponse vide → aucune
    //   écriture. Le témoin prouve que la discrimination est effective.
    await _avecPmu(jourAutorise: jourFaux, () async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final demandees = _datesRapportsDemandees();
    final etat = _etat(pmu, 'bon');
    // ignore: avoid_print
    print('[MESURE T15] demandées=$demandees etatGain=${etat['etatGain']}');

    expect(demandees.every((d) => d == jourProg), isTrue,
        reason: '★ la production demande TOUJOURS le jour du programme');
    expect(demandees.any((d) => d == jourFaux), isFalse,
        reason: '★ et jamais la journée que le serveur a servi ($jourFaux)');
    expect(etat['etatGain'], isNull,
        reason: '★ la mauvaise journée n\'a servi AUCUNE donnée : pas d\'écriture '
            '— preuve que la réponse est bien discriminante');

    await _demonter(tester);
  });
}
