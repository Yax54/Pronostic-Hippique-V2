import sys
p = '/home/user/flutter_app/lib/services/alert_service.dart'
s = open(p, encoding='utf-8').read(); n0 = len(s); ops = []
def sub(old, new, n=1):
    global s
    c = s.count(old); ops.append((old[:60].replace('\n', ' '), c, n))
    if c != n: return False
    s = s.replace(old, new); return True
ok = True
ok &= sub("""      double? cotePlace;           // cote Placé réelle PMU
      final List<int> placesOfficielles = [];  // top 3 placés
""", """      // ★ É10 — rapport Simple Placé PAR CHEVAL payé (numéro → rapport pour
      //   1 €). Avant, une seule « cote Placé » était retenue : celle du
      //   PREMIER cheval du rapport, appliquée à n'importe quel cheval joué.
      final Map<int, double> dividendesPlace = <int, double>{};
      final List<int> placesOfficielles = [];  // chevaux payés au Simple Placé
""")
ok &= sub("""          // On garde la cote du 1er cheval placé comme référence
          cotePlace ??= div(rList.first as Map<String, dynamic>);
          for (final p in rList) {
            final n = int.tryParse((p as Map)['combinaison']?.toString() ?? '');
            if (n != null && !placesOfficielles.contains(n)) {
              placesOfficielles.add(n);
            }
          }
""", """          for (final p in rList) {
            final n = int.tryParse((p as Map)['combinaison']?.toString() ?? '');
            if (n != null && !placesOfficielles.contains(n)) {
              placesOfficielles.add(n);
            }
            final d = div(Map<String, dynamic>.from(p));
            if (n != null && d != null) dividendesPlace.putIfAbsent(n, () => d);
          }
""")
ok &= sub("""        final estPlace = placesOfficielles.map((n) => n.toString()).contains(monNumero) || estPlaceViaArrivee;
""", """        // ★ É10 — le rapport `E_SIMPLE_PLACE` publié FAIT FOI : il liste
        //   exactement les chevaux payés (deux de 4 à 7 inscrits, trois à
        //   partir de 8, ex æquo compris). Avant, « dans les 3 premiers de
        //   l'arrivée » suffisait même quand le rapport ne payait que deux
        //   chevaux. Sans rapport publié, le comportement antérieur est
        //   conservé tel quel (aucun gain n'est alors chiffré).
        final estPlace = placesOfficielles.isNotEmpty
            ? (monNumeroInt != null && placesOfficielles.contains(monNumeroInt))
            : estPlaceViaArrivee;
        // Rapport Placé DU cheval joué ; `null` s'il n'est pas publié.
        final double? cotePlace =
            monNumeroInt == null ? null : dividendesPlace[monNumeroInt];
""")
for o in ops: print(('OK ' if o[1] == o[2] else 'KO ') + f"{o[1]}/{o[2]}  {o[0]}")
if not ok: print('AUCUNE ÉCRITURE'); sys.exit(1)
open(p, 'w', encoding='utf-8').write(s); print('ÉCRIT', n0, '->', len(s))
