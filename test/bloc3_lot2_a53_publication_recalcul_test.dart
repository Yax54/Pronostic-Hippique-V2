import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/screens/races_screen.dart';
import 'package:pronostic_hippique/screens/course_detail_screen.dart';
import 'package:pronostic_hippique/screens/programme_screen.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';
import 'support/double_emission_notifs.dart';

class Store extends SharedPreferencesStorePlatform {
  final Map<String, Object> _valeurs = <String, Object>{};
  final List<String> journal = <String>[];

  final Set<String> clesEnEchecSet = <String>{};

  String? _cleSuspendue;
  Completer<void>? _entreeSet;
  Completer<void>? _verrouSet;

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
    _valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    journal.add('GETALL');
    final prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final e in _valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    journal.add('REM $key');
    _valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    if (clesEnEchecSet.contains(key)) return false;
    if (_cleSuspendue != null && key == _cleSuspendue) {
      final entree = _entreeSet;
      _entreeSet = null;
      if (entree != null && !entree.isCompleted) entree.complete();
      await _verrouSet!.future;
    }
    _valeurs[key] = value;
    return true;
  }

  Completer<void> armerSuspensionSet(String cle) {
    final entree = Completer<void>();
    _entreeSet = entree;
    _verrouSet = Completer<void>();
    _cleSuspendue = 'flutter.$cle';
    return entree;
  }

  void libererSet() {
    final v = _verrouSet;
    _verrouSet = null;
    _cleSuspendue = null;
    if (v != null && !v.isCompleted) v.complete();
  }

  void semer(String cle, Object valeur) => _valeurs['flutter.$cle'] = valeur;
  bool contient(String cle) => _valeurs.containsKey('flutter.$cle');
  Object? lire(String cle) => _valeurs['flutter.$cle'];

  List<String> clesCache() => _valeurs.keys
      .where((k) => k.startsWith('flutter.cache_reunions_'))
      .map((k) => k.replaceFirst('flutter.', ''))
      .toList()
    ..sort();
}

late Store store;

Future<void> _rafraichirEtAttendre() async {
  await _service.refresh();
  // Le calcul en isolate se termine après refresh, y compris si le programme
  // a déjà été mis à jour. La barrière couvre aussi les tâches en cascade.
  await _service.attendreTachesEnVol();
  expect(_service.nbTachesEnVol, 0);
}

Future<bool> _attendreQue(bool Function() c, [int max = 4000]) async {
  for (var i = 0; i < max; i++) {
    if (c()) return true;
    await Future<void>.delayed(Duration.zero);
  }
  return c();
}

String get _dateDuJour {
  final n = DateTime.now();
  return '${n.day.toString().padLeft(2, '0')}'
      '${n.month.toString().padLeft(2, '0')}'
      '${n.year}';
}

String get kCache => 'cache_reunions_$_dateDuJour';
String get kTs => '${kCache}_ts';

class Mock {
  Mock({required this.nums});

  List<int> nums;

  Map<int, String> statuts = <int, String>{};

  String lieu = 'NONPARTANTS';

  String participantsJson() => jsonEncode({
        'participants': [
          for (final n in <int>{
            ...nums,
            ...statuts.keys,
          })
            {
              'numPmu': n,
              'nom': 'CHEVAL_$n',
              'statut': statuts[n] ?? 'PARTANT',
              'age': 5,
              'sexe': 'M',
            },
        ],
      });
}

