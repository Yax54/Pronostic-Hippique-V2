// É10 renforcée — recensement EN LECTURE SEULE des tickets Placé déjà
// enregistrés dont le verdict ou le gain ne concorde pas avec les données
// officielles (suites des défauts corrigés par `0f7a288` et `111a3f4`).
//
// Captures authentiques du 15/11/2026 :
//   R1C6 : 15 inscrits, arrivée 9-4-15-10 ; Placé payé : 9 (3,00), 4 (2,60),
//          15 (6,90) ;
//   R2C2 : 7 inscrits, arrivée 3-1-2-6 ; Placé payé : 3 (2,60), 1 (7,30).
//
//   RT-01  Simple Placé 3e sur 15 inscrits, enregistré PERDU (défaut D1) ;
//   RT-02  Gagnant+Placé 3e sur 7 inscrits, enregistré GAGNÉ (défaut D1) ;
//   RT-03  Simple Placé 3e sur 7 inscrits, enregistré GAGNÉ (défaut D2) ;
//   RT-04  Simple Placé payé, gain enregistré au rapport du mauvais cheval
//          (défaut D2) : 20,00 € enregistrés, 59,00 € officiels ;
//   RT-05  tickets corrects : aucun n'est signalé ;
//   RT-06  nombre d'inscrits inconnu : « à vérifier » au rang 3 seulement ;
//          sans arrivée : « non examinable », jamais classé ;
//   RT-07  lecture seule : tickets, mémoire IA et stockage inchangés, aucun
//          échange réseau ;
//   RT-08  onglet d'audit : ce qui est affiché ;
//   RT-09  écran Audit : cinquième onglet présent.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/screens/audit_screen.dart';
import 'package:pronostic_hippique/services/alert_service.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recensement_tickets_place.dart';
import 'package:pronostic_hippique/widgets/ia/ia_tab_verification_gains.dart';

import 'support/harnais_pmu_officiel.dart';

const String kJour = '15112026';
final DateTime kDepart = DateTime(2026, 11, 15, 14, 30);

TrackedCourse suivi(int r, int c, String type, int numero, bool gagne,
        List<int> arrivee, {double mise = 10}) =>
    TrackedCourse(
      numReunion: r,
      numCourse: c,
      nomCourse: 'PRIX R${r}C$c',
      hippodrome: 'AUTEUIL',
      heureDepart: kDepart,
      nomCheval: 'CHEVAL_$numero',
      numeroCheval: numero,
      miseEngagee: mise,
      typePari: type,
      numerosJoues: <int>[numero],
      isGagne: gagne,
      arriveeFinale: arrivee,
      messageResultat: 'Résultat déjà enregistré',
    );

UserPrediction pari(String id, int r, int c, String type, int numero,
        bool correct, {double mise = 10, double? gain}) =>
    UserPrediction(
      id: id,
      dateStr: '2026-11-15',
      numReunion: r,
      numCourse: c,
      nomCourse: 'PRIX R${r}C$c',
      hippodrome: 'AUTEUIL',
      numeroCheval: numero,
      nomCheval: 'CHEVAL_$numero',
      cote: 5.0,
      typePari: type,
      createdAt: kDepart,
      isCorrect: correct,
      montantMise: mise,
      gainRealise: gain,
      numerosJoues: <int>[numero],
    );

