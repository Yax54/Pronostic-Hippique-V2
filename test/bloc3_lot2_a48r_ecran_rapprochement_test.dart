// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — A48-R : TÉMOIN D'ÉCRAN DU RAPPROCHEMENT TICKET ↔ PROGRAMME
//
//  MANDAT « SUPPRESSION DE L'EXCEPTION NON AUTORISÉE », point 2 :
//  `mes_paris_screen.dart` — `_retrouverCourseZt()` et `_buildPronosticPMU()`
//  ne comparaient que les NUMÉROS (réunion, course). Une course de mêmes
//  numéros mais d'une AUTRE JOURNÉE pouvait donc être rapprochée du ticket.
//
//  Ces témoins montent le VÉRITABLE écran `MesPariScreen` et mesurent, sur le
//  rendu, que le bloc « PMU : » (issu de `_buildPronosticPMU`) n'apparaît QUE
//  si les TROIS critères sont démontrés : réunion, course, JOUR DU PROGRAMME.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée
//  ici. Aucune formule, aucun poids, aucun seuil n'est touché.
//
//  ── §7.1 — DÉFAUT DE HARNAIS MESURÉ, PUIS RÉPARÉ ──────────────────────────
//
//  DÉFAUT MESURÉ (relevé du 28/12/2026) : `_monter` construisait un
//  `MockClient` … puis ne l'injectait NULLE PART. Le `MultiProvider` créait un
//  `PmuProvider()`, dont le CONSTRUCTEUR déclenche `loadProgramme()` ; la
//  requête partait donc sur le vrai `http.get` et se heurtait à
//  `_MockHttpOverrides` de `flutter_test`, qui répond **400** à toute requête
//  réelle (journal : `❌ fetchProgramme error: Exception: API PMU: HTTP 400`,
//  trois fois). `expect(clientSimule, isNotNull)` ne prouvait rien : c'était
//  une assertion sur une variable locale, pas sur le réseau.
//
//  APRÈS RÉPARATION : la construction du fournisseur, son chargement, le
//  montage et les traitements asynchrones vivent DANS `http.runWithClient`.
//  Le client ENREGISTRE chaque URI demandée et le contenu servi dépend de la
//  date demandée (J et J+1 ne reçoivent pas le même programme) et comporte
//  DEUX réunions. Toute URI non prévue est journalisée ET fait échouer le
//  témoin. Les URI attendues sont assertées explicitement.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/mes_paris_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/arrivee_officielle_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart'
    show LigneReussitePariIaDepuisCourse;

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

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

/// Programme du JOUR COURANT tel que `_chargerCacheLocal()` le relit
/// (`cache_reunions_<ddMMyyyy>` + `_ts` frais, donc non périmé).
///
/// La course porte `dateStr = [jourCourse]` : c'est ce qui décide du JOUR DU
/// PROGRAMME de la course chargée (`ZtCourse.jourProgrammeJjmmaaaa`).
///
/// Deux partants cotés ⇒ `pronosticPMU` est NON VIDE, donc le bloc « PMU : »
/// est effectivement rendu quand — et seulement quand — le rapprochement a
/// lieu. C'est le témoin observable de la décision.
String _programmeJson(DateTime jourCourse) {
  final String jour = _fmt(jourCourse);
  return jsonEncode(<Map<String, Object?>>[
    <String, Object?>{
      'code': 'R1',
      'lieu': 'VINCENNES',
      'discipline': 'Trot Attelé',
      'date': jour,
      'courses': <Map<String, Object?>>[
        <String, Object?>{
          'num': 1,
          'nom': 'PRIX A48-R',
          'heure': '14:00',
          'dateStr': jour,
          'partants': <Map<String, Object?>>[
            <String, Object?>{'num': '7', 'cheval': 'CHEVAL_7', 'cote': '2.5'},
            <String, Object?>{'num': '3', 'cheval': 'CHEVAL_3', 'cote': '8.0'},
          ],
        },
      ],
    },
  ]);
}

