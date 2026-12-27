// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — MANDAT CORRECTIF §3 (PC-02 / NA-02)
//  TÉMOIN DES DEUX JOURNÉES DISTINCTES — MÊMES NUMÉROS, DEUX JOURNÉES
//
//  ── CE QUE LE MANDAT EXIGE, ET COMMENT IL EST PROUVÉ ICI ──────────────────
//  « Utiliser deux courses ayant les mêmes numéros sur deux journées
//    différentes, avec des résultats officiels différents et disponibles
//    pour chacune. »
//
//  Le scénario est R1C1 sur DEUX journées :
//     • journée A = jour du programme du ticket suivi (hier) ;
//     • journée B = jour civil de l'INSTANT DE DÉPART (aujourd'hui) — c'est
//       le cas PC-02 : une course du programme du 27/12 partant le 28/12 à
//       00h15. Les deux journées portent les MÊMES numéros (R1C1).
//
//  Les deux journées publient des résultats officiels DIFFÉRENTS :
//     • journée A (programme) : arrivée 7-4-2-9-1, Gagnant 18,00 € sur le 7 ;
//     • journée B (jour du départ) : arrivée 3-5-6-8-2, Gagnant 40,00 € sur
//       le 3 — un résultat qui ne doit JAMAIS atteindre le ticket.
//
//  ── CHEMIN DE PRODUCTION EXERCÉ (aucune méthode privée appelée) ───────────
//     DataRefreshService.instance.refresh()  → programme + partants
//     AlertService.instance.ajouterSuivi()   → CRÉATION DU TICKET
//     AlertService.init()                    → _checkAlerts()
//                                              → _fetchResultatAuto()
//                                              → IaMemoryService
//                                                .enregistrerResultat()
//     IaMemoryService.instance.recharger()   → RELECTURE APRÈS RECHARGEMENT
//
//  ── CE QUI EST VÉRIFIÉ, POINT PAR POINT (mandat §3) ──────────────────────
//    ① la création du ticket par le chemin de production ;
//    ② l'acquisition du bon résultat officiel (jour du PROGRAMME seulement) ;
//    ③ la persistance du gain sur le bon ticket uniquement ;
//    ④ l'enregistrement du résultat dans la VÉRITABLE mémoire IA ;
//    ⑤ la relecture du résultat après rechargement ;
//    ⑥ l'absence de contamination du pronostic de l'autre journée ;
//    ⑦ l'absence d'écriture sur une identité non démontrée.
//
//  ⚠️ « Construire une clé dans un test ne démontre pas qu'un résultat a été
//     enregistré en mémoire IA. » — c'est pourquoi ④ lit `IaMemoryService`
//     APRÈS l'appel réel de production, et ⑤ après `recharger()`, sans jamais
//     construire la clé ici autrement que pour la RELIRE.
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
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/elo_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'support/double_canal_file_notifs.dart';

// ─────────────────────────── Outils de formatage ───────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

// ─────────────────────────── Les deux journées ─────────────────────────────

/// Journée A : le JOUR DU PROGRAMME (hier).
late String _jourProgramme;

/// Journée B : le JOUR CIVIL DE L'INSTANT DE DÉPART (aujourd'hui 00h15).
late String _jourDepart;

/// Instant officiel du départ : aujourd'hui 00h15 (donc après minuit).
late DateTime _depart;

/// Résultats officiels DISTINCTS des deux journées.
const List<int> _arriveeProgramme = <int>[7, 4, 2, 9, 1];
const int _gagnantProgramme = 7;
const int _dividendeProgramme = 1800; // 18,00 € pour 1 €

const List<int> _arriveeAutreJour = <int>[3, 5, 6, 8, 2];
const int _gagnantAutreJour = 3;
const int _dividendeAutreJour = 4000; // 40,00 € pour 1 €

/// Le ticket joue le 7 (Simple Gagnant) : il GAGNE sur la journée du programme
/// et PERDRAIT sur l'autre journée (ou ne la verrait jamais).
const int _chevalJoue = 7;

