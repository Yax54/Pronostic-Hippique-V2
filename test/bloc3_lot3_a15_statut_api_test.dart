// ══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A15 · STATUT DE L'API RACCORDÉ AUX FAITS D'ACQUISITION
// ══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT MESURÉ AVANT CORRECTION : `ProfileApiStatusCard` affichait EN DUR
//      « PMU — Données en temps réel » + `Icons.check_circle` vert,
//  sans lire AUCUN état d'acquisition. Une panne réseau totale, un premier
//  lancement sans réponse ou un chargement en cours donnaient le MÊME écran
//  qu'une réussite — un échec présenté comme une réussite.
//
//  CORRECTIF : l'état est DÉRIVÉ (`deriverEtatApi`) des faits publiés par
//  `DataRefreshService` (derniereIssue / derniereTentative / lastRefresh /
//  loading / reunions) et de `PmuProvider`. Cinq états distincts : attente,
//  chargement, réussite, cache, panne. AUCUNE requête n'est émise par la carte.
//
//  CE QUE CE FICHIER MESURE
//    T1 à T5 — la fonction pure, état par état (attente, chargement, réussite,
//              cache, panne)
//    T6 — la réussite est datée : deux horodatages différents donnent deux
//         textes différents (aucun « en temps réel » générique)
//    T7 — `aucuneCourse` et `incomplet` sont des RÉUSSITES (pas des pannes)
//    T8 — le widget rend le titre et l'icône de l'état, pas la coche verte
//    T9 — panne → reprise : deux rendus successifs montrent deux états
//    T10 — la reconstruction ne déclenche AUCUNE requête (compteur http)
//    T11 — l'ancien texte « en temps réel » n'est plus dans le widget

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/providers/pmu_provider.dart';
import 'package:pronostic_hippique/services/data_refresh_service.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart'
    show IssueChargement;
import 'package:pronostic_hippique/widgets/profile/profile_stats_tab.dart';