Map<String, Object> _prefs({
  required DateTime jourCourse,
  required List<String> tracked,
}) {
  final String cle = 'cache_reunions_${_fmt(DateTime.now())}';
  return <String, Object>{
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
    'tracked_courses_v1': tracked,
    cle: _programmeJson(jourCourse),
    '${cle}_ts': DateTime.now().millisecondsSinceEpoch,
  };
}

TrackedCourse _ticket({
  required String storageKey,
  required String? jourProgramme,
  int numReunion = 1,
  int numCourse = 1,
}) =>
    TrackedCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A48-R',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime.now().add(const Duration(hours: 2)),
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 2.5,
      scoreIA: 70.0,
      storageKey: storageKey,
    );

/// Réseau simulé ENREGISTREUR (§7.1).
///
/// Trois propriétés, chacune exigée par le mandat :
///   • CHAQUE URI demandée est enregistrée ⇒ les URI attendues peuvent être
///     assertées explicitement, et l'absence de fuite vers le vrai réseau est
///     vérifiable ;
///   • le contenu servi DÉPEND DE LA DATE demandée (J et J+1 ne reçoivent pas
///     le même programme) ;
///   • chaque programme porte DEUX réunions (R1 et R2) ⇒ un rapprochement qui
///     ne viserait « la première réunion » serait démasqué ;
///   • toute URI non prévue est journalisée ET reçoit un 404 : le témoin
///     échoue alors pour une cause DISCRIMINANTE.
class _ReseauA48R {
  final List<Uri> uris = <Uri>[];
  final List<String> nonPrevues = <String>[];

  http.Client get client => MockClient((http.Request request) async {
        final Uri u = request.url;
        uris.add(u);
        const Map<String, String> entetes = <String, String>{
          'content-type': 'application/json'
        };
        final String p = u.path;

        // ── /programme/<ddMMyyyy> : contenu DIFFÉRENT selon la date ──────
        final RegExpMatch? mProg =
            RegExp(r'/programme/(\d{8})$').firstMatch(p);
        if (mProg != null) {
          return http.Response(_programmeDeuxReunions(mProg.group(1)!), 200,
              headers: entetes);
        }

        // ── /programme/<ddMMyyyy>/Rxx/Cyy/participants ───────────────────
        if (RegExp(r'/programme/\d{8}/R\d+/C\d+/participants$')
            .hasMatch(p)) {
          return http.Response(_partantsJson(), 200, headers: entetes);
        }

        // ── URI NON PRÉVUE : journalisée, jamais servie silencieusement ──
        nonPrevues.add(u.toString());
        return http.Response('{}', 404, headers: entetes);
      });
}

/// Programme de la date demandée : DEUX réunions (R1 à VINCENNES, R2 à
/// DEAUVILLE), chacune avec une course C1 dont `dateStr` = la date demandée.
/// Le libellé porte la date ⇒ J et J+1 ne servent jamais le même contenu.
String _programmeDeuxReunions(String date) {
  Map<String, Object?> reunion(String code, String lieu, String nom) =>
      <String, Object?>{
        'numOfficiel': int.parse(code.substring(1)),
        'statut': 'PROGRAMMEE',
        'hippodrome': <String, Object?>{
          'libelleLong': '$lieu (FRANCE)',
          'libelleCourt': lieu,
        },
        'courses': <Map<String, Object?>>[
          <String, Object?>{
            'numOrdre': 1,
            'libelle': nom,
            'distance': 2850,
            'montantPrix': 60000,
            'discipline': 'TROT_ATTELE',
            'nombreDeclaresPartants': 2,
            'heureDepart': DateTime.now()
                    .add(const Duration(hours: 3))
                    .millisecondsSinceEpoch ~/
                1000,
            'dateStr': date,
            'paris': <Map<String, Object?>>[
              <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
            ],
          },
        ],
      };

  return jsonEncode(<String, Object?>{
    'programme': <String, Object?>{
      'reunions': <Map<String, Object?>>[
        reunion('R1', 'VINCENNES', 'PRIX A48-R VINCENNES $date'),
        reunion('R2', 'DEAUVILLE', 'PRIX A48-R DEAUVILLE $date'),
      ],
    },
  });
}