List<int> arr(int r, int c) => arriveeAuthentique(kJour, r, c);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 120));

  test('RT-01 — Simple Placé 3e sur 15 inscrits enregistré perdu', () async {
    await amorcerMemoireEtDepotVides(const []);
    await amorcerArriveesOfficielles(kJour, [(1, 6)]);
    final t = suivi(1, 6, 'Simple Placé', 15, false, arr(1, 6));
    var r = recenserTicketsPlace(suivis: [t]);
    expect(r.nbExamines, 1);
    var c = r.concernes.single;
    expect(c.motif, MotifTicketPlace.perduMaisPaye);
    expect(c.preuve, PreuveRecensement.probable);
    expect(c.rang, 3);
    expect(c.nbInscrits, 15);
    expect(c.netOfficiel, isNull, reason: 'aucun rapport conservé : pas de €');

    await conserverResultatsOfficiels(kJour, [(1, 6)]);
    r = recenserTicketsPlace(suivis: [t]);
    c = r.concernes.single;
    expect(c.motif, MotifTicketPlace.perduMaisPaye);
    expect(c.preuve, PreuveRecensement.etabli);
    expect(c.netOfficiel, closeTo(10 * 6.90 - 10, 1e-6));
  }, timeout: delai);

  test('RT-02 — Gagnant+Placé 3e sur 7 inscrits enregistré gagné', () async {
    await amorcerMemoireEtDepotVides(const []);
    await amorcerArriveesOfficielles(kJour, [(2, 2)]);
    final r = recenserTicketsPlace(
        suivis: [suivi(2, 2, 'Gagnant+Placé', 2, true, arr(2, 2))]);
    final c = r.concernes.single;
    expect(c.motif, MotifTicketPlace.gagneMaisNonPaye);
    expect(c.preuve, PreuveRecensement.probable);
    expect(c.nbInscrits, 7);
    // Contre-épreuve : le vainqueur (n°3) et le 2e (n°1) ne sont pas signalés.
    expect(
        recenserTicketsPlace(suivis: [
          suivi(2, 2, 'Gagnant+Placé', 3, true, arr(2, 2)),
          suivi(2, 2, 'Gagnant+Placé', 1, true, arr(2, 2)),
        ]).concernes,
        isEmpty);
  }, timeout: delai);

  test('RT-03 — Simple Placé 3e sur 7 inscrits enregistré gagné', () async {
    await amorcerMemoireEtDepotVides(const []);
    await conserverResultatsOfficiels(kJour, [(2, 2)]);
    final r = recenserTicketsPlace(
        paris: [pari('p1', 2, 2, 'Simple Placé', 2, true, gain: 16.0)]);
    final c = r.concernes.single;
    expect(c.source, 'profil');
    expect(c.courseKey, 'R2C2_$kJour');
    expect(c.motif, MotifTicketPlace.gagneMaisNonPaye);
    expect(c.preuve, PreuveRecensement.etabli);
    expect(c.gainEnregistre, 16.0);
    expect(c.netOfficiel, closeTo(-10.0, 1e-9));
  }, timeout: delai);

  test('RT-04 — gain enregistré au rapport du mauvais cheval', () async {
    await amorcerMemoireEtDepotVides(const []);
    await conserverResultatsOfficiels(kJour, [(1, 6)]);
    // Défaut D2 : rapport du PREMIER cheval du bloc (n°9 : 3,00) appliqué au
    // n°15 → 10 × 3,00 − 10 = 20,00 €. Officiel : 10 × 6,90 − 10 = 59,00 €.
    final r = recenserTicketsPlace(
        paris: [pari('p1', 1, 6, 'Simple Placé', 15, true, gain: 20.0)]);
    final c = r.concernes.single;
    expect(c.motif, MotifTicketPlace.gainDifferent);
    expect(c.preuve, PreuveRecensement.etabli);
    expect(c.gainEnregistre, 20.0);
    expect(c.netOfficiel, closeTo(59.0, 1e-6));
  }, timeout: delai);

  test('RT-05 — tickets corrects : aucun signalement', () async {
    await amorcerMemoireEtDepotVides(const []);
    await amorcerArriveesOfficielles(kJour, [(1, 6), (2, 2)]);
    await conserverResultatsOfficiels(kJour, [(1, 6), (2, 2)]);
    final r = recenserTicketsPlace(suivis: [
      suivi(1, 6, 'Simple Placé', 15, true, arr(1, 6)), // 3e sur 15 : payé
      suivi(1, 6, 'Simple Placé', 10, false, arr(1, 6)), // 4e : perdu
      suivi(2, 2, 'Simple Placé', 2, false, arr(2, 2)), // 3e sur 7 : perdu
      suivi(2, 2, 'Gagnant+Placé', 2, false, arr(2, 2)),
      suivi(1, 6, 'Tiercé', 9, true, arr(1, 6)), // hors périmètre
    ], paris: [
      pari('ok', 1, 6, 'Simple Placé', 9, true, gain: 20.0), // 10 × 3,00 − 10
      pari('att', 1, 6, 'Simple Placé', 4, true), // gain non renseigné
    ]);
    expect(r.nbExamines, 6, reason: 'le Tiercé n\'est pas examiné');
    expect(r.nbNonExaminables, 0);
    expect(r.concernes, isEmpty);
  }, timeout: delai);

  test('RT-06 — inscrits inconnus, arrivée absente', () async {
    await amorcerMemoireEtDepotVides(const []);
    final r = recenserTicketsPlace(suivis: [
      suivi(2, 2, 'Simple Placé', 2, true, arr(2, 2)), // 3e, inscrits ?
      suivi(2, 2, 'Simple Placé', 6, false, arr(2, 2)), // 4e : rien à dire
      suivi(2, 2, 'Simple Placé', 1, true, arr(2, 2)), // 2e : rien à dire
      suivi(1, 6, 'Simple Placé', 15, false, const <int>[]), // pas d'arrivée
    ], paris: [
      UserPrediction(
          id: 'x',
          dateStr: 'illisible',
          numReunion: 1,
          numCourse: 1,
          nomCourse: 'P',
          hippodrome: 'H',
          numeroCheval: 1,
          nomCheval: 'C',
          cote: 2,
          typePari: 'Simple Placé',
          createdAt: kDepart,
          isCorrect: true),
    ]);
    expect(r.nbExamines, 5);
    expect(r.nbNonExaminables, 2);
    final c = r.concernes.single;
    expect(c.preuve, PreuveRecensement.aVerifier);
    expect(c.numero, 2);
    expect(c.nbInscrits, isNull);
  }, timeout: delai);

  test('RT-07 — lecture seule : rien n\'est modifié, aucun réseau', () async {
    await amorcerMemoireEtDepotVides([
      pronosticSur('R2C2_$kJour',
          typePari: 'Simple Placé',
          ordreIA: [2, 3, 1, 6, 7, 4],
          arrivee: arr(2, 2)),
    ]);
    await amorcerArriveesOfficielles(kJour, [(1, 6), (2, 2)]);
    await conserverResultatsOfficiels(kJour, [(1, 6), (2, 2)]);
    final suivis = [suivi(1, 6, 'Simple Placé', 15, false, arr(1, 6))];
    final paris = [pari('p1', 2, 2, 'Simple Placé', 2, true, gain: 16.0)];
    Future<String> etat() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      return json.encode(<String, dynamic>{
        's': suivis.map((t) => t.toJson()).toList(),
        'p': paris.map((p) => p.toJson()).toList(),
        'ia': IaMemoryService.instance.pronostics.map((p) => p.toJson()).toList(),
        'poids': IaMemoryService.instance.poids.toJson(),
        'seuils': IaMemoryService.instance.seuilsConfiance.toJson(),
        'prefs': {
          for (final k in (prefs.getKeys().toList()..sort())) k: '${prefs.get(k)}'
        },
      });
    }

    final avant = await etat();
    late RecensementTicketsPlace r;
    final reseau = await sousCapturesAuthentiques(() async {
      r = recenserTicketsPlace(suivis: suivis, paris: paris);
    });
    expect(r.concernes.length, 2, reason: 'témoin : le recensement a travaillé');
    expect(reseau.total, 0);
    expect(await etat(), avant);
    expect(suivis.single.isGagne, isFalse, reason: 'verdict non réécrit');
    expect(paris.single.gainRealise, 16.0, reason: 'gain non réécrit');
  }, timeout: delai);

  testWidgets('RT-08 — onglet d\'audit : affichage', (tester) async {
    late List<TrackedCourse> suivis;
    late List<UserPrediction> paris;
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides([
        pronosticSur('R2C2_$kJour',
            typePari: 'Simple Placé',
            ordreIA: [2, 3, 1, 6, 7, 4],
            arrivee: arr(2, 2)),
        pronosticSur('R1C6_$kJour',
            typePari: 'Gagnant+Placé',
            ordreIA: [15, 9, 4, 10, 1, 11],
            arrivee: arr(1, 6)),
      ]);
      await amorcerArriveesOfficielles(kJour, [(1, 6), (2, 2)]);
      await conserverResultatsOfficiels(kJour, [(1, 6), (2, 2)]);
      suivis = [suivi(1, 6, 'Simple Placé', 15, false, arr(1, 6))];
      paris = [pari('p1', 1, 6, 'Simple Placé', 15, true, gain: 20.0)];
    });
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(700, 2600);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              backgroundColor: const Color(0xFF0D1B2A),
              body: IaTabVerificationGains(suivis: suivis, paris: paris))));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
    });
    expect(tester.takeException(), isNull);
    expect(find.text('Tickets Placé examinés'), findsOneWidget);
    expect(find.text('R1C6_$kJour · Simple Placé · N°15'), findsNWidgets(2));
    expect(find.text('enregistré perdu, place payée'), findsOneWidget);
    expect(find.text('gain enregistré différent du gain officiel'),
        findsOneWidget);
    expect(find.text('Gain enregistré : 20.00 €'), findsOneWidget);
    expect(find.text('Net officiel : 59.00 €'), findsNWidgets(2));
    expect(find.text('Preuve : établi (rapport officiel conservé)'),
        findsNWidgets(2));
    expect(find.textContaining('Aucun ticket n\'est modifié ni recalculé'),
        findsOneWidget);
    // Mémoire IA : 2 conseils Placé, 2 comptés réussis, 1 seul payé.
    expect(find.text('Conseils Placé résolus'), findsOneWidget);
    expect(find.text('Réussis mais non payés'), findsOneWidget);
    final valeurs = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .toList();
    final i = valeurs.indexOf('Réussis mais non payés');
    expect(valeurs[i + 1], '1');
    expect(valeurs[valeurs.indexOf('À une place payée (règlement)') + 1], '1');
    expect(valeurs[valeurs.indexOf('Comptés réussis (rang ≤ 3)') + 1], '2');
  }, timeout: delai);

  testWidgets('RT-09 — écran Audit : cinquième onglet', (tester) async {
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(const []);
    });
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 1600);
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: AuditScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    });
    expect(find.text('🎫 Paris Placé'), findsOneWidget);
    expect(find.text('📊 19 Critères'), findsOneWidget);
    expect(find.byType(Tab), findsNWidgets(5));
  }, timeout: delai);
}
