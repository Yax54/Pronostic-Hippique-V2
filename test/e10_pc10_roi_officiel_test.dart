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
import 'dart:io';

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

import 'package:pronostic_hippique/services/laboratoire/outils_statistiques_pc11.dart';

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


/// Courses d'une date dont la capture publie [typeRapport] ET qui figurent au
/// programme (sans programme, le harnais répond 404 : la course n'existe pas).
List<(int, int)> _coursesAvecRapport(String date, String typeRapport) {
  final out = <(int, int)>[];
  final re = RegExp('^R(\\d+)C(\\d+)_$date\\.json\$');
  final noms = Directory(kDossierCaptures)
      .listSync()
      .whereType<File>()
      .map((f) => f.path.split('/').last)
      .toList()
    ..sort();
  for (final n in noms) {
    final m = re.firstMatch(n);
    if (m == null) continue;
    final r = int.parse(m.group(1)!);
    final c = int.parse(m.group(2)!);
    if (courseDuProgramme(date, r, c) == null) continue;
    final brut = rapportsAuthentiques(date, r, c);
    if (brut == null) continue;
    final types = (json.decode(brut) as List)
        .map((b) => (b as Map)['typePari'])
        .toSet();
    if (!types.contains(typeRapport)) continue;
    out.add((r, c));
  }
  return out;
}

/// Corpus RÉEL : [max] courses de [date] en Simple Gagnant — ou, si [melange],
/// un Gagnant+Placé tous les 5 paris, ce qui produit des mises DIFFÉRENTES
/// (2 € contre 1 €) et donc le cas où le rapport des sommes n'est plus une
/// moyenne.
///
/// Le favori IA est le gagnant une fois sur trois (pari payé), un autre numéro
/// déclaré les deux autres fois (pari perdu) : le corpus porte des gains ET des
/// pertes. Sans les deux, l'intervalle serait plat et ne prouverait rien.
List<IaPronostic> _corpusOfficiel(String date,
    {int max = 42, bool melange = false}) {
  final out = <IaPronostic>[];
  for (final (r, c) in _coursesAvecRapport(date, 'E_SIMPLE_GAGNANT')) {
    if (out.length >= max) break;
    final arr = arriveeAuthentique(date, r, c);
    final nb =
        (courseDuProgramme(date, r, c)!['nombreDeclaresPartants'] as num)
            .toInt();
    final gagnant = arr.first;
    final autre = gagnant == 1 ? (nb >= 2 ? 2 : 1) : 1;
    final i = out.length;
    final choisir = i % 3 == 0 ? gagnant : autre;
    final type = (melange && i % 5 == 0) ? 'Gagnant+Placé' : 'Simple Gagnant';
    final ordre = <int>[choisir];
    for (var n = 1; n <= nb && ordre.length < 4; n++) {
      if (n != choisir) ordre.add(n);
    }
    out.add(pronosticSur('R${r}C${c}_$date',
        typePari: type, ordreIA: ordre, arrivee: arr));
  }
  return out;
}

