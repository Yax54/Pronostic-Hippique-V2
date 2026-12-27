// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 2 — §5 A21 : LES DEUX AUTRES ÉCRANS CONCERNÉS
//
//  La consigne exige de « vérifier Programme, Courses, Accueil ». Les
//  témoins A21-1..A21-5 couvrent l'onglet Courses (`RacesScreen`). Ce
//  fichier couvre les DEUX restants, sur le VRAI écran monté et le VRAI
//  `DataRefreshService` :
//    • `ProgrammeScreen` — distinction panne / absence réelle ;
//    • `HomeScreen`      — distinction panne / absence réelle.
//
//  QUESTION MESURÉE, pour chacun des deux :
//      une PANNE persistante (service en erreur, aucune donnée) produit-elle
//      un message de PANNE, ou l'écran affiche-t-il « aucune course » —
//      c'est-à-dire une panne présentée comme une absence réelle (§2) ?
//
//  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE MÉTIER.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/main.dart' show NavigationNotifier;
import 'package:pronostic_hippique/screens/home_screen.dart';
import 'package:pronostic_hippique/screens/programme_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/cote_tracker_service.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Client qui échoue TOUJOURS : la panne est persistante.
http.Client _clientPanne() => MockClient((http.Request request) async {
      throw http.ClientException('réseau coupé (témoin A21 ecrans)');
    });

/// Client qui répond « 200 avec zéro réunion » : journée réellement vide.
http.Client _clientJourneeVide() => MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, Object?>{
          'programme': <String, Object?>{'reunions': <Object?>[]},
        }),
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      );
    });

void _preparer() {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  ZoneTurfService.viderCachePourResetComplet();
  DataRefreshService.instance.viderMemoirePourResetComplet();
  CoteTrackerService.instance.arreter();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-P — `ProgrammeScreen`
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-P — ProgrammeScreen : une panne n\'est pas une absence',
      (WidgetTester tester) async {
    _preparer();

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
          ],
          child: const MaterialApp(home: ProgrammeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Le service tente et ÉCHOUE : c'est l'état que l'écran doit rendre.
      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final svc = DataRefreshService.instance;
      debugPrint('[MESURE A21-P] service : '
          'issue=${svc.derniereIssue?.name} lastError=${svc.lastError != null} '
          'reunions=${svc.reunions.length}');

      expect(svc.lastError, isNotNull,
          reason: 'la panne doit être publiée par le service');

      final bool erreurAffichee =
          find.text('Réseau indisponible').evaluate().isNotEmpty;
      final bool absenceAffichee = tester
          .widgetList<Text>(find.byType(Text))
          .any((t) => (t.data ?? '').contains('Aucune course'));

      debugPrint('[MESURE A21-P] ecran : '
          'titrePanne=$erreurAffichee absenceAffichee=$absenceAffichee');

      expect(erreurAffichee, isTrue,
          reason: 'une panne réseau doit produire le titre d\'échec de l\'écran');
      expect(absenceAffichee, isFalse,
          reason: 'une panne ne doit JAMAIS être présentée comme une absence '
              'réelle de courses (§2)');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, _clientPanne);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-H — `HomeScreen`
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-H — HomeScreen : une panne n\'est pas une absence',
      (WidgetTester tester) async {
    _preparer();

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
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

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final bool erreurAffichee = find
          .text('Impossible de charger le programme PMU')
          .evaluate()
          .isNotEmpty;
      final bool absenceAffichee = tester
          .widgetList<Text>(find.byType(Text))
          .any((t) => (t.data ?? '').contains('Aucune course'));

      debugPrint('[MESURE A21-H] ecran : '
          'titrePanne=$erreurAffichee absenceAffichee=$absenceAffichee');

      expect(erreurAffichee, isTrue,
          reason: 'une panne réseau doit produire le titre d\'échec de l\'écran');
      expect(absenceAffichee, isFalse,
          reason: 'une panne ne doit JAMAIS être présentée comme une absence '
              'réelle de courses (§2)');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, _clientPanne);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-PV — `ProgrammeScreen` : journée réellement vide
  //
  //  Symétrique du témoin A21-5 : ici l'absence est RÉELLE, elle ne doit pas
  //  produire de titre d'échec.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-PV — ProgrammeScreen : journée vide sans titre d\'échec',
      (WidgetTester tester) async {
    _preparer();

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
          ],
          child: const MaterialApp(home: ProgrammeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final svc = DataRefreshService.instance;
      debugPrint('[MESURE A21-PV] issue=${svc.derniereIssue?.name} '
          'lastError=${svc.lastError}');

      expect(svc.derniereIssue, IssueChargement.aucuneCourse);
      expect(svc.lastError, isNull);

      final bool erreurAffichee =
          find.text('Réseau indisponible').evaluate().isNotEmpty;
      expect(erreurAffichee, isFalse,
          reason: 'une journée sans course ne doit pas produire de titre '
              'd\'échec');

      // Le cycle a réussi : il a démarré le tracker de cotes (timer
      // périodique de 3 min). On l'arrête avant de rendre la main, sans quoi
      // `FakeAsync` signale une minuterie en suspens.
      CoteTrackerService.instance.arreter();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, _clientJourneeVide);
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A21-PS — `ProgrammeScreen` : la correction de panne n'arme AUCUNE boucle
  //
  //  La resynchronisation ajoutée est conditionnée à `_error != svc.lastError`
  //  — un prédicat de changement RÉEL. Ce témoin le prouve : sous panne
  //  persistante, plus aucune image ne reste programmée après convergence.
  // ═══════════════════════════════════════════════════════════════════════
  testWidgets('A21-PS — ProgrammeScreen : panne persistante, aucune boucle',
      (WidgetTester tester) async {
    _preparer();

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DataRefreshService>.value(
                value: DataRefreshService.instance),
            ChangeNotifierProvider<NavigationNotifier>(
                create: (_) => NavigationNotifier()),
          ],
          child: const MaterialApp(home: ProgrammeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      await DataRefreshService.instance.refresh();
      await tester.pump();
      await tester.pump();

      // Laisser la synchronisation se poser.
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      bool frameArmee = false;
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (tester.binding.hasScheduledFrame) frameArmee = true;
      }

      debugPrint('[MESURE A21-PS] panne persistante : frameArmee=$frameArmee');

      expect(frameArmee, isFalse,
          reason: 'la resynchronisation de panne ne doit armer aucune '
              'reconstruction permanente');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, _clientPanne);
  });
}