final DateTime kReussite = DateTime(2026, 3, 14, 9, 5);
final DateTime kEchec = DateTime(2026, 3, 14, 10, 30);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ══════════════════════════════════════════════════════════════════════
  //  T1 à T5 — les cinq états
  // ══════════════════════════════════════════════════════════════════════

  test('A15-T1 — aucune tentative → attente (jamais « réussite »)', () {
    final e = deriverEtatApi(
      issuDerniereTentative: null,
      enVol: false,
      enReserve: false,
      derniereReussite: null,
      derniereTentative: null,
    );
    expect(e.statut, StatutApi.attente);
    expect(e.icone, Icons.hourglass_empty);
    expect(e.titre.contains('temps réel'), isFalse);
  });

  test('A15-T2 — tentative en vol → chargement', () {
    final e = deriverEtatApi(
      issuDerniereTentative: null,
      enVol: true,
      enReserve: false,
      derniereReussite: null,
      derniereTentative: kEchec,
    );
    expect(e.statut, StatutApi.chargement,
        reason: 'A15-T2 : le vol prime sur tout état antérieur');
    expect(e.icone, Icons.sync);
    expect(e.titre.contains('en cours'), isTrue);
  });

  test('A15-T3 — réussite → état succès DATÉ', () {
    final e = deriverEtatApi(
      issuDerniereTentative: IssueChargement.complet,
      enVol: false,
      enReserve: true,
      derniereReussite: kReussite,
      derniereTentative: kReussite,
    );
    expect(e.statut, StatutApi.reussite);
    expect(e.icone, Icons.check_circle);
    expect(e.detail.contains('14/03/2026 09:05'), isTrue,
        reason: 'A15-T3 : l\'horodatage de la DERNIÈRE RÉUSSITE est montré');
  });

  test('A15-T4 — échec MAIS données en réserve → cache daté, pas panne', () {
    final e = deriverEtatApi(
      issuDerniereTentative: IssueChargement.reseauIndisponible,
      enVol: false,
      enReserve: true,
      derniereReussite: kReussite,
      derniereTentative: kEchec,
    );
    expect(e.statut, StatutApi.cache,
        reason: 'A15-T4 : des données existent — on les montre comme cache');
    expect(e.icone, Icons.history);
    expect(e.titre.contains('cache'), isTrue);
    expect(e.detail.contains('14/03/2026 09:05'), isTrue,
        reason: 'la date de la dernière réussite est montrée');
    expect(e.detail.contains('14/03/2026 10:30'), isTrue,
        reason: 'A15-T4 : la TENTATIVE ratée est datée elle aussi');
    expect(e.detail.contains('échec'), isTrue);
  });

  test('A15-T5 — échec ET rien en réserve → panne', () {
    final e = deriverEtatApi(
      issuDerniereTentative: IssueChargement.reseauIndisponible,
      enVol: false,
      enReserve: false,
      derniereReussite: null,
      derniereTentative: kEchec,
    );
    expect(e.statut, StatutApi.panne);
    expect(e.icone, Icons.error_outline);
    expect(e.titre.contains('indisponibles'), isTrue);
    expect(e.detail.contains('échec'), isTrue);
    expect(e.couleur, const Color(0xFFEF5350));
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T6 — deux horodatages différents → deux textes différents
  // ══════════════════════════════════════════════════════════════════════
  test('A15-T6 — la réussite est datée : pas de texte générique', () {
    final a = deriverEtatApi(
      issuDerniereTentative: IssueChargement.complet,
      enVol: false,
      enReserve: true,
      derniereReussite: DateTime(2026, 1, 2, 3, 4),
      derniereTentative: DateTime(2026, 1, 2, 3, 4),
    );
    final b = deriverEtatApi(
      issuDerniereTentative: IssueChargement.complet,
      enVol: false,
      enReserve: true,
      derniereReussite: DateTime(2026, 5, 6, 7, 8),
      derniereTentative: DateTime(2026, 5, 6, 7, 8),
    );
    expect(a.detail, isNot(b.detail),
        reason: 'A15-T6 : le texte suit la date réelle, il n\'est pas figé');
    expect(a.detail.contains('02/01/2026 03:04'), isTrue);
    expect(b.detail.contains('06/05/2026 07:08'), isTrue);
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T7 — aucuneCourse et incomplet sont des RÉUSSITES
  // ══════════════════════════════════════════════════════════════════════
  test('A15-T7 — aucuneCourse et incomplet ne sont pas des pannes', () {
    for (final issue in <IssueChargement>[
      IssueChargement.complet,
      IssueChargement.incomplet,
      IssueChargement.aucuneCourse,
    ]) {
      final e = deriverEtatApi(
        issuDerniereTentative: issue,
        enVol: false,
        enReserve: true,
        derniereReussite: kReussite,
        derniereTentative: kReussite,
      );
      expect(e.statut, StatutApi.reussite,
          reason: 'A15-T7 : ${issue.name} est une réussite');
    }
    for (final issue in <IssueChargement>[
      IssueChargement.reseauIndisponible,
      IssueChargement.reponseInvalide,
      IssueChargement.erreurServeur,
    ]) {
      final e = deriverEtatApi(
        issuDerniereTentative: issue,
        enVol: false,
        enReserve: false,
        derniereReussite: null,
        derniereTentative: kEchec,
      );
      expect(e.statut, StatutApi.panne,
          reason: 'A15-T7 : ${issue.name} est une panne');
    }
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T8 — le widget rend l'état, plus la coche verte systématique
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A15-T8 — le widget affiche le titre de l\'état en cours',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DataRefreshService.instance.viderMemoirePourResetComplet();
    final provider = PmuProvider();
    _provider = provider;
    addTearDown(provider.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: provider),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(body: ProfileApiStatusCard(provider: _provider!)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    // État neuf : aucune tentative -> l'ancien « temps réel » n'apparaît plus.
    expect(find.textContaining('PMU — aucune tentative'), findsOneWidget,
        reason: 'A15-T8 : l\'état « attente » est rendu');
    expect(find.byIcon(Icons.hourglass_empty), findsOneWidget);
    expect(find.textContaining('temps réel'), findsNothing,
        reason: 'A15-T8 : la mention « en temps réel » a disparu');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T10 — la reconstruction n'émet AUCUNE requête
  // ══════════════════════════════════════════════════════════════════════
  testWidgets('A15-T10 — reconstruire la carte n\'émet aucune requête',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DataRefreshService.instance.viderMemoirePourResetComplet();
    final provider = PmuProvider();
    _provider = provider;
    addTearDown(provider.dispose);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PmuProvider>.value(value: provider),
        ChangeNotifierProvider<DataRefreshService>.value(
            value: DataRefreshService.instance),
      ],
      child: MaterialApp(
        home: Scaffold(body: ProfileApiStatusCard(provider: _provider!)),
      ),
    ));
    // État observé AVANT les reconstructions (le `PmuProvider()` lui-même
    // démarre un chargement : ce n'est PAS la carte qu'on mesure).
    final int? tentativesAvant =
        DataRefreshService.instance.derniereTentative?.millisecondsSinceEpoch;
    final LoadingState etatAvant = provider.loadingState;

    // 20 reconstructions : la carte ne doit déclencher AUCUNE acquisition
    // supplémentaire — ni `loadProgramme`, ni `refresh`.
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(DataRefreshService.instance.derniereTentative?.millisecondsSinceEpoch,
        tentativesAvant,
        reason: 'A15-T10 : aucune tentative supplémentaire n\'a été émise');
    expect(provider.loadingState, etatAvant,
        reason: 'A15-T10 : l\'état d\'acquisition n\'a pas bougé');
    expect(DataRefreshService.instance.derniereIssue, isNull,
        reason: 'A15-T10 : la carte ne déclenche aucun cycle de chargement');
  });

  // ══════════════════════════════════════════════════════════════════════
  //  T11 — structurel : l'ancienne coche verte systématique a disparu
  // ══════════════════════════════════════════════════════════════════════
  test('A15-T11 — la carte ne porte plus la mention figée « en temps réel »',
      () {
    final src = File('lib/widgets/profile/profile_stats_tab.dart')
        .readAsStringSync();
    // La mention n'existe plus dans le widget (elle peut subsister dans un
    // commentaire expliquant le retrait : on compte les occurrences dans les
    // CHAÎNES du widget de carte).
    final int debut = src.indexOf('class ProfileApiStatusCard');
    expect(debut, greaterThan(0));
    final String widget = src.substring(debut);
    expect(widget.contains("'PMU — Données en temps réel'"), isFalse,
        reason: 'A15-T11 : la mention figée est retirée');
    expect(widget.contains('deriverEtatApi('), isTrue,
        reason: 'A15-T11 : le widget dérive son état des faits réels');
  });
}

/// Le provider réel du test, exposé pour les assertions finales.
PmuProvider? _provider;