/// Code source sans ses lignes de commentaire (pour ne pas confondre une
/// mention dans la prose et un usage réel).
String _codeSansCommentaires(String chemin) => File(chemin)
    .readAsStringSync()
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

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

  // ══════════════════════════════════════════════════════════════════════════
  //  E10-L3-19 — INTERVALLE DE CONFIANCE DU ROI OFFICIEL (bootstrap PC-11)
  // ══════════════════════════════════════════════════════════════════════════

  test('RO-10 — l\'intervalle du ROI officiel existe, encadre le ROI et il est '
      'déterministe', () async {
    final corpus = _corpusOfficiel('15112026');
    expect(corpus.length, 42, reason: 'témoin : corpus réel de 42 courses');
    await amorcerMemoireEtDepotVides(corpus);
    late CompletementOfficiel c;
    await sousCapturesAuthentiques(() async {
      c = await svc.completerRapportsOfficiels(kFiltres, plafond: 60);
    });
    expect(c.obtenues, greaterThanOrEqualTo(30),
        reason: 'témoin : au moins 30 paris chiffrables');

    final b = svc.bilanOfficiel(kFiltres);
    expect(b.nbDetermines, greaterThanOrEqualTo(30));
    expect(b.roi, isNotNull);

    // ① PRÉSENCE dans le résultat du service.
    final IntervalleConfiance ic = svc.intervalleRoiOfficiel(kFiltres);
    expect(ic.estDisponible, isTrue, reason: 'effectif suffisant ⇒ intervalle');
    expect(ic.borneBasse, isNotNull);
    expect(ic.borneHaute, isNotNull);

    // ② COHÉRENCE avec le ROI officiel déjà en place.
    expect(ic.moyenne! * 100.0, closeTo(b.roi!, 1e-6),
        reason: 'la moyenne de l\'intervalle EST le ROI officiel');
    expect(ic.borneBasse!, lessThanOrEqualTo(ic.moyenne!));
    expect(ic.borneHaute!, greaterThanOrEqualTo(ic.moyenne!));
    expect(ic.effectif, b.nbDetermines,
        reason: 'une observation par pari chiffré, ni plus ni moins');
    expect(ic.graine, kGraineBootstrapPc11);
    expect(ic.niveau, 0.95);

    // ③ DÉTERMINISME : deux appels, mêmes bornes (graine fixe 20261214).
    final IntervalleConfiance ic2 = svc.intervalleRoiOfficiel(kFiltres);
    expect(ic2.borneBasse, ic.borneBasse);
    expect(ic2.borneHaute, ic.borneHaute);

    // ④ PRÉSENCE PAR TYPE DE PARI : chaque groupe porte son intervalle.
    final parType = svc.bilanOfficielParTypePari(kFiltres);
    expect(parType.length, kTypesPariRoi.length);
    for (final g in parType) {
      expect(g.intervalleRoi, isNotNull, reason: 'groupe ${g.label}');
    }
    final sg = parType.firstWhere((g) => g.label == 'Simple Gagnant');
    expect(sg.intervalleRoi!.estDisponible, isTrue);
    expect(sg.intervalleRoi!.moyenne! * 100.0, closeTo(sg.bilan.roi!, 1e-6));
    // Un type sans pari chiffré : intervalle INDISPONIBLE, jamais inventé.
    final cg = parType.firstWhere((g) => g.label == 'Couplé Gagnant');
    expect(cg.bilan.nbDetermines, 0);
    expect(cg.intervalleRoi!.estDisponible, isFalse);
    expect(cg.intervalleRoi!.borneBasse, isNull);
  }, timeout: delai);

  test('RO-11 — à mises égales le rapport de sommes coïncide avec la moyenne ; '
      'à mises différentes il s\'en écarte', () async {
    // ── Mises IDENTIQUES (1 € partout) : la mise commune se factorise, donc le
    //    rapport des sommes EST la moyenne. Les deux intervalles coïncident —
    //    c'est ce qui autorise à réutiliser le moteur PC-11 tel quel.
    final obs = <double>[
      for (var i = 0; i < 40; i++) (i % 5 == 0 ? 12.5 : -1.0) + i * 0.01,
    ];
    final IntervalleConfiance icMoy = intervalleConfianceMoyenne(observations: obs);
    final IntervalleConfiance icRap = intervalleConfianceRapportDeSommes(
      numerateurs: obs,
      denominateurs: List<double>.filled(obs.length, 1.0),
    );
    expect(icMoy.estDisponible, isTrue);
    expect(icRap.estDisponible, isTrue);
    expect(icRap.moyenne!, closeTo(icMoy.moyenne!, 1e-15));
    expect(icRap.borneBasse!, closeTo(icMoy.borneBasse!, 1e-15));
    expect(icRap.borneHaute!, closeTo(icMoy.borneHaute!, 1e-15));

    // ── Mises DIFFÉRENTES : l'intervalle reste le RAPPORT DES SOMMES.
    final num2 = <double>[
      for (var i = 0; i < 40; i++) i % 4 == 0 ? 3.0 : -1.0,
    ];
    final den2 = <double>[for (var i = 0; i < 40; i++) i.isEven ? 1.0 : 2.0];
    final IntervalleConfiance ic2 = intervalleConfianceRapportDeSommes(
        numerateurs: num2, denominateurs: den2);
    expect(ic2.estDisponible, isTrue);
    var sn = 0.0, sd = 0.0;
    for (var i = 0; i < num2.length; i++) {
      sn += num2[i];
      sd += den2[i];
    }
    expect(ic2.moyenne!, closeTo(sn / sd, 1e-15));
    var rend = 0.0;
    for (var i = 0; i < num2.length; i++) {
      rend += num2[i] / den2[i];
    }
    rend /= num2.length;
    expect((rend - sn / sd).abs(), greaterThan(1e-9),
        reason: 'témoin : les deux grandeurs diffèrent bien ici');
    expect(ic2.moyenne!, isNot(closeTo(rend, 1e-9)),
        reason: 'une moyenne de rendements individuels n\'est PAS le ROI');

    // ── Au niveau du SERVICE, avec des mises réellement différentes.
    final corpus = _corpusOfficiel('15112026', max: 42, melange: true);
    await amorcerMemoireEtDepotVides(corpus);
    await sousCapturesAuthentiques(() async {
      await svc.completerRapportsOfficiels(kFiltres, plafond: 60);
    });
    final paris =
        svc.parisOfficiels(kFiltres).where((p) => p.estDetermine).toList();
    final mises = paris.map((p) => p.mise).toSet();
    expect(mises.length, greaterThan(1), reason: 'témoin : mises différentes');
    var net = 0.0, mise = 0.0, parRendement = 0.0;
    for (final p in paris) {
      net += p.resultatNet!;
      mise += p.mise;
      parRendement += p.resultatNet! / p.mise;
    }
    parRendement /= paris.length;
    final b = svc.bilanOfficiel(kFiltres);
    final IntervalleConfiance ic = svc.intervalleRoiOfficiel(kFiltres);
    expect(ic.moyenne! * 100.0, closeTo(b.roi!, 1e-6),
        reason: 'ROI officiel = gains nets cumulés / mises cumulées, y compris '
            'dans les rééchantillonnages');
    expect(ic.moyenne!, closeTo(net / mise, 1e-12));
    expect((parRendement - net / mise).abs(), greaterThan(1e-9),
        reason: 'témoin : substituer une moyenne de rendements individuels '
            'donnerait un autre chiffre');
  }, timeout: delai);

  test('RO-12 — sous 30 observations : intervalle INDISPONIBLE, jamais inventé',
      () async {
    await amorcerMemoireEtDepotVides(jeu());
    await sousCapturesAuthentiques(
        () async => svc.completerRapportsOfficiels(kFiltres));
    final b = svc.bilanOfficiel(kFiltres);
    expect(b.nbDetermines, 6, reason: 'témoin : 6 paris chiffrés sur 7');
    final IntervalleConfiance ic = svc.intervalleRoiOfficiel(kFiltres);
    expect(ic.estDisponible, isFalse);
    expect(ic.motifIndisponibilite, kMotifEffectifInsuffisant);
    expect(ic.effectif, 6);
    expect(ic.borneBasse, isNull);
    expect(ic.borneHaute, isNull);
    expect(libelleIntervalleRoiOfficiel(ic), contains('IC indisponible'));
    expect(libelleIntervalleRoiOfficiel(ic), contains('effectif insuffisant'));

    // La borne du module : 29 refusé, 30 accepté.
    final vingtNeuf =
        List<double>.generate(29, (i) => i % 3 == 0 ? 2.0 : -1.0);
    expect(
        intervalleConfianceRapportDeSommes(
                numerateurs: vingtNeuf,
                denominateurs: List<double>.filled(29, 1.0))
            .motifIndisponibilite,
        kMotifEffectifInsuffisant);
    final trente = List<double>.generate(30, (i) => i % 3 == 0 ? 2.0 : -1.0);
    expect(
        intervalleConfianceRapportDeSommes(
                numerateurs: trente, denominateurs: List<double>.filled(30, 1.0))
            .estDisponible,
        isTrue);
  }, timeout: delai);

  test('RO-13 — le ROI officiel ne dépend pas des cotes prévisionnelles',
      () async {
    final corpus = _corpusOfficiel('15112026', max: 36);
    await amorcerMemoireEtDepotVides(corpus);
    await sousCapturesAuthentiques(() async {
      await svc.completerRapportsOfficiels(kFiltres, plafond: 60);
    });

    final b0 = svc.bilanOfficiel(kFiltres);
    final IntervalleConfiance ic0 = svc.intervalleRoiOfficiel(kFiltres);
    final r0 = svc.calculerResume(kFiltres);
    expect(b0.nbDetermines, greaterThanOrEqualTo(30),
        reason: 'témoin : le corpus chiffre bien les paris');

    // On FALSIFIE les cotes prévisionnelles de tous les pronostics.
    for (final p in IaMemoryService.instance.pronostics) {
      p.coteFavoriPmu = 999.0;
      final f = p.favoriIA;
      p.cotesPmuParNumero = f == null ? {'1': 999.0} : {f: 999.0, '1': 999.0};
    }

    final b1 = svc.bilanOfficiel(kFiltres);
    final IntervalleConfiance ic1 = svc.intervalleRoiOfficiel(kFiltres);
    final r1 = svc.calculerResume(kFiltres);

    // ① LE ROI OFFICIEL EST INCHANGÉ.
    expect(b1.resultatNet, b0.resultatNet);
    expect(b1.misesEngagees, b0.misesEngagees);
    expect(b1.gainsBruts, b0.gainsBruts);
    expect(b1.roi, b0.roi);
    expect(ic1.borneBasse, ic0.borneBasse);
    expect(ic1.borneHaute, ic0.borneHaute);

    // ② TÉMOIN DE NON-VACUITÉ : la falsification atteint bien le chemin
    //    fondé sur la cote — le résumé, lui, change.
    expect(r1.roi, isNot(closeTo(r0.roi, 1e-9)),
        reason: 'calculerResume suit la cote : il DOIT bouger, sinon la '
            'falsification ne prouverait rien');

    // ③ STRUCTURE : la section officielle du service ne lit aucune cote.
    final src = _codeSansCommentaires('lib/services/roi_value_service.dart');
    final i = src.indexOf('_simulerOfficiel(');
    final j = src.indexOf('RoiSummary calculerResume');
    expect(i, greaterThan(0));
    expect(j, greaterThan(i));
    final section = src.substring(i, j);
    expect(section.toLowerCase().contains('cote'), isFalse,
        reason: 'aucune cote prévisionnelle dans le chemin officiel');
    expect(section.contains('intervalleConfianceRapportDeSommes'), isTrue);
  }, timeout: delai);

  testWidgets('RO-14 — l\'intervalle est effectivement affiché, par type de pari',
      (tester) async {
    // ① Petit jeu : effectif insuffisant → l'indisponibilité est DITE.
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(jeu());
      await sousCapturesAuthentiques(
          () async => svc.completerRapportsOfficiels(kFiltres));
    });
    await _monter(tester, const RoiTabTypePari(filters: kFiltres));
    expect(find.textContaining('IC indisponible — effectif insuffisant'),
        findsWidgets);

    // ② Corpus d'effectif suffisant : les bornes sont affichées.
    await tester.runAsync(() async {
      await amorcerMemoireEtDepotVides(_corpusOfficiel('15112026', max: 36));
      await sousCapturesAuthentiques(() async {
        await svc.completerRapportsOfficiels(kFiltres, plafond: 60);
      });
    });
    await _monter(tester, const SizedBox());
    await _monter(tester, const RoiTabTypePari(filters: kFiltres));
    expect(find.textContaining('IC 95 % : ['), findsWidgets);

    // ③ Les DEUX chemins sont raccordés par la MÊME présentation, et aucune
    //    vue ne calcule de statistique.
    for (final chemin in <String>[
      'lib/widgets/roi/roi_tab_type_pari.dart',
      'lib/screens/roi_value_screen.dart',
    ]) {
      final src = _codeSansCommentaires(chemin);
      expect(src.contains('LigneIntervalleRoiOfficiel('), isTrue,
          reason: '$chemin doit rendre la ligne commune');
      expect(src.contains('groupe.intervalleRoi'), isTrue, reason: chemin);
      expect(src.contains('<String, RoiOfficielParGroupe>{'), isTrue,
          reason: chemin);
      for (final interdit in <String>[
        'Random(',
        'intervalleConfiance',
        'resultatNet',
        'misesEngagees',
        'borneBasse',
        'borneHaute',
      ]) {
        expect(src.contains(interdit), isFalse,
            reason: '$chemin ne calcule RIEN : « $interdit » interdit');
      }
    }
  }, timeout: delai);

}
