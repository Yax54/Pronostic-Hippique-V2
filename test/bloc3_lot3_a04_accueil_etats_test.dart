// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A04 : « GESTION DES ERREURS, DU CHARGEMENT ET DU CACHE
//  SUR L'ACCUEIL »
//
//  SEPT SITUATIONS, MESURÉES SUR LE VÉRITABLE `HomeScreen` DE PRODUCTION :
//
//    ① chargement en cours          → indicateur, AUCUNE absence annoncée
//    ② exception réseau (sans cache)→ cause identifiable + réessayer
//    ③ erreur HTTP (sans cache)     → jamais confondue avec une journée vide
//    ④ réponse valide sans course   → état vide légitime, aucune fausse erreur
//    ⑤ réponse partielle            → l'information disponible est conservée,
//                                     AUCUNE donnée inventée
//    ⑥ panne avec cache disponible  → dernières données conservées ET
//                                     IDENTIFIABLES COMME MISES EN CACHE
//    ⑦ retour du réseau             → actualisation réelle, disparition de
//                                     l'état d'erreur
//
//  ── DÉFAUTS MESURÉS AVANT CORRECTION (consignés dans l'archive de preuves) ─
//
//    (1) « A04-1 » — AU MONTAGE, avant toute tentative : `loading == false`,
//        `lastError == null`, `_reunions` vide ⇒ l'accueil affichait
//        « Aucune course disponible ». C'est-à-dire une ABSENCE DE COURSE
//        annoncée alors qu'AUCUNE information n'avait encore été obtenue.
//        Le bandeau de chargement, lui, n'était pas rendu.
//
//    (6) « A04-6 » — SOUS PANNE, AVEC DES DONNÉES À L'ÉCRAN : `lastError` est
//        bien renseigné par le service, mais l'accueil ne l'affiche QUE
//        lorsque `_reunions` est VIDE (`if (!loading && error != null &&
//        _reunions.isEmpty) _buildError()`). Dès lors que des données sont
//        affichées, RIEN ne signale que le programme montré provient du cache
//        et n'est pas frais : ni la provenance, ni la cause, ni un moyen de
//        réessayer. Les deux exigences du mandat — « identifiables comme
//        mises en cache » et « cause identifiable et possibilité de
//        réessayer » — n'étaient pas satisfaites.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT AU DÉPART. Le réseau PMU est substitué par
//     `http.runWithClient` + `MockClient` discriminant ; tout le reste
//     traverse le chemin de PRODUCTION (`DataRefreshService` →
//     `ZoneTurfService.chargerProgramme` → `_reunions` → `HomeScreen`).
// ═══════════════════════════════════════════════════════════════════════════

library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Format / fixtures ─────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Une réunion du programme PMU, telle que la lit `chargerProgramme`.
Map<String, Object?> _reunionJson(
  int numOfficiel,
  String lieu,
  String nom,
  int distance,
  DateTime maintenant,
) {
  final int ts = maintenant.add(const Duration(hours: 2)).millisecondsSinceEpoch;
  final String date = _fmt(maintenant);
  return <String, Object?>{
    'numOfficiel': numOfficiel,
    'statut': 'PROGRAMMEE',
    'hippodrome': <String, Object?>{
      'libelleLong': '$lieu (FRANCE)',
      'libelleCourt': lieu,
    },
    'courses': <Map<String, Object?>>[
      <String, Object?>{
        'numOrdre': 1,
        'libelle': nom,
        'distance': distance,
        'montantPrix': 60000,
        'discipline': 'TROT_ATTELE',
        'nombreDeclaresPartants': 2,
        'heureDepart': ts,
        'dateStr': date,
        'paris': <Map<String, Object?>>[
          <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
        ],
      },
    ],
  };
}

String _programmeDe(List<Map<String, Object?>> reunions) =>
    jsonEncode(<String, Object?>{
      'programme': <String, Object?>{'reunions': reunions},
    });

String _corpsPartants() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'cote': 2.5},
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'cote': 8.0},
      ],
    });

