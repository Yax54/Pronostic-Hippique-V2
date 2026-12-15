import sys
p = '/home/user/flutter_app/test/services/e10_na19_probabilite_pari_test.dart'
s = open(p, encoding='utf-8').read()
ops = []
def sub(old, new, n=1):
    global s
    c = s.count(old)
    ops.append((old[:60].replace('\n', ' '), c, n))
    if c != n: return False
    s = s.replace(old, new); return True
ok = True
ok &= sub("""    expect(t.fraction!, greaterThan(champ.ordreExact(['1', '2', '3'])!));
    expect(q.fraction!, lessThan(t.fraction!));
    expect(q5.fraction!, lessThan(q.fraction!));
    expect(q5.fraction!, greaterThan(0.0));
""", """    expect(t.fraction!, greaterThan(champ.ordreExact(['1', '2', '3'])!));
    // Valeurs recoupées par une énumération brute INDÉPENDANTE, en Python, de
    // toutes les arrivées (scripts_intervention/na19_verif_harville.py,
    // journal E10_NA19_VERIF_INDEPENDANTE_HARVILLE_PYTHON.log).
    expect(champ.ordreExact(['1', '2', '3']), closeTo(0.031951184979588175, 1e-12));
    expect(t.fraction, closeTo(0.1520379073360485, 1e-12));
    expect(q.fraction, closeTo(0.1371430853994823, 1e-12));
    expect(q5.fraction, closeTo(0.16094630867764953, 1e-12));
    // ⚠️ AUCUNE monotonie entre ces trois paris : ils ne portent ni sur les
    //    mêmes chevaux ni sur le même nombre de places. Ici (8 chevaux) les 5
    //    favoris parmi les 5 premiers sont PLUS probables que les 4 favoris
    //    parmi les 4 premiers. Une première version de ce test affirmait le
    //    contraire : c'était une hypothèse fausse, écartée par la mesure.
    expect(q5.fraction!, greaterThan(q.fraction!));
""")
ok &= sub("""    final sheet = File('lib/widgets/bet_bottom_sheet.dart').readAsStringSync();
    // Le nom ne subsiste que dans le commentaire qui explique sa suppression.
    final sansCommentaires = calc
        .split('\\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\\n');
""", """    final sheetBrut =
        File('lib/widgets/bet_bottom_sheet.dart').readAsStringSync();
    // Les anciens noms et libellés ne subsistent que dans les COMMENTAIRES qui
    // expliquent leur suppression : la garde porte sur le code, dans les deux
    // fichiers de la même façon.
    String code(String source) => source
        .split('\\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\\n');
    final sansCommentaires = code(calc);
    final sheet = code(sheetBrut);
    // Contre-épreuve de la garde : une vraie ligne de code qui afficherait
    // l'ancien libellé EST détectée ; la même phrase en commentaire ne l'est
    // pas.
    const sonde = "  /// affiché « ~x % de réussite ».\\n"
        "    child: Text('~12% de réussite'),\\n";
    expect(code(sonde).contains('% de réussite'), isTrue);
    expect(code("  // « ~x % de réussite »\\n").contains('% de réussite'), isFalse);
""")
for o in ops:
    print(('OK ' if o[1] == o[2] else 'KO ') + f"{o[1]}/{o[2]}  {o[0]}")
if not ok:
    print('AUCUNE ÉCRITURE'); sys.exit(1)
open(p, 'w', encoding='utf-8').write(s); print('ÉCRIT')
