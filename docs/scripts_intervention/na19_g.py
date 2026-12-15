import sys
R='/home/user/flutter_app/'
p=R+'lib/widgets/bet_bottom_sheet.dart'
s=open(p,encoding='utf-8').read(); ops=[]
def sub(old,new,n=1):
    global s
    c=s.count(old); ops.append((old[:56].replace('\n',' '),c,n))
    if c!=n: return False
    s=s.replace(old,new); return True
ok=True
ok&=sub("""                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
""","""                // NA-19-RANGEE-BADGE — `Wrap` et non `Row` : le libellé de
                // probabilité (« marché ≈ 76 % (3 premières places) ») est plus
                // long que l'ancien ; en `Row` la rangée débordait (mesuré).
                Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
""")
ok&=sub("""                  const SizedBox(width: 6),
                  Text('Mise : ${r.mise.toStringAsFixed(0)}€',
""","""                  Text('Mise : ${r.mise.toStringAsFixed(0)}€',
""")
ok&=sub("""                  Row(children: [
                    // Badge probabilité — « inconnue » plutôt qu'un chiffre faux.
""","""                  // NA-19-RANGEE-BADGE — `Wrap` et non `Row` (même motif).
                  Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    // Badge probabilité — « inconnue » plutôt qu'un chiffre faux.
""")
ok&=sub("""                    const SizedBox(width: 8),
                    // Gain estimé — « indéterminé » plutôt qu'un montant inventé.
""","""                    // Gain estimé — « indéterminé » plutôt qu'un montant inventé.
""")
for o in ops: print(('OK ' if o[1]==o[2] else 'KO ')+f"{o[1]}/{o[2]}  {o[0]}")
if not ok: print('AUCUNE ÉCRITURE'); sys.exit(1)
open(p,'w',encoding='utf-8').write(s)
t=R+'test/e10_na19_bet_sheet_widget_test.dart'
x=open(t,encoding='utf-8').read()
a=x[x.index("  // ★ RÉGRESSION DE MISE EN PAGE introduite par NA-19"):x.index("  testWidgets('BS-03")]
b="""  // ★ RÉGRESSION DE MISE EN PAGE introduite par NA-19, MESURÉE puis corrigée.
  //   Journaux : E10_NA19_DEBORDEMENT_ancien_code_0f6cada.log (avant NA-19,
  //   700 px : aucun débordement) et …_avant_correction_HEAD.log (après NA-19 :
  //   5 débordements de 115 à 178 px sur la rangée du badge). Les nouveaux
  //   libellés sont plus longs que l'ancien « ~32% réussite ».
  testWidgets('BS-04 — 700 px : aucun débordement (comme avant NA-19)',
      (tester) async {
    await ouvrirCalculateur(tester, course());
    expect(gDebordements, isEmpty);
    await ouvrirCalculateur(tester, course(sansCote: 6));
    expect(gDebordements, isEmpty);
  }, timeout: delai);

  // À 360 px, la feuille débordait DÉJÀ avant NA-19 en plusieurs endroits avec
  // la police de test (Ahem, plus large que la police réelle) : ces
  // débordements-là sont relevés et imprimés, pas corrigés ici. Ce test exige
  // seulement qu'AUCUN ne vienne des rangées de badge de probabilité.
  testWidgets('BS-05 — 360 px : les rangées de badge ne débordent pas',
      (tester) async {
    final lignes = File('lib/widgets/bet_bottom_sheet.dart').readAsLinesSync();
    final rangees = <int>{
      for (var i = 0; i < lignes.length; i++)
        if (lignes[i].contains('NA-19-RANGEE-BADGE'))
          for (var k = 1; k <= 4; k++) i + 1 + k,
    };
    expect(rangees.length, 8, reason: 'TÉMOIN : deux rangées repérées');
    for (final c in [course(), course(sansCote: 6)]) {
      await ouvrirCalculateur(tester, c, largeur: 360);
      final fautifs = gDebordements
          .where((d) => rangees.contains(int.tryParse(
              RegExp(r'l\\.(\\d+)').firstMatch(d)?.group(1) ?? '')))
          .toList();
      expect(fautifs, isEmpty);
    }
  }, timeout: delai);

"""
x=x.replace(a,b)
x=x.replace("import 'package:flutter/material.dart';","import 'dart:io';\n\nimport 'package:flutter/material.dart';",1)
open(t,'w',encoding='utf-8').write(x); print('ÉCRIT')
