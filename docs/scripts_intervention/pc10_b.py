import sys, re
R = '/home/user/flutter_app/'
ops = []; F = {}
# 1. Couleur neutre quand le montant n'est pas chiffrable (jamais vert).
for rel in ['lib/widgets/roi/roi_tab_global.dart', 'lib/widgets/roi/roi_tab_type_pari.dart', 'lib/screens/roi_value_screen.dart']:
    s = open(R + rel, encoding='utf-8').read()
    for a in ["s.roi >= 0 ? Colors.greenAccent : Colors.redAccent", "s.roi  >= 0 ? Colors.greenAccent : Colors.redAccent", "s.gainNet >= 0 ? Colors.greenAccent : Colors.redAccent"]:
        c = s.count(a); ops.append((rel.split('/')[-1], a[:30], c))
        s = s.replace(a, "!s.roiChiffrable ? Colors.white38 : " + a)
    F[rel] = s
# 2. Test de widget des onglets ROI réels, bâti sur les fixtures de v41.
src = open(R + 'test/v41_a44_abstention_stats_test.dart', encoding='utf-8').read()
pre = src[src.index("import '"):src.index("void main() {")]
extra = ""
for imp in ["import 'package:flutter/material.dart';", "import 'package:pronostic_hippique/widgets/roi/roi_tab_global.dart';", "import 'package:pronostic_hippique/widgets/roi/roi_tab_type_pari.dart';"]:
    if imp not in pre: extra += imp + "\n"
entete = '''// É10 renforcée — PC-10 : ce que les onglets ROI AFFICHENT réellement.
//   RW-01  Tiercé seul : « non chiffrable », jamais un pourcentage ni des euros ;
//   RW-02  Simple Gagnant : ROI et gain estimés affichés, mention d'estimation ;
//   RW-03  onglet par type : le Tiercé n'a pas de montant, le Simple Gagnant si.
'''
tests = r'''
Future<void> _monter(WidgetTester tester, Widget onglet) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(900, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: onglet)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const delai = Timeout(Duration(seconds: 90));

  testWidgets('RW-01 — Tiercé seul : non chiffrable', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Tiercé',
          gagnant: true),
    ]);
    await _monter(tester, const RoiTabGlobal(filters: RoiValueFilters()));
    expect(find.text('ROI estimé sur cote'), findsOneWidget);
    expect(find.text('non chiffrable'), findsWidgets);
    expect(find.textContaining('+240.0%'), findsNothing,
        reason: 'ancien affichage : (3,4 − 1)/1 = +240 % pour un Tiercé');
    expect(find.textContaining('+2.40 €'), findsNothing);
    expect(find.textContaining('ESTIMÉS, sur les Simple Gagnant seulement'),
        findsOneWidget);
  }, timeout: delai);

  testWidgets('RW-02 — Simple Gagnant : estimation affichée', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: true),
      faireProno(
          cle: 'R1C2_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: false),
    ]);
    await _monter(tester, const RoiTabGlobal(filters: RoiValueFilters()));
    expect(find.text('+70.0%'), findsWidgets);
    expect(find.text('+1.40 €'), findsOneWidget);
    expect(find.text('Gain net estimé'), findsOneWidget);
  }, timeout: delai);

  testWidgets('RW-03 — par type : Tiercé sans montant', (tester) async {
    final jour = DateTime.now().subtract(const Duration(days: 3));
    await amorcer(<IaPronostic>[
      faireProno(
          cle: 'R1C1_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Simple Gagnant',
          gagnant: true),
      faireProno(
          cle: 'R1C2_${_ddmmyyyy(jour)}',
          jour: jour,
          typePari: 'Tiercé',
          gagnant: true),
    ]);
    await _monter(tester, const RoiTabTypePari(filters: RoiValueFilters()));
    expect(find.text('+240.0%'), findsOneWidget,
        reason: 'le Simple Gagnant gagné à 3,4 : (3,4 − 1)/1');
    expect(find.text('non chiffrable'), findsOneWidget,
        reason: 'le Tiercé');
    expect(find.text('Gain net estimé : non chiffrable'), findsOneWidget);
    expect(find.text('Gain net estimé : +2.40 €'), findsOneWidget);
  }, timeout: delai);
}
'''
for o in ops: print(f"{o[2]}  {o[0]:26s} {o[1]}")
if sum(o[2] for o in ops) < 6: print('AUCUNE ÉCRITURE'); sys.exit(1)
for rel, c in F.items(): open(R + rel, 'w', encoding='utf-8').write(c)
open(R + 'test/e10_pc10_roi_onglets_test.dart', 'w', encoding='utf-8').write(entete + extra + pre + tests)
print('ÉCRIT')