DateTime _jourDemande(Uri url) {
  final segs = url.pathSegments;
  final i = segs.indexOf('programme');
  if (i >= 0 && i + 1 < segs.length) {
    final s = segs[i + 1];
    if (s.length == 8) {
      final d = int.tryParse(s.substring(0, 2));
      final m = int.tryParse(s.substring(2, 4));
      final y = int.tryParse(s.substring(4, 8));
      if (d != null && m != null && y != null) return DateTime(y, m, d);
    }
  }
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _finDeJour(DateTime jour) {
  for (var h = 23; h >= 12; h--) {
    final t = DateTime(jour.year, jour.month, jour.day, h, 59);
    if (t.year == jour.year && t.month == jour.month && t.day == jour.day) {
      return t;
    }
  }
  return DateTime(jour.year, jour.month, jour.day, 12, 0);
}

DateTime _departFictif(Uri url) {
  final now = DateTime.now();
  final jour = _jourDemande(url);
  final plus3 = now.add(const Duration(hours: 3));
  if (plus3.year == jour.year &&
      plus3.month == jour.month &&
      plus3.day == jour.day) {
    return plus3;
  }
  return _finDeJour(jour);
}

String _programme({required String lieu, required Uri url}) {
  final depart = _departFictif(url).millisecondsSinceEpoch;
  return jsonEncode({
    'programme': {
      'reunions': [
        {
          'numOfficiel': 1,
          'hippodrome': {
            'libelleLong': '$lieu (FRANCE)',
            'libelleCourt': lieu,
          },
          'courses': [
            {
              'numOrdre': 1,
              'libelle': 'PRIX R01-c',
              'discipline': 'ATTELE',
              'distance': 2100,
              'montantPrix': 30000,
              'paris': <Map<String, dynamic>>[],
              'heureDepart': depart,
            },
          ],
        },
      ],
    },
  });
}

Future<T> _avecScenario<T>(
  Future<T> Function() action,
  Mock m, {
  List<Uri>? urls,
}) {
  final client = MockClient((request) async {
    urls?.add(request.url);
    const Map<String, String> h = <String, String>{
      'content-type': 'application/json'
    };
    if (request.url.path.contains('participants')) {
      return http.Response(m.participantsJson(), 200, headers: h);
    }
    if (request.url.path.contains('programme')) {
      return http.Response(_programme(lieu: m.lieu, url: request.url), 200,
          headers: h);
    }
    return http.Response('{}', 404, headers: h);
  });
  return http.runWithClient(action, () => client);
}

Widget _app(Widget child) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: _pmuFixe),
        ChangeNotifierProvider<NavigationNotifier>.value(
            value: NavigationNotifier()),
        ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ChangeNotifierProvider.value(value: AlertService.instance),
        ChangeNotifierProvider.value(value: IaPersonalityService.instance),
        ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
        ChangeNotifierProvider.value(value: IaBadgesService.instance),
        ChangeNotifierProvider.value(value: IaMemoryService.instance),
      ],
      child: MaterialApp(home: child),
    );
late PmuProvider _pmuFixe;

Map<String, Object> _prefs() => <String, Object>{
      'ia_precision_migrated_v3': true,
      'ia_poids_v3': json.encode(<String, Object?>{
        'nbMisesAJour': 0,
        'calibrationScore': 50.0,
      }),
      'ia_seuils_v1': json.encode(<String, Object?>{}),
      'ia_precision_v2': json.encode(<String, Object?>{}),
      'ia_stats_labels_v1': json.encode(<String, Object?>{}),
      'ia_stats_types_v1': <String>[],
      'ia_journal_v2': <String>[],
    };

Future<void> _reset({WidgetTester? tester}) async {
  store = Store();
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = store;
  _prefs().forEach(store.semer);
  SharedPreferences.resetStatic();
  installerDoubleCanalFileNotifs(tester);
  AlertService.instance.reinitialiserChaineFilePourTest();
  // Le disque de test est neuf. recharger() seul conserve néanmoins les DQ
  // détectées sur la même course au test précédent. Employer la barrière
  // publique, qui ne vide aucune réservation d’émission en cours.
  await AlertService.instance.executerResetComplet(() async {});
  expect(AlertService.instance.disqPourCourseIdentite(
      numReunion: 1, numCourse: 1, jourProgramme: _dateDuJour), isEmpty);
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await EloService.instance.reinitialiser();
  await ArriveeOfficielleService.instance.charger();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
  _pmuFixe = PmuProvider();
  AlertService.instance.setPmuProvider(_pmuFixe);
}

