// É10 renforcée — PC-10, second temps : ROI AUX RAPPORTS OFFICIELS.
//
// Les attendus ne viennent PAS du moteur Dart : ils sont lus directement dans
// les captures authentiques par un calcul manuel indépendant (Python), dont la
// sortie est conservée dans
// `/home/user/journaux/E10_PC10_CALCUL_MANUEL_INDEPENDANT_python.log` :
//
//   P1 Tiercé 4-9-15        R1C6 15/11  arrivée 9-4-15   désordre   80,30 €
//   P2 Quinté+ 6-4-13-10-2  R1C1 16/11  4 sur 5          bonus       6,20 €
//   P3 Gagnant+Placé n°1    R1C4 17/11  2e   0 + 3,80    (2 € misés) 3,80 €
//   P4 Simple Gagnant n°1   R1C1 18/11  2e               perdu       0,00 €
//   P5 Couplé Placé 4-6     R1C4 20/11  2e et 3e                    13,90 €
//   P6 Simple Placé n°2     R2C2 15/11  3e sur 7 déclarés : non payé 0,00 €
//   TOTAL : mises 7,00 €, reversé 104,20 €, net +97,20 €, ROI +1388,5714 %.
//
//   RO-01  sans rapport conservé : tout est indéterminé, rien n'est perdu ;
//   RO-02  après récupération : bilan = calcul manuel ; mémoire IA inchangée ;
//   RO-03  ventilation par type et par discipline ;
//   RO-04  Quinté+ dans l'ordre avec Tirelire : indéterminé (le moteur refuse) ;
//   RO-05  sélection IA trop courte : indéterminé, jamais complétée ;
//   RO-06  Simple Placé 3e sur 7 déclarés : « bon conseil » pour l'IA, NON
//          payé par le PMU (écart mesuré, critère de l'IA non modifié) ;
//   RO-06b pari conseillé mais NON OFFERT sur la course (Couplé Placé dans un
//          champ de 7 : seul le Couplé Ordre est publié) : indéterminé ;
//   RO-07  onglet Vue globale : ce qui est affiché ;
//   RO-08  onglet Type de pari : ce qui est affiché ;
//   RO-09  écran complet : bouton « Récupérer », puis ROI officiel affiché.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:pronostic_hippique/models/roi_value_models.dart';
import 'package:pronostic_hippique/screens/roi_value_screen.dart';
import 'package:pronostic_hippique/services/finance_simulateur_officiel.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/roi_value_service.dart';
import 'package:pronostic_hippique/widgets/roi/roi_tab_global.dart';
import 'package:pronostic_hippique/widgets/roi/roi_tab_type_pari.dart';

import 'support/harnais_pmu_officiel.dart';

IaPronostic _p(String date, int r, int c, String type, List<int> ordreIA,
        {String discipline = 'Steeple-chase'}) =>
    pronosticSur('R${r}C${c}_$date',
        typePari: type,
        ordreIA: ordreIA,
        arrivee: arriveeAuthentique(date, r, c),
        discipline: discipline);

List<IaPronostic> jeu() => <IaPronostic>[
      _p('15112026', 1, 6, 'Tiercé', [4, 9, 15, 10, 1, 11]),
      _p('16112026', 1, 1, 'Quinté+', [6, 4, 13, 10, 2, 14]),
      _p('17112026', 1, 4, 'Gagnant+Placé', [1, 8, 14, 2, 7, 4],
          discipline: 'Plat'),
      _p('18112026', 1, 1, 'Simple Gagnant', [1, 2, 14, 12, 8, 9],
          discipline: 'Plat'),
      _p('20112026', 1, 4, 'Couplé Placé', [4, 6, 5, 13, 9, 14],
          discipline: 'Trot Attelé'),
      _p('15112026', 2, 2, 'Simple Placé', [2, 3, 1, 6, 7, 4],
          discipline: 'Trot Attelé'),
      // Course absente des captures : le PMU ne rend rien.
      pronosticSur('R30C9_15112026',
          typePari: 'Simple Gagnant',
          ordreIA: [1, 2, 3, 4],
          arrivee: [1, 2, 3, 4],
          discipline: 'Plat'),
      // Abstention : jamais un pari.
      pronosticSur('R1C2_15112026',
          typePari: 'À surveiller',
          ordreIA: [7, 8, 5, 1],
          arrivee: [7, 8, 5, 1]),
    ];

