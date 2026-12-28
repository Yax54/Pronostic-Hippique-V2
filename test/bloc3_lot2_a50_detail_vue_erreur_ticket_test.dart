// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §3.2 (suite) : LE TICKET HISTORIQUE SURVIT À L'ABSENCE
//  DE COURSE ASSOCIÉE
//  TÉMOINS POSITIFS PERMANENTS
//
//  ── LE DÉFAUT QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ────────────────
//
//  Quand `ParisDetailScreen._charger()` refuse d'associer la course — cas
//  RÉEL d'un ticket historique antérieur au champ `jourProgramme`, pour lequel
//  aucun jour officiel n'est établi — la vue d'erreur s'affichait SANS AUCUNE
//  action : ni le verdict officiel déjà enregistré sur le ticket, ni la
//  suppression du suivi. Ces deux informations vivent pourtant dans le ticket
//  lui-même et ne dépendent PAS du programme.
//
//  ⚠️ LA GARDE STRICTE EST CONSERVÉE : aucun jour n'est inventé, aucune course
//     étrangère n'est associée, le bouton « Parier » reste hors de portée.
//
//  ── CE QUE CES TÉMOINS EXIGENT ───────────────────────────────────────────
//
//   ① ticket historique (`jourProgramme: null`) portant un verdict persisté :
//      la vue d'erreur rend le bandeau du verdict, avec ses quatre états ;
//   ② la suppression manuelle du suivi fonctionne depuis la vue d'erreur, sur
//      la SEULE clé de stockage du suivi ouvert, et laisse les autres intacts ;
//   ③ aucun recalcul ni écriture financière : le ticket reste bit à bit ce
//      qu'il était (verdict, montants, rapports attribués) ;
//   ④ aucune requête spécifique injustifiée : aucune date de programme n'est
//      demandée quand le jour n'est pas établi ;
//   ⑤ le cas POSITIF symétrique : jour officiel réellement fourni par le
//      programme simulé ⇒ la course est affichée et « Parier » est offert.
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
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/screens/paris_detail_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/gain_pmu_types.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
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

/// Réseau simulé. Journalise TOUTES les URI réellement demandées.
///
/// ⚠️ AUCUNE réponse ne « dépend du hasard » : le programme servi est celui
///    demandé, et son contenu porte une identité observable (distance).
Future<T> _avecReseau<T>(
  Future<T> Function(List<Uri> uris) action, {
  required String? jourServi,
  required int heureMs,
}) async {
  final List<Uri> uris = <Uri>[];
  final http.Client client = MockClient((http.Request request) async {
    uris.add(request.url);
    const Map<String, String> entetes = <String, String>{
      'content-type': 'application/json'
    };
    final String p = request.url.path;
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
    if (p.contains('programme')) {
      final bool bon = jourServi != null &&
          p.endsWith('/programme/$jourServi');
      if (!bon) {
        return http.Response(
            jsonEncode(<String, Object?>{
              'programme': <String, Object?>{'reunions': <Object?>[]},
            }),
            200,
            headers: entetes);
      }
      return http.Response(
          jsonEncode(<String, Object?>{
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
                    <String, Object?>{
                      'numOrdre': 1,
                      'libelle': 'PRIX DU JOUR',
                      'distance': 2850,
                      'montantPrix': 50000,
                      'discipline': 'TROT_ATTELE',
                      'nombreDeclaresPartants': 2,
                      'heureDepart': heureMs,
                      'paris': <Map<String, Object?>>[
                        <String, Object?>{'typePari': 'E_SIMPLE_GAGNANT'}
                      ],
                    },
                  ],
                },
              ],
            },
          }),
          200,
          headers: entetes);
    }
    return http.Response('{}', 200, headers: entetes);
  });
  return http.runWithClient(() => action(uris), () => client);
}

