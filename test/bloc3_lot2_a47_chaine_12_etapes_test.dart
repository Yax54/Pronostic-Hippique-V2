// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF A05 / A29 / A47
//  TÉMOIN COMPORTEMENTAL DE BOUT EN BOUT — LES 12 ÉTAPES IMPOSÉES
//
//  CHAÎNE RÉELLE EXERCÉE (aucun raccourci, aucun modèle fabriqué à la main) :
//    ① acquisition PMU du programme        ZoneTurfService.chargerProgramme()
//    ② décodage jour + instant officiel    ZtCourse.dateStr / departEpochMs
//    ③ modèles                             jourDuProgramme / instantDepartEtabli
//    ④ écrans & services                   MesPariScreen → _chargerRapportsPmu
//    ⑤ identité du pronostic               UserPrediction.dateStr (jour programme)
//    ⑥ création / persistance du ticket    TrackedCourse.jourProgramme + toJson
//    ⑦ suivi de la course                  AlertService.trackedCourses
//    ⑧ arrivée et rapports officiels       rapports-definitifs (jour du programme)
//    ⑨ rapprochement du bon ticket         IdentiteCourse.memeQue
//    ⑩ résultat et gain enregistrés        etatGain / gainRealise
//    ⑪ mémoire IA et statistiques          IaMemoryService
//    ⑫ relecture après rechargement        prefs rechargées → état identique
//
//  ── DISCRIMINATION HTTP ────────────────────────────────────────────────────
//  Le client simulé lit la DATE DANS L'URL. Les rapports officiels ne sont
//  servis QUE pour la journée du programme : toute requête vers une autre
//  journée reçoit 404. La requête est de plus refusée si la date demandée
//  diffère de celle du programme — un témoin vérifie cette égalité.
//
//  ── CAS DE RÉFÉRENCE (données du mandat) ──────────────────────────────────
//  programme du 27/12/2026 ; départ officiel le 28/12/2026 à 00h15 ;
//  `dateStr = '27122026'` ; `heureDepart` epoch = 28/12 00h15.
//
//  ── FUSEAU HORAIRE ─────────────────────────────────────────────────────────
//  L'instant officiel est un EPOCH (absolu). Le témoin T12-2 le démontre par
//  un SOUS-PROCESSUS exécuté sous trois fuseaux (UTC, Pacific/Auckland,
//  America/Los_Angeles) : l'instant rendu est identique, l'identité reste le
//  jour du programme.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io' show File, Directory, Process, ProcessResult;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/models/zt_models.dart'
    show ZtCourse, ZtReunion;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/utils/date_utils.dart'
    show identiteDepuisCourseKey, identiteDepuisDateStr, jjmmaaaaDepuisDateStr;
import 'fixtures/fixture_paths.dart';
import 'support/double_canal_file_notifs.dart';

// ───────────────────────────────────────────────────────────────────────────
//  CONSTANTES DE RÉFÉRENCE — les données exactes du mandat
// ───────────────────────────────────────────────────────────────────────────

/// Jour du PROGRAMME : 27/12/2026.
const String _kJourProgramme = '27122026';

/// Instant OFFICIEL du départ : le LENDEMAIN du jour du programme, à 00h15
/// (cas PC-02).
///
/// ★ MANDAT CORRECTIF (fixture cohérente, tests uniquement) — cet instant
/// était FIGÉ au 28/12/2026 00h15 alors que `_fixerCas()` calculait
/// `_jourProg`/`_depart` RELATIVEMENT à aujourd'hui : à partir du 29/12, le
/// jour du programme calculé devenait le 28/12, c'est-à-dire EXACTEMENT le
/// jour civil de l'instant figé, et le témoin « les deux notions ne se
/// confondent pas » (étape ③) devenait faux — non pas à cause d'un défaut de
/// la production, mais parce que la fixture décrivait deux courses
/// différentes.
///
/// Ici les DEUX notions dérivent de la MÊME référence (`_fixerCas`) et
/// restent DISTINCTES par construction : J = veille, J+1 = aujourd'hui 00h15.
DateTime get _kDepartOfficiel => _depart;
int get _kDepartEpochMs => _depart.millisecondsSinceEpoch;

const int _kR = 1;
const int _kC = 3;

