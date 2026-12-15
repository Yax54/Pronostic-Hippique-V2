import sys
p = '/home/user/flutter_app/lib/screens/mes_paris_screen.dart'
s = open(p, encoding='utf-8').read(); n0 = len(s); ops = []
def sub(old, new, n=1):
    global s
    c = s.count(old); ops.append((old[:58].replace('\n', ' '), c, n))
    if c != n: return False
    s = s.replace(old, new); return True
ok = True
ok &= sub("""            final nbPartants = course.numerosJoues.length;
            final topPlace = nbPartants >= 8 ? 3 : (nbPartants >= 5 ? 3 : 2);
            gagnant = arrivee.take(topPlace).contains(monNumero);
""", """            // ★ É10 — places payées selon les INSCRITS de la course
            //   (règlement : 2 places de 4 à 7 inscrits, 3 à partir de 8),
            //   et non selon le nombre de chevaux JOUÉS, qui vaut 1 ici.
            gagnant = estClassePlaceSimplePlace(
              numero: monNumero,
              arrivee: arrivee,
              groupes: groupes,
              nbInscrits: resultat?.statutsPartants.length ?? 0,
            );
""")
ok &= sub("""            final estPlace = arrivee.take(3).contains(monNumero);
            final posGP = arrivee.indexOf(monNumero) + 1;
""", """            // ★ É10 — même règle de places payées que le Simple Placé.
            final estPlace = estClassePlaceSimplePlace(
              numero: monNumero,
              arrivee: arrivee,
              groupes: groupes,
              nbInscrits: resultat?.statutsPartants.length ?? 0,
            );
            final posGP = arrivee.indexOf(monNumero) + 1;
""")
i = s.index("import '../services/alert_service.dart';")
ok &= sub("import '../services/alert_service.dart';\n", "import '../services/alert_service.dart';\nimport '../services/verdict_simple_place.dart'; // ★ É10 : places payées\n")
for o in ops: print(('OK ' if o[1] == o[2] else 'KO ') + f"{o[1]}/{o[2]}  {o[0]}")
if not ok: print('AUCUNE ÉCRITURE'); sys.exit(1)
open(p, 'w', encoding='utf-8').write(s); print('ÉCRIT', n0, '->', len(s))