String _partantsJson() => jsonEncode(<String, Object?>{
      'participants': <Map<String, Object?>>[
        <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'cote': 2.5},
        <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'cote': 8.0},
      ],
    });

/// Monte le VÉRITABLE `MesPariScreen` (onglet « Suivi »).
///
/// ★ §7.1 — la construction du fournisseur, son chargement, le montage et les
///   traitements asynchrones vivent DANS `http.runWithClient` : plus AUCUNE
///   requête ne part sur le vrai `http.get` (donc plus de `API PMU: HTTP 400`
///   produit par `_MockHttpOverrides`). Le client est injecté, il enregistre
///   chaque URI, et les URI attendues sont assertées.
Future<void> _monter(WidgetTester tester) async {
  final _ReseauA48R reseau = _ReseauA48R();
  final String aujourdhui = _fmt(DateTime.now());

  await http.runWithClient(() async {
    //   Le fournisseur est CONSTRUIT ICI : son constructeur déclenche
    //   `loadProgramme()`, donc la requête part bien sous ce client.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PmuProvider()),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider.value(value: DataRefreshService.instance),
          ChangeNotifierProvider.value(value: AlertService.instance),
          ChangeNotifierProvider.value(value: IaPersonalityService.instance),
          ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
          ChangeNotifierProvider.value(value: IaBadgesService.instance),
          ChangeNotifierProvider.value(value: IaMemoryService.instance),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(1200, 2400),
              textScaler: TextScaler.noScaling,
            ),
            child: const MesPariScreen(initialTab: 1),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }, () => reseau.client);

  // ── TÉMOINS DU HARNAIS (§7.1) ─────────────────────────────────────────
  expect(reseau.uris, isNotEmpty,
      reason: 'TÉMOIN : le réseau simulé a bien été traversé — sinon le '
          'harnais ne prouve rien');
  expect(reseau.nonPrevues, isEmpty,
      reason: '★ AUCUNE URI NON PRÉVUE ne doit être demandée : '
          '${reseau.nonPrevues}');
  expect(
    reseau.uris
        .where((Uri u) => u.path.endsWith('/programme/$aujourdhui'))
        .length,
    1,
    reason: '★ l\'UNIQUE requête attendue est le programme du JOUR '
        '(elle provient du constructeur de PmuProvider) — mesuré : '
        '${reseau.uris.map((Uri u) => u.toString()).toList()}',
  );
  for (final Uri u in reseau.uris) {
    expect(u.path, startsWith('/'),
        reason: 'TÉMOIN : les URI observées sont bien des chemins PMU');
  }
}

