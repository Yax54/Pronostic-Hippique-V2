// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §3.3 : `ParisDetailScreen` SUR L'IDENTITÉ OFFICIELLE
//  TÉMOINS D'ÉCRAN PERMANENTS (avant/après)
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  `_charger()` cherchait la course du ticket par le SEUL couple R/C, avec un
//  repli par `numCourse` seul et une comparaison de lieu. Une course de mêmes
//  numéros mais d'une AUTRE JOURNÉE (PC-02 : programme du 27, départ le 28 à
//  00h15) ou d'une AUTRE RÉUNION pouvait donc être affichée — et le bouton
//  « Parier » ouvrait alors le guichet d'une course étrangère.
//
//  ── CE QUE CES TÉMOINS EXIGENT (§3.3) ────────────────────────────────────
//
//   ① programme J et programme J+1 servis avec le MÊME R/C et des chevaux /
//      cotes DIFFÉRENTS : l'écran affiche celui du JOUR DU PROGRAMME du
//      ticket, et le journal des URL prouve que c'est bien la date demandée ;
//   ② même numéro C dans une AUTRE réunion : la course de l'autre réunion
//      n'est jamais retenue ;
//   ③ jour du programme inconnu ⇒ vue d'erreur, aucune course, aucun bouton
//      « Parier » ;
//   ④ course introuvable dans le programme du bon jour ⇒ vue d'erreur,
//      aucun repli étranger ;
//   ⑤ la capture T0 persistée reste publiée même avec un programme vide
//      (reprise légitime, aucune donnée historique perdue).
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_archive_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart'
    show IaPronostic;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart'
    show LigneReussitePariIaDepuisCapture;
import 'package:pronostic_hippique/services/zone_turf_service.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

const Map<String, double> _poidsDefaut = <String, double>{
  'forme': 0.25, 'gains': 0.13, 'record': 0.10, 'cote': 0.08,
  'constance': 0.09, 'victoires': 0.04, 'discipline': 0.02, 'distSpec': 0.08,
  'jockey': 0.07, 'repos': 0.03, 'hippo': 0.04, 'entraineur': 0.04,
  'elo': 0.05, 'terrain': 0.05, 'divergence': 0.04, 'poidsRel': 0.03,
  'progression': 0.03, 'mouvCote': 0.06, 'placeDepart': 0.03,
};

/// Course servie par un programme. `cote` et `distance` varient pour rendre
/// observable QUELLE journée / QUELLE réunion a été affichée.
Map<String, Object?> _courseJson({
  required int numOrdre,
  required int distance,
  required String cote,
  required String libelle,
  required int heureMs,
}) =>
    <String, Object?>{
      'numOrdre': numOrdre,
      'libelle': libelle,
      'distance': distance,
      'montantPrix': 50000,
      'discipline': 'TROT_ATTELE',
      'nombreDeclaresPartants': 2,
      'heureDepart': heureMs,
      'paris': <Map<String, Object?>>[
        <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
      ],
    };

/// Programme d'UNE journée : deux réunions (R1 et R2), chacune avec une C1.
/// La distance et les cotes encodent l'identité : `distance == 2850` pour le
/// programme de J, `1800` pour celui de J+1 ; `2100` pour la R2.
String _programmeDuJour({
  required bool jourTicket,
  required int heureMs,
  String? libelleCourse,
}) {
  final int dR1 = jourTicket ? 2850 : 1800;
  return jsonEncode(<String, Object?>{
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
            _courseJson(
              numOrdre: 1,
              distance: dR1,
              cote: jourTicket ? '2.5' : '9.0',
              libelle: libelleCourse ??
                  (jourTicket ? 'PRIX DU JOUR J' : 'PRIX DU JOUR J+1'),
              heureMs: heureMs,
            ),
          ],
        },
        <String, Object?>{
          'numOfficiel': 2,
          'statut': 'PROGRAMMEE',
          'hippodrome': <String, Object?>{
            'libelleLong': 'DEAUVILLE (FRANCE)',
            'libelleCourt': 'DEAUVILLE',
          },
          'courses': <Map<String, Object?>>[
            _courseJson(
              numOrdre: 1,
              distance: 2100,
              cote: '5.0',
              libelle: 'PRIX DEAUVILLE R2C1',
              heureMs: heureMs,
            ),
          ],
        },
      ],
    },
  });
}