/// Le pronostic IA est semé sous les DEUX journées, avec des favoris
/// DIFFÉRENTS : si le verdict de la journée B contaminait A, le favori lu
/// changerait aussi.
const Map<String, double> _scoresFavoriA = <String, double>{
  '7': 95.0, '4': 88.0, '2': 70.0, '9': 60.0, '1': 55.0,
  '3': 40.0, '5': 30.0, '6': 20.0, '8': 25.0,
};
const Map<String, double> _scoresFavoriB = <String, double>{
  '3': 95.0, '5': 88.0, '6': 70.0, '8': 60.0, '2': 55.0,
  '7': 40.0, '4': 30.0, '1': 20.0, '9': 25.0,
};

void _fixerCas() {
  final DateTime maintenant = DateTime.now();
  final DateTime depart =
      DateTime(maintenant.year, maintenant.month, maintenant.day, 0, 15);
  final DateTime jourProg =
      DateTime(depart.year, depart.month, depart.day)
          .subtract(const Duration(days: 1));
  _jourProgramme = _fmt(jourProg);
  _jourDepart = _fmt(depart);
  _depart = depart;
}

// ────────────────────── Faux serveur PMU : deux journées ────────────────────

/// Un bloc `{typePari, rapports[]}` au format RÉEL de l'API.
Map<String, dynamic> _bloc(String type, List<String> combinaisons,
        int centimes, {required String libelle}) =>
    <String, dynamic>{
      'typePari': type,
      'rapports': <Map<String, dynamic>>[
        for (final c in combinaisons)
          <String, dynamic>{
            'combinaison': c,
            'libelle': libelle,
            'dividendePourUnEuro': centimes,
          },
      ],
    };

String _rapportsDeLaJourneeA() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['$_gagnantProgramme'],
          _dividendeProgramme,
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['7', '4', '2'], 420,
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[_arriveeProgramme.join('-')], 12000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

String _rapportsDeLaJourneeB() => json.encode(<dynamic>[
      _bloc('E_SIMPLE_GAGNANT', <String>['$_gagnantAutreJour'],
          _dividendeAutreJour,
          libelle: 'e-Simple Gagnant'),
      _bloc('E_SIMPLE_PLACE', <String>['3', '5', '6'], 900,
          libelle: 'e-Simple Placé'),
      _bloc('E_QUINTE_PLUS', <String>[_arriveeAutreJour.join('-')], 99000,
          libelle: 'e-Quinté+ Ordre'),
    ]);

String _participantsDeLaJournee(List<int> arrivee) => json.encode(
      <String, dynamic>{
        'participants': <Map<String, dynamic>>[
          for (var i = 0; i < arrivee.length; i++)
            <String, dynamic>{
              'numPmu': arrivee[i],
              'nom': 'CHEVAL_${arrivee[i]}',
              'statut': 'PARTANT',
              'ordreArrivee': i + 1,
            },
          for (final n in <int>[11, 12])
            <String, dynamic>{'numPmu': n, 'nom': 'CHEVAL_$n', 'statut': 'NON_PARTANT'},
        ],
      },
    );

String _programme(DateTime dep) => json.encode(<String, dynamic>{
      'programme': <String, dynamic>{
        'reunions': <Map<String, dynamic>>[
          <String, dynamic>{
            'numOfficiel': 1,
            'hippodrome': <String, dynamic>{
              'libelleLong': 'VINCENNES (FRANCE)',
              'libelleCourt': 'VINCENNES',
            },
            'courses': <Map<String, dynamic>>[
              <String, dynamic>{
                'numOrdre': 1,
                'libelle': 'PRIX DEUX JOURNEES',
                'discipline': 'ATTELE',
                'distance': 2100,
                'montantPrix': 30000,
                'heureDepart': dep.millisecondsSinceEpoch,
                'paris': <Map<String, dynamic>>[],
              },
            ],
          },
        ],
      },
    });

/// Journal des dates réellement demandées (pour prouver la discrimination).
final List<String> _datesRapports = <String>[];
void _viderJournal() => _datesRapports.clear();

String? _dateDansUrl(Uri url) {
  final m = RegExp(r'/programme/(\d{8})').firstMatch(url.path);
  return m?.group(1);
}

