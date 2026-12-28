// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A48 : LE PRODUCTEUR `bet_bottom_sheet`
//
//  DÉFAUT MESURÉ AVANT CORRECTION (mandat A48 §2) : quand `overrideKey` était
//  fourni, la feuille de pari INVENTAIT une identité :
//      final (numR, numC) = overrideKey != null ? (99, numCourse + 1000)
//                                              : (_numReunion, c.numCourse);
//      iaMemKey = '${overrideKey}_ia'
//  ⇒ le pronostic IA était enregistré sous une réunion/course inexistantes, et
//    le ticket portait cette même identité forgée.
//
//  APRÈS CORRECTION :
//    • l'identité est TOUJOURS l'identité officielle (réunion réelle + numéro
//      de course réel) ;
//    • `iaMemKey` est décidée par l'autorité centralisée, depuis la seule
//      identité officielle — jamais depuis la clé de stockage ;
//    • `overrideKey` reste STRICTEMENT la clé de stockage unique du ticket.
//
//  Chemin exercé : le VRAI `showBetSheet` → bouton « Valider » réel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/bet_bottom_sheet.dart';
import 'support/double_canal_file_notifs.dart';

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const Map<String, double> _poidsDefaut = <String, double>{
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
  'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
  'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
  'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
  'placeDepart': 0.03,
};

ZtPartant _partant(String numero, String nom, String cote, double score) =>
    ZtPartant(
      numero: numero,
      nom: nom,
      driver: 'DRIVER $nom',
      entraineur: 'ENT $nom',
      proprietaire: 'PROP $nom',
      gains: '50000',
      record: '1\'12"0',
      musique: '1a2a3a4a5a',
      cote: cote,
      ageSexe: 'H5',
      statsJockeyCsv: 'J|10|20',
      statsHippodromeCsv: '5|2|3',
      statsEntraineurCsv: 'E|10|20|30|40|5',
      statsTerrainCsv: 'bon|5|2|3',
      joursRepos: 20,
      gainsDernierAn: 20000,
      placeDepartInt: 3,
      poids: 55.0,
      scoreIA: score,
    );

List<ZtPartant> _champ() => <ZtPartant>[
      _partant('7', 'ETOILE DU A48', '18.0', 82.0),
      _partant('1', 'ALPHA', '4.5', 61.0),
      _partant('2', 'BRAVO', '6.0', 55.0),
      _partant('3', 'CHARLIE', '8.0', 48.0),
      _partant('4', 'DELTA', '11.0', 42.0),
      _partant('5', 'ECHO', '15.0', 35.0),
      _partant('6', 'FOXTROT', '25.0', 30.0),
      _partant('8', 'GOLF', '32.0', 25.0),
      _partant('9', 'HOTEL', '40.0', 20.0),
    ];

/// Course du programme, à une date CONNUE (`dateStr` = jour du programme).
ZtCourse _course({required String dateStr, int numCourse = 3}) {
  final DateTime h = DateTime.now().add(const Duration(hours: 2));
  return ZtCourse(
    numCourse: numCourse,
    anchor: '315',
    nom: 'PRIX A48 PRODUCTEUR',
    heure: '${h.hour.toString().padLeft(2, '0')}:'
        '${h.minute.toString().padLeft(2, '0')}',
    distance: '2850m',
    prix: '50000',
    type: 'Trot Attelé',
    piste: 'bon',
    categorie: 'Course D',
    isQuinte: false,
    pronosticZt: const <int>[7, 1, 2, 3, 4],
    partants: _champ(),
    dateStr: dateStr,
  );
}

ZtReunion _reunion(ZtCourse c, String dateStr) => ZtReunion(
      code: 'R1',
      lieu: 'VINCENNES',
      discipline: 'Trot',
      dateStr: dateStr,
      courses: <ZtCourse>[c],
    );