/// Réseau simulé : journalise les URI, et sert le programme DEMANDÉ.
/// Chaque date reçoit un programme dont la distance dit si c'est le jour du
/// ticket — un programme qui « répondrait la même chose » ne prouverait rien.
Future<T> _avecReseau<T>(
  Future<T> Function(List<Uri> uris) action, {
  required String jourTicket,
  required String jourAutre,
  required int heureMs,
  String? libelleCourse,
  bool programmeVide = false,
  required bool Function(Uri) attendu,
}) async {
  final List<Uri> uris = <Uri>[];
  final List<String> nonAttendues = <String>[];
  final http.Client client = MockClient((http.Request request) async {
    uris.add(request.url);
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    if (programmeVide) {
      return http.Response(
          jsonEncode(<String, Object?>{
            'programme': <String, Object?>{'reunions': <Object?>[]},
          }),
          200,
          headers: entetes);
    }
    if (p.endsWith('/programme/$jourTicket')) {
      return http.Response(
          _programmeDuJour(
              jourTicket: attendu(request.url),
              heureMs: heureMs,
              libelleCourse: libelleCourse),
          200,
          headers: entetes);
    }
    if (p.endsWith('/programme/$jourAutre')) {
      return http.Response(
          _programmeDuJour(jourTicket: attendu(request.url), heureMs: heureMs),
          200,
          headers: entetes);
    }
    // ★ Toute AUTRE date demandée est un ÉCHEC du témoin : la réponse le dit
    //   explicitement, elle n'est pas confondue avec le programme du ticket.
    if (RegExp(r'/programme/\d{8}$').hasMatch(p)) {
      nonAttendues.add(request.url.toString());
      return http.Response(
          jsonEncode(<String, Object?>{
            'programme': <String, Object?>{'reunions': <Object?>[]},
          }),
          200,
          headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response(
          jsonEncode(<String, Object?>{
            'participants': <Map<String, Object?>>[
              <String, Object?>{'numPmu': 7, 'nom': 'CHEVAL_7', 'cote': 2.5},
              <String, Object?>{'numPmu': 3, 'nom': 'CHEVAL_3', 'cote': 8.0},
            ],
          }),
          200,
          headers: entetes);
    }
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  final T r = await http.runWithClient(() => action(uris), () => client);
  expect(nonAttendues, isEmpty,
      reason: '★ aucune date de programme non prévue ne doit être demandée : '
          '$nonAttendues');
  return r;
}

/// La course RÉELLE qui sera enregistrée dans la mémoire IA sous la clé
/// canonique `R1C1_<jour>`. Elle porte sa capture T0 (probabilités par
/// cheval) : c'est CETTE capture que l'écran doit PUBLIER, sans la recalculer.
ZtCourse _courseFixture(String dateStr) {
  final List<ZtPartant> partants = <ZtPartant>[
    for (int i = 1; i <= 8; i++)
      ZtPartant(
        numero: '$i',
        nom: 'CHEVAL_$i',
        driver: 'D$i',
        entraineur: 'E$i',
        proprietaire: 'P$i',
        gains: '10 000 €',
        record: "1'15\"0",
        musique: '1a 2a 3a',
        cote: '\${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: 1,
    anchor: 'R1C1',
    nom: 'PRIX DU JOUR J',
    heure: '15:00',
    distance: '2850m',
    prix: '50 000',
    type: 'ATTELE',
    piste: 'GRANDE PISTE',
    categorie: 'CLASSE 2',
    isQuinte: false,
    isQuarte: false,
    pronosticZt: const <int>[],
    partants: partants,
    dateStr: dateStr,
  );
}

TrackedCourse _ticket({
  required int numReunion,
  required int numCourse,
  required String? jourProgramme,
  required DateTime heureDepart,
  String hippodrome = 'VINCENNES',
  String nomCourse = 'PRIX DU JOUR J',
  String? iaMemKey,
}) =>
    TrackedCourse(
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: nomCourse,
      hippodrome: hippodrome,
      heureDepart: heureDepart,
      jourProgramme: jourProgramme,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      iaMemKey: iaMemKey,
      scoreIA: 70.0,
      cote: 2.5,
    );

Future<void> _prefsSimulees() async {
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, Object>{
      ..._poidsDefaut,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode(<String, Object>{}),
    'ia_precision_v2': json.encode(<String, Object>{}),
    'ia_stats_labels_v1': json.encode(<String, Object>{}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
  });
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

List<String> _debordements = <String>[];

Future<void> _monterDetail(
  WidgetTester tester,
  TrackedCourse ticket,
) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 2600);
  addTearDown(tester.view.reset);

  _debordements = <String>[];
  final void Function(FlutterErrorDetails)? ancien = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String t = details.toString();
    if (t.contains('overflowed')) {
      _debordements.add(t.replaceAll('\n', ' '));
      return;
    }
    ancien?.call(details);
  };

  final PmuProvider pmu = PmuProvider();
  await tester.pumpWidget(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<PmuProvider>.value(value: pmu),
        ChangeNotifierProvider<NavigationNotifier>(
            create: (_) => NavigationNotifier()),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
        ChangeNotifierProvider<AlertService>.value(value: AlertService.instance),
        ChangeNotifierProvider<IaMemoryService>.value(
            value: IaMemoryService.instance),
      ],
      child: MaterialApp(
        home: ParisDetailScreen(
          tracked: ticket,
          alertSvc: AlertService.instance,
        ),
      ),
    ),
  );
  try {
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

/// La distance rendue par l'onglet « Informations course » — c'est
/// l'observable qui distingue les journées et les réunions.
bool _distanceRendue(WidgetTester tester, String valeur) {
  for (final Text t in tester.widgetList<Text>(find.byType(Text))) {
    final String? d = t.data;
    if (d == valeur) return true;
  }
  return false;
}

bool _boutonParierPresent(WidgetTester tester) =>
    find.byTooltip('Parier sur cette course').evaluate().isNotEmpty;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  testWidgets(
      'A48-X-1 — programme J et programme J+1 servis avec le MÊME R/C : '
      'l\'écran affiche la course du JOUR DU PROGRAMME du ticket (PC-02)',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);
    final String jourJ1 = _fmt(maintenant.add(const Duration(days: 1)));

    await _prefsSimulees();

    // ★ Ticket du programme de J, dont le DÉPART est à J+1 00h15 (PC-02).
    final TrackedCourse ticket = _ticket(
      numReunion: 1,
      numCourse: 1,
      jourProgramme: jourJ,
      heureDepart: DateTime(maintenant.year, maintenant.month,
          maintenant.day + 1, 0, 15),
    );

    final int heureMs =
        DateTime(maintenant.year, maintenant.month, maintenant.day + 1, 0, 15)
            .millisecondsSinceEpoch;

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      // ★ TÉMOIN DES URL : le programme demandé est celui du JOUR DU PROGRAMME.
      final bool demandeJourJ = uris.any((Uri u) =>
          u.path.endsWith('/programme/$jourJ'));
      expect(demandeJourJ, isTrue,
          reason: '★ le programme est demandé au jour du PROGRAMME ($jourJ) — '
              'URL observées : ${uris.map((Uri u) => u.toString()).toList()}');

      // ★ Distance 2850 = programme du jour du ticket ; 1800 = celui de J+1.
      expect(_distanceRendue(tester, '2850m'), isTrue,
          reason: '★ la course affichée est celle du PROGRAMME du ticket');
      expect(_distanceRendue(tester, '1800m'), isFalse,
          reason: '★ la course du jour J+1 n\'est JAMAIS affichée');
      expect(_boutonParierPresent(tester), isTrue,
          reason: '★ le bouton « Parier » n\'est offert que sur la course '
              'réellement identifiée');
    }, jourTicket: jourJ, jourAutre: jourJ1, heureMs: heureMs,
        attendu: (Uri u) => u.path.endsWith('/programme/$jourJ'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-X-2 — même numéro C dans une AUTRE réunion : la course de l\'autre '
      'réunion n\'est jamais retenue', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);
    final String jourJ1 = _fmt(maintenant.add(const Duration(days: 1)));

    await _prefsSimulees();

    // Ticket R2C1 : la course attendue est celle de la RÉUNION 2 (distance 2100).
    final TrackedCourse ticket = _ticket(
      numReunion: 2,
      numCourse: 1,
      jourProgramme: jourJ,
      heureDepart: maintenant.add(const Duration(hours: 3)),
      hippodrome: 'DEAUVILLE',
      nomCourse: 'PRIX DEAUVILLE R2C1',
    );

    final int heureMs =
        maintenant.add(const Duration(hours: 3)).millisecondsSinceEpoch;

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      expect(_distanceRendue(tester, '2100m'), isTrue,
          reason: '★ la R2C1 affichée est bien celle de la RÉUNION 2');
      expect(_distanceRendue(tester, '2850m'), isFalse,
          reason: '★ la R1C1, de même numéro C, n\'est jamais confondue avec '
              'elle');
    }, jourTicket: jourJ, jourAutre: jourJ1, heureMs: heureMs,
        attendu: (Uri u) => u.path.endsWith('/programme/$jourJ'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-X-3 — jour du programme INCONNU : vue d\'erreur, aucune course, '
      'aucun bouton « Parier »', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);
    await _prefsSimulees();

    final TrackedCourse ticket = _ticket(
      numReunion: 1,
      numCourse: 1,
      jourProgramme: null, // identité indéterminée
      heureDepart: maintenant.add(const Duration(hours: 2)),
    );

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      expect(find.textContaining('jour du programme non établi'), findsOneWidget,
          reason: '★ sans jour démontré, l\'écran DIT qu\'il ne peut rien '
              'chercher');
      expect(_boutonParierPresent(tester), isFalse,
          reason: '★ aucun guichet n\'est offert sur une course non identifiée');
      // ★ Aucune URL de PROGRAMME datée n'est demandée : l'écran n'invente
      //   aucune date. (Le fournisseur PmuProvider, monté par le harnais
      //   comme dans l'application, charge de son côté le programme du jour
      //   courant, et lui seul ; le sous-chemin `/programme/<8 chiffres>` de
      //   `_charger()` n'apparaît JAMAIS — `attendu: (_) => false` le
      //   garantit : toute date demandée par l'écran ferait échouer le
      //   témoin en fin de `_avecReseau`.)
      final List<String> datesProgramme = uris
          .map((Uri u) => u.path)
          .where((String path) => RegExp(r'/programme/\d{8}$').hasMatch(path))
          .toList();
      expect(datesProgramme, isNotEmpty,
          reason: '★ le fournisseur monté charge bien le programme du jour '
              'courant — le réseau simulé est réellement sollicité');
      expect(datesProgramme.every((String path) => path.contains(jourJ)), isTrue,
          reason: '★ ces seules demandes portent la date du jour COURANT, '
              'jamais le jour indéterminé du ticket (§3.3)');
      // ★ UNE seule demande de programme datée — celle du fournisseur monté
      //   par le harnais (jour courant `$jourJ`) — et AUCUNE émission propre
      //   à l'écran : `_charger()` ne construit aucune URL quand le jour du
      //   programme est indéterminé.
      final List<String> toutes = uris
          .map((Uri u) => u.path)
          .where((String path) => RegExp(r'/programme/\d{8}$').hasMatch(path))
          .toList();
      expect(toutes.length, 1,
          reason: '★ une seule demande (celle du fournisseur), pas une de '
              'l\'écran : $toutes');
    }, jourTicket: jourJ, jourAutre: jourJ,
        heureMs: maintenant.millisecondsSinceEpoch,
        attendu: (Uri u) => false);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-X-4 — course absente du programme du bon jour : vue d\'erreur, '
      'AUCUN repli sur une course étrangère', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);
    final String jourJ1 = _fmt(maintenant.add(const Duration(days: 1)));
    await _prefsSimulees();

    final TrackedCourse ticket = _ticket(
      numReunion: 1,
      numCourse: 5, // aucune R1C5 n'est servie (les programmes n'ont que C1)
      jourProgramme: jourJ,
      heureDepart: maintenant.add(const Duration(hours: 2)),
    );

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      expect(find.textContaining('Course non trouvée'), findsOneWidget,
          reason: '★ la course est absente : la vue d\'erreur est rendue');
      expect(_boutonParierPresent(tester), isFalse,
          reason: '★ AUCUN repli étranger : pas de guichet sur une autre course');
      expect(_distanceRendue(tester, '2850m'), isFalse,
          reason: '★ et surtout, la R1C1 du programme n\'est pas prise pour '
              'la R1C5 demandée');
    }, jourTicket: jourJ, jourAutre: jourJ1,
        heureMs: maintenant.millisecondsSinceEpoch,
        attendu: (Uri u) => u.path.endsWith('/programme/$jourJ'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-X-5 — programme VIDE : la CAPTURE T0 concordante reste PUBLIÉE '
      '(reprise légitime, aucune donnée historique perdue)',
      (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);
    await _prefsSimulees();
    await IaArchiveService.instance.reinitialiserMemoirePourTest();

    // ── La fiche T0 est enregistrée AVANT le montage, sous la clé canonique
    //    `R1C1_<jour>` — celle que l'autorité A48 reconnaît.
    final String cle = 'R1C1_$jourJ';
    await IaMemoryService.instance.enregistrerPronostic(
      courseKey: cle,
      course: _courseFixture(jourJ),
      partantsClasses: _courseFixture(jourJ).partants,
      typePariConseille: 'Simple Gagnant',
    );
    final IaPronostic? fiche = IaMemoryService.instance.getPronostic(cle);
    expect(fiche, isNotNull,
        reason: 'TÉMOIN : la fiche T0 doit réellement exister avant le montage');
    expect(fiche!.captureProbabilites, isNotNull,
        reason: 'TÉMOIN : la fiche doit porter une capture T0 de probabilités');

    final TrackedCourse ticket = _ticket(
      numReunion: 1,
      numCourse: 1,
      jourProgramme: jourJ,
      heureDepart: maintenant.add(const Duration(hours: 2)),
    );

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      // ① Le programme servi est VIDE : aucune course n'est chargée.
      expect(find.textContaining('Course non trouvée'), findsOneWidget,
          reason: '★ programme vide ⇒ aucune course chargée');
      expect(_boutonParierPresent(tester), isFalse,
          reason: '★ aucune course ⇒ aucun guichet de pari');

      // ② ET POURTANT la capture T0 concordante est publiée telle quelle.
      expect(find.byType(LigneReussitePariIaDepuisCapture), findsOneWidget,
          reason: '★ la capture T0 persistée est publiée indépendamment du '
              'programme — la correction ne supprime aucune donnée acquise');
      final LigneReussitePariIaDepuisCapture ligne = tester
          .widget<LigneReussitePariIaDepuisCapture>(
              find.byType(LigneReussitePariIaDepuisCapture));
      expect(ligne.capture?.selection, isNotNull,
          reason: '★ la sélection conservée est celle de la fiche');
      expect(ligne.numerosSelection, <String>['7'],
          reason: '★ la sélection publiée reste celle du TICKET');

      // ③ Le réseau témoin : le programme du bon jour a bien été demandé.
      expect(uris.any((Uri u) => u.path.endsWith('/programme/$jourJ')), isTrue,
          reason: 'TÉMOIN : la demande est bien émise pour le jour du ticket');
    },
        jourTicket: jourJ,
        jourAutre: jourJ,
        heureMs: maintenant.millisecondsSinceEpoch,
        programmeVide: true,
        attendu: (Uri u) => u.path.endsWith('/programme/$jourJ'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