/// Le rapport officiel persisté : Simple Gagnant 9 @ 7,50 € pour 10 € misés.
/// Construit par la FABRIQUE DE PRODUCTION (`RapportAttribue.calculer`), qui
/// refuse toute mise nulle — le montant n'est donc jamais écrit à la main.
RapportAttribue _rapport75() => RapportAttribue.calculer(
      rapport: const RapportPublie(
        codePmu: 'E_SIMPLE_GAGNANT',
        libelle: 'e-Simple Gagnant 9',
        combinaison: '9',
        pourUnEuro: 7.5,
      ),
      miseAppliquee: 10.0,
    );

/// Ticket HISTORIQUE : `jourProgramme` ABSENT (null) — exactement ce que le
/// disque contient pour un pari enregistré avant l'introduction du champ.
TrackedCourse _ticketHistorique({
  required EtatGain etatGain,
  List<RapportAttribue>? rapportsAttribues,
  double? remboursementPmu,
  MotifNonDetermination? motif,
  String storageKey = 'R1C1_15112026_1700000000001',
}) =>
    TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX HISTORIQUE',
      hippodrome: 'VINCENNES',
      heureDepart: DateTime.now().subtract(const Duration(minutes: 90)),
      jourProgramme: null,
      numeroCheval: 9,
      nomCheval: 'CHEVAL_9',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[9],
      numerosDansOrdre: const <int>[9],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      scoreIA: 70.0,
      cote: 7.5,
      storageKey: storageKey,
      etatGain: etatGain,
      rapportsAttribues: rapportsAttribues,
      remboursementPmu: remboursementPmu,
      motifNonDetermination: motif,
    );

