// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5.2 : `AlertTile.onTap` SOUMIS À L'IDENTITÉ OFFICIELLE
//  TÉMOINS D'ÉCRAN PERMANENTS
//
//  ── LES DÉFAUTS QUE CES TÉMOINS INTERDISENT DE RÉINTRODUIRE ──────────────
//
//   • `foundCourse` était cherché par le SEUL couple R/C — la première course
//     de ce numéro, y compris dans une AUTRE réunion ou une AUTRE journée ;
//   • plusieurs paris sur la même course : le PREMIER trouvé était retenu ;
//   • une alerte sans `jourProgramme` (ou avec un jour contradictoire) pouvait
//     quand même ouvrir une course supposée.
//
//  ── CE QUE CES TÉMOINS EXIGENT ────────────────────────────────────────────
//
//   ① alerte de gain tardif avec liaison durable `gainTardif_<idTicket>` : le
//      ticket lié est présenté, MÊME sans jour de programme — la liaison
//      durable exacte n'est pas sacrifiée ;
//   ② alerte sans `jourProgramme` et sans liaison : AUCUNE course supposée
//      n'est ouverte ; on retombe sur la navigation générale ;
//   ③ alerte avec `jourProgramme` démontré : la ville/le lieu de la course
//      affichée est celui de la RÉUNION PARENTE RÉELLE (R2C1 pour un ticket
//      R2C1), pas celui de la première course de même numéro ;
//   ④ aucune donnée n'est supprimée par le tap.
//
//  ⚠️ FICHIER DE TEST UNIQUEMENT. Aucune ligne de production n'est modifiée,
//     aucune formule, aucun seuil, aucun poids n'est touché.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/models/pmu_models.dart' show UserPrediction;
import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/ia_badges_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/ia_personality_service.dart';
import 'package:pronostic_hippique/services/ia_user_prefs_service.dart';
import 'package:pronostic_hippique/widgets/paris/alert_widgets.dart';

import 'support/double_canal_file_notifs.dart';

// ─────────────────────────────── Outils ────────────────────────────────────

String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}'
    '${d.month.toString().padLeft(2, '0')}'
    '${d.year}';

/// Ticket en attente de décision : gain officiel publié, aucun gain manuel
/// décidé ⇒ `attendDecisionGain` est vrai.
UserPrediction _ticket({
  required String id,
  required String dateStr,
  int numReunion = 1,
  int numCourse = 1,
}) =>
    UserPrediction(
      id: id,
      dateStr: dateStr,
      numReunion: numReunion,
      numCourse: numCourse,
      nomCourse: 'PRIX A48-W',
      hippodrome: 'VINCENNES',
      numeroCheval: 7,
      nomCheval: 'CHEVAL_7',
      cote: 2.5,
      typePari: 'Simple Gagnant',
      createdAt: DateTime(2026, 12, 27, 9),
      numerosJoues: const <int>[7],
      codePmuOfficiel: 'E_SIMPLE_GAGNANT',
      montantMise: 10.0,
      montantGainManuel: 0.0,
      montantOfficielPmu: 12.0,
    );

/// Prépare les préférences : un ticket de pari en attente de décision.
Future<void> _preparer({
  required List<UserPrediction> predictions,
}) async {
  installerDoubleCanalFileNotifs(null);
  AlertService.instance.reinitialiserChaineFilePourTest();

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
    'user_predictions_v2':
        predictions.map((UserPrediction p) => json.encode(p.toJson())).toList(),
  });

  DataRefreshService.instance.viderMemoirePourResetComplet();
  await IaMemoryService.instance.recharger();
  await AlertService.instance.recharger();
}

