#!/usr/bin/env python3
"""RM-05c — Compléter les fixtures de tests : forme RÉELLE d'un rapport PMU.

Les fixtures de 4 fichiers fabriquaient `{'rapport': cote}` sans `typePari`,
sans `typeRapport` et sans `dateRapport`. Or la source publie ces trois champs
dans 100 % des cas mesurés (9 686/9 686 en Référence, 9 711/9 711 en Direct sur
800 fichiers ; `numPmu1` cohérent sur 741/741 partants du témoin).

L'ancienne lecture ignorait toute date, donc elle tolérait silencieusement des
fixtures qui ne reproduisaient pas la donnée réelle. Les compléter rend le test
FIDÈLE, ce qui est la seule manière honnête de ne pas « modifier un attendu pour
faire passer un test » : les VALEURS de cote et toutes les assertions restent
identiques.

Ancres comptées : chaque ancre doit apparaître EXACTEMENT une fois par fichier,
sinon AUCUNE ÉCRITURE pour ce fichier.
"""
import io, sys

# Bloc de remplacement, paramétré par l'expression de la cote.
def bloc(expr_cote, indent="      ", var_num="num", depart_var="departFixtureMs"):
    i = indent
    return (
        f"{i}// ★ RM-05 — forme RÉELLE d'un rapport PMU (typePari, typeRapport,\n"
        f"{i}//   dateRapport). Les VALEURS de cote sont inchangées.\n"
        f"{i}'dernierRapportDirect': <String, dynamic>{{\n"
        f"{i}  'typePari': 'E_SIMPLE_GAGNANT',\n"
        f"{i}  'typeRapport': 'DIRECT',\n"
        f"{i}  'rapport': {expr_cote},\n"
        f"{i}  'numPmu1': {var_num},\n"
        f"{i}  'dateRapport': {depart_var}\n"
        f"{i}      .subtract(const Duration(minutes: 15))\n"
        f"{i}      .millisecondsSinceEpoch,\n"
        f"{i}}},\n"
        f"{i}'dernierRapportReference': <String, dynamic>{{\n"
        f"{i}  'typePari': 'E_SIMPLE_GAGNANT',\n"
        f"{i}  'typeRapport': 'REFERENCE',\n"
        f"{i}  'rapport': {expr_cote},\n"
        f"{i}  'numPmu1': {var_num},\n"
        f"{i}  'dateRapport': {depart_var}\n"
        f"{i}      .subtract(const Duration(minutes: 30))\n"
        f"{i}      .millisecondsSinceEpoch,\n"
        f"{i}}},"
    )

CIBLES = [
    {
        "fichier": "test/z63_fraicheur_cache_test.dart",
        "avant": ("      'dernierRapportDirect': {'rapport': cotes[i]},\n"
                  "      'dernierRapportReference': {'rapport': cotes[i]},"),
        "apres": bloc("cotes[i]"),
        "declaration": (
            "String _participants(List<double> cotes, {Set<int> nonPartants = const {}}) {\n"
            "  // ★ RM-05 — horodatage des rapports, ancré sur le départ de la fixture.\n"
            "  final DateTime departFixtureMs =\n"
            "      DateTime.now().add(const Duration(minutes: 5));"
        ),
        "declaration_avant": (
            "String _participants(List<double> cotes, {Set<int> nonPartants = const {}}) {"
        ),
    },
    {
        "fichier": "test/z63_ordre_publication_test.dart",
        "avant": ("      'dernierRapportDirect': {'rapport': cotes[i]},\n"
                  "      'dernierRapportReference': {'rapport': cotes[i]},"),
        "apres": bloc("cotes[i]"),
        "declaration": (
            "      // ★ RM-05 — horodatage des rapports, ancré sur le départ.\n"
            "      final DateTime departFixtureMs =\n"
            "          DateTime.now().add(const Duration(minutes: 5));"
        ),
        "declaration_avant": "    final num = i + 1;",
        "declaration_mode": "prefixe",
    },
]


def traiter(c):
    p = c["fichier"]
    s = io.open(p, encoding="utf-8").read()
    n = s.count(c["avant"])
    if n != 1:
        sys.stderr.write("AUCUNE ÉCRITURE %s : ancre rapport %d fois (1 attendue)\n"
                         % (p, n))
        return False
    if c.get("declaration_mode") == "prefixe":
        d = s.count(c["declaration_avant"])
        if d < 1:
            sys.stderr.write("AUCUNE ÉCRITURE %s : ancre déclaration absente\n" % p)
            return False
        s = s.replace(c["declaration_avant"],
                      c["declaration"] + "\n" + c["declaration_avant"], 1)
    else:
        d = s.count(c["declaration_avant"])
        if d != 1:
            sys.stderr.write("AUCUNE ÉCRITURE %s : ancre signature %d fois\n" % (p, d))
            return False
        s = s.replace(c["declaration_avant"], c["declaration"], 1)
    s = s.replace(c["avant"], c["apres"], 1)
    io.open(p, "w", encoding="utf-8").write(s)
    print("  OK %s" % p)
    return True


def main():
    ok = True
    for c in CIBLES:
        ok = traiter(c) and ok
    return 0 if ok else 2


if __name__ == "__main__":
    sys.exit(main())