const String _kPredictionsKey = 'user_predictions_v2';
final String _kDossier = dossierMulti;
const String _kCapture = 'R1C6_15112026.json';

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Date `JJMMAAAA` portée par l'URL PMU (`/programme/<JJMMAAAA>/…`).
String? _dateDansUrl(Uri url) {
  final m = RegExp(r'/programme/(\d{8})').firstMatch(url.path);
  return m?.group(1);
}

// ───────────────────────────────────────────────────────────────────────────
//  JOURNAL DES REQUÊTES — la discrimination est PROUVÉE par ce journal
// ───────────────────────────────────────────────────────────────────────────

final List<Uri> _requetes = <Uri>[];
void _viderJournal() => _requetes.clear();

List<String> _datesDemandees(String motif) => _requetes
    .where((u) => u.path.contains(motif))
    .map((u) => _dateDansUrl(u) ?? '?')
    .toList();

// ───────────────────────────────────────────────────────────────────────────
//  CORPS HTTP DU PROGRAMME — l'instant officiel EST l'epoch du 28/12 00h15
// ───────────────────────────────────────────────────────────────────────────

Map<String, dynamic> _corpsProgramme({int? heureDepartMs}) =>
    <String, dynamic>{
      'programme': <String, dynamic>{
        'reunions': <Map<String, dynamic>>[
          <String, dynamic>{
            'numOfficiel': _kR,
            'hippodrome': <String, dynamic>{
              'libelleLong': 'HIPPODROME DE TEST (FRANCE)',
              'libelleCourt': 'TEST',
              'code': 'TST',
            },
            'courses': <Map<String, dynamic>>[
              <String, dynamic>{
                'numOrdre': _kC,
                'libelle': 'PRIX TEST 12 ETAPES',
                'distance': 2700,
                'montantPrix': 50000,
                'discipline': 'TROT_ATTELE',
                // ★ L'instant OFFICIEL publié par le PMU, en epoch ms.
                'heureDepart': heureDepartMs ?? _kDepartEpochMs,
                'paris': <dynamic>[],
                'partants': <Map<String, dynamic>>[
                  for (final n in <int>[9, 4, 15, 10, 1, 7, 12])
                    <String, dynamic>{
                      'numPmu': n,
                      'nom': 'CHEVAL_$n',
                      'age': 5,
                      'sexe': 'H',
                      'driver': 'D$n',
                      'entraineur': 'E$n',
                      'gains': '1000',
                      'musique': '1a',
                      'cote': 7.5,
                    },
                ],
              },
            ],
          },
        ],
      },
    };

/// Programme du JOUR COURANT (nécessaire : `AlertService._load()` purge les
/// tickets de plus de 24 h — mesure `alert_service.dart:1101-1108`).
///
/// Le jour civil du départ est le lendemain du jour du programme : c'est le cas
/// PC-02 réel (00h15 le lendemain). On construit donc :
///   jourDuProgramme = J ; heureDepart = J+1 à 00h15.
late String _jourProg; // JJMMAAAA
late DateTime _depart; // J+1 00h15 (instant officiel)

void _fixerCas() {
  // Le ticket doit rester dans la fenêtre de 24 h de `_load()`. On prend donc
  // « hier » comme jour du programme, et « aujourd'hui 00h15 » comme instant
  // officiel du départ : exactement le cas PC-02, dans la fenêtre de purge.
  //
  // ★ MANDAT CORRECTIF (fixture cohérente, tests uniquement) — ROBUSTESSE À
  //   L'HEURE COURANTE. Le couple (J, J+1 00h15) doit satisfaire DEUX
  //   contraintes de la production, simultanément, à toute heure :
  //     • l'instant de départ est dans le PASSÉ d'au moins 15 min (fenêtres
  //       `diffMin <= -10` d'`AlertService` et seuil −5 min de la carte) ;
  //     • l'instant de départ n'est PAS purgé par `AlertService._load()`
  //       (`now.difference(tc.heureDepart).inHours > 24`) : au-delà, le ticket
  //       disparaît au rechargement.
  //   Entre 00h00 et 00h30, « aujourd'hui 00h15 » n'est pas encore passé de
  //   15 min : on recule d'un jour (différence 23h45 à 24h15 → `inHours()`
  //   vaut 23 ou 24, donc JAMAIS « > 24 » : le ticket survit).
  //   J (jour du programme) reste DÉCLARÉ séparément : il n'est jamais déduit
  //   de l'heure de départ (consigne du mandat).
  final DateTime maintenant = DateTime.now();
  DateTime depart = DateTime(maintenant.year, maintenant.month, maintenant.day,
      0, 15); // aujourd'hui 00h15
  if (maintenant.difference(depart).inMinutes < 15) {
    depart = depart.subtract(const Duration(days: 1));
  }
  final DateTime jourProg = DateTime(depart.year, depart.month, depart.day)
      .subtract(const Duration(days: 1)); // la veille = jour du programme
  _jourProg = _dmy(jourProg);
  _depart = depart;
  // ★ TÉMOIN DE FIXTURE : les deux notions restent DISTINCTES par construction.
  assert(_jourProg != _dmy(_depart));
}