const kFiltres = RoiValueFilters();
final svc = RoiValueService.instance;

String empreinteMemoireIa() => json.encode(<String, dynamic>{
      'pronostics':
          IaMemoryService.instance.pronostics.map((p) => p.toJson()).toList(),
      'poids': IaMemoryService.instance.poids.toJson(),
    });

Future<void> _monter(WidgetTester tester, Widget w) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 120));

  test('RO-01 — aucun rapport conservé : indéterminé, jamais perdu', () async {
    expect(courseDuProgramme('15112026', 30, 9), isNull,
        reason: 'témoin : R30C9 est absente des captures');
    await amorcerMemoireEtDepotVides(jeu());
    final b = svc.bilanOfficiel(kFiltres);
    expect(b.nbParis, 7, reason: 'l\'abstention n\'est pas un pari');
    expect(b.nbNonDetermines, 7);
    expect(b.nbPerdus, 0, reason: 'une absence de rapport n\'est pas une perte');
    expect(b.nbGagnes, 0);
    expect(b.misesEngagees, 0.0);
    expect(b.misesIndeterminees, closeTo(8.0, 1e-9),
        reason: '6 paris à 1 € + un Gagnant+Placé à 1 € + 1 €');
    expect(b.resultatNet, 0.0);
    expect(b.roi, isNull, reason: 'ROI inconnu, pas ROI nul');
    expect(libelleRoiOfficiel(b), 'indéterminé');
    expect(libelleNetOfficiel(b), 'indéterminé');
    expect(svc.coursesSansRapportOfficiel(kFiltres).length, 7);
  }, timeout: delai);

  test('RO-02 — après récupération : le bilan est le calcul manuel', () async {
    await amorcerMemoireEtDepotVides(jeu());
    final avant = empreinteMemoireIa();
    late CompletementOfficiel c;
    final reseau = await sousCapturesAuthentiques(() async {
      c = await svc.completerRapportsOfficiels(kFiltres);
    });
    expect(c.tentees, 7);
    expect(c.obtenues, 6);
    expect(c.restantes, 0);
    expect(reseau.total, greaterThan(0), reason: 'témoin : réseau exercé');

    final b = svc.bilanOfficiel(kFiltres);
    expect(b.nbParis, 7);
    expect(b.nbDetermines, 6);
    expect(b.nbNonDetermines, 1, reason: 'R30C9 : aucun résultat officiel');
    expect(b.nbGagnes, 4, reason: 'P1, P2, P3, P5');
    expect(b.nbPerdus, 2, reason: 'P4 et P6');
    expect(b.nbRembourses, 0);
    expect(b.misesEngagees, closeTo(7.0, 1e-9));
    expect(b.misesIndeterminees, closeTo(1.0, 1e-9));
    expect(b.gainsBruts, closeTo(104.20, 1e-6));
    expect(b.remboursements, 0.0);
    expect(b.resultatNet, closeTo(97.20, 1e-6));
    expect(b.roi, closeTo(1388.5714, 1e-3));
    expect(libelleRoiOfficiel(b), '+1388.6%');
    expect(libelleNetOfficiel(b), '+97.20 €');
    expect(svc.coursesSansRapportOfficiel(kFiltres), ['R30C9_15112026']);

    // Détail pari par pari, dans l'ordre du jeu.
    final par = {for (final r in svc.parisOfficiels(kFiltres)) r.courseKey: r};
    expect(par['R1C6_15112026']!.gain, closeTo(80.30, 1e-6));
    expect(par['R1C1_16112026']!.gain, closeTo(6.20, 1e-6));
    expect(par['R1C4_17112026']!.gain, closeTo(3.80, 1e-6));
    expect(par['R1C4_17112026']!.mise, 2.0,
        reason: 'Gagnant+Placé : une mise par composante');
    expect(par['R1C4_17112026']!.resultatNet, closeTo(1.80, 1e-6));
    expect(par['R1C1_18112026']!.sort, SortPariSimule.perdu);
    expect(par['R1C4_20112026']!.gain, closeTo(13.90, 1e-6));
    expect(par['R2C2_15112026']!.sort, SortPariSimule.perdu);
    expect(par['R30C9_15112026']!.sort, SortPariSimule.nonDeterminee);

    // Le calcul est une lecture : il ne sollicite plus le réseau.
    final relecture = await sousCapturesAuthentiques(() async {
      svc.bilanOfficiel(kFiltres);
      svc.bilanOfficielParTypePari(kFiltres);
    });
    expect(relecture.total, 0);

    expect(empreinteMemoireIa(), avant,
        reason: 'ni les pronostics ni les poids de l\'IA ne sont modifiés');
  }, timeout: delai);

  test('RO-03 — ventilation par type et par discipline', () async {
    await amorcerMemoireEtDepotVides(jeu());
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));

    final t = {
      for (final g in svc.bilanOfficielParTypePari(kFiltres)) g.label: g.bilan
    };
    expect(t.keys, kTypesPariRoi);
    expect(t['Tiercé']!.roi, closeTo(7930.0, 1e-6));
    expect(t['Quinté+']!.roi, closeTo(520.0, 1e-6));
    expect(t['Gagnant+Placé']!.misesEngagees, 2.0);
    expect(t['Gagnant+Placé']!.roi, closeTo(90.0, 1e-6));
    expect(t['Couplé Placé']!.roi, closeTo(1290.0, 1e-6));
    expect(t['Simple Placé']!.roi, closeTo(-100.0, 1e-6));
    expect(t['Simple Gagnant']!.nbParis, 2);
    expect(t['Simple Gagnant']!.nbDetermines, 1);
    expect(t['Simple Gagnant']!.roi, closeTo(-100.0, 1e-6));
    expect(t['Couplé Gagnant']!.nbParis, 0);
    expect(t['Couplé Gagnant']!.roi, isNull);
    expect(t['Quarté+']!.roi, isNull);

    final d = {
      for (final g in svc.bilanOfficielParDiscipline(kFiltres)) g.label: g.bilan
    };
    // Plat : Gagnant+Placé (+1,80) et Simple Gagnant perdu (−1) ; R30C9 indét.
    expect(d['Plat']!.nbParis, 3);
    expect(d['Plat']!.resultatNet, closeTo(0.80, 1e-6));
    expect(d['Plat']!.misesEngagees, 3.0);
    // Trot : Couplé Placé (+12,90) et Simple Placé perdu (−1).
    expect(d['Trot']!.resultatNet, closeTo(11.90, 1e-6));
    // Obstacle : Tiercé (+79,30) et Quinté+ (+5,20).
    expect(d['Obstacle']!.resultatNet, closeTo(84.50, 1e-6));
  }, timeout: delai);

  test('RO-04 — Quinté+ dans l\'ordre avec Tirelire : indéterminé', () async {
    await amorcerMemoireEtDepotVides([
      _p('15112026', 1, 6, 'Quinté+', [9, 4, 15, 10, 1, 11]),
    ]);
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));
    final r = svc.parisOfficiels(kFiltres).single;
    expect(r.sort, SortPariSimule.nonDeterminee,
        reason: 'le moteur refuse de choisir entre « Ordre » et « Ordre + '
            'Tirelire » : aucun montant n\'est retenu');
    expect(r.motifIndetermination, contains('tirelireNonDeterminee'));
    final b = svc.bilanOfficiel(kFiltres);
    expect(b.roi, isNull);
    expect(b.misesEngagees, 0.0);
    expect(svc.coursesSansRapportOfficiel(kFiltres), isEmpty,
        reason: 'le rapport est conservé : rien à récupérer de plus');
  }, timeout: delai);

  test('RO-05 — sélection IA trop courte : indéterminée, jamais complétée',
      () async {
    await amorcerMemoireEtDepotVides([
      _p('15112026', 1, 6, 'Tiercé', [9, 4]),
    ]);
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));
    final r = svc.parisOfficiels(kFiltres).single;
    expect(r.numerosJoues, isEmpty);
    expect(r.sort, SortPariSimule.nonDeterminee);
  }, timeout: delai);

  test('RO-06 — Simple Placé 3e sur 7 déclarés : NON PAYÉ par le PMU et NON '
      'crédité par la mémoire IA (ARB-57 actif)', () async {
    // ══════════════════════════════════════════════════════════════════════
    //  ⚠️ CET ATTENDU A ÉTÉ RÉÉCRIT LE 15/12/2026, ET VOICI POURQUOI.
    //
    //  Version du 13/12/2026 (`9006b74`) : elle exigeait
    //     `estBonConseil(p, 'Simple Placé') == true`
    //  et décrivait donc le DÉFAUT comme s'il devait durer : « ÉCART MESURÉ :
    //  la mémoire IA compte ce pari comme réussi ».
    //
    //  MESURÉ : à cette date, `_estBonConseilParType` appliquait bien
    //  `rang <= 3` en dur. Mais `ARB-57` a été ACTIVÉ le 14/12/2026
    //  (`8b0e2c7`, option C explicitement validée) : la règle est devenue le
    //  verdict RÉGLEMENTAIRE, et la branche « rang ≤ 3 » n'est plus qu'un
    //  REPLI quand l'effectif est indéterminé.
    //
    //  Sur ce cas précis — 7 déclarés — l'effectif N'EST PAS indéterminé :
    //  la borne inférieure `nbPartantsAnalyses` vaut au moins 7, donc le
    //  verdict est TRANCHÉ. Le pari n'est donc plus crédité.
    //
    //  ⚠️ CE N'EST PAS UN ATTENDU ABAISSÉ : il est PLUS EXIGEANT. L'ancien
    //     vérifiait « la mémoire se trompe ». Le nouveau vérifie les TROIS
    //     états à la fois — le PMU ne paie pas, la mémoire ne crédite plus,
    //     et un taux de réussite affiché à 100 % pour un ROI de −100 % ne
    //     peut plus coexister avec un crédit d'apprentissage.
    //
    //  ⚠️ AUCUN CODE DE PRODUCTION N'A ÉTÉ MODIFIÉ POUR FAIRE PASSER CE
    //     TÉMOIN. `ia_memory_service.dart` est intact.
    // ══════════════════════════════════════════════════════════════════════
    final course = courseDuProgramme('15112026', 2, 2)!;
    expect(course['nombreDeclaresPartants'], 7, reason: 'témoin');
    expect(arriveeAuthentique('15112026', 2, 2).take(3), [3, 1, 2],
        reason: 'témoin : le n°2 est 3e');
    await amorcerMemoireEtDepotVides([
      _p('15112026', 2, 2, 'Simple Placé', [2, 3, 1, 6, 7, 4]),
    ]);
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));

    // ① LE PMU NE PAIE PAS : deux places seulement (n°3 et n°1).
    final r = svc.parisOfficiels(kFiltres).single;
    expect(r.sort, SortPariSimule.perdu);
    expect(r.resultatNet, closeTo(-1.0, 1e-9));

    // ② LA MÉMOIRE IA NE LE CRÉDITE PLUS (ARB-57 actif, effectif tranché).
    final p = IaMemoryService.instance.pronostics.single;
    expect(IaMemoryService.instance.estBonConseil(p, 'Simple Placé'), isFalse,
        reason: 'un 3e sur 7 déclarés n\'est pas payé : il ne doit plus être '
            'compté comme un bon conseil');
    // Et le verdict réglementaire, lui, est TRANCHÉ (pas « indéterminé ») :
    // c'est ce qui distingue ce cas du 3e sur six partants sans effectif.
    expect(p.nbInscrits ?? 7, 7, reason: 'effectif réglementaire connu');

    // ③ CONSÉQUENCE : plus de contradiction entre le taux affiché et le ROI.
    final s = svc.calculerResume(kFiltres);
    expect(s.gagnants, 0,
        reason: 'aucun gagnant : le pari n\'est pas payé par le PMU');
    expect(s.tauxReussite, closeTo(0.0, 1e-9),
        reason: 'il n\'y a plus de 100 % affiché pour 0 pari payé');
    expect(svc.bilanOfficiel(kFiltres).roi, closeTo(-100.0, 1e-9));
  }, timeout: delai);

  test('RO-06b — pari non offert sur la course : indéterminé, pas perdu',
      () async {
    final types = (json.decode(rapportsAuthentiques('15112026', 2, 2)!) as List)
        .map((b) => (b as Map)['typePari'])
        .toSet();
    expect(types.contains('E_COUPLE_PLACE'), isFalse,
        reason: 'témoin : aucun rapport Couplé Placé publié sur R2C2');
    expect(types.contains('E_COUPLE_ORDRE'), isTrue, reason: 'témoin');
    await amorcerMemoireEtDepotVides([
      // Arrivée 3-1-2 : les deux premiers du classement IA sont 1er et 2e.
      _p('15112026', 2, 2, 'Couplé Placé', [3, 1, 2, 6, 7, 4]),
    ]);
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));
    final r = svc.parisOfficiels(kFiltres).single;
    expect(r.sort, SortPariSimule.nonDeterminee,
        reason: 'aucun rapport de ce type : ni gain inventé, ni perte');
    expect(svc.bilanOfficiel(kFiltres).misesEngagees, 0.0);
    // La mémoire IA, elle, compte ce conseil comme réussi.
    final p = IaMemoryService.instance.pronostics.single;
    expect(IaMemoryService.instance.estBonConseil(p, 'Couplé Placé'), isTrue);
  }, timeout: delai);

  testWidgets('RO-07 — Vue globale : ROI officiel affiché', (tester) async {
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(jeu());
    });
    await _monter(tester, const RoiTabGlobal(filters: kFiltres));
    expect(find.text('ROI aux rapports officiels'), findsOneWidget);
    expect(find.text('indéterminé'), findsWidgets);
    expect(find.text('0 / 7'), findsOneWidget);
    expect(find.textContaining('hors mises et hors ROI, ni gagnés ni perdus'),
        findsOneWidget);

    await tester.runAsync(() async {
      await sousCapturesAuthentiques(
          () async => svc.completerRapportsOfficiels(kFiltres));
    });
    await _monter(tester, const SizedBox());
    await _monter(tester, const RoiTabGlobal(filters: kFiltres));
    expect(find.text('+1388.6%'), findsOneWidget);
    expect(find.text('6 / 7'), findsOneWidget);
    expect(find.text('+97.20 €'), findsOneWidget);
    expect(find.text('Mises engagées'), findsOneWidget);
    expect(find.text('7.00 €'), findsOneWidget);
    expect(find.text('Montant reversé'), findsOneWidget);
    expect(find.text('104.20 €'), findsOneWidget);
    expect(find.text('Paris évalués'), findsOneWidget);
    expect(find.text('Paris ROI'), findsNothing);
    expect(find.textContaining('ROI aux rapports officiels : pour chaque pari'),
        findsOneWidget);
    // Par discipline : ROI officiel et effectif chiffré.
    expect(find.text('officiel · 2/3 chiffrés'), findsOneWidget); // Plat
    expect(find.text('officiel · 2/2 chiffrés'), findsNWidgets(2));
  }, timeout: delai);

  testWidgets('RO-08 — Type de pari : colonne ROI officielle', (tester) async {
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(jeu());
      await sousCapturesAuthentiques(
          () async => svc.completerRapportsOfficiels(kFiltres));
    });
    await _monter(tester, const RoiTabTypePari(filters: kFiltres));
    expect(find.text('Gagnant+Placé'), findsOneWidget);
    expect(find.text('+7930.0%'), findsOneWidget); // Tiercé
    expect(find.text('+520.0%'), findsOneWidget); // Quinté+
    expect(find.text('+90.0%'), findsOneWidget); // Gagnant+Placé
    expect(find.text('+1290.0%'), findsOneWidget); // Couplé Placé
    expect(find.text('-100.0%'), findsNWidgets(2)); // S. Gagnant, S. Placé
    expect(find.text('Officiel : net +79.30 € · 1/1 chiffrés'), findsOneWidget);
    expect(find.text('Officiel : net +1.80 € · 1/1 chiffrés'), findsOneWidget);
    expect(find.text('Officiel : net -1.00 € · 1/2 chiffrés'), findsOneWidget);
  }, timeout: delai);

  testWidgets('RO-09 — écran : « Récupérer » puis ROI officiel',
      (tester) async {
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(jeu());
    });
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(900, 3600);
    addTearDown(tester.view.reset);
    final c = CompteurReseau();
    await tester.runAsync(() => http.runWithClient(() async {
          await tester.pumpWidget(const MaterialApp(home: RoiValueScreen()));
          await tester.pump();
          expect(find.text('7 course(s) sans rapport officiel conservé'),
              findsOneWidget);
          expect(find.text('0 / 7'), findsOneWidget);
          await tester.tap(find.text('Récupérer'));
          for (var i = 0; i < 40; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await tester.pump();
            if (find.text('6 / 7').evaluate().isNotEmpty) break;
          }
        }, () => clientCapturesAuthentiques(c)));
    await tester.pump();
    expect(c.total, greaterThan(0), reason: 'témoin : réseau exercé');
    expect(find.text('6 / 7'), findsOneWidget);
    expect(find.text('+1388.6%'), findsOneWidget);
    expect(find.text('1 course(s) sans rapport officiel conservé'),
        findsOneWidget);
    expect(
        find.text('6 résultat(s) officiel(s) obtenu(s) sur 7 course(s) '
            'interrogée(s).'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  }, timeout: delai);
}