final _service = DataRefreshService.instance;
final _memoire = IaMemoryService.instance;
String get _cle => 'R1C1_$_dateDuJour';
ZtCourse get _ram => _service.reunions.single.courses.single;
List<int> _ordre(ZtCourse c) =>
    c.partantsParRangIA.map((p) => p.numInt).toList();
Future<void> _charger(Mock m, {WidgetTester? tester}) async {
  await _avecScenario(() async {
    await _reset(tester: tester);
    await _rafraichirEtAttendre();
    expect(_memoire.getPronostic(_cle)?.scoresIA.keys,
        unorderedEquals(['1', '2', '3']));
    expect(_ordre(_ram), unorderedEquals([1, 2, 3]));
  }, m);
}

Future<bool> _dq(List<int> dq, {ZtCourse? source}) => _service.reAnalyserCourse(
    courseKey: _cle,
    course: source ?? _ram,
    codeReunionSource: 'R1',
    disqualifies: dq);

void _verifier(ZtCourse c, Map<int, String> hors) {
  final actifs = [1, 2, 3].where((n) => !hors.containsKey(n)).toList();
  final officiels =
      c.partants.map((p) => [p.numInt, p.statutPmu, p.rang, p.scoreIA]);
  debugPrint(
      'Publication $_cle officiels: $officiels classement: ${_ordre(c)} confiance: ${c.confianceIA}');
  expect(c.partants.map((p) => p.numInt), [1, 2, 3]);
  for (final p in c.partants.where((p) => hors.containsKey(p.numInt))) {
    expect(p.statutPmu, hors[p.numInt]);
    expect(p.estHorsCourse, isTrue);
    expect([p.rang, p.scoreIA, p.labelIA, p.explicationIA], [0, 0.0, '', '']);
  }
  expect(_ordre(c), unorderedEquals(actifs));
  expect(c.partantsParRangIA.map((p) => p.rang),
      List.generate(actifs.length, (i) => i + 1));
  if (actifs.isEmpty) {
    expect(c.confianceIA, 0);
    return;
  }
  final f = _memoire.getPronostic(_cle)!;
  expect(
      f.scoresIA, {for (final p in c.partantsParRangIA) p.numero: p.scoreIA});
  expect(f.scoresCriteres.keys, unorderedEquals(f.scoresIA.keys));
  expect(f.confiancePredite, closeTo(c.confianceIA, 1e-8));
}