Future<void> _resetServices() async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': jsonEncodePoids(),
    'ia_seuils_v1': '{}',
    'ia_precision_v2': '{}',
    'ia_stats_labels_v1': '{}',
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'ia_pronostics_v2': <String>[],
    'user_predictions_v2': <String>[],
    'tracked_courses_v1': <String>[],
  });
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

String jsonEncodePoids() {
  final StringBuffer b = StringBuffer('{');
  var premier = true;
  _poidsDefaut.forEach((String k, double v) {
    if (!premier) b.write(',');
    premier = false;
    b.write('"$k":$v');
  });
  b.write(',"nbMisesAJour":0,"calibrationScore":50.0}');
  return b.toString();
}

Future<void> _viderSuivi() async {
  for (final String k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

const String _cleStockage = 'CLE_STOCKAGE_UNIQUE_A48';

/// Monte la VRAIE feuille de pari via son point d'entrée public, puis appuie
/// sur le VRAI bouton « Valider ».
Future<void> _jouerLePari(
  WidgetTester tester, {
  required ZtCourse course,
  required ZtReunion reunion,
  required PmuProvider pmu,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(1200, 2400);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (d.toString().contains('overflowed')) return;
    ancien?.call(d);
  };

  late BuildContext ctxHote;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: pmu),
        ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ChangeNotifierProvider.value(value: AlertService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext c) {
              ctxHote = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    ),
  );
  await tester.pump();

  showBetSheet(
    ctxHote,
    reunion: reunion,
    course: course,
    alertService: AlertService.instance,
    chevalSuggere: course.partants.first,
    onBetPlaced: () {},
    overrideKey: _cleStockage,
  );
  try {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    Finder bouton = find.textContaining('Valider');

    // ★ MESURÉ : la `ListView` du sheet est PARESSEUSE et le bouton est le
    //   DERNIER enfant. Après un premier drag de -2600 px il était encore
    //   rendu à y ≈ 2411 (viewport 2400) ⇒ hors écran, le tap ne touchait
    //   rien (`warnIfMissed` masquait l'échec). On amène donc le bouton
    //   RÉELLEMENT dans le viewport (`ensureVisible`) avant de taper — comme
    //   le fait `test/b2_a_ventilation_gagnant_place_test.dart::_choisirType`.
    if (bouton.evaluate().isEmpty) {
      final Finder listes = find.byType(ListView);
      if (listes.evaluate().isNotEmpty) {
        await tester.drag(listes.last, const Offset(0, -2600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
      }
      bouton = find.textContaining('Valider');
      if (bouton.evaluate().isEmpty) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -1200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        bouton = find.textContaining('Valider');
      }
    }
    expect(bouton, findsWidgets,
        reason: 'TÉMOIN : le bouton « Valider » est rendu par la vraie feuille');

    await tester.ensureVisible(bouton.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(bouton.first);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<T> _sansReseau<T>(Future<T> Function() action) => http.runWithClient(
      action,
      () => MockClient((http.Request r) async {
        const Map<String, String> h = {'content-type': 'application/json'};
        return http.Response('{"programme":{"reunions":[]}}', 200,
            headers: h);
      }),
    );

/// Réponse « programme » COMPLÈTE, de la même forme que celle des services
/// de production (`PmuApiService.fetchProgramme` attend
/// `{"programme":{"reunions":[...]}}` puis filtre par `isFrench`).
/// Une réunion R1 (hippodrome français ⇒ `isFrench == true`) portant la
/// course n°3 du programme, exactement l'identité que le harnais joue.
String _programmeJson(String dateStr, {required int numCourse}) {
  final DateTime depart = DateTime.now().add(const Duration(hours: 2));
  final int ts = depart.millisecondsSinceEpoch;
  return jsonEncode(<String, dynamic>{
    'programme': <String, dynamic>{
      'reunions': <Map<String, dynamic>>[
        <String, dynamic>{
          'numOfficiel': 1,
          'hippodrome': <String, String>{
            'libelleCourt': 'VINCENNES',
            'code': 'VIN',
            'libelleLong': 'HIPPODROME DE VINCENNES',
          },
          'statut': 'PROGRAMMEE',
          'courses': <Map<String, dynamic>>[
            <String, dynamic>{
              'numReunion': 1,
              'numOrdre': numCourse,
              'libelle': 'PRIX A48 PRODUCTEUR',
              'libelleCourt': 'PRIX A48 PRODUCTEUR',
              'heureDepart': ts,
              'distance': 2850,
              'discipline': 'TROT_ATTELE',
              'specialite': 'ATTELE',
              'montantPrix': 50000,
              'nombreDeclaresPartants': 9,
              'statut': 'PROGRAMME',
            },
          ],
        },
      ],
    },
  });
}

/// Interception réseau qui sert le VRAI programme (au lieu d'une liste vide).
Future<T> _avecProgramme<T>(String dateStr, Future<T> Function() action) =>
    http.runWithClient(
      action,
      () => MockClient((http.Request r) async {
        const Map<String, String> h = {'content-type': 'application/json'};
        return http.Response(_programmeJson(dateStr, numCourse: 3), 200,
            headers: h);
      }),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    installerDoubleCanalFileNotifs(null);
    AlertService.instance.reinitialiserChaineFilePourTest();
    await _resetServices();
    await _viderSuivi();
  });

  tearDown(_viderSuivi);

  testWidgets('P-A48-1 — avec overrideKey, l\'identité du ticket reste '
      'l\'identité OFFICIELLE : ni (99, n+1000), ni `_ia` forgé',
      (WidgetTester tester) async {
    final String jourProg = _fmt(DateTime.now());
    final ZtCourse course = _course(dateStr: jourProg, numCourse: 3);
    final ZtReunion reunion = _reunion(course, jourProg);

    // ★ MESURÉ : `PmuProvider()` déclenche `loadProgramme()` dans son
    //   CONSTRUCTEUR (`pmu_provider.dart:157`). Le provider est donc construit
    //   À L'INTÉRIEUR de la fenêtre `MockClient`, et la simulation reste
    //   installée pendant tous les appels asynchrones du parcours.
    late PmuProvider pmu;
    await _sansReseau(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _jouerLePari(tester,
          course: course, reunion: reunion, pmu: pmu);
    });

    final Map<String, TrackedCourse> suivis =
        AlertService.instance.trackedCourses;
    // ignore: avoid_print
    print('[MESURE P-A48-1] suivis=${suivis.keys.toList()} ');

    expect(suivis, isNotEmpty,
        reason: 'TÉMOIN : le pari a bien créé un suivi par le chemin réel');

    final TrackedCourse tc = suivis.values.last;
    // ignore: avoid_print
    print('[MESURE P-A48-1b] numReunion=${tc.numReunion} '
        'numCourse=${tc.numCourse} jourProgramme=${tc.jourProgramme} '
        'iaMemKey=${tc.iaMemKey} storageKey=${tc.storageKey}');

    // ── ① L'IDENTITÉ EST L'IDENTITÉ OFFICIELLE ───────────────────────────
    expect(tc.numReunion, 1,
        reason: '★ la réunion vient du programme (R1), jamais de 99');
    expect(tc.numCourse, 3,
        reason: '★ le numéro de course est le vrai (3), jamais 3 + 1000');
    expect(tc.numReunion, isNot(99),
        reason: '★ l\'identité forgée (99, …) a disparu');

    // ── ② LA CLÉ MÉMOIRE IA NE DÉRIVE PAS DE LA CLÉ DE STOCKAGE ──────────
    expect(tc.iaMemKey, isNot('${_cleStockage}_ia'),
        reason: '★ l\'ancienne clé « \${overrideKey}_ia » n\'existe plus');
    expect(tc.iaMemKey, isNot(contains(_cleStockage)),
        reason: '★ la clé de stockage ne participe JAMAIS à l\'identité '
            'mémoire');
    expect(tc.iaMemKey, 'R1C3_$jourProg',
        reason: '★ la clé mémoire est la clé CANONIQUE de l\'identité '
            'officielle (jour du programme + réunion + course)');

    // ── ③ `overrideKey` RESTE LA CLÉ DE STOCKAGE UNIQUE DU TICKET ────────
    // ★ MESURÉ : `_valider` publie `storageKeyLiee = genererIdentifiantTicket(
    //   _courseKey)` (cf. lignes 3420-3423 de `bet_bottom_sheet.dart`) et
    //   passe CETTE clé en `overrideKey` de `ajouterSuivi`. `_courseKey`
    //   vaut l'`overrideKey` de l'appelant : la clé de stockage persistée est
    //   donc `<overrideKey>_<microsecondes>`, utilisée TELLE QUELLE par
    //   `ajouterSuivi` (aucune concaténation supplémentaire).
    expect(tc.storageKey, isNotNull);
    expect(tc.storageKey!, startsWith(_cleStockage),
        reason: '★ la clé de stockage du ticket dérive de la clé fournie par '
            'l\'appelant — elle n\'est devenue ni identité ni clé mémoire');
    expect(tc.storageKey, isNot(contains('_ia')),
        reason: '★ la clé de stockage n\'a pas été contaminée par l\'identité '
            'mémoire');
    expect(suivis.containsKey(tc.storageKey), isTrue,
        reason: '★ le ticket est bien indexé par SA clé de stockage');
    expect(suivis.containsKey(_cleStockage), isFalse,
        reason: '★ la clé brute de l\'appelant n\'est pas la clé persistée');

    // ── ④ LES DONNÉES RÉELLEMENT PERSISTÉES ──────────────────────────────
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> brut =
        prefs.getStringList('tracked_courses_v1') ?? <String>[];
    // ignore: avoid_print
    print('[MESURE P-A48-1c] disque=${brut.length} entrée(s) '
        '| cle=${brut.isEmpty ? "-" : "présente"}');
    expect(brut, isNotEmpty,
        reason: '★ le suivi du ticket a bien été ÉCRIT sur disque par `_save()`');
    final List<Map<String, dynamic>> surDisque = brut
        .map((String e) => jsonDecode(e) as Map<String, dynamic>)
        .toList();
    final Map<String, dynamic> enreg = surDisque.firstWhere(
      (Map<String, dynamic> m) => m['storageKey'] == tc.storageKey,
      orElse: () => <String, dynamic>{},
    );
    expect(enreg, isNotEmpty,
        reason: '★ l\'enregistrement disque porte la clé de stockage du ticket');
    expect(enreg['numReunion'], 1,
        reason: '★ l\'identité PERSISTÉE est la réunion officielle');
    expect(enreg['numCourse'], 3,
        reason: '★ l\'identité PERSISTÉE est le numéro de course officiel');
    expect(enreg['iaMemKey'], 'R1C3_$jourProg',
        reason: '★ la clé mémoire PERSISTÉE est l\'identité officielle');
    expect(jsonEncode(enreg), isNot(contains('${_cleStockage}_ia')),
        reason: '★ aucune trace de l\'ancienne clé forgée « \${overrideKey}_ia »');
  });

  testWidgets('P-A48-2 — sans jour de programme établi, AUCUNE clé mémoire IA '
      'n\'est forgée (l\'état indéterminé est conservé)',
      (WidgetTester tester) async {
    // `dateStr` vide ⇒ `dateDuProgrammeConnue == false` ⇒ identité non
    // démontrée. Aucune date n\'est inventée depuis l\'instant de départ.
    final ZtCourse course = _course(dateStr: '', numCourse: 3);
    expect(course.jourProgrammeJjmmaaaa, isNull,
        reason: 'HARNAIS : le jour du programme n\'est PAS établi');
    final ZtReunion reunion = _reunion(course, '');

    late PmuProvider pmu;
    await _sansReseau(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _jouerLePari(tester,
          course: course, reunion: reunion, pmu: pmu);
    });

    final Map<String, TrackedCourse> suivis =
        AlertService.instance.trackedCourses;
    expect(suivis, isNotEmpty,
        reason: 'TÉMOIN : le pari a bien créé un suivi');

    final TrackedCourse tc = suivis.values.last;
    // ignore: avoid_print
    print('[MESURE P-A48-2] iaMemKey=${tc.iaMemKey} '
        'jourProgramme=${tc.jourProgramme} storageKey=${tc.storageKey}');

    expect(tc.iaMemKey, isNull,
        reason: '★ sans identité démontrée, aucune clé mémoire n\'est forgée '
            '— ni depuis la clé de stockage, ni depuis l\'instant de départ');
    expect(tc.jourProgramme, isNull);
    expect(tc.storageKey, isNotNull);
    expect(tc.storageKey!, startsWith(_cleStockage),
        reason: '★ le ticket conserve malgré tout sa clé de stockage unique');
    // Le pronostic n\'a donc pas été mémorisé sous une identité inventée.
    expect(IaMemoryService.instance.pronosticsCount, 0,
        reason: '★ aucune entrée de mémoire IA n\'a été créée');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  P-A48-3 — DEUX TICKETS DE LA MÊME COURSE : clés de stockage DISTINCTES,
  //             identité mémoire UNIQUE et identique (le pronostic).
  //  Le programme est réellement chargé avant toute interaction
  //  (`PmuProvider.loadProgramme` → `PmuApiService.fetchProgramme`).
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('P-A48-3 — deux tickets de la même course restent DISTINCTS '
      'et sont rattachés au MÊME pronostic', (WidgetTester tester) async {
    final String jourProg = _fmt(DateTime.now());
    final ZtCourse course = _course(dateStr: jourProg, numCourse: 3);
    final ZtReunion reunion = _reunion(course, jourProg);

    late PmuProvider pmu;
    await _avecProgramme(jourProg, () async {
      pmu = PmuProvider();
      // ★ Vérification exigée : le programme est EFFECTIVEMENT chargé avant
      //   de poursuivre les interactions du widget.
      //   ⚠️ MESURÉ : dans la zone `FakeAsync` de `testWidgets`, un
      //   `Future.delayed` n'est JAMAIS délivré (aucun Timer n'avance) ⇒ gel.
      //   On pompe le binder (`tester.pump`) pour laisser la réponse du
      //   client simulé se délivrer, comme le fait le reste du harnais.
      for (var i = 0; i < 60 && pmu.reunions.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      // ignore: avoid_print
      print('[MESURE P-A48-3] programme charge : '
          '${pmu.reunions.length} reunion(s) | '
          'courses=${pmu.reunions.isEmpty ? 0 : pmu.reunions.first.courses.length}');
      expect(pmu.reunions, isNotEmpty,
          reason: 'HARNAIS : le programme réel doit être chargé avant les '
              'interactions (sinon le témoin ne mesurerait rien)');
      expect(pmu.reunions.first.courses.first.numOrdre, 3,
          reason: 'HARNAIS : la course du programme est bien celle jouée');

      // Premier ticket : la feuille réelle + le VRAI bouton « Valider ».
      await _jouerLePari(tester,
          course: course, reunion: reunion, pmu: pmu);
      // Second ticket, MÊME course, MÊME identité officielle.
      await _jouerLePari(tester,
          course: course, reunion: reunion, pmu: pmu);
    });

    final Map<String, TrackedCourse> suivis =
        AlertService.instance.trackedCourses;
    // ignore: avoid_print
    print('[MESURE P-A48-3b] ${suivis.length} ticket(s) : '
        '${suivis.values.map((TrackedCourse t) => '${t.storageKey} → '
            'iaMemKey=${t.iaMemKey}').toList()}');

    expect(suivis, hasLength(2),
        reason: '★ deux validations sur la même course produisent DEUX '
            'tickets distincts (aucun écrasement)');

    final List<TrackedCourse> tickets = suivis.values.toList();
    final TrackedCourse t1 = tickets[0];
    final TrackedCourse t2 = tickets[1];

    // ── ① LES CLÉS DE STOCKAGE SONT DISTINCTES ─────────────────────────────
    expect(t1.storageKey, isNot(t2.storageKey),
        reason: '★ deux tickets de la même course ne partagent jamais leur clé '
            'de stockage');
    expect(t1.storageKey!, startsWith(_cleStockage));
    expect(t2.storageKey!, startsWith(_cleStockage));

    // ── ② LES DEUX TICKETS PORTENT LA MÊME IDENTITÉ OFFICIELLE ─────────────
    for (final TrackedCourse t in <TrackedCourse>[t1, t2]) {
      expect(t.numReunion, 1);
      expect(t.numCourse, 3);
      expect(t.jourProgramme, jourProg);
      expect(t.iaMemKey, 'R1C3_$jourProg',
          reason: '★ le rattachement au pronostic est l\'identité OFFICIELLE '
              '(jour du programme + réunion + course)');
      expect(t.iaMemKey, isNot(contains(_cleStockage)),
          reason: '★ la clé de stockage ne contamine pas le rattachement');
    }
    expect(t1.iaMemKey, t2.iaMemKey,
        reason: '★ les deux tickets pointent vers LE MÊME pronostic');

    // ── ③ LE PRONOSTIC EXISTE RÉELLEMENT ET EST RELISIBLE ───────────────────
    final IaPronostic? fiche =
        IaMemoryService.instance.getPronostic('R1C3_$jourProg');
    // ignore: avoid_print
    print('[MESURE P-A48-3c] pronostic R1C3_$jourProg : '
        '${fiche == null ? "ABSENT" : "présent"} | '
        'pronosticsCount=${IaMemoryService.instance.pronosticsCount}');
    expect(fiche, isNotNull,
        reason: '★ le pronostic rattaché est réellement mémorisé (pas une '
            'simple clé calculée dans le harnais)');

    // ── ④ PERSISTANCE DISQUE DES DEUX TICKETS ───────────────────────────────
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> brut =
        prefs.getStringList('tracked_courses_v1') ?? <String>[];
    expect(brut, hasLength(2),
        reason: '★ les DEUX tickets sont persistés sur disque');
    final List<Map<String, dynamic>> surDisque = brut
        .map((String e) => jsonDecode(e) as Map<String, dynamic>)
        .toList();
    final Set<Object?> clesDisque =
        surDisque.map((Map<String, dynamic> m) => m['storageKey']).toSet();
    expect(clesDisque, hasLength(2),
        reason: '★ les deux clés de stockage survivent distinctement au disque');
    expect(clesDisque.contains(t1.storageKey), isTrue);
    expect(clesDisque.contains(t2.storageKey), isTrue);
    for (final Map<String, dynamic> m in surDisque) {
      expect(m['iaMemKey'], 'R1C3_$jourProg',
          reason: '★ chaque enregistrement disque reste rattaché au pronostic '
              'officiel');
      expect(m['numReunion'], 1);
      expect(m['numCourse'], 3);
    }

    // ── ⑤ DEUX PARIS DISTINCTS ONT ÉTÉ ENREGISTRÉS DANS LE PROFIL ───────────
    // ignore: avoid_print
    print('[MESURE P-A48-3d] predictions=${pmu.predictions.length}');
    expect(pmu.predictions, hasLength(2),
        reason: '★ deux validations ⇒ deux paris dans le profil');
    expect(
        pmu.predictions.map((UserPrediction p) => p.idTicketLie).toSet(),
        hasLength(2),
        reason: '★ chaque pari est lié à SON ticket, sans collision');
  });
}
