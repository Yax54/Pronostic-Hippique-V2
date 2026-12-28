// ═══════════════════════════════════════════════════════════════════════════
//  G.41 — LA FICHE DU PARI DÉTAIL SURVIT À LA DISPARITION DE SA COURSE
//
//  ── LE DÉFAUT FERMÉ PAR CE FICHIER ────────────────────────────────────────
//
//  `paris_detail_screen.dart` construisait le bloc « Réussite du pari »
//  UNIQUEMENT si `_course != null`. Or `_course` redevient `null` dès que la
//  course quitte le programme courant — c'est-à-dire précisément dans le cas
//  où l'écran affiche sa vue d'erreur « Course non trouvée dans le programme
//  du jour ». Les probabilités EFFECTIVEMENT CONSERVÉES au départ du pari
//  disparaissaient donc de l'écran, alors qu'elles sont toujours lisibles dans
//  la fiche T0 persistée.
//
//  ── CE QUI EST PROUVÉ, ET COMMENT ─────────────────────────────────────────
//
//  On monte le VÉRITABLE `ParisDetailScreen`, avec un programme qui NE CONTIENT
//  PAS la course du ticket, et une fiche T0 réellement enregistrée dans
//  `IaMemoryService`. Puis on lit la donnée EFFECTIVEMENT rendue par le
//  composant monté (`LigneReussitePariIa.donnees`).
//
//    P.1 témoin : la vue d'erreur est bien affichée (`_course == null`) ;
//    P.2 la réussite conservée est PUBLIÉE, avec sa valeur exacte ;
//    P.3 la sélection publiée est celle du TICKET (5-3-4), pas celle du
//        conseil (1-2-3) ;
//    P.4 témoin de discrimination : SANS fiche, le bloc n'affiche AUCUN
//        pourcentage — la correction ne fabrique donc rien.
//
//  ⚠️ Ce que ce fichier ne prouve pas : le rendu sur un appareil Android réel.
//     La sandbox est x86_64 Linux ; on mesure la logique et le widget, pas le
//     tactile.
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
import 'package:pronostic_hippique/services/ia_memory_models.dart' show IaPronostic;
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/capture_probabilites_t0.dart';
import 'package:pronostic_hippique/services/recherche/raccordement_seuils_d4.dart';
import 'package:pronostic_hippique/services/recherche/reussite_pari_complet.dart';
import 'package:pronostic_hippique/services/recherche/seuils_decisionnels_d4.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';
import 'package:pronostic_hippique/widgets/ia/ligne_reussite_pari_ia.dart';

import 'support/double_canal_file_notifs.dart';

const double kTol = 1e-12;

// ── Le ticket : une course qui N'EST PAS dans le programme servi.
const int kNumR = 1;
const int kNumC = 10;
const String kNomCourse = 'PRIX DE LA COURSE DISPARUE';
const String kHippodrome = 'SAINT-CLOUD';
const String kTypePari = 'Tiercé';

/// Les numéros RÉELLEMENT joués — différents du conseil IA (1-2-3).
const List<int> kNumerosJoues = <int>[5, 3, 4];

