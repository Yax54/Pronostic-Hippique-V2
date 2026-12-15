# NA-19 : gain_calculator.dart — retrait des « probabilités » sans fondement.
# Aucun montant, aucune cote, aucune fourchette n'est modifié.
import re, sys
p = '/home/user/flutter_app/lib/services/gain_calculator.dart'
s = open(p, encoding='utf-8').read()
orig = s
ops = []
def sub(old, new, n=1):
    global s
    c = s.count(old)
    ops.append((old[:60].replace('\n', ' '), c, n))
    if c != n:
        return False
    s = s.replace(old, new)
    return True

ok = True
# 1. lignes de calcul de « prob »
ok &= sub("    final prob = _coteToProbabilite(coteGagnant);\n", "", 2)
ok &= sub("    final prob = (_coteToProbabilite(coteGagnant) * 2.8).clamp(5.0, 85.0);\n", "")
ok &= sub("    final prob = (_coteToProbabilite(cote1) * _coteToProbabilite(cote2) / 100 * 6).clamp(1.0, 40.0);\n", "")
ok &= sub("    final prob = _probaTierce(cotes3, nbPartants);\n", "")
ok &= sub("    final prob = (_probaTierce(cotes4.take(3).toList(), nbPartants) * 0.30).clamp(0.1, 20.0);\n", "")
ok &= sub("    final prob = (_probaTierce(cotes5.take(3).toList(), nbPartants) * 0.20 * 0.30).clamp(0.05, 5.0);\n", "")
# 2. arguments du constructeur
ok &= sub("      probabiliteEstimee: prob.clamp(1.0, 95.0),\n", "", 2)
ok &= sub("      probabiliteEstimee: prob,\n", "", 5)
ok &= sub("      probabiliteEstimee: 0.0,\n", "")
# 3. champ et paramètre
ok &= sub("  final double probabiliteEstimee;\n", "")
ok &= sub("    required this.probabiliteEstimee,\n", "")
# 4. fonctions
ok &= sub("""  static double _coteToProbabilite(double cote) {
    if (cote <= 0) return 0;
    return (1 / cote * 100).clamp(1.0, 95.0);
  }
""", """  // ★ É10 renforcée / NA-19 (PC-08) — PLUS AUCUNE « PROBABILITÉ » ICI.
  //
  // Ce calculateur rendait un `probabiliteEstimee` affiché « ~x % réussite » :
  //   • `1/cote` sans retrait du prélèvement (Σ des 1/cote d'une course > 1,
  //     donc chaque valeur surestimée) ;
  //   • tiercé = p1 × 0,75·p2 × 0,55·p3 : facteurs sans source et de sens
  //     INVERSE au modèle de Harville, où ils sont supérieurs à 1 ;
  //   • placé ×2,8 ; couplé ×6 ; quarté ×0,30 ; quinté ×0,20×0,30 : sans source.
  // Ces valeurs ne pouvaient pas être corrigées ici : ce calculateur ne reçoit
  // que la cote d'un cheval, jamais le champ, or la renormalisation exige
  // toutes les cotes. Le champ `probabiliteEstimee` est donc SUPPRIMÉ.
  // Les probabilités implicites du marché sont calculées, quand le champ le
  // permet, par `probabilite_pari_marche.dart` (renormalisation + Harville).
  // Aucun MONTANT de ce fichier n'a été modifié par cette correction.
""")
ok &= sub("""  static double _probaTierce(List<double> cotes, int nbPartants) {
    if (cotes.length < 3) return 0;
    final p1 = _coteToProbabilite(cotes[0]) / 100;
    final p2 = _coteToProbabilite(cotes[1]) / 100 * 0.75;
    final p3 = _coteToProbabilite(cotes[2]) / 100 * 0.55;
    return (p1 * p2 * p3 * 100).clamp(0.1, 30.0);
  }

""", "")
# 5. en-tête : la source des fourchettes n'est pas établie
ok &= sub("""//    • → On affiche une FOURCHETTE basée sur les statistiques PMU réelles
""", """//    • → On affiche une FOURCHETTE d'ordre de grandeur.
//      ⚠️ É10 / NA-19 : AUCUNE source ni mesure n'a été retrouvée pour les
//      bornes ci-dessous ni pour le « facteur cote ». Elles sont conservées
//      telles quelles (montants inchangés) mais ne doivent pas être présentées
//      comme des statistiques PMU : ce sont des ordres de grandeur indicatifs.
""")
ok &= sub("//  FOURCHETTES BASÉES SUR LES STATISTIQUES PMU (pour une mise de 2€)\n",
          "//  FOURCHETTES INDICATIVES, SOURCE NON ÉTABLIE (pour une mise de 2€)\n")
for o in ops:
    print(('OK ' if o[1] == o[2] else 'KO ') + f"{o[1]}/{o[2]}  {o[0]}")
if not ok:
    print('AUCUNE ÉCRITURE'); sys.exit(1)
assert 'probabiliteEstimee' not in s.replace('`probabiliteEstimee`', '')
assert '_coteToProbabilite' not in s and '_probaTierce' not in s
open(p, 'w', encoding='utf-8').write(s)
print('ÉCRIT', len(orig), '->', len(s))