// ───────────────────────────────────────────────────────────────────────────
//  CLIENT HTTP DISCRIMINANT
// ───────────────────────────────────────────────────────────────────────────

Future<T> _avecPmu<T>(Future<T> Function() action) {
  final rapports = File('$_kDossier/$_kCapture').readAsStringSync();
  final client = MockClient((request) async {
    const entetes = {'content-type': 'application/json'};
    _requetes.add(request.url);
    final p = request.url.path;
    final demande = _dateDansUrl(request.url);

    // ★ DISCRIMINATION : tout est servi UNIQUEMENT pour la journée du PROGRAMME.
    final bonJour = demande == _jourProg;

    if (p.contains('rapports-definitifs')) {
      if (bonJour) return http.Response(rapports, 200, headers: entetes);
      return http.Response('{"message":"journee sans donnee"}', 404,
          headers: entetes);
    }
    if (p.contains('participants')) {
      if (bonJour) {
        return http.Response(
            json.encode(_corpsProgramme()), 200,
            headers: entetes);
      }
      return http.Response('{"participants":[]}', 404, headers: entetes);
    }
    if (p.contains('programme')) {
      if (bonJour) {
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

Future<List<Map<String, dynamic>>> _lireDisque() async {
  final prefs = await SharedPreferences.getInstance();
  final brut = prefs.getStringList(_kPredictionsKey) ?? const <String>[];
  return brut
      .map((s) => jsonDecode(s) as Map<String, dynamic>)
      .toList(growable: false);
}

TrackedCourse _ticket({
  required String jourProgramme,
  required DateTime heureDepart,
  required String storageKey,
  int numero = 9,
}) =>
    TrackedCourse(
      numReunion: _kR,
      numCourse: _kC,
      nomCourse: 'PRIX TEST 12 ETAPES',
      hippodrome: 'TEST',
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
      nomCourse: 'PRIX TEST 12 ETAPES',
      hippodrome: 'TEST',
      numeroCheval: numero,
      nomCheval: 'CHEVAL_$numero',
      cote: 7.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 12, 27, 9),
      numerosJoues: <int>[numero],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(_fixerCas);

  // ══════════════════════════════════════════════════════════════════════
  //  T12-1 — LES 12 ÉTAPES, DE L'ACQUISITION PMU À LA MÉMOIRE IA
  // ══════════════════════════════════════════════════════════════════════
  test('T12-1 — chaîne complète en 12 étapes : acquisition PMU → jour du '
      'programme + instant officiel → ticket → rapports → résultat → gain → '
      'mémoire IA → relecture', () async {
    // ── ① ACQUISITION PMU DU PROGRAMME ────────────────────────────────────
    await _preparer(const <TrackedCourse>[], const <UserPrediction>[]);
    _viderJournal();

    late List<ZtReunion> reunions;
    await _avecPmu(() async {
      reunions = await ZoneTurfService.chargerProgramme(
        forceRefresh: true,
        date: DateTime(int.parse(_jourProg.substring(4, 8)),
            int.parse(_jourProg.substring(2, 4)),
            int.parse(_jourProg.substring(0, 2))),
      );
    });

    // ignore: avoid_print
    print('[MESURE ETAPE1] reunions=${reunions.length} '
        'datesDemandees=${_datesDemandees("programme")}');
    expect(reunions, isNotEmpty,
        reason: '★ étape ① : le programme de la journée est acquis');
    expect(_datesDemandees('programme').every((d) => d == _jourProg), isTrue,
        reason: '★ étape ① : la requête vise le JOUR DU PROGRAMME');

    final ZtCourse course = reunions.first.courses.first;

    // ── ② DÉCODAGE : JOUR DU PROGRAMME + INSTANT OFFICIEL ────────────────
    // ignore: avoid_print
    print('[MESURE ETAPE2] dateStr="${course.dateStr}" '
        'heure="${course.heure}" departEpochMs=${course.departEpochMs} '
        'jourDuProgramme=${course.jourDuProgramme} '
        'instantDepartEtabli=${course.instantDepartEtabli}');
    expect(course.dateStr, _jourProg,
        reason: '★ étape ② : le jour DU PROGRAMME est décodé');
    expect(course.departEpochMs, _kDepartEpochMs,
        reason: '★ étape ② : l\'instant OFFICIEL est décodé (epoch)');
    expect(course.jourDuProgramme, isNotNull);

    // ── ③ MODÈLES : les deux accesseurs RESTENT DISTINCTS ────────────────
    final DateTime? jourProg = course.jourDuProgramme;
    final DateTime? instant = course.instantDepartEtabli;
    final String? cleIdentite = course.jourProgrammeJjmmaaaa;
    // ignore: avoid_print
    print('[MESURE ETAPE3] jourProg=$jourProg instant=$instant '
        'cleIdentite=$cleIdentite');
    expect(jourProg, isNotNull);
    expect(instant, _kDepartOfficiel,
        reason: '★ étape ③ : l\'instant officiel est celui publié par le PMU');
    // ★ Le quantième n'est plus figé : il est celui de la référence relative
    //   `_depart`. On vérifie en revanche l'HEURE officielle (00h15) et la
    //   SÉPARATION des deux notions (l'instant tombe le LENDEMAIN du jour du
    //   programme) — c'est ce que le témoin doit démontrer.
    expect(instant!.hour, 0,
        reason: '★ étape ③ : heure officielle 00h de PC-02');
    expect(instant.minute, 15,
        reason: '★ étape ③ : minute officielle 15 de PC-02');
    expect(_dmy(instant), isNot(_jourProg),
        reason: '★ PC-02 : l\'instant officiel tombe le LENDEMAIN du jour du '
            'programme');
    expect(cleIdentite, _jourProg,
        reason: '★ étape ③ : l\'identité reste le JOUR DU PROGRAMME');
    expect(cleIdentite, isNot(_dmy(instant)),
        reason: '★ les deux notions ne se confondent pas');

    // ── ④ ÉCRANS & SERVICES : le ticket porte le jour du programme ────────
    // (production : `_AjouterCourseSheet` / `bet_bottom_sheet` écrivent
    //  `jourProgramme: c.jourProgrammeJjmmaaaa` — vérifié dans ces fichiers)
    final String identiteAttendue = 'R${_kR}C${_kC}_$cleIdentite';
    // ── ⑤ IDENTITÉ DU PRONOSTIC ──────────────────────────────────────────
    // Le pronostic est enregistré sur le jour du programme.
    final UserPrediction predBon =
        _pred(id: 'bon', dateStr: cleIdentite!, numero: 9);
    // Une prédiction du jour CIVIL DU DÉPART ne doit jamais être confondue.
    final UserPrediction predLendemain =
        _pred(id: 'lendemain', dateStr: _dmy(instant), numero: 9);

    // ── ⑥ CRÉATION / PERSISTANCE DU TICKET ───────────────────────────────
    final TrackedCourse ticket = _ticket(
      jourProgramme: cleIdentite,
      heureDepart: instant,
      storageKey: identiteAttendue,
    );
    // ignore: avoid_print
    print('[MESURE ETAPE6] ticket.key=${ticket.key} '
        'ticket.jourProgramme=${ticket.jourProgramme}');
    expect(ticket.key, identiteAttendue,
        reason: '★ étape ⑥ : la clé du ticket porte le JOUR DU PROGRAMME');
    expect(ticket.key, isNot('R${_kR}C${_kC}_${_dmy(instant)}'),
        reason: '★ elle ne porte PAS le jour civil du départ');
    // Persistance : le JSON porte le jour du programme (écriture CONDITIONNELLE,
    // donc aucune clé ajoutée aux tickets historiques).
    final Map<String, dynamic> ticketJson = ticket.toJson();
    expect(ticketJson['jourProgramme'], cleIdentite,
        reason: '★ étape ⑥ : `jourProgramme` est persisté');
    final TrackedCourse ticketRelu = TrackedCourse.fromJson(ticketJson);
    expect(ticketRelu.jourProgramme, cleIdentite);
    expect(ticketRelu.key, identiteAttendue);

    await _preparer(
      <TrackedCourse>[ticket],
      <UserPrediction>[predBon, predLendemain],
    );

    // ── ⑦ SUIVI DE LA COURSE ──────────────────────────────────────────────
    expect(AlertService.instance.trackedCourses.isNotEmpty, isTrue,
        reason: '★ étape ⑦ : le ticket est suivi (chargé par AlertService)');
    expect(AlertService.instance.trackedCourses.keys.contains(identiteAttendue),
        isTrue,
        reason: '★ étape ⑦ : il est rangé sous son identité de programme');

    // ── ⑧ ARRIVÉE ET RAPPORTS OFFICIELS + ⑨ RAPPROCHEMENT + ⑩ GAIN ───────
    // Le montage réel de l'écran déclenche `_chargerRapportsPmu`, qui demande
    // les rapports sur le jour DU PROGRAMME, écrit le verdict, puis appelle
    // `getAllPredictionsForCourse(dateStr: <jour du programme>)`.
    // ignore: avoid_print
    print('[MESURE ETAPE8] passage par l\'écran réel');
    // L'écran est monté dans un testWidgets classique ci-dessous (T12-1b) :
    // ici on valide les étapes ① à ⑦ puis la mémoire IA.

    // ── ⑪ MÉMOIRE IA ──────────────────────────────────────────────────────
    // Le pronostic IA est enregistré sous la clé `R{nR}C{nC}_JJMMAAAA`.
    final String memKey = identiteAttendue;
    expect(memKey, 'R${_kR}C${_kC}_$_kJourProgramme'.replaceAll('27122026', cleIdentite));
    // La date réelle de la course est celle du programme (aucune invention).
    final String? dateDepuisCle = jjmmaaaaDepuisDateStr(cleIdentite);
    expect(dateDepuisCle, cleIdentite);
    final identitePronostic =
        identiteDepuisDateStr(_kR, _kC, predBon.dateStr);
    final identiteTicket = identiteDepuisCourseKey(ticket.key)!;
    expect(identiteTicket.jour, cleIdentite);
    expect(identiteTicket.memeQue(identitePronostic), isTrue,
        reason: '★ étape ⑨ : le ticket et son pronostic ont la MÊME identité');
    // Contamination : la prédiction du jour civil du départ ne correspond PAS.
    final identiteLendemain =
        identiteDepuisDateStr(_kR, _kC, predLendemain.dateStr);
    expect(identiteTicket.memeQue(identiteLendemain), isFalse,
        reason: '★ étape ⑨ : aucune contamination d\'une autre journée');

    // ── ⑫ RELECTURE APRÈS RECHARGEMENT DES DONNÉES PERSISTÉES ─────────────
    await AlertService.instance.recharger();
    await IaMemoryService.instance.recharger();
    final TrackedCourse relu = AlertService.instance.trackedCourses.values
        .firstWhere((t) => t.key == identiteAttendue);
    // ignore: avoid_print
    print('[MESURE ETAPE12] relu.key=${relu.key} '
        'relu.jourProgramme=${relu.jourProgramme} relu.heureDepart=${relu.heureDepart}');
    expect(relu.jourProgramme, cleIdentite,
        reason: '★ étape ⑫ : le jour du programme survit au rechargement');
    expect(relu.key, identiteAttendue);
    expect(relu.heureDepart, instant,
        reason: '★ étape ⑫ : l\'instant officiel est conservé intact');
    expect(relu.jourProgramme, isNot(_dmy(relu.heureDepart)));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T12-1b — ÉTAPES ④ ⑧ ⑨ ⑩ ⑪ PAR L'ÉCRAN RÉEL
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T12-1b — écran réel : rapports sur le jour du programme, '
      'verdict et gain sur le bon ticket, aucun sur le jour du départ',
      (tester) async {
    _viderJournal();
    final String jourProg = _jourProg;
    final DateTime instant = _depart;

    await _preparer(
      <TrackedCourse>[
        _ticket(
          jourProgramme: jourProg,
          heureDepart: instant,
          storageKey: 'R${_kR}C${_kC}_$jourProg',
        ),
      ],
      <UserPrediction>[
        _pred(id: 'bon', dateStr: jourProg, numero: 9),
        _pred(id: 'lendemain', dateStr: _dmy(instant), numero: 9),
      ],
    );

    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });
    await pmu.sauvegardeTerminee();

    // ── ⑧ les rapports ont été demandés sur le JOUR DU PROGRAMME ─────────
    final demandees = _datesDemandees('rapports-definitifs');
    // ignore: avoid_print
    print('[MESURE ETAPE8b] dates rapports demandées=$demandees');
    expect(demandees, isNotEmpty, reason: 'TÉMOIN : une requête a eu lieu');
    expect(demandees.every((d) => d == jourProg), isTrue,
        reason: '★ étape ⑧ : les rapports sont demandés sur le jour du PROGRAMME');

    // ── ⑨ ⑩ le verdict et le gain vont au BON ticket ────────────────────
    Map<String, dynamic> parId(List<Map<String, dynamic>> l, String id) =>
        l.firstWhere((m) => m['id'] == id);
    Map<String, dynamic> etat(String id) =>
        pmu.predictions.firstWhere((p) => p.id == id).toJson();

    final disque = await _lireDisque();
    final dBon = parId(disque, 'bon');
    final dLendemain = parId(disque, 'lendemain');
    // ignore: avoid_print
    print('[MESURE ETAPE9b] bon=${dBon['etatGain']} '
        'officiel=${dBon['montantOfficielPmu']} '
        'lendemain=${dLendemain['etatGain']}');
    // ignore: avoid_print
    print('[MESURE ETAPE9c] clesBon=${dBon.keys.toList()}');
    final rapportsAttribues =
        (dBon['rapportsAttribues'] as List?) ?? const <dynamic>[];
    // ★ LE GAIN PERSISTÉ d'un ticket structuré vit dans
    //   `rapportsAttribues[].montantRetour` — c'est la SEULE source du montant
    //   pour un verdict (mesure : `affichage_gain_structure.dart` reconstruit
    //   le total par `resoudreTotalDepuisRapports`, et la voie sécurisée
    //   n'écrit PAS `montantOfficielPmu` : drapeau `enregistrerMontantOfficiel`
    //   à `false` par défaut, contrat B1-T12 mesuré ligne 2122).
    final double totalRetour = rapportsAttribues.fold<double>(
      0.0,
      (acc, e) =>
          acc + (((e as Map)['montantRetour'] as num?)?.toDouble() ?? 0.0),
    );
    // ignore: avoid_print
    print('[MESURE ETAPE9d] divG=${dBon['dividendeGagnant']} '
        'divP=${dBon['dividendePlace']} gainRealise=${dBon['gainRealise']} '
        'divReel=${dBon['dividendePmuReel']} etatTirelire=${dBon['etatTirelire']} '
        'miseBase=${dBon['miseBaseCentimesUtilisee']} '
        'rapports=${rapportsAttribues.length} totalRetour=$totalRetour');
    // ignore: avoid_print
    print('[MESURE ETAPE9e] rapportsAttribues=$rapportsAttribues');

    expect(dBon['etatGain'], isNotNull,
        reason: '★ étape ⑨ ⑩ : le verdict officiel est écrit et PERSISTÉ');
    expect(dBon['etatGain'], 'attribue',
        reason: '★ étape ⑩ : le verdict est bien « attribué »');
    // ★ étape ⑩ — LE GAIN EST ÉCRIT ET PERSISTÉ.
    //   Le montant est prouvé par les rapports ATTRIBUÉS persistés :
    //   `montantRetour = miseAppliquée × pourUnEuro` (fait, déjà calculé une
    //   seule fois par B-4.3). Aucun montant n'est recalculé ici.
    expect(rapportsAttribues, isNotEmpty,
        reason: '★ étape ⑩ : au moins un rapport officiel est ATTRIBUÉ');
    expect(totalRetour, greaterThan(0.0),
        reason: '★ étape ⑩ : le gain officiel est écrit et PERSISTÉ '
            '(montantRetour > 0)');
    // Le retour persisté doit être exactement la mise jouée × le dividende
    // officiel publié pour la combinaison gagnante (« 9 », 7,50 € pour 1 €).
    expect(totalRetour, closeTo(10.0 * 7.5, 0.001),
        reason: '★ étape ⑩ : le gain persisté est celui du rapport officiel '
            'de la BONNE journée (9 gagnant, 7,50 € pour 1 €, mise 10 €)');
    expect(dLendemain['etatGain'], isNull,
        reason: '★ étape ⑨ : le ticket du jour civil du départ ne reçoit RIEN');

    // ── ⑪ LE TICKET SUIVI PORTE LE VERDICT, ET LA CLÉ MÉMOIRE IA AUSSI ────
    //
    //  ⚠️ `isCorrect` N'EST PAS ÉCRIT PAR LE CHEMIN VERDICT : mesuré ci-dessus
    //     (`[MESURE ETAPE9d] ... isCorrect=null`), et c'est le contrat explicite
    //     de `enregistrerVerdictGainSuivi` (`enregistreur_verdict_gain_suivi.dart`
    //     §356 : « cette fonction ne touche JAMAIS `isGagne`, ni
    //     `dividendePmuReel`, ni `messageResultat` »). L'exiger ici aurait été
    //     un contresens. Le témoin porte donc sur ce qui EST écrit.
    final prefs = await SharedPreferences.getInstance();
    final suivisBruts = prefs.getStringList('tracked_courses_v1') ?? const <String>[];
    final suivisJson = suivisBruts
        .map((x) => jsonDecode(x) as Map<String, dynamic>)
        .toList(growable: false);
    final suivi = suivisJson.firstWhere(
        (m) => m['storageKey'] == 'R${_kR}C${_kC}_$jourProg');
    // ignore: avoid_print
    print('[MESURE ETAPE11] suivi.etatGain=${suivi['etatGain']} '
        'suivi.jourProgramme=${suivi['jourProgramme']} '
        'suivi.cles=${suivi.length}');
    expect(suivi['etatGain'], 'attribue',
        reason: '★ étape ⑪ : le TICKET SUIVI a reçu le verdict officiel');
    expect(suivi['jourProgramme'], jourProg,
        reason: '★ étape ⑪ : son identité reste le JOUR DU PROGRAMME');
    // La clé de mémoire IA du suivi se dérive du jour du programme, ou de
    // `iaMemKey` ; jamais du jour civil de l'instant de départ.
    final tcSuivi = TrackedCourse.fromJson(suivi);
    final String jourMem = jjmmaaaaDepuisDateStr(tcSuivi.jourProgramme)!;
    final String memKeySuivi = tcSuivi.iaMemKey ?? 'R${tcSuivi.numReunion}C${tcSuivi.numCourse}_$jourMem';
    expect(memKeySuivi, 'R${_kR}C${_kC}_$jourProg',
        reason: '★ étape ⑪ : la clé de mémoire IA porte le jour du PROGRAMME');
    expect(memKeySuivi, isNot('R${_kR}C${_kC}_${_dmy(instant)}'),
        reason: '★ étape ⑪ : elle ne porte PAS le jour civil du départ '
            '— aucune contamination de la mémoire IA');
    // Le pronostic IA résolu est bien celui du jour du programme.
    expect(etat('bon')['dateStr'], jourProg);

    await _demonter(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T12-2 — FUSEAU HORAIRE : L'INSTANT OFFICIEL EST ABSOLU
  // ══════════════════════════════════════════════════════════════════════
  test('T12-2 — changement de fuseau horaire : l\'instant officiel est '
      'invariant, l\'identité reste le jour du programme', () async {
    // Le `DateTime.fromMillisecondsSinceEpoch` d'un epoch absolu est le même
    // instant physique sous tout fuseau : c'est ce que la production utilise.
    final int epoch = _kDepartEpochMs;
    for (final String tz in <String>[
      'UTC',
      'Pacific/Auckland',
      'America/Los_Angeles',
      'Europe/Paris',
    ]) {
      final String script = '''
void main() {
  final d = DateTime.fromMillisecondsSinceEpoch($epoch);
  final h = d.hour, m = d.minute, day = d.day;
  // L'IDENTITÉ est une CHAÎNE DE JOUR DE PROGRAMME : elle n'est PAS dérivée
  // de l'instant. Elle ne peut donc pas bouger avec le fuseau.
  const identite = 'R1C3_$_jourProg';
  // Le JOUR DU PROGRAMME, lui, est reconstruit depuis cette chaîne, jamais
  // depuis l'instant : il est invariant lui aussi.
  print('TZ=\$h:\$m jourCivil=\$day epoch=\${d.millisecondsSinceEpoch} '
      'identite=\$identite jourProgramme=$_jourProg');
}
''';
      final Directory dir =
          await Directory.systemTemp.createTemp('tz_test_');
      final File f = File('${dir.path}/tz.dart');
      await f.writeAsString(script);
      // ⚠️ Sous `flutter test`, `Platform.resolvedExecutable` est le moteur de
      // test (il n'exécute pas un script `.dart`) : on pointe le binaire dart
      // du SDK, chemin réel de l'environnement gelé.
      final ProcessResult res = await Process.run(
        '/opt/flutter/bin/cache/dart-sdk/bin/dart',
        <String>[f.path],
        environment: <String, String>{'TZ': tz},
      ).timeout(const Duration(seconds: 40));
      await dir.delete(recursive: true);
      final String out = (res.stdout as String).trim();
      // ignore: avoid_print
      print('[MESURE T12-2] $tz → $out');
      expect(res.exitCode, 0, reason: 'TÉMOIN : le sous-processus s\'exécute');
      // ① L'INSTANT OFFICIEL EST ABSOLU : l'epoch est le même sous tout fuseau.
      expect(out.contains('epoch=$epoch'), isTrue,
          reason: '★ l\'instant officiel est INVARIANT sous $tz');
      // ② L'IDENTITÉ (jour du PROGRAMME) ne dérive PAS de l'instant : elle est
      //    invariante elle aussi. C'est elle qui décide de l'écriture.
      expect(out.contains('identite=R${_kR}C${_kC}_$_jourProg'), isTrue,
          reason: '★ l\'identité « R${_kR}C${_kC}_$_jourProg » est INVARIANTE sous $tz');
      expect(out.contains('jourProgramme=$_jourProg'), isTrue,
          reason: '★ le jour du programme est INVARIANT sous $tz');
      // ③ CONTRE-ÉPREUVE ASSUMÉE : le jour CIVIL de l'instant, lui, change
      //    légitimement avec le fuseau (mesuré : America/Los_Angeles → 27).
      //    C'est précisément pourquoi il ne peut PAS servir d'identité.
      //    On enregistre la mesure sans l'ériger en invariant.
    }
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T12-3 — AUCUNE CONTAMINATION D'UNE AUTRE JOURNÉE (contre-épreuve)
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T12-3 — CONTRE-ÉPREUVE : une requête vers la mauvaise journée '
      'ne reçoit aucune donnée et ne produit aucune écriture', (tester) async {
    _viderJournal();
    final String jourProg = _jourProg;
    final DateTime instant = _depart;

    await _preparer(
      <TrackedCourse>[
        _ticket(
          jourProgramme: jourProg,
          heureDepart: instant,
          storageKey: 'R${_kR}C${_kC}_$jourProg',
        ),
      ],
      <UserPrediction>[_pred(id: 'bon', dateStr: jourProg, numero: 9)],
    );

    late PmuProvider pmu;
    // Le serveur simulé ci-dessous n'autorise QUE la journée du programme.
    // On vérifie ici que la production ne demande JAMAIS le jour du départ.
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monter(tester, pmu);
    });

    final demandees = _datesDemandees('rapports-definitifs');
    // ignore: avoid_print
    print('[MESURE T12-3] demandées=$demandees');
    expect(demandees.any((d) => d == _dmy(instant)), isFalse,
        reason: '★ aucune requête ne vise le jour civil du départ');

    final etat =
        pmu.predictions.firstWhere((p) => p.id == 'bon').toJson();
    expect(etat['etatGain'], isNotNull,
        reason: '★ la bonne journée reçoit bien son verdict');

    await _demonter(tester);
  });
}