const Map<String, double> _poidsDefaut = <String, double>{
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

// ───────────────────────────────────────────────────────────────────────────
//  LA FIXTURE DE COURSE — identique à celle des deux fichiers de preuve
// ───────────────────────────────────────────────────────────────────────────
ZtCourse courseFixture(String dateStr) {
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
        cote: '${2.0 + i}',
        ageSexe: '5H',
        scoreIA: 100.0 - i * 5.0,
        rang: i,
      ),
  ];
  return ZtCourse(
    numCourse: kNumC,
    anchor: 'R${kNumR}C$kNumC',
    nom: kNomCourse,
    heure: '15:00',
    distance: '2100',
    prix: '30 000 €',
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

/// Le suivi du ticket, tel que `bet_bottom_sheet` le produit.
TrackedCourse suiviTicket(DateTime dep,
    {String? iaMemKey, String? jourProgramme}) => TrackedCourse(
      numReunion: kNumR,
      numCourse: kNumC,
      nomCourse: kNomCourse,
      hippodrome: kHippodrome,
      heureDepart: dep,
      // ★ A48-R — FIXTURE RECTIFIÉE. Le ticket doit porter le JOUR DU
      //   PROGRAMME de sa course : sans lui, l'identité n'est pas démontrée
      //   et l'autorité A48 refuse désormais la lecture (l'exception
      //   `jourNonDemonstreEnLecture`, non autorisée, a été SUPPRIMÉE).
      //   Aucune assertion n'est modifiée : la fixture satisfait enfin le
      //   contrat d'identité que la production exige.
      jourProgramme: jourProgramme,
      miseEngagee: 10.0,
      typePari: kTypePari,
      numerosJoues: kNumerosJoues,
      iaMemKey: iaMemKey,
      scoreIA: 90.0,
      cote: 12.0,
    );

// ───────────────────────────────────────────────────────────────────────────
//  LE PROGRAMME SERVI — il NE contient PAS la course du ticket
// ───────────────────────────────────────────────────────────────────────────
//
//  `_charger()` cherche par `numCourse`, avec un repli par `numCourse` seul :
//  servir un `numOrdre` DIFFÉRENT suffit à faire rendre `null` à `_course`.
//  C'est exactement l'état « la course a quitté le programme courant ».
String _programmeSansLaCourse(DateTime dep, {int numOrdre = 3}) => json.encode({
      'programme': {
        'reunions': <Map<String, dynamic>>[
          {
            'numOfficiel': 7,
            'hippodrome': {
              'libelleLong': 'AUTRE HIPPODROME (FRANCE)',
              'libelleCourt': 'AUTRE',
            },
            'courses': <Map<String, dynamic>>[
              {
                'numOrdre': numOrdre,
                'libelle': 'PRIX SANS RAPPORT',
                'distance': 2000,
                'montantPrix': 20000,
                'discipline': 'PLAT',
                'heureDepart': dep.millisecondsSinceEpoch,
                'paris': <Map<String, dynamic>>[],
              },
            ],
          },
        ],
      },
    });

Future<T> _avecPmu<T>(
  DateTime dep,
  Future<T> Function() action, {
  int numOrdre = 3,
}) {
  final String programme = _programmeSansLaCourse(dep, numOrdre: numOrdre);
  final http.Client client = MockClient((http.Request request) async {
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
    if (p.contains('rapports-definitifs')) {
      return http.Response('[]', 200, headers: entetes);
    }
    if (p.contains('participants')) {
      return http.Response('{"participants":[]}', 200, headers: entetes);
    }
    if (p.contains('programme')) {
      return http.Response(programme, 200, headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(action, () => client);
}

// ───────────────────────────────────────────────────────────────────────────
//  MONTAGE DU VÉRITABLE ÉCRAN
// ───────────────────────────────────────────────────────────────────────────
List<String> _debordements = <String>[];

Future<void> _monterDetail(
  WidgetTester tester,
  TrackedCourse ticket,
  PmuProvider pmu,
) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 2400);
  addTearDown(tester.view.reset);

  // Les débordements de rendu PRÉEXISTANTS de cet écran sont collectés, jamais
  // confondus avec l'objet de ce fichier (même précaution que Z5).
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

  // Pompe COURTES : `_chargerRapportsPmu` arme un `.timeout(15 s)`.
  try {
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // ── État simulé : disque posé AVANT tout getInstance() ────────────────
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
  });

  group('P — LA FICHE DU PARI DÉTAIL SURVIT À LA DISPARITION DE SA COURSE', () {
    testWidgets(
        'P.1–P.3 la course a quitté le programme : la réussite CONSERVÉE est '
        'publiée, sur la sélection du TICKET', (WidgetTester tester) async {
      // ── La fiche T0 est enregistrée AVANT le montage de l'écran ─────────
      final DateTime dep = DateTime.now().subtract(const Duration(minutes: 90));
      final ZtCourse c = courseFixture(_ddmmyyyy(dep));
      final String cle = 'R${kNumR}C$kNumC\_${_ddmmyyyy(dep)}';

      installerDoubleCanalFileNotifs(tester);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ZoneTurfService.viderCachePourResetComplet();
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await IaMemoryService.instance.recharger();
      await IaArchiveService.instance.reinitialiserMemoirePourTest();

      await IaMemoryService.instance.enregistrerPronostic(
        courseKey: cle,
        course: c,
        partantsClasses: c.partants,
        typePariConseille: kTypePari,
      );

      final IaPronostic? fiche =
          IaMemoryService.instance.getPronostic(cle) ??
              IaArchiveService.instance.versionRetenue(cle);
      expect(fiche, isNotNull,
          reason: 'TÉMOIN : la fiche T0 doit exister, sinon le harnais est faux');
      expect(fiche!.captureProbabilites, isNotNull,
          reason: 'TÉMOIN : la fiche doit porter la capture');
      final CaptureProbabilitesT0 capture = fiche.captureProbabilites!;
      expect(capture.selection, <String>['1', '2', '3'],
          reason: 'TÉMOIN : le CONSEIL porte 1-2-3, le TICKET porte 5-3-4 — '
              'c\'est bien la divergence qui déclenchait le défaut');
      expect(capture.probabiliteReussiteComplete, isNotNull,
          reason: 'TÉMOIN : la réussite du CONSEIL a bien été conservée');

      // ── La valeur ATTENDUE pour le ticket : rejouée par le module validé,
      //    sur la distribution et la calibration CONSERVÉES. Ce n'est pas une
      //    recopie du code testé : `reussiteConserveePourSelection` est
      //    l'implémentation, `reussiteCompleteDuPari` est la référence.
      final Map<String, double> distributionConservee = <String, double>{
        for (final ProbabiliteChevalT0 p in capture.probabilitesParCheval)
          if (p.victoire != null) p.numero: p.victoire!,
      };
      final ReussitePari attendu = reussiteCompleteDuPari(
        typePari: kTypePari,
        probabilites: ProbabilitesDecisionnelles(
          probabiliteSimpleGagnant: null,
          probabiliteSimplePlace: null,
          probabiliteCoupleGagnant: null,
          probabiliteCouplePlace: null,
          probabiliteTierce: null,
          table: TableCalibrationDecisionnelle.livree(),
          numeroGagnant: null,
          numeroPlace: null,
          coupleGagnant: const <String>[],
          couplePlace: const <String>[],
          tierce: const <String>[],
          distributionVictoire: distributionConservee,
        ),
        numeros: <String>['5', '3', '4'],
      );
      expect(attendu.disponible, isTrue,
          reason: 'témoin de non-vacuité : le rejeu doit aboutir');
      expect(attendu.probabilite, isNot(closeTo(
          capture.probabiliteReussiteComplete!, kTol)),
          reason: 'TÉMOIN DE DISCRIMINATION : la réussite du ticket 5-3-4 '
              'diffère de celle du conseil 1-2-3 — sans quoi le défaut serait '
              'indétectable');

      // ── La course N'EST PAS dans le programme servi ──────────────────────
      late PmuProvider pmu;
      await _avecPmu(dep, () async {
        pmu = PmuProvider();
        await pmu.reloadPredictions();
        await _monterDetail(
            tester,
            suiviTicket(dep,
                iaMemKey: cle, jourProgramme: _ddmmyyyy(dep)),
            pmu);
      });

      // ── P.1 TÉMOIN : `_course == null`, la vue d'erreur est affichée ─────
      expect(find.textContaining('Course non trouvée'), findsOneWidget,
          reason: 'TÉMOIN : c\'est bien le cas « course disparue du programme » '
              '— celui où l\'ancien code n\'affichait RIEN');

      // ── P.2 la réussite CONSERVÉE est publiée, à la valeur exacte ────────
      expect(find.byType(LigneReussitePariIa), findsOneWidget,
          reason: 'le bloc de réussite doit être rendu malgré la disparition '
              'de la course du programme');
      final LigneReussitePariIa ligne =
          tester.widget<LigneReussitePariIa>(find.byType(LigneReussitePariIa));
      expect(ligne.donnees.reussite.disponible, isTrue);
      expect(ligne.donnees.reussite.probabilite,
          closeTo(attendu.probabilite!, kTol),
          reason: 'mesure=${ligne.donnees.reussite.probabilite} / '
              'attendu=${attendu.probabilite}');
      expect(ligne.donnees.reussite.probabilite,
          isNot(closeTo(capture.probabiliteReussiteComplete!, kTol)),
          reason: 'la probabilité du CONSEIL ne doit jamais être affichée sous '
              'les numéros du TICKET');

      // ── P.3 la sélection publiée est celle du TICKET ────────────────────
      expect(ligne.donnees.reussite.numeros, <String>['5', '3', '4'],
          reason: 'la réussite publiée décrit la sélection AFFICHÉE');
      expect(ligne.donnees.lignes.map((LigneDetailIa l) => l.numero).toList(),
          <String>['5', '3', '4'],
          reason: 'le panneau liste les chevaux du TICKET');

      // ignore: avoid_print
      print('─── MESURE G.41 — PARI DÉTAIL, COURSE DISPARUE ───────────────');
      // ignore: avoid_print
      print('  vue d\'erreur affichée          : oui (course absente)');
      // ignore: avoid_print
      print('  réussite publiée              : '
          '${ligne.donnees.reussite.probabilite}');
      // ignore: avoid_print
      print('  sélection publiée             : '
          '${ligne.donnees.reussite.numeros.join("-")}');
      // ignore: avoid_print
      print('  débordements de rendu         : ${_debordements.length}');
    });

    testWidgets('P.4 sans fiche NI course chargée, AUCUN pourcentage n\'est '
        'inventé', (WidgetTester tester) async {
      final DateTime dep = DateTime.now().subtract(const Duration(minutes: 90));

      installerDoubleCanalFileNotifs(tester);
      AlertService.instance.reinitialiserChaineFilePourTest();
      ZoneTurfService.viderCachePourResetComplet();
      DataRefreshService.instance.viderMemoirePourResetComplet();
      await IaMemoryService.instance.recharger();
      await IaArchiveService.instance.reinitialiserMemoirePourTest();

      late PmuProvider pmu;
      await _avecPmu(dep, () async {
        pmu = PmuProvider();
        await pmu.reloadPredictions();
        await _monterDetail(tester, suiviTicket(dep), pmu);
      });

      expect(find.textContaining('Course non trouvée'), findsOneWidget,
          reason: 'TÉMOIN : course absente du programme');
      expect(find.byType(LigneReussitePariIa), findsNothing,
          reason: 'sans fiche ni course, aucune probabilité ne doit être '
              'affichée : la correction ne fabrique rien');
      expect(find.textContaining('Réussite du pari'), findsNothing);
    });
  });
}