Future<void> _preparer(List<TrackedCourse> suivis) async {
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();
  SharedPreferences.setMockInitialValues(<String, Object>{
    'ia_precision_migrated_v3': true,
    'ia_poids_v3': json.encode(<String, Object>{
      ..._poidsDefaut,
      'nbMisesAJour': 0,
      'calibrationScore': 50.0,
    }),
    'ia_seuils_v1': json.encode({}),
    'ia_precision_v2': json.encode({}),
    'ia_stats_labels_v1': json.encode({}),
    'ia_stats_types_v1': <String>[],
    'ia_journal_v2': <String>[],
    'tracked_courses_v1':
        suivis.map((t) => json.encode(t.toJson())).toList(),
  });
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

List<String> _debordements = <String>[];

Future<void> _monterDetail(WidgetTester tester, TrackedCourse ticket) async {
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
  try {
    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<PmuProvider>(
              create: (_) => PmuProvider()),
          ChangeNotifierProvider<NavigationNotifier>(
              create: (_) => NavigationNotifier()),
          ChangeNotifierProvider<DataRefreshService>.value(
              value: DataRefreshService.instance),
          ChangeNotifierProvider<AlertService>.value(
              value: AlertService.instance),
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
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  } finally {
    FlutterError.onError = ancien;
  }
}

List<String> _textes(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? '')
    .where((s) => s.isNotEmpty)
    .toList();

bool _contient(WidgetTester tester, String motif) =>
    _textes(tester).any((s) => s.contains(motif));

bool _boutonParierPresent(WidgetTester tester) =>
    find.byTooltip('Parier sur cette course').evaluate().isNotEmpty;

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  ① LE VERDICT OFFICIEL PERSISTÉ SURVIT À L'ABSENCE DE COURSE
  // ─────────────────────────────────────────────────────────────────────────
  group('A50-1 — ticket historique (jour non établi) : verdict officiel rendu',
      () {
    testWidgets('A50-1a « attribue » : le bandeau annonce le gain persisté',
        (WidgetTester tester) async {
      final ticket = _ticketHistorique(
        etatGain: EtatGain.attribue,
        rapportsAttribues: <RapportAttribue>[_rapport75()],
      );
      await _preparer(<TrackedCourse>[ticket]);
      await _avecReseau((List<Uri> uris) async {
        await _monterDetail(tester, ticket);
        expect(_contient(tester, 'Gain gagné'), isTrue,
            reason: '★ le verdict persisté doit être rendu même sans course');
        expect(_contient(tester, '75'), isTrue,
            reason: '★ le montant persisté est restitué tel quel');
      }, jourServi: null, heureMs: 0);
      await _demonter(tester);
    });

    testWidgets('A50-1b « perdu » : le bandeau annonce la perte', (tester) async {
      final ticket =
          _ticketHistorique(etatGain: EtatGain.perdu);
      await _preparer(<TrackedCourse>[ticket]);
      await _avecReseau((List<Uri> uris) async {
        await _monterDetail(tester, ticket);
        expect(_contient(tester, 'Pari perdu'), isTrue,
            reason: '★ le verdict « perdu » persisté est rendu');
        expect(_contient(tester, 'Gain gagné'), isFalse,
            reason: '★ aucun montant sur un ticket perdu');
      }, jourServi: null, heureMs: 0);
      await _demonter(tester);
    });

    testWidgets('A50-1c « rembourse » : état remboursé, jamais un gain',
        (tester) async {
      final ticket = _ticketHistorique(
        etatGain: EtatGain.rembourse,
        remboursementPmu: 10.0,
      );
      await _preparer(<TrackedCourse>[ticket]);
      await _avecReseau((List<Uri> uris) async {
        await _monterDetail(tester, ticket);
        expect(_contient(tester, 'embours'), isTrue,
            reason: '★ l\'état remboursé est rendu');
        expect(_contient(tester, 'Gain gagné'), isFalse,
            reason: '★ un remboursement n\'est jamais un gain');
      }, jourServi: null, heureMs: 0);
      await _demonter(tester);
    });

    testWidgets('A50-1d « nonDetermine » : le motif persisté est rendu',
        (tester) async {
      final ticket = _ticketHistorique(
        etatGain: EtatGain.nonDetermine,
        motif: MotifNonDetermination.arriveeNonDefinitive,
      );
      await _preparer(<TrackedCourse>[ticket]);
      await _avecReseau((List<Uri> uris) async {
        await _monterDetail(tester, ticket);
        expect(_contient(tester, 'indéterminé'), isTrue,
            reason: '★ l\'état indéterminé est rendu');
        expect(_contient(tester, 'Gain gagné'), isFalse,
            reason: '★ aucun montant inventé');
      }, jourServi: null, heureMs: 0);
      await _demonter(tester);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  ② LA SUPPRESSION DU SUIVI DEPUIS LA VUE D'ERREUR
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'A50-2 — « Supprimer ce suivi » depuis la vue d\'erreur : seul le suivi '
      'ouvert disparaît, aucun autre', (WidgetTester tester) async {
    final ticket = _ticketHistorique(
      etatGain: EtatGain.perdu,
      storageKey: 'R1C1_15112026_1700000000001',
    );
    final autre = _ticketHistorique(
      etatGain: EtatGain.perdu,
      storageKey: 'R1C1_15112026_1700000000002',
    );
    await _preparer(<TrackedCourse>[ticket, autre]);
    expect(AlertService.instance.trackedCourses.length, 2,
        reason: 'TÉMOIN : deux suivis chargés');

    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      final Finder bouton = find.text('Supprimer ce suivi');
      expect(bouton, findsOneWidget,
          reason: '★ la suppression est accessible dans la vue d\'erreur');
      await tester.ensureVisible(bouton);
      await tester.pump();
      await tester.tap(bouton);
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final Finder confirmer = find.widgetWithText(TextButton, 'Supprimer');
      expect(confirmer, findsOneWidget,
          reason: '★ la confirmation utilisateur est exigée');
      await tester.tap(confirmer);
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }, jourServi: null, heureMs: 0);

    final Map<String, TrackedCourse> apres =
        AlertService.instance.trackedCourses;
    expect(apres.containsKey(ticket.storageKey), isFalse,
        reason: '★ le suivi OUVERT est retiré (clé de stockage exacte)');
    expect(apres.length, 1,
        reason: '★ un seul suivi retiré ; il reste ${apres.length} entrée(s)');
    expect(apres.containsKey(autre.storageKey), isTrue,
        reason: '★ l\'AUTRE suivi n\'est jamais touché');
    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  ③ AUCUN RECALCUL, AUCUNE ÉCRITURE FINANCIÈRE
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'A50-3 — le verdict persisté est rendu SANS recalcul ni modification',
      (WidgetTester tester) async {
    final ticket = _ticketHistorique(
      etatGain: EtatGain.attribue,
      rapportsAttribues: <RapportAttribue>[_rapport75()],
    );
    final String avant = json.encode(ticket.toJson());
    await _preparer(<TrackedCourse>[ticket]);
    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);
    }, jourServi: null, heureMs: 0);

    final TrackedCourse? relu =
        AlertService.instance.trackedCourses[ticket.storageKey];
    expect(relu, isNotNull, reason: '★ le suivi est toujours là');
    expect(json.encode(relu!.toJson()), avant,
        reason: '★ le ticket persisté est BIT À BIT inchangé après rendu');
    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  ④ AUCUNE REQUÊTE SPÉCIFIQUE INJUSTIFIÉE
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'A50-4 — jour non établi : AUCUNE date de programme n\'est demandée',
      (WidgetTester tester) async {
    final ticket = _ticketHistorique(etatGain: EtatGain.perdu);
    await _preparer(<TrackedCourse>[ticket]);
    final List<Uri> vues = <Uri>[];
    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);
      vues.addAll(uris);
    }, jourServi: null, heureMs: 0);

    final List<String> programmes = vues
        .map((u) => u.path)
        .where((p) => p.contains('programme'))
        .toList();
    expect(programmes, isEmpty,
        reason: '★ aucune date ne peut être demandée quand le jour n\'est pas '
            'établi — observé : $programmes');
    await _demonter(tester);
  });

  // ─────────────────────────────────────────────────────────────────────────
  //  ⑤ LE CAS POSITIF SYMÉTRIQUE : JOUR OFFICIEL FOURNI PAR LE PROGRAMME
  // ─────────────────────────────────────────────────────────────────────────
  testWidgets(
      'A50-5 — jour officiel réellement fourni : la course est affichée et '
      '« Parier » est offert', (WidgetTester tester) async {
    final DateTime maintenant = DateTime.now();
    final String jourJ = _fmt(maintenant);

    final ticket = TrackedCourse(
      numReunion: 1,
      numCourse: 1,
      nomCourse: 'PRIX DU JOUR',
      hippodrome: 'VINCENNES',
      heureDepart: maintenant.add(const Duration(hours: 2)),
      jourProgramme: jourJ,
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      miseEngagee: 10.0,
      typePari: 'Simple Gagnant',
      numerosJoues: const <int>[7],
      numerosDansOrdre: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      scoreIA: 70.0,
      cote: 2.5,
      storageKey: 'R1C1_${jourJ}_1700000000003',
    );

    await _preparer(<TrackedCourse>[ticket]);
    await _avecReseau((List<Uri> uris) async {
      await _monterDetail(tester, ticket);

      expect(uris.any((u) => u.path.endsWith('/programme/$jourJ')), isTrue,
          reason: '★ le programme est demandé au jour OFFICIEL fourni');
      expect(_contient(tester, '2850m'), isTrue,
          reason: '★ la course du programme est affichée (distance observée)');
      expect(_boutonParierPresent(tester), isTrue,
          reason: '★ « Parier » n\'est offert que sur une course identifiée');
    }, jourServi: jourJ, heureMs: maintenant.add(const Duration(hours: 2))
        .millisecondsSinceEpoch);
    await _demonter(tester);
  });
}