// ─────────────────────────── Réseau simulé DISCRIMINANT ────────────────────

/// Scénario mutable : le MÊME client sert toutes les situations, et un seul
/// drapeau change — c'est ce qui rend la simulation discriminante (aucune
/// situation ne peut passer par accident sur le chemin d'une autre).
class _Scenario {
  /// `false` ⇒ toute requête lève une `ClientException` (panne réseau).
  bool reseau = true;

  /// `true` ⇒ /programme répond HTTP 500 (erreur serveur).
  bool erreurHttp = false;

  /// `true` ⇒ /programme répond 200 avec ZÉRO réunion (journée vide).
  bool journeeVide = false;

  /// `true` ⇒ /programme répond le programme, /participants répond HTTP 500
  /// (réponse PARTIELLE : programme connu, partants inconnus).
  bool participantsEnErreur = false;

  /// Verrou : quand il est posé, la requête attend qu'il soit complété.
  Completer<void>? verrou;

  /// Journal des chemins réellement demandés.
  final List<String> chemins = <String>[];

  late final DateTime maintenant = DateTime.now();

  late final String programme = _programmeDe(<Map<String, Object?>>[
    _reunionJson(1, 'VINCENNES', 'PRIX A04 VINCENNES', 2850, maintenant),
    _reunionJson(2, 'DEAUVILLE', 'PRIX A04 DEAUVILLE', 2100, maintenant),
  ]);