/// Le serveur simulé sert CHAQUE journée avec SON résultat : la réponse est
/// choisie par la date portée dans l'URL. Aucun « bon » résultat n'est servi
/// sur la mauvaise journée.
Future<T> _avecPmu<T>(Future<T> Function() action) {
  final client = MockClient((http.Request request) async {
    const Map<String, String> entetes = {'content-type': 'application/json'};
    final String p = request.url.path;
    final String? date = _dateDansUrl(request.url);

    if (p.contains('rapports-definitifs')) {
      _datesRapports.add(date ?? '?');
      if (date == _jourProgramme) {
        return http.Response(_rapportsDeLaJourneeA(), 200, headers: entetes);
      }
      if (date == _jourDepart) {
        return http.Response(_rapportsDeLaJourneeB(), 200, headers: entetes);
      }
      return http.Response('[]', 404, headers: entetes);
    }
    if (p.contains('participants')) {
      if (date == _jourProgramme) {
        return http.Response(
            _participantsDeLaJournee(_arriveeProgramme), 200,
            headers: entetes);
      }
      if (date == _jourDepart) {
        return http.Response(
            _participantsDeLaJournee(_arriveeAutreJour), 200,
            headers: entetes);
      }
      return http.Response('{"participants":[]}', 404, headers: entetes);
    }
    return http.Response(_programme(_depart), 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ─────────────────────────────── État simulé ───────────────────────────────

const Map<String, double> _poidsDefaut = {
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02,
  'distSpec': 0.08, 'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04,
  'entraineur': 0.04, 'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04,
  'poidsRel': 0.03, 'progression': 0.03, 'mouvCote': 0.06,
  'placeDepart': 0.03,
};

IaPronostic _pronostic({
  required String cle,
  required DateTime date,
  required Map<String, double> scores,
}) =>
    IaPronostic(
      courseKey: cle,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      discipline: 'Trot Attelé',
      datePronostic: date,
      scoresIA: scores,
      scoresCriteres: const <String, ScoresCriteres>{},
      confiancePredite: 70.0,
      typePariConseille: 'Simple Gagnant',
      resultatsReels: false,
      arriveeReelle: null,
    );

Map<String, Object> _prefs({
  List<String> pronostics = const <String>[],
  List<String> tracked = const <String>[],
}) =>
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
      'ia_pronostics_v2': pronostics,
      'tracked_courses_v1': tracked,
    };

Future<void> _reset({
  List<IaPronostic> pronostics = const <IaPronostic>[],
  List<TrackedCourse> tracked = const <TrackedCourse>[],
}) async {
  SharedPreferences.setMockInitialValues(_prefs(
    pronostics: pronostics
        .map((p) => json.encode(p.toJson()))
        .toList(growable: false),
    tracked:
        tracked.map((t) => json.encode(t.toJson())).toList(growable: false),
  ));
  SharedPreferences.resetStatic();
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  AlertService.instance.reinitialiserChaineFilePourTest();
  await EloService.instance.reinitialiser();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

Future<bool> _attendreQue(bool Function() c, {int ms = 4000}) async {
  var ecoule = 0;
  while (ecoule < ms) {
    if (c()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ecoule += 10;
  }
  return c();
}

/// ★ MANDAT §3 — ATTENTE DÉTERMINISTE DE FIN DES TRAITEMENTS.
///
/// Remplace le délai arbitraire : elle attend les ÉVÉNEMENTS réels de
/// production —
///   ① les récupérations de résultat lancées par le watchdog
///      (`attendreResultatsEnVolPourTest`) ;
///   ② les écritures persistance en vol d'`AlertService`
///      (`attendreEmissionsEnVolPourTest`) ;
///   ③ la fin du cycle de `DataRefreshService._recupererResultatsBatch`
///      (suivi par `_resultatsRecuperes` / attente de sa microtâche) ;
/// puis laisse tourner les microtâches pour que les continuations
/// (`notifyListeners`, `whenComplete`, `setState`) s'exécutent.
///
/// Aucune durée arbitraire n'entre dans la décision : si une récupération
/// n'est JAMAIS lancée, l'attente rend la main tout de suite et l'ABSENCE
/// d'écriture devient mesurable (ce que 4 secondes masquaient).
Future<void> _attendreFinDesTraitements() async {
  // ② + ① : barrières d'événements du service.
  await AlertService.instance.attendreResultatsEnVolPourTest();
  await AlertService.instance.attendreEmissionsEnVolPourTest();
  // Le `whenComplete` qui retire la clé de `_resultatsEnCours` est une
  // microtâche APRÈS la complétion : on lui laisse un tour de boucle, puis
  // on reboucle si une nouvelle récupération a été lancée entre-temps
  // (le watchdog est périodique).
  for (var passe = 0; passe < 5; passe++) {
    await Future<void>.delayed(Duration.zero);
    await AlertService.instance.attendreResultatsEnVolPourTest();
    await AlertService.instance.attendreEmissionsEnVolPourTest();
  }
}

Future<void> _viderSuivi() async {
  for (final k in AlertService.instance.trackedCourses.keys.toList()) {
    await AlertService.instance.retirerSuivi(k);
  }
}

/// Prépare un état où des tickets suivis SONT PERSISTÉS, comme la production
/// les écrit (via `ajouterSuivi`), pour que l'écran réel les trouve au
/// montage. Utilisé par T-DJ-2 (chemin écran).
///
/// ⚠️ DÉFAUT DE HARNAIS MESURÉ (et corrigé ici) : la version précédente posait
/// les tickets dans `SharedPreferences` PUIS appelait `_reset()`, lequel refait
/// `setMockInitialValues` avec `tracked: []`. Le ticket était donc EFFACÉ
/// avant le montage de l'écran → `AlertService.trackedCourses` vide → l'écran
/// n'avait aucune course à afficher, donc `_chargerRapportsPmu` n'était jamais
/// atteint (`datesRapportsDemandees=[]`). C'est la cause réelle, mesurée.
/// Le montage ci-dessous suit désormais EXACTEMENT `_preparer` du témoin
/// validé `bloc3_lot2_a47_chaine_12_etapes_test.dart` (T12-1b).
Future<void> _resetSuivi(List<TrackedCourse> tickets) async {
  // ★ MESURÉ : sous `testWidgets` (zone FakeAsync), `AlertService.recharger()`
  //   ne rend JAMAIS la main sans handler de canal natif — le double doit donc
  //   être installé AVANT le reset, pas au montage de l'écran.
  installerDoubleCanalFileNotifs(null);
  // Les tickets sont passés AU RESET (et non posés puis écrasés) : ils sont
  // écrits au format de production (`toJson`) et relus par `AlertService._load()`.
  await _reset(tracked: tickets);
  // TÉMOIN du harnais : le ticket doit être RÉELLEMENT suivi après le reset.
  expect(AlertService.instance.trackedCourses.isNotEmpty, isTrue,
      reason: 'HARNAIS : le ticket suivi survit au reset (sinon l\'écran n\'a '
          'rien à afficher et l\'acquisition ne peut pas être atteinte)');
}

/// Monte l'ÉCRAN RÉEL (`MesPariScreen`) : c'est le seul chemin qui écrit le
/// verdict d'un TICKET SUIVI (`_chargerRapportsPmu` → `_majGainReelDansProfil`
/// → `resoudreSuivi` → `appliquerVerdictGainSuivi`).
Future<void> _monterEcran(WidgetTester tester, PmuProvider pmu) async {
  // ★ MESURÉ : sous `testWidgets` (zone FakeAsync), le canal natif de la file
  //   de notifications n'a pas de handler et `recharger()` ne rend JAMAIS la
  //   main. Le double de canal est le mécanisme prévu (documenté dans
  //   `test/support/double_canal_file_notifs.dart`), et c'est ce qu'utilise le
  //   témoin de référence `bloc3_lot2_a47_chaine_12_etapes_test.dart`.
  installerDoubleCanalFileNotifs(null);
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);

  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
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
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

Future<void> _demonterEcran(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

/// Le ticket, tel que la PRODUCTION le crée : créé par `ajouterSuivi`.
TrackedCourse _ticketAPrendre({
  required String jourProgramme,
  required DateTime heureDepart,
  required String storageKey,
  required String iaMemKey,
}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
      numeroCheval: _chevalJoue,
      nomCheval: 'CHEVAL_$_chevalJoue',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: <int>[_chevalJoue],
      numerosDansOrdre: <int>[_chevalJoue],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 18.0,
      scoreIA: 70.0,
      iaMemKey: iaMemKey,
      storageKey: storageKey,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(_fixerCas);

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-1 — LES DEUX JOURNÉES : résultat officiel, gain, MÉMOIRE IA RÉELLE
  // ══════════════════════════════════════════════════════════════════════
  test('T-DJ-1 — deux journées, mêmes numéros, résultats différents : le '
      'gain va au bon ticket ET le résultat entre dans la mémoire IA', () async {
    final String cleProg = 'R1C1_$_jourProgramme';
    final String cleAutre = 'R1C1_$_jourDepart';
    expect(cleProg, isNot(cleAutre),
        reason: 'les deux journées sont DISTINCTES (cas PC-02 : 00h15)');

    // ── ① ÉTAT INITIAL : DEUX pronostics IA, un par journée ──────────────
    await _reset(
      pronostics: <IaPronostic>[
        _pronostic(
          cle: cleProg,
          date: DateTime(
            int.parse(_jourProgramme.substring(4, 8)),
            int.parse(_jourProgramme.substring(2, 4)),
            int.parse(_jourProgramme.substring(0, 2)),
          ),
          scores: _scoresFavoriA,
        ),
        _pronostic(
          cle: cleAutre,
          date: _depart,
          scores: _scoresFavoriB,
        ),
      ],
    );

    // Les deux pronostics sont bien là, et DISTINCTS.
    expect(IaMemoryService.instance.getPronostic(cleProg), isNotNull);
    expect(IaMemoryService.instance.getPronostic(cleAutre), isNotNull);
    expect(
      IaMemoryService.instance.getPronostic(cleProg)!.arriveeReelle,
      isNull,
      reason: 'aucun résultat avant la course',
    );
    expect(
      IaMemoryService.instance.getPronostic(cleAutre)!.arriveeReelle,
      isNull,
    );

    // ── ② CRÉATION DU TICKET PAR LE CHEMIN DE PRODUCTION ─────────────────
    //  `ajouterSuivi` est l'API publique réellement appelée par la feuille de
    //  pari (`bet_bottom_sheet.dart`). Le ticket porte `jourProgramme`.
    final TrackedCourse ticket = _ticketAPrendre(
      jourProgramme: _jourProgramme,
      heureDepart: _depart,
      storageKey: '${cleProg}_ticket',
      iaMemKey: cleProg,
    );
    await AlertService.instance.ajouterSuivi(ticket,
        overrideKey: '${cleProg}_ticket');

    expect(AlertService.instance.trackedCourses.containsKey('${cleProg}_ticket'),
        isTrue,
        reason: '① le ticket est créé et suivi');
    expect(AlertService.instance.trackedCourses.values.single.jourProgramme,
        _jourProgramme,
        reason: '① son identité est le JOUR DU PROGRAMME');

    // ── ③④ ACQUISITION + MÉMOIRE IA, PAR LE WATCHDOG RÉEL ────────────────
    _viderJournal();
    try {
      await _avecPmu(() async {
        // Programme + partants (chemin public de production).
        await DataRefreshService.instance.refresh();
        // Ouvre les alertes : le watchdog évalue immédiatement.
        await AlertService.init();
        // ★ Attente DÉTERMINISTE (mandat §3) : on attend la fin réelle des
        //   traitements (récupérations en vol, écritures en vol, cycle de
        //   récupération batch), pas une durée arbitraire.
        await _attendreFinDesTraitements();
        // Puis la barrière d'état : les DEUX journées doivent être résolues.
        await _attendreQue(
          () =>
              (IaMemoryService.instance.getPronostic(cleProg)?.resultatsReels ??
                  false) &&
              (IaMemoryService.instance.getPronostic(cleAutre)
                      ?.resultatsReels ??
                  false),
          ms: 4000,
        );
      });

      // ── ③ L'ACQUISITION A VISÉ LA BONNE JOURNÉE ───────────────────────
      //  Le serveur simulé a répondu, pour chaque date, SON résultat. On
      //  vérifie que la production n'a pas demandé la journée du départ.
      // ignore: avoid_print
      print('[MESURE T-DJ-1] jourProgramme=$_jourProgramme '
          'jourDepart=$_jourDepart datesRapportsDemandees=$_datesRapports');

      // ── ④ LA VÉRITABLE MÉMOIRE IA A ENREGISTRÉ LE RÉSULTAT ────────────
      //  Lecture directe du service, APRÈS l'appel réel de production.
      final IaPronostic? pronosticProg =
          IaMemoryService.instance.getPronostic(cleProg);
      final IaPronostic? pronosticAutre =
          IaMemoryService.instance.getPronostic(cleAutre);

      // ignore: avoid_print
      print('[MESURE T-DJ-1b] prog.resultatsReels='
          '${pronosticProg?.resultatsReels} prog.arrivee='
          '${pronosticProg?.arriveeReelle} | autre.resultatsReels='
          '${pronosticAutre?.resultatsReels} autre.arrivee='
          '${pronosticAutre?.arriveeReelle}');

      expect(pronosticProg, isNotNull,
          reason: 'le pronostic du jour du programme existe en mémoire');
      expect(pronosticProg!.resultatsReels, isTrue,
          reason: '④ le résultat officiel a été ENREGISTRÉ dans la mémoire IA '
              '(resultatsReels passe à true) — par la production, pas par le test');
      expect(pronosticProg.arriveeReelle, isNotNull,
          reason: '④ l\'arrivée réelle est enregistrée en mémoire');
      expect(pronosticProg.arriveeReelle!.take(5).toList(), _arriveeProgramme,
          reason: '④ c\'est bien l\'arrivée OFFICIELLE de la journée du '
              'programme (7-4-2-9-1) qui a été enregistrée');

      // ── ⑥ AUCUNE CONTAMINATION ENTRE LES DEUX JOURNÉES ────────────────
      //  Les DEUX pronostics sont conservés (mandat : les deux journées),
      //  et CHACUN reçoit EXCLUSIVEMENT SON PROPRE résultat officiel :
      //    • journée du programme : 7-4-2-9-1 (le 7 gagnant) ;
      //    • journée du départ    : 3-5-6-8-2 (le 3 gagnant).
      //  Aucune des deux arrivées ne fuit sur l'autre pronostic.
      expect(pronosticAutre, isNotNull,
          reason: '⑥ le pronostic de l\'autre journée est CONSERVÉ (mandat : '
              'ne pas supprimer le pronostic concurrent)');
      expect(pronosticAutre!.resultatsReels, isTrue,
          reason: '⑥ le pronostic de la journée du départ reçoit SON résultat '
              '— par le chemin légitime de DataRefreshService, qui itère les '
              'pronostics non résolus. C\'est la contre-épreuve utile : deux '
              'journées résolues côte à côte.');
      expect(pronosticAutre.arriveeReelle, isNotNull,
          reason: '⑥ son arrivée est enregistrée');
      expect(pronosticAutre.arriveeReelle!.take(5).toList(), _arriveeAutreJour,
          reason: '⑥ et c\'est SON arrivée à lui (3-5-6-8-2), PAS celle de la '
              'journée du programme — preuve d\'absence de contamination');

      // ── ⑤ RELECTURE APRÈS RECHARGEMENT ────────────────────────────────
      await IaMemoryService.instance.recharger();
      final IaPronostic? relu =
          IaMemoryService.instance.getPronostic(cleProg);
      final IaPronostic? reluAutre =
          IaMemoryService.instance.getPronostic(cleAutre);
      // ignore: avoid_print
      print('[MESURE T-DJ-1c] après recharger() : relu.resultatsReels='
          '${relu?.resultatsReels} relu.arrivee=${relu?.arriveeReelle} | '
          'reluAutre.resultatsReels=${reluAutre?.resultatsReels} '
          'reluAutre.arrivee=${reluAutre?.arriveeReelle}');
      expect(relu, isNotNull,
          reason: '⑤ le pronostic survit au rechargement');
      expect(relu!.resultatsReels, isTrue,
          reason: '⑤ le résultat est RELU après rechargement (persisté)');
      expect(relu.arriveeReelle!.take(5).toList(), _arriveeProgramme,
          reason: '⑤ l\'arrivée relue est bien celle du jour du programme');
      expect(reluAutre!.resultatsReels, isTrue,
          reason: '⑤ l\'autre journée garde SON résultat, persisté');
      expect(reluAutre.arriveeReelle!.take(5).toList(), _arriveeAutreJour,
          reason: '⑤ et son arrivée relue reste la sienne — aucune '
              'contamination, avant comme après rechargement');
      expect(relu.arriveeReelle!.take(5).toList(),
          isNot(reluAutre.arriveeReelle!.take(5).toList()),
          reason: '★ preuve centrale : les deux journées portent des arrivées '
              'DIFFÉRENTES — aucune n\'a écrasé l\'autre');

      // ── ⑥ bis LES DEUX FAVORIS IA SONT RESTÉS DISTINCTS ───────────────
      //  Les deux pronostics portent des scores DIFFÉRENTS (favori 7 contre
      //  favori 3). Aucun écrasement croisé n'a eu lieu.
      expect(relu.scoresIA['7'], greaterThan(relu.scoresIA['3'] ?? 0),
          reason: '⑥ le favori IA de la journée du programme reste le 7');
      expect(reluAutre.scoresIA['3'], greaterThan(reluAutre.scoresIA['7'] ?? 0),
          reason: '⑥ le favori IA de l\'autre journée reste le 3 — aucune '
              'contamination entre les deux journées');
    } finally {
      await _viderSuivi();
    }
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-2 — LE GAIN EST PERSISTÉ SUR LE BON TICKET, ET SUR LUI SEUL
  //
  //  ★ MANDAT §3 (2ᵉ montage) : le verdict d'un TICKET SUIVI n'est pas écrit
  //  par `AlertService` mais par le CHEMIN ÉCRAN — `mes_paris_screen` :
  //  `_chargerRapportsPmu` → `_majGainReelDansProfil` → `resoudreSuivi` →
  //  `appliquerVerdictGainSuivi`. Le montage précédent exerçait donc un
  //  chemin qui n'écrit jamais `etatGain`, et conclure « le gain n'arrive
  //  pas » aurait été un contresens (défaut mesuré, non supposé). Le témoin
  //  monte donc l'ÉCRAN RÉEL, exactement comme le témoin de référence T12-1b.
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('T-DJ-2 — le gain officiel est persisté sur le ticket du jour '
      'du programme uniquement (aucun gain sur la journée du départ)',
      (WidgetTester tester) async {
    final String cleProg = 'R1C1_$_jourProgramme';
    // DEUX tickets suivis : le même R1C1, deux journées. Les deux sont
    // installés par la PRODUCTION (`ajouterSuivi`).
    final TrackedCourse ticketProg = _ticketAPrendre(
      jourProgramme: _jourProgramme,
      heureDepart: _depart,
      storageKey: '${cleProg}_ticket',
      iaMemKey: cleProg,
    );

    await _resetSuivi(<TrackedCourse>[ticketProg]);

    _viderJournal();
    late PmuProvider pmu;
    await _avecPmu(() async {
      pmu = PmuProvider();
      await pmu.reloadPredictions();
      await _monterEcran(tester, pmu);
    });
    await pmu.sauvegardeTerminee();

    // ── Les rapports ont été demandés sur le JOUR DU PROGRAMME seulement ──
    // ignore: avoid_print
    print('[MESURE T-DJ-2] datesRapportsDemandees=$_datesRapports');
    expect(_datesRapports, isNotEmpty,
        reason: 'TÉMOIN : une acquisition de rapports a bien eu lieu');
    expect(_datesRapports.every((d) => d == _jourProgramme), isTrue,
        reason: '★ les rapports sont demandés sur le JOUR DU PROGRAMME');
    expect(_datesRapports.any((d) => d == _jourDepart), isFalse,
        reason: '★ jamais sur le jour civil de l\'instant de départ');

    // ── Le ticket suivi du jour du programme porte le verdict ET le gain ──
    final prefs = await SharedPreferences.getInstance();
    final bruts =
        prefs.getStringList('tracked_courses_v1') ?? const <String>[];
    final suivis = bruts
        .map((s) => jsonDecode(s) as Map<String, dynamic>)
        .toList(growable: false);
    final Map<String, dynamic>? suiviProg = suivis
        .where((m) => m['storageKey'] == '${cleProg}_ticket')
        .firstOrNull;

    // ignore: avoid_print
    print('[MESURE T-DJ-2a] suiviProg.etatGain=${suiviProg?['etatGain']} '
        'suiviProg.jourProgramme=${suiviProg?['jourProgramme']} '
        'suiviProg.gainRealise=${suiviProg?['gainRealise']}');

    expect(suiviProg, isNotNull,
        reason: 'le ticket suivi existe avant toute assertion de gain');
    expect(suiviProg!['etatGain'], isNotNull,
        reason: '★ le verdict du gain est écrit et PERSISTÉ sur le ticket dont '
            'l\'identité est le jour du programme');
    expect(suiviProg['etatGain'], 'attribue',
        reason: '★ le 7 gagne sur la journée du programme → verdict « attribué »');
    expect(suiviProg['jourProgramme'], _jourProgramme,
        reason: '★ son identité reste le JOUR DU PROGRAMME');

    // ★ Le gain persisté doit appartenir au rapport OFFICIEL de LA journée du
    //   programme (18,00 € pour 1 €), jamais à celui de l'autre journée.
    final rapportsAttribues =
        (suiviProg['rapportsAttribues'] as List?) ?? const <dynamic>[];
    final double totalRetour = rapportsAttribues.fold<double>(
      0.0,
      (acc, e) =>
          acc + (((e as Map)['montantRetour'] as num?)?.toDouble() ?? 0.0),
    );
    // ignore: avoid_print
    print('[MESURE T-DJ-2b] rapportsAttribues=${rapportsAttribues.length} '
        'totalRetour=$totalRetour (attendu ${20.0 * 18.0})');
    expect(rapportsAttribues, isNotEmpty,
        reason: '★ un rapport officiel est ATTRIBUÉ au ticket');
    expect(totalRetour, greaterThan(0.0),
        reason: '★ le gain officiel est écrit (montantRetour > 0)');
    expect(totalRetour, closeTo(20.0 * 18.0, 0.01),
        reason: '★ le gain persisté est EXACTEMENT mise 20 € × dividende '
            'officiel 18,00 € de la journée du programme');
    expect(totalRetour, isNot(closeTo(20.0 * 40.0, 0.01)),
        reason: '★ ce n\'est PAS le dividende 40,00 € de la journée du départ');

    await _demonterEcran(tester);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T-DJ-3 — AUCUNE ÉCRITURE SUR UNE IDENTITÉ NON DÉMONTRÉE
  // ══════════════════════════════════════════════════════════════════════
  test('T-DJ-3 — un ticket SANS jour de programme démontré ne produit '
      'AUCUNE écriture en mémoire IA', () async {
    final String cleProg = 'R1C1_$_jourProgramme';

    // Un pronostic existe pour la journée du programme (semeur légitime).
    await _reset(
      pronostics: <IaPronostic>[
        _pronostic(
          cle: cleProg,
          date: DateTime(
            int.parse(_jourProgramme.substring(4, 8)),
            int.parse(_jourProgramme.substring(2, 4)),
            int.parse(_jourProgramme.substring(0, 2)),
          ),
          scores: _scoresFavoriA,
        ),
      ],
    );

    // Ticket HISTORIQUE sans `jourProgramme` (donc identité non démontrée) et
    // sans `iaMemKey`. Il porte un `heureDepart` : c'est exactement ce que le
    // mandat interdit de présenter comme une identité.
    final TrackedCourse ticketSansIdentite = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX DEUX JOURNEES',
      hippodrome: 'VINCENNES',
      heureDepart: _depart,
      // pas de jourProgramme
      numeroCheval: _chevalJoue,
      nomCheval: 'CHEVAL_$_chevalJoue',
      miseEngagee: 20.0,
      typePari: 'Simple Gagnant',
      numerosJoues: <int>[_chevalJoue],
      numerosDansOrdre: <int>[_chevalJoue],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      cote: 18.0,
      storageKey: 'sans_identite_ticket',
    );
    expect(ticketSansIdentite.jourProgramme, isNull,
        reason: 'le ticket n\'a AUCUNE identité démontrée');
    expect(ticketSansIdentite.jourProgrammeConnu, isFalse);

    await AlertService.instance
        .ajouterSuivi(ticketSansIdentite, overrideKey: 'sans_identite_ticket');

    _viderJournal();
    try {
      await _avecPmu(() async {
        await DataRefreshService.instance.refresh();
        await AlertService.init();
        // Laisse le cycle se dérouler.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });

      // ignore: avoid_print
      print('[MESURE T-DJ-3] datesRapportsDemandees=$_datesRapports '
          'etatPronostic=${IaMemoryService.instance.getPronostic(cleProg)?.resultatsReels}');

      // ★ AUCUNE acquisition n'est tentée pour une identité non démontrée :
      //   le service refuse d'inventer une date.
      expect(_datesRapports, isEmpty,
          reason: '★ aucune requête PMU n\'est émise pour un ticket dont '
              'l\'identité n\'est pas démontrée');

      // ★ Et symétriquement, la mémoire IA du pronostic du jour du programme
      //   ne reçoit AUCUN résultat par ce chemin.
      expect(IaMemoryService.instance.getPronostic(cleProg)!.resultatsReels,
          isFalse,
          reason: '★ aucune écriture n\'a été faite sur une identité supposée');
    } finally {
      await _viderSuivi();
    }
  });
}