// L'indicateur de course en cours s'anime en continu. Attendre la cible
// rendue, jamais la fin de toutes les animations.
Future<void> _afficherJusqua(WidgetTester tester, String texte) async {
  for (int i=0; i<70; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (find.text(texte).evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 400));
      return;
    }
  }
  expect(find.text(texte), findsWidgets, reason: 'Sortie attendue à l’écran');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDownAll(() {
    AlertService.instance.dispose();
    _service.dispose();
  });
  test('A53-R1 — scores et confiance recalculés, statut conservé, disque IA',
      () async {
    await _charger(Mock(nums: [1, 2, 3]));
    final source = _ram.copyWith(partants: [
      for (final p in _ram.partants) p.copyWith(scoreIA: -30.0, rang: 99)
    ]);
    final r0 = _service.reunions;
    final avant = _memoire.getPronostic(_cle)!;
    final t0 = avant.captureProbabilites?.versJson();
    expect(await _dq([2], source: source), isTrue);
    expect(_ram.partantsParRangIA.any((p) => p.rang == 99 || p.scoreIA == -30),
        isFalse);
    _verifier(_ram, {2: 'DISQUALIFIE'});
    expect(identical(_service.reunions, r0), isFalse);
    expect(source.partants.every((p) => p.rang == 99), isTrue);
    expect(avant.nbPartantsAnalyses,
        _memoire.getPronostic(_cle)!.nbPartantsAnalyses);
    await _memoire.recharger();
    _verifier(_ram, {2: 'DISQUALIFIE'});
    debugPrint('T0 présent avant recalcul: ${t0 != null}');
    expect(_memoire.getPronostic(_cle)!.captureProbabilites?.versJson(), t0);
  });
  test('A53-R2 — deux disqualifications puis aucun actif, sans faux succès',
      () async {
    await _charger(Mock(nums: [1, 2, 3]));
    expect(await _dq([2]), isTrue);
    expect(await _dq([3]), isTrue);
    _verifier(_ram, {2: 'DISQUALIFIE', 3: 'DISQUALIFIE'});
    final avant = _memoire.getPronostic(_cle);
    expect(await _dq([1]), isFalse);
    _verifier(_ram, {1: 'DISQUALIFIE', 2: 'DISQUALIFIE', 3: 'DISQUALIFIE'});
    expect(identical(avant, _memoire.getPronostic(_cle)), isTrue);
  });
  test('A53-R3 — dernier actif retiré en une fois, publication vide', () async {
    await _charger(Mock(nums: [1, 2, 3]));
    var emissions = 0;
    void observer() {
      emissions++;
    }

    _service.addListener(observer);
    try {
      expect(await _dq([1, 2, 3]), isFalse);
      _verifier(_ram, {1: 'DISQUALIFIE', 2: 'DISQUALIFIE', 3: 'DISQUALIFIE'});
      expect(emissions, 1);
    } finally {
      _service.removeListener(observer);
    }
  });
  test('A53-R4 — refresh réel, statut seul puis relecture du cache', () async {
    final m = Mock(nums: [1, 2, 3]);
    await _charger(m);
    m.statuts = {2: 'DISQUALIFIE'};
    final urls = <Uri>[];
    await _avecScenario(_rafraichirEtAttendre, m, urls: urls);
    expect(urls.any((u) => u.path.contains('participants')), isTrue);
    _verifier(_ram, m.statuts);
    final raw = jsonDecode(store.lire(kCache) as String) as List;
    _verifier(ZtReunion.fromJson(raw.single).courses.single, m.statuts);
    await _memoire.recharger();
    await _avecScenario(_rafraichirEtAttendre, m);
    _verifier(_ram, m.statuts);
  });
  testWidgets('A53-R5 — détail déjà ouvert, onglet classique et onglet IA',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    await tester.pumpWidget(_app(
        CourseDetailScreen(course: _ram, reunion: _service.reunions.single)));
    await tester.pump();
    await tester.tap(find.text('📋 Classique'));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(find.text('DQ — Disqualifié'), findsNothing);
    final ok = await tester.runAsync(() => _dq([2]));
    expect(ok, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(find.text('DQ — Disqualifié'), findsOneWidget);
    await tester.tap(find.text('🤖 IA'));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsNothing);
    expect(find.text('CHEVAL_1'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('A53-R7 — programme affiché et navigation après disqualification',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    await tester.pumpWidget(_app(const ProgrammeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsWidgets);
    expect(await tester.runAsync(() => _dq([2])), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsNothing);
    expect(find.text('CHEVAL_1'), findsWidgets);
    await tester.tap(find.text('CHEVAL_1').first);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
    _verifier(detail.course, {2: 'DISQUALIFIE'});
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'A53-R10 — courses affichées et navigation après disqualification',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    await tester.pumpWidget(_app(const RacesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsWidgets);
    expect(await tester.runAsync(() => _dq([2])), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsNothing);
    expect(find.text('CHEVAL_1'), findsWidgets);
    await tester.tap(find.text('CHEVAL_1').first);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<CourseDetailScreen>(find.byType(CourseDetailScreen));
    _verifier(detail.course, {2: 'DISQUALIFIE'});
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test(
      'A53-R8 — recalcul direct, cache PMU et cache local sans prolonger la durée',
      () async {
    final m = Mock(nums: [1, 2, 3]);
    await _charger(m);
    final ts = store.lire(kTs);
    expect(ts, isNotNull);
    expect(await _dq([2]), isTrue);
    final urls = <Uri>[];
    final prog = await _avecScenario(
        () => ZoneTurfService.chargerProgramme(), m,
        urls: urls);
    expect(urls, isEmpty);
    _verifier(prog.single.courses.single, {2: 'DISQUALIFIE'});
    expect(store.lire(kTs), ts);
    final raw = jsonDecode(store.lire(kCache) as String) as List;
    _verifier(
        ZtReunion.fromJson(raw.single).courses.single, {2: 'DISQUALIFIE'});
  });
  test('A53-R9 — la capture présente avant recalcul reste intacte', () async {
    await _charger(Mock(nums: [1, 2, 3]));
    final avant = _memoire.getPronostic(_cle)!.captureProbabilites?.versJson();
    expect(avant, isNotNull);
    expect(await _dq([2]), isTrue);
    await _memoire.recharger();
    expect(_memoire.getPronostic(_cle)!.captureProbabilites?.versJson(), avant);
  });
  testWidgets('A53-R11 — la fiche en lecture seule reste historique',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    await tester.pumpWidget(_app(CourseDetailScreen(
        course: _ram, reunion: _service.reunions.single, lectureSeule: true)));
    await tester.pump();
    await tester.tap(find.text('📋 Classique'));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(await tester.runAsync(() => _dq([2])), isTrue);
    await tester.pumpAndSettle();
    expect(_ordre(_ram), unorderedEquals([1, 3]));
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(find.text('DQ — Disqualifié'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'A53-R12 — ticket ouvert, classement courant et statut après recalcul',
      (tester) async {
    tester.view.physicalSize = const Size(1240, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    final tc = TrackedCourse(
        numReunion: 1,
        numCourse: 1,
        nomCourse: 'PRIX R01-c',
        hippodrome: m.lieu,
        heureDepart: _ram.heureDateTime,
        jourProgramme: _dateDuJour,
        nomCheval: 'CHEVAL_2',
        numeroCheval: 2,
        miseEngagee: 10,
        typePari: 'Simple Gagnant',
        iaMemKey: _cle,
        storageKey: '${_cle}_R12');
    final initial = jsonEncode(tc.toJson());
    await _avecScenario(() async {
      await tester.pumpWidget(_app(
          ParisDetailScreen(tracked: tc, alertSvc: AlertService.instance)));
      await tester.pumpAndSettle();
      expect(find.text('Score IA'), findsOneWidget);
      await tester.tap(find.text('PRONOSTIC IA'));
      await tester.pumpAndSettle();
      expect(find.text('TOP 3 — SÉLECTION IA'), findsOneWidget);
      expect(find.text('CHEVAL_2'), findsWidgets);
      expect(await tester.runAsync(() => _dq([2])), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('TOP 2 — SÉLECTION IA'), findsOneWidget);
      expect(find.text('CHEVAL_2'), findsNothing);
      expect(find.text('CHEVAL_1'), findsWidgets);
      await tester.tap(find.text('MON PARI'));
      await tester.pumpAndSettle();
      expect(find.text('CHEVAL_2'), findsWidgets);
      expect(find.text('DQ — Disqualifié'), findsOneWidget);
      expect(find.text('Score IA'), findsNothing);
      expect(jsonEncode(tc.toJson()), initial);
      await tester.pumpWidget(const SizedBox.shrink());
    }, m);
  });
  test('A53-R6 — détection par le service d’alertes depuis les statuts PMU',
      () async {
    final m = Mock(nums: [1, 2, 3]);
    await _charger(m);
    final svc = AlertService.instance;
    final jour = _dateDuJour;
    final dep = DateTime.now().subtract(const Duration(minutes: 20));
    m.statuts = {2: 'DISQUALIFIE', 3: 'TOMBE'};

    await svc.ajouterSuivi(
      TrackedCourse(
        numReunion: 1,
        numCourse: 1,
        nomCourse: 'PRIX A52-5 DISQ',
        hippodrome: 'VINCENNES',
        heureDepart: dep,
        jourProgramme: jour,
        nomCheval: 'CHEVAL_1',
        numeroCheval: 1,
        miseEngagee: 10.0,
        typePari: 'Simple Gagnant',
        iaMemKey: 'R1C1_$jour',
        storageKey: 'R1C1_${jour}_a53r6',
      ),
      overrideKey: 'R1C1_${jour}_a53r6',
    );

    final urls = <Uri>[];
    await _avecScenario(() async {
      AlertService.instance.setPmuProvider(_pmuFixe);
      await AlertService.init();
      expect(
          await _attendreQue(
              () => svc.alerts.any((a) => a.id.endsWith('_reanalyse'))),
          isTrue);
    }, m, urls: urls);
    expect(urls.any((u) => u.path.contains('/$jour/R01/C01/participants')),
        isTrue);
    _verifier(_ram, m.statuts);
    expect(svc.alerts.where((a) => a.id.endsWith('_reanalyse')), hasLength(1));
    for (final k in svc.trackedCourses.keys.toList()) {
      await svc.retirerSuivi(k);
    }
  });
  testWidgets('A53-R13 — détail ouvert quand tous les partants sortent',
      (tester) async {
    tester.view.physicalSize = const Size(1100, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    await tester.pumpWidget(_app(
        CourseDetailScreen(course: _ram, reunion: _service.reunions.single)));
    await tester.pump();
    await tester.tap(find.text('📋 Classique'));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(find.text('DQ — Disqualifié'), findsNothing);
    final ok = await tester.runAsync(() => _dq([1, 2, 3]));
    expect(ok, isFalse);
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsOneWidget);
    expect(find.text('DQ — Disqualifié'), findsNWidgets(3));
    await tester.tap(find.text('🤖 IA'));
    await tester.pumpAndSettle();
    expect(find.text('CHEVAL_2'), findsNothing);
    expect(find.text('CHEVAL_1'), findsNothing);
    expect(find.text('CHEVAL_3'), findsNothing);
    expect(tester.takeException(), isNull);
    debugPrint('Zéro actif · 3 officiels avec statut DQ, aucun des 3 dans IA, aucune exception');
    await tester.pumpWidget(const SizedBox.shrink());
  });


  Future<void> parcours(WidgetTester tester, {required bool tous}) async {
    tester.view.physicalSize = const Size(1240, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Mock(nums: [1, 2, 3]);
    await tester.runAsync(() => _charger(m, tester: tester));
    final tc = TrackedCourse(
        numReunion: 1,
        numCourse: 1,
        nomCourse: 'PRIX R01-c',
        hippodrome: m.lieu,
        heureDepart: DateTime.now().subtract(const Duration(minutes: 6)),
        jourProgramme: _dateDuJour,
        nomCheval: 'CHEVAL_2',
        numeroCheval: 2,
        miseEngagee: 10,
        typePari: 'Simple Gagnant',
        iaMemKey: _cle,
        storageKey: '${_cle}_R12');
    final svc = AlertService.instance;
    final canal = DoubleEmissionNotifs();
    canal.installer();
    await tester.runAsync(() async {
      await svc.ajouterSuivi(tc, overrideKey: tc.storageKey!);
    });
    final initial = jsonEncode(tc.toJson());
    await _avecScenario(() async {
      await tester.pumpWidget(_app(
          ParisDetailScreen(tracked: tc, alertSvc: AlertService.instance)));
      await _afficherJusqua(tester, 'Score IA');
      expect(find.text('Score IA'), findsOneWidget);
      await tester.tap(find.text('PRONOSTIC IA'));
      await _afficherJusqua(tester, 'TOP 3 — SÉLECTION IA');
      expect(find.text('TOP 3 — SÉLECTION IA'), findsOneWidget);
      expect(find.text('CHEVAL_2'), findsWidgets);
      final urls = <Uri>[];
      final horodatage = store.lire(kTs);
      m.statuts = {
        if (tous) 1: 'DISQUALIFIE',
        2: 'DISQUALIFIE',
        if (tous) 3: 'DISQUALIFIE',
      };
      await tester.runAsync(() => _avecScenario(() async {
        AlertService.instance.setPmuProvider(_pmuFixe);
        final signal = Completer<void>();
        void publication() {
          if (!signal.isCompleted && _ram.partantsParRangIA.length == (tous ? 0 : 2)) {
            signal.complete();
          }
        }
        _service.addListener(publication);
        try {
          await AlertService.init();
          await signal.future.timeout(const Duration(seconds: 8),
              onTimeout: () {
            // Montrer l'état courant si l'ancienne implémentation est
            // sortie avant sa publication, sans accepter le silence.
            expect(urls.any((u) => u.path.contains('/$_dateDuJour/R01/C01/participants')), isTrue);
            expect(_ordre(_ram), unorderedEquals(tous ? <int>[] : [1, 3]),
                reason: 'classement encore visible après détection PMU');
            fail('Le service n’a pas notifié la publication attendue.');
          });
        } finally {
          _service.removeListener(publication);
        }
        await _service.attendreTachesEnVol();
        await svc.attendreEmissionsEnVolPourTest();
        expect(_service.nbTachesEnVol, 0);
      }, m, urls: urls));
      debugPrint('Trajet · appels ${urls.map((u) => u.path).join(',')}');
      expect(urls.any((u) => u.path.contains('/$_dateDuJour/R01/C01/participants')), isTrue);
      expect(canal.bilan.appels.where((a) => a.courseKey == '${tc.key}_reanalyse'),
          hasLength(tous ? 0 : 1));
      final confirmations = svc.alerts.where((a) => a.id.endsWith('_reanalyse'));
      expect(confirmations, hasLength(tous ? 0 : 1));
      if (!tous) expect(confirmations.single.id, '${tc.key}_reanalyse');
      debugPrint('Trajet · confirmations ${confirmations.map((a) => a.id)}');
      debugPrint('Trajet · sélection en mémoire ${_ordre(_ram)}');
      if (tous) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('Pronostic IA recalculé sans'), findsNothing);
        expect(find.text('Pronostic IA non disponible'), findsOneWidget);
        expect(find.text('CHEVAL_1'), findsNothing);
        expect(find.text('CHEVAL_3'), findsNothing);
      } else {
        await _afficherJusqua(tester, 'TOP 2 — SÉLECTION IA');
        expect(find.text('TOP 2 — SÉLECTION IA'), findsOneWidget);
        expect(find.text('CHEVAL_1'), findsWidgets);
      }
      expect(find.textContaining('DQ/Retrait détecté'), findsOneWidget);
      expect(find.text('CHEVAL_2'), findsNothing);
      await tester.tap(find.text('MON PARI'));
      await _afficherJusqua(tester, 'DQ — Disqualifié');
      expect(find.text('CHEVAL_2'), findsWidgets);
      expect(find.text('DQ — Disqualifié'), findsOneWidget);
      expect(find.text('Score IA'), findsNothing);
      expect(jsonEncode(tc.toJson()), initial);
      debugPrint('Trajet · TOP 3 → ${_ordre(_ram).length} actifs, n°2 absent des favoris, présent avec DQ dans Mon pari, JSON ticket inchangé');
      _verifier(_ram, m.statuts);
      expect(horodatage, isNotNull);
      expect(store.lire(kTs), horodatage);
      final brut = jsonDecode(store.lire(kCache) as String) as List;
      _verifier(ZtReunion.fromJson(brut.single).courses.single, m.statuts);
      await tester.runAsync(() async {
        await _memoire.recharger();
        _verifier(_ram, m.statuts);
      });
      debugPrint('Trajet · cache sans prolongation et fiche IA rechargée concordants');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, m);
  }

  testWidgets('A53-R14 — détection PMU, recalcul et ticket déjà ouvert',
      (tester) => parcours(tester, tous: false));
  testWidgets('A53-R15 — dernier actif, ticket ouvert sans faux succès',
      (tester) => parcours(tester, tous: true));
}