  late final MockClient client = MockClient((http.Request request) async {
    chemins.add(request.url.path);
    final Completer<void>? v = verrou;
    if (v != null) await v.future;

    if (!reseau) {
      throw http.ClientException('réseau coupé (témoin A04)');
    }

    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;

    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (p.contains('participants')) {
      if (participantsEnErreur) {
        return http.Response('erreur participants', 500, headers: entetes);
      }
      return http.Response(_corpsPartants(), 200, headers: entetes);
    }
    if (p.contains('programme')) {
      if (erreurHttp) {
        return http.Response('erreur serveur', 500, headers: entetes);
      }
      if (journeeVide) {
        return http.Response(
          _programmeDe(<Map<String, Object?>>[]),
          200,
          headers: entetes,
        );
      }
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
}

// ─────────────────────────────── Outils de lecture ─────────────────────────

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

bool _contient(WidgetTester tester, String motif) =>
    _textes(tester).any((String t) => t.contains(motif));

bool _loaderRendu(WidgetTester tester) =>
    find.byType(CircularProgressIndicator).evaluate().isNotEmpty;

/// « Aucune course … » — l'absence de course ANNONCÉE à l'écran.
bool _absenceAnnoncee(WidgetTester tester) =>
    _textes(tester).any((String t) => t.contains('Aucune course'));

const String kTitreErreurAccueil = 'Impossible de charger le programme PMU';

bool _titreErreurRendu(WidgetTester tester) =>
    find.text(kTitreErreurAccueil).evaluate().isNotEmpty;

bool _boutonReessayer(WidgetTester tester) =>
    find.text('Réessayer').evaluate().isNotEmpty;

/// La ligne « Prochaines Courses » d'une course (marqueur `🐴` propre à cette
/// section).
bool _ligneRendue(WidgetTester tester, String lieu, String distance) =>
    _textes(tester).any((String t) =>
        t.startsWith('$lieu • $distance • ') && t.contains('🐴'));

// ─────────────────────────────── Harnais ───────────────────────────────────

Future<void> _preparer() async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, double>{
      'forme': 0.25,
      'gains': 0.13,
      'record': 0.10,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
  });
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  CoteTrackerService.instance.arreter();
  await AlertService.instance.recharger();
}

Future<void> _monterAccueil(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 4000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    if (details.toString().contains('overflowed')) return;
    ancien?.call(details);
  };
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _pomper(WidgetTester tester, [int n = 20]) async {
  for (int i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  CoteTrackerService.instance.arreter();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
  // ⚠️ HARNAIS : le cycle de rafraîchissement laisse des tâches de fond
  //    (sauvegarde du cache, enregistrement des pronostics). On pompe la zone
  //    encore quelques images pour les laisser se poser, sans quoi un test
  //    ultérieur hérite d'un cycle encore en vol.
  for (int i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    CoteTrackerService.instance.arreter();
    DataRefreshService.instance.dispose();
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ① CHARGEMENT EN COURS — aucune absence annoncée prématurément
  //
  //  Ce témoin est le PREMIER du fichier et exploite l'état NEUF du service
  //  (`derniereIssue == null`, aucune tentative) : c'est exactement la
  //  situation du démarrage de l'application, entre `runApp()` et la
  //  première tentative réseau. Aucune donnée, aucune information : l'écran
  //  ne doit RIEN annoncer d'autre qu'une attente.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-1 — au montage, sans aucune tentative : indicateur d\'attente, '
      'JAMAIS « Aucune course disponible »', (WidgetTester tester) async {
    await _preparer();
    expect(DataRefreshService.instance.derniereIssue, isNull,
        reason: 'HARNAIS : aucune tentative n\'a encore eu lieu');

    final _Scenario sc = _Scenario();
    await http.runWithClient(() async {
      await _monterAccueil(tester);

      final bool loader = _loaderRendu(tester);
      final bool absence = _absenceAnnoncee(tester);
      final bool titre = _titreErreurRendu(tester);

      debugPrint('[MESURE A04-1] loader=$loader absenceAnnoncee=$absence '
          'titreErreur=$titre');

      expect(absence, isFalse,
          reason: '★ aucune absence de course ne doit être annoncée avant '
              'd\'avoir obtenu la moindre information');
      expect(titre, isFalse,
          reason: '★ aucune tentative n\'a échoué : aucun titre d\'échec');
      expect(loader, isTrue,
          reason: '★ sans donnée et sans info, l\'écran montre une ATTENTE');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ① bis CHARGEMENT EN COURS (réseau en vol)
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-2 — chargement en vol : indicateur rendu, aucune absence annoncée '
      'et aucune erreur affirmée', (WidgetTester tester) async {
    await _preparer();
    final _Scenario sc = _Scenario();
    sc.verrou = Completer<void>();

    await http.runWithClient(() async {
      await _monterAccueil(tester);

      final Future<void> cycle = DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      final bool chargement = DataRefreshService.instance.loading;
      final bool loader = _loaderRendu(tester);
      final bool absence = _absenceAnnoncee(tester);
      final bool titre = _titreErreurRendu(tester);

      debugPrint('[MESURE A04-2] loading=$chargement loader=$loader '
          'absenceAnnoncee=$absence titreErreur=$titre');

      expect(chargement, isTrue, reason: 'HARNAIS : le cycle est bien en vol');
      expect(absence, isFalse,
          reason: '★ pendant le chargement, aucune absence n\'est annoncée');
      expect(titre, isFalse,
          reason: '★ un chargement n\'est pas un échec');
      expect(loader, isTrue,
          reason: '★ un indicateur de chargement est rendu');

      sc.verrou!.complete();
      await cycle;
      await _pomper(tester);

      expect(DataRefreshService.instance.reunions.length, 2,
          reason: 'HARNAIS : le cycle se termine et alimente l\'écran');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ② EXCEPTION RÉSEAU (sans cache) — cause identifiable + réessayer
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-3 — exception réseau sans cache : la CAUSE est nommée, un '
      '« Réessayer » est offert, et jamais une journée sans course',
      (WidgetTester tester) async {
    await _preparer();
    final _Scenario sc = _Scenario();
    sc.reseau = false;

    await http.runWithClient(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      await _pomper(tester);

      final bool titre = _titreErreurRendu(tester);
      final bool cause = _contient(tester, 'Réseau indisponible');
      final bool reessayer = _boutonReessayer(tester);
      final bool absence = _absenceAnnoncee(tester);

      debugPrint('[MESURE A04-3] titre=$titre cause=$cause '
          'reessayer=$reessayer absenceAnnoncee=$absence');

      expect(titre, isTrue, reason: '★ l\'échec est annoncé comme un échec');
      expect(cause, isTrue,
          reason: '★ la CAUSE est identifiable : « Réseau indisponible »');
      expect(reessayer, isTrue,
          reason: '★ un moyen de réessayer est offert');
      expect(absence, isFalse,
          reason: '★ une panne réseau n\'est JAMAIS une journée sans course');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ③ ERREUR HTTP
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-4 — erreur HTTP sans cache : cause distincte du réseau, aucune '
      'confusion avec une journée sans course', (WidgetTester tester) async {
    await _preparer();
    final _Scenario sc = _Scenario();
    sc.erreurHttp = true;

    await http.runWithClient(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      await _pomper(tester);

      final bool titre = _titreErreurRendu(tester);
      final bool cause = _contient(tester, 'Le PMU a répondu par une erreur');
      final bool absence = _absenceAnnoncee(tester);
      final bool reessayer = _boutonReessayer(tester);

      debugPrint('[MESURE A04-4] issue='
          '${DataRefreshService.instance.derniereIssue?.name} titre=$titre '
          'cause=$cause reessayer=$reessayer absenceAnnoncee=$absence');

      expect(DataRefreshService.instance.derniereIssue?.name, 'erreurServeur',
          reason: 'HARNAIS : l\'issue réelle est bien « erreurServeur »');
      expect(titre, isTrue);
      expect(cause, isTrue,
          reason: '★ la cause HTTP est nommée, distincte du réseau');
      expect(reessayer, isTrue);
      expect(absence, isFalse,
          reason: '★ une erreur HTTP n\'est JAMAIS une journée sans course');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ④ RÉPONSE VALIDE SANS COURSE — état vide légitime, aucune fausse erreur
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-5 — réponse valide sans course : « Aucune course disponible » est '
      'légitime et AUCUN titre d\'échec n\'apparaît',
      (WidgetTester tester) async {
    await _preparer();
    final _Scenario sc = _Scenario();
    sc.journeeVide = true;

    await http.runWithClient(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      await _pomper(tester);

      final bool absence = _absenceAnnoncee(tester);
      final bool titre = _titreErreurRendu(tester);
      final String? err = DataRefreshService.instance.lastError;

      debugPrint('[MESURE A04-5] issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'lastError=$err absenceAnnoncee=$absence titreErreur=$titre');

      expect(DataRefreshService.instance.derniereIssue?.name, 'aucuneCourse',
          reason: 'HARNAIS : la source a RÉPONDU, la journée est vide');
      expect(err, isNull,
          reason: '★ une journée vide n\'est pas une erreur');
      expect(absence, isTrue,
          reason: '★ l\'état vide est le seul état affiché');
      expect(titre, isFalse,
          reason: '★ aucune fausse erreur');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ⑤ RÉPONSE PARTIELLE — information disponible conservée, rien d'inventé
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-6 — réponse partielle (programme connu, partants en erreur) : '
      'l\'information disponible est montrée, AUCUNE donnée inventée',
      (WidgetTester tester) async {
    await _preparer();
    final _Scenario sc = _Scenario();
    sc.participantsEnErreur = true;

    await http.runWithClient(() async {
      await _monterAccueil(tester);
      await DataRefreshService.instance.refresh();
      await _pomper(tester);

      final bool issueIncomplet =
          DataRefreshService.instance.derniereIssue?.name == 'incomplet';
      final bool ligneRendue = _ligneRendue(tester, 'VINCENNES', '2850m');
      final bool titre = _titreErreurRendu(tester);
      final bool chevauxInventes = _contient(tester, 'CHEVAL_');

      final int nbPartants = DataRefreshService.instance.reunions
          .expand((r) => r.courses)
          .fold<int>(0, (int s, dynamic c) => s + (c.partants.length as int));

      debugPrint('[MESURE A04-6] issue='
          '${DataRefreshService.instance.derniereIssue?.name} '
          'ligneRendue=$ligneRendue titreErreur=$titre '
          'chevauxInventes=$chevauxInventes nbPartants=$nbPartants');

      expect(issueIncomplet, isTrue,
          reason: 'HARNAIS : programme lu, aucun partant ⇒ issue « incomplet »');
      expect(ligneRendue, isTrue,
          reason: '★ l\'information RÉELLEMENT obtenue (réunion, hippodrome, '
              'distance) reste affichée');
      expect(titre, isFalse,
          reason: '★ un programme partiel n\'est pas un échec');
      expect(nbPartants, 0,
          reason: '★ aucune partant n\'est fabriqué');
      expect(chevauxInventes, isFalse,
          reason: '★ aucun nom de cheval n\'est inventé');

      await _demonter(tester);
    }, () => sc.client);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  ⑥ PANNE AVEC CACHE DISPONIBLE
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets(
      'A04-7 — panne alors que le cache est disponible : données conservées, '
      'IDENTIFIABLES COMME MISES EN CACHE, cause et « Réessayer »',
      (WidgetTester tester) async {
    await _preparer();

    // ── Semis du cache local du jour + relecture par le chemin de PRODUCTION
    //    (`DataRefreshService.init()` → `_chargerCacheLocal()`).
    final String cle = 'cache_reunions_${_fmt(DateTime.now())}';
    final DateTime maintenant = DateTime.now();
    final String jour = _fmt(maintenant);
    // ⚠️ HARNAIS : l'heure de départ est DÉRIVÉE de l'horloge du test, et non
    //    écrite en dur. Une heure figée (« 14:00 ») tombe dans le passé dès
    //    que la suite s'exécute après 14 h 30 : la course sort alors de la
    //    fenêtre de `_prochainesCoursesCouples` (`isAfter(now − 30 min)`) et
    //    n'est plus rendue — le témoin mesurerait la filtration horaire, pas
    //    la conservation des données.
    final String heureDepart = '${maintenant.add(const Duration(hours: 2)).hour}'
        ':${maintenant.add(const Duration(hours: 2)).minute.toString().padLeft(2, '0')}';
    final String cacheJson = jsonEncode(<Map<String, Object?>>[
      <String, Object?>{
        'code': 'R1',
        'lieu': 'VINCENNES',
        'discipline': 'Trot Attelé',
        'date': jour,
        'courses': <Map<String, Object?>>[
          <String, Object?>{
            'num': 1,
            'nom': 'PRIX A04 CACHE',
            'heure': heureDepart,
            'dateStr': jour,
            'distance': '2850',
            'partants': <Map<String, Object?>>[
              <String, Object?>{'num': '7', 'cheval': 'CHEVAL_CACHE_7', 'cote': '2.5'},
            ],
          },
        ],
      },
    ]);

    SharedPreferences.setMockInitialValues(<String, Object>{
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
      cle: cacheJson,
      '${cle}_ts': maintenant.millisecondsSinceEpoch,
    });
    installerDoubleCanalFileNotifs(tester);
    AlertService.instance.reinitialiserChaineFilePourTest();
    ZoneTurfService.viderCachePourResetComplet();
    DataRefreshService.instance.viderMemoirePourResetComplet();
    CoteTrackerService.instance.arreter();
    await IaMemoryService.instance.recharger();
    await AlertService.instance.recharger();

    final _Scenario sc = _Scenario();
    sc.journeeVide = true; // init() ne doit pas écraser le cache

    // ⚠️ HARNAIS : les tâches de fond laissées par les témoins PRÉCÉDENTS vivent
    //    dans LEUR zone FakeAsync. Les attendre depuis `tester.runAsync()` (zone
    //    réelle) ne peut aboutir — FakeAsync n'avance que si l'on `pump`. On les
    //    laisse donc se poser ici par pompage, puis l'attente dans `runAsync`
    //    est BORNÉE : c'est un garde de harnais, aucune assertion n'est
    //    affaiblie (elles portent toutes sur l'état observé après).
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    await tester.runAsync(() => http.runWithClient(() async {
          await DataRefreshService.init();
          await Future<void>.delayed(const Duration(milliseconds: 200));
          await Future.any(<Future<void>>[
            DataRefreshService.instance.attendreTachesEnVol(),
            Future<void>.delayed(const Duration(milliseconds: 800)),
          ]);
        }, () => sc.client));

    expect(DataRefreshService.instance.reunions.length, 1,
        reason: 'HARNAIS : la réunion du cache est en RAM');

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 4000);
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
            ChangeNotifierProvider<AlertService>.value(
                value: AlertService.instance),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      // ── La PANNE : le réseau tombe.
      sc.journeeVide = false;
      sc.reseau = false;
      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);

      final bool donneesConservees = _ligneRendue(tester, 'VINCENNES', '2850m');
      final bool identifieCache = _textes(tester)
          .any((String t) => t.toLowerCase().contains('cache'));
      final bool cause =
          _contient(tester, 'Réseau indisponible');
      final bool reessayer = _boutonReessayer(tester);
      final bool titrePlein = _titreErreurRendu(tester);

      debugPrint('[MESURE A04-7] donneesConservees=$donneesConservees '
          'identifieCache=$identifieCache cause=$cause reessayer=$reessayer '
          'titreErreurPlein=$titrePlein '
          'lastError=${DataRefreshService.instance.lastError}');

      expect(donneesConservees, isTrue,
          reason: '★ les dernières données valides sont CONSERVÉES à l\'écran');
      expect(identifieCache, isTrue,
          reason: '★ elles sont IDENTIFIABLES COMME MISES EN CACHE');
      expect(cause, isTrue,
          reason: '★ la cause de la panne est nommée à l\'écran');
      expect(reessayer, isTrue,
          reason: '★ un moyen de réessayer est offert');
      expect(titrePlein, isFalse,
          reason: '★ le plein écran d\'échec est réservé au cas SANS donnée');

      // ── LE BOUTON « RÉESSAYER » DÉCLENCHE RÉELLEMENT L'ACQUISITION.
      //
      //    Mesure : on compte les requêtes /programme avant et après le
      //    toucher. Le réseau est ENCORE en panne ⇒ la requête part et
      //    échoue : c'est bien une acquisition, pas un simple rafraîchissement
      //    d'affichage.
      int requetesProgramme() => sc.chemins
          .where((String p) => p.contains('programme') &&
              !p.contains('participants'))
          .length;
      final int avant = requetesProgramme();

      final Finder bouton = find.text('Réessayer');
      expect(bouton, findsOneWidget,
          reason: 'HARNAIS : un seul « Réessayer » à l\'écran');

      await tester.tap(bouton, warnIfMissed: false);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await _pomper(tester, 30);

      final int apres = requetesProgramme();
      debugPrint('[MESURE A04-7 bouton] requetesProgramme avant=$avant '
          'apres=$apres');

      expect(apres, greaterThan(avant),
          reason: '★ « Réessayer » déclenche une ACQUISITION réelle '
              '(une requête /programme est émise)');

      // ── ⑦ RETOUR DU RÉSEAU : l'état d'erreur disparaît, les données fraîches
      //    remplacent celles du cache.
      sc.reseau = true;
      await tester.runAsync(() => DataRefreshService.instance.refresh());
      await _pomper(tester, 30);

      final bool erreurRestante = _textes(tester)
          .any((String t) => t.toLowerCase().contains('cache'));
      final bool frais = _ligneRendue(tester, 'DEAUVILLE', '2100m');

      debugPrint('[MESURE A04-7 retour] erreurRestante=$erreurRestante '
          'donneesFraiches=$frais lastError='
          '${DataRefreshService.instance.lastError}');

      expect(DataRefreshService.instance.lastError, isNull,
          reason: '★ le retour du réseau résout réellement l\'état d\'erreur');
      expect(erreurRestante, isFalse,
          reason: '★ le bandeau de cache disparaît puisque la cause est levée');
      expect(frais, isTrue,
          reason: '★ l\'écran est actualisé avec les données fraîches');

      await _demonter(tester);
    }, () => sc.client);
  });
}