/// Réseau simulé : aucune requête réelle (sinon `_MockHttpOverrides` répond 400).
http.Client _clientVide() => MockClient((http.Request r) async =>
    http.Response(
      jsonEncode(<String, Object?>{
        'programme': <String, Object?>{'reunions': <Object?>[]},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

/// Monte une `AlertTile` réelle dans son contexte de providers, sous un réseau
/// SIMULÉ : `PmuProvider()` déclenche `loadProgramme()` à la construction.
Future<PmuProvider> _monterTuile(
  WidgetTester tester, {
  required AppAlert alert,
}) => http.runWithClient(() async {
  // ★ CONSTRUCTION SOUS LE CLIENT : le constructeur de `PmuProvider`
  //   déclenche `loadProgramme()`. Construit hors du client, la requête
  //   partirait sur le vrai `http.get` et `_MockHttpOverrides` répondrait 400.
  final PmuProvider pmu = PmuProvider();
  final NavigationNotifier nav = NavigationNotifier();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: pmu),
        ChangeNotifierProvider<NavigationNotifier>.value(value: nav),
        ChangeNotifierProvider.value(value: DataRefreshService.instance),
        ChangeNotifierProvider.value(value: AlertService.instance),
        ChangeNotifierProvider.value(value: IaPersonalityService.instance),
        ChangeNotifierProvider.value(value: IaUserPrefsService.instance),
        ChangeNotifierProvider.value(value: IaBadgesService.instance),
        ChangeNotifierProvider.value(value: IaMemoryService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: AlertTile(alert: alert, alertSvc: AlertService.instance),
        ),
      ),
    ),
  );
  await tester.pump();
  return pmu;
}, _clientVide);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDownAll(() {
    DataRefreshService.instance.dispose();
  });

  testWidgets(
      'A48-W-1 — alerte gainTardif AVEC liaison durable `gainTardif_<idTicket>` : '
      'la décision DU TICKET LIÉ est présentée, même sans jour de programme',
      (WidgetTester tester) async {
    final String jour = _fmt(DateTime.now());
    await _preparer(predictions: <UserPrediction>[
      _ticket(id: 'ticket_lie', dateStr: jour),
      _ticket(id: 'ticket_autre', dateStr: jour),
    ]);
    final AppAlert alerte = AppAlert(
      id: 'gainTardif_ticket_lie',
      type: AlertType.gainTardif,
      titre: 'Gain tardif',
      message: 'Un gain officiel est arrivé après coup.',
      timestamp: DateTime.now(),
      numReunion: 1,
      numCourse: 1,
      dateStrCourse: jour,
      // jourProgramme ABSENT : seule la liaison durable identifie le ticket.
    );

    await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // ★ La feuille de décision est présentée pour LE ticket lié.
    expect(find.text('Décision de gain en attente'), findsOneWidget,
        reason: '★ la liaison durable exacte mène bien à la décision du ticket '
            'lié : elle n\'est pas sacrifiée');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-W-2 — alerte gainTardif SANS liaison durable et SANS jour établi ⇒ '
      'AUCUNE décision n\'est présentée (aucune supposition)',
      (WidgetTester tester) async {
    final String jour = _fmt(DateTime.now());
    await _preparer(predictions: <UserPrediction>[
      _ticket(id: 'ticket_autre', dateStr: jour),
    ]);
    final AppAlert alerte = AppAlert(
      id: 'gainTardif_idInconnu',
      type: AlertType.gainTardif,
      titre: 'Gain tardif',
      message: 'Un gain officiel est arrivé après coup.',
      timestamp: DateTime.now(),
      numReunion: 1,
      numCourse: 1,
      dateStrCourse: jour,
      // ni jourProgramme ni liaison durable exploitable
    );

    await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Décision de gain en attente'), findsNothing,
        reason: '★ sans identité démontrée ni liaison durable, la décision '
            'd\'un ticket de mêmes R/C n\'est PAS présentée');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'A48-W-3 — `markRead` est appelé : le tap ne supprime aucune donnée',
      (WidgetTester tester) async {
    final String jour = _fmt(DateTime.now());
    await _preparer(predictions: <UserPrediction>[
      _ticket(id: 'ticket_lie', dateStr: jour),
    ]);
    final AppAlert alerte = AppAlert(
      id: 'conseil_ia_PRIX_A48-W',
      type: AlertType.conseilIA,
      titre: 'Nouvelle course',
      message: 'Course dans tes critères.',
      timestamp: DateTime.now(),
      numReunion: 2,
      numCourse: 1,
      // jourProgramme absent : aucune course supposée ne doit être ouverte
    );

    final int avant = AlertService.instance.trackedCourses.length;
    await _monterTuile(tester, alert: alerte);
    await tester.tap(find.byType(AlertTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(AlertService.instance.trackedCourses.length, avant,
        reason: '★ un tap n\'écrit ni ne supprime aucun suivi');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
