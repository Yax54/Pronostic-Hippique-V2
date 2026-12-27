#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
★ BLOC 3 / LOT 2 — CLÔTURE DÉFINITIVE (§10.7/§10.8)
Comptage du journal `flutter test --machine` selon la MÉTHODE DE LA RÉFÉRENCE
INDÉPENDANTE (ChatGPT) — 9 027 événements `testDone` :

  • réussites VISIBLES          : result=success, hidden=false
  • réussites INTERNES hors chargement : result=success, hidden=true,
                                    name NE COMMENÇANT PAS par "loading "
  • événements VIRTUELS de chargement  : name COMMENÇANT par "loading "
                                    (entrées protocolaires, pas des tests)
  • tests IGNORÉS                : skipped=true

Total attendu = visible + interne + chargement + ignorés = `testDone` bruts.
Ce script ne modifie rien : lecture seule du journal, sortie sur stdout.
"""
import json
import sys
from collections import Counter


def analyser(chemin):
    # État par testID (le nom est publié au testStart, le résultat au testDone)
    noms = {}
    suites = {}
    total_suites = None
    done = []
    done_success = False
    exit_line = None

    with open(chemin, "r", encoding="utf-8", errors="replace") as f:
        for ligne in f:
            ligne = ligne.strip()
            if not ligne:
                continue
            if ligne.startswith("EXIT="):
                exit_line = ligne
                continue
            if not ligne.startswith("{"):
                # lignes [{"event":"test.startedProcess"...}] → hors protocole
                continue
            try:
                ev = json.loads(ligne)
            except Exception:
                continue
            t = ev.get("type")
            if t == "suite":
                s = ev.get("suite") or {}
                suites[s.get("id")] = s.get("path")
            elif t == "allSuites":
                total_suites = ev.get("count")
            elif t == "testStart":
                tt = ev.get("test") or {}
                noms[tt.get("id")] = tt.get("name", "")
            elif t == "testDone":
                done.append(ev)
            elif t == "done":
                done_success = bool(ev.get("success"))

    visibles = 0
    internes = 0
    chargements = 0
    ignores = 0
    echecs = 0
    erreurs = 0
    par_resultat = Counter()
    noms_echecs = []

    for ev in done:
        tid = ev.get("testID")
        nom = noms.get(tid, "")
        res = ev.get("result")
        skipped = bool(ev.get("skipped"))
        hidden = bool(ev.get("hidden"))
        par_resultat[res] += 1

        if skipped:
            ignores += 1
            continue
        if nom.startswith("loading "):
            chargements += 1
            continue
        if res == "success":
            if hidden:
                internes += 1
            else:
                visibles += 1
        elif res == "failure":
            echecs += 1
            noms_echecs.append(nom)
        elif res == "error":
            erreurs += 1
            noms_echecs.append(nom)

    return {
        "total_suites": total_suites,
        "suites_declarees": len(suites),
        "testDone": len(done),
        "visibles": visibles,
        "internes": internes,
        "chargements": chargements,
        "ignores": ignores,
        "echecs": echecs,
        "erreurs": erreurs,
        "par_resultat": dict(par_resultat),
        "done_success": done_success,
        "exit": exit_line,
        "noms_echecs": noms_echecs,
    }


def main():
    if len(sys.argv) < 2:
        print("usage: compter_suite_machine_cloture.py <journal.log>")
        return 2
    r = analyser(sys.argv[1])
    print("=== BLOC 3 / LOT 2 — COMPTAGE SUITE MACHINE (MÉTHODE RÉFÉRENCE) ===")
    print(f"suites annoncées (allSuites)   : {r['total_suites']}")
    print(f"suites vues (événements suite) : {r['suites_declarees']}")
    print(f"testDone bruts                 : {r['testDone']}")
    print(f"  réussites visibles           : {r['visibles']}")
    print(f"  réussites internes (hors load): {r['internes']}")
    print(f"  événements virtuels chargement: {r['chargements']}")
    print(f"  tests ignorés (skipped)       : {r['ignores']}")
    print(f"  ÉCHECS                        : {r['echecs']}")
    print(f"  ERREURS                       : {r['erreurs']}")
    print(f"répartition par resultat       : {r['par_resultat']}")
    print(f"done.success                   : {r['done_success']}")
    print(f"ligne EXIT                     : {r['exit']}")
    somme = r['visibles'] + r['internes'] + r['chargements'] + r['ignores']
    print(f"somme des 4 catégories         : {somme} (== testDone ? "
          f"{'OUI' if somme == r['testDone'] else 'NON'})")
    if r['noms_echecs']:
        print("premiers noms en échec :")
        for n in r['noms_echecs'][:20]:
            print("   -", n)
    return 0


if __name__ == "__main__":
    sys.exit(main())