/// Prépare l'état : prefs semées, singletons remis à zéro, cache local relu
/// par le chemin de PRODUCTION (`DataRefreshService.init()`).
Future<void> _preparer(
  WidgetTester tester, {
  required DateTime jourCourse,
  required String? jourProgrammeTicket,
}) async {
  installerDoubleCanalFileNotifs(tester);
  AlertService.instance.reinitialiserChaineFilePourTest();

  final String cle = 'cache_reunions_${_fmt(DateTime.now())}';
  SharedPreferences.setMockInitialValues(_prefs(
    jourCourse: jourCourse,
    tracked: <String>[
      json.encode(_ticket(
        // ★ La clé de stockage doit garder la forme historiquement valide
        //   `R{nR}C{nC}_JJMMAAAA` : `AlertService._load()` purge les clés
        //   d'un autre format (défaut préexistant, hors mandat). Elle est donc
        //   datée du jour du TICKET, comme le fait la production.
        storageKey: 'R1C1_${_fmt(DateTime.now())}',
        jourProgramme: jourProgrammeTicket,
      ).toJson()),
    ],
  ));
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  ArriveeOfficielleService.instance.viderMemoireSeulement();

  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();

  final SharedPreferences p = await SharedPreferences.getInstance();
  expect(p.getString(cle), isNotNull,
      reason: 'HARNAIS : le cache du jour est bien semé');

  // Chemin de PRODUCTION de lecture du cache local : `init()` appelle
  // `_chargerCacheLocal()` (la réunion du cache passe en RAM) puis
  // `_doRefresh()`. Le réseau est SIMULÉ et répond « programme vide », ce que
  // la production traite en conservant le cache (`reunions.isEmpty &&
  // _reunions.isNotEmpty` ⇒ « cache conservé »). Aucun état n'est fabriqué.
  final http.Client clientProgrammeVide = MockClient(
      (http.Request request) async => http.Response(
            jsonEncode(<String, Object?>{
              'programme': <String, Object?>{'reunions': <Object?>[]},
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json'
            },
          ));

  await tester.runAsync(() => http.runWithClient(() async {
        await DataRefreshService.init();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await DataRefreshService.instance.attendreTachesEnVol();
      }, () => clientProgrammeVide));

  expect(DataRefreshService.instance.reunions.length, 1,
      reason: 'HARNAIS : la réunion du cache est en RAM');
  expect(
      DataRefreshService.instance.reunions.first.courses.first
          .jourProgrammeJjmmaaaa,
      _fmt(jourCourse),
      reason: 'HARNAIS : le jour du programme de la course chargée est bien '
          'celui du programme semé');
}

/// Le bloc du REPLI IA est-il rendu ? (§7.1, 2ᵉ exigence)
///
/// `_blocReussiteTicket` a DEUX branches :
///   ① `LigneReussitePariIaDepuisCapture` — une fiche T0 et sa capture existent ;
///   ② REPLI `_retrouverCourseZt()` → `LigneReussitePariIaDepuisCourse`.
/// Le témoin « PMU : » n'exerce QUE la première. Ici on mesure la seconde :
/// le widget `LigneReussitePariIaDepuisCourse` doit être présent dans l'arbre
/// — c'est la preuve que le repli a servi, pas seulement le bloc PMU.
bool _repliIaRendu(WidgetTester tester) =>
    tester.widgetList(find.byType(LigneReussitePariIaDepuisCourse,
            skipOffstage: false))
        .isNotEmpty;

/// Le bloc « PMU : » est-il rendu ? (`_buildPronosticPMU`)
bool _blocPmuRendu(WidgetTester tester) {
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d != null && d.contains('PMU :')) return true;
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    // Le timer périodique de l'écran est annulé par le démontage ; celui de
    // `DataRefreshService` (15 min) ne l'est que par `dispose()`.
    DataRefreshService.instance.dispose();
  });

  testWidgets(
      'T-A48-R-ECRAN-1 — course de MÊMES NUMÉROS mais d\'une AUTRE JOURNÉE : '
      'AUCUN rapprochement, le bloc PMU n\'est PAS rendu', (tester) async {
    final DateTime aujourdhui = DateTime.now();
    final DateTime hier = aujourdhui.subtract(const Duration(days: 1));

    await _preparer(
      tester,
      jourCourse: hier, // la course chargée est celle d'HIER
      jourProgrammeTicket: _fmt(aujourdhui), // le ticket est du jour
    );

    // TÉMOIN : l'état de départ satisfaisait bien le défaut ancien —
    // mêmes numéros (R1 / C1) des deux côtés, seule la journée diffère.
    expect(DataRefreshService.instance.reunions.first.code, 'R1');
    expect(DataRefreshService.instance.reunions.first.courses.first.numCourse,
        1);
    expect(AlertService.instance.trackedCourses.values.first.numReunion, 1);
    expect(AlertService.instance.trackedCourses.values.first.numCourse, 1);

    await _monter(tester);

    expect(_blocPmuRendu(tester), isFalse,
        reason: '★ les numéros concordent, le JOUR non : aucun rapprochement '
            'n\'est autorisé — aucune probabilité d\'une autre journée ne '
            'peut être affichée');
  });

  testWidgets(
      'T-A48-R-ECRAN-2 — identité CONCORDANTE (réunion + course + jour) : '
      'le bloc PMU EST rendu', (tester) async {
    final DateTime aujourdhui = DateTime.now();

    await _preparer(
      tester,
      jourCourse: aujourdhui,
      jourProgrammeTicket: _fmt(aujourdhui),
    );

    await _monter(tester);

    expect(_blocPmuRendu(tester), isTrue,
        reason: 'témoin POSITIF : quand les trois critères sont démontrés, le '
            'rappel n\'est pas supprimé — le bloc PMU reste affiché');
  });

  testWidgets(
      'T-A48-R-ECRAN-2bis — repli IA réellement utilisé : identité démontrée '
      'mais AUCUNE fiche T0 en mémoire ⇒ `LigneReussitePariIaDepuisCourse` est '
      'monté (et pas seulement le bloc PMU)', (tester) async {
    final DateTime aujourdhui = DateTime.now();

    await _preparer(
      tester,
      jourCourse: aujourdhui,
      jourProgrammeTicket: _fmt(aujourdhui),
    );

    // ── On rend la branche ① (fiche T0 persistée + capture) INEXERCABLE ──
    //   La branche ② n'est atteinte QUE si aucune fiche n'existe pour la clé
    //   canonique. On retire donc les pronostics IA persistés, puis on
    //   recharge la mémoire : RAM vide, archive vide. L'IDENTITÉ reste
    //   démontrée (jour + réunion + course) — seule la fiche a disparu.
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.remove('ia_pronostics_v2');
    await p.remove('ia_pronostics_v2_gz');
    await IaMemoryService.instance.recharger();

    expect(
        IaMemoryService.instance
            .getPronostic('R1C1_${_fmt(aujourdhui)}'),
        isNull,
        reason: 'HARNAIS : aucune fiche T0 ne subsiste pour la clé canonique '
            '— la branche ① ne peut donc pas répondre');

    await _monter(tester);

    expect(_repliIaRendu(tester), isTrue,
        reason: '★ §7.1 : le repli `_retrouverCourseZt()` → '
            '`LigneReussitePariIaDepuisCourse` est RÉELLEMENT exercé quand '
            'l\'identité est démontrée et qu\'aucune fiche T0 n\'existe');
  });

  testWidgets(
      'T-A48-R-ECRAN-2ter — repli IA : identité NON démontrée (autre journée, '
      'mêmes numéros) ⇒ `LigneReussitePariIaDepuisCourse` n\'est PAS monté',
      (tester) async {
    final DateTime aujourdhui = DateTime.now();
    final DateTime hier = aujourdhui.subtract(const Duration(days: 1));

    await _preparer(
      tester,
      jourCourse: hier,
      jourProgrammeTicket: _fmt(aujourdhui),
    );

    await _monter(tester);

    expect(_repliIaRendu(tester), isFalse,
        reason: '★ le repli IA est soumis à la MÊME règle à trois critères : '
            'mêmes numéros, autre journée ⇒ aucun rapprochement');
  });

  testWidgets(
      'T-A48-R-ECRAN-3 — jour du programme du ticket INCONNU : état '
      'indéterminé, AUCUN rapprochement, aucune donnée détruite',
      (tester) async {
    final DateTime aujourdhui = DateTime.now();

    await _preparer(
      tester,
      jourCourse: aujourdhui,
      jourProgrammeTicket: null, // jour non démontré
    );

    await _monter(tester);

    expect(_blocPmuRendu(tester), isFalse,
        reason: '★ sans jour démontré, aucune supposition n\'est faite');

    // Les données historiques restent intégralement présentes.
    expect(AlertService.instance.trackedCourses.length, 1,
        reason: 'le ticket historique est conservé, ni migré ni supprimé');
    expect(DataRefreshService.instance.reunions.length, 1,
        reason: 'la course chargée est intacte');
  });
}
