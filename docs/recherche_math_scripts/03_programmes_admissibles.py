#!/usr/bin/env python3
"""Programmes du jour rendus admissibles : réunions françaises seulement, champs d'après course retirés.
Aucune valeur n'est ajoutée ni modifiée (transformation soustractive)."""
import json, glob, re
R = "/home/user/recherche_math/corpus"
APRES = ["ordreArrivee", "arriveeDefinitive", "isArriveeDefinitive", "rapportsDefinitifsDisponibles", "dureeCourse", "incidents",
         "statut", "categorieStatut", "departImminent", "isDepartImminent", "replayDisponible", "participants", "pronosticsExpires"]
n = 0
for fp in glob.glob(R + "/brut/prog_*.json"):
    d = re.search(r"prog_(\d{8})", fp).group(1)
    pr = json.load(open(fp))
    pr["programme"]["reunions"] = [r for r in pr["programme"]["reunions"] if (r.get("pays") or {}).get("code") == "FRA"]
    for r in pr["programme"]["reunions"]:
        for c in r["courses"]:
            for k in APRES: c.pop(k, None)
            n += 1
    json.dump(pr, open(f"{R}/admissible/prog_{d}.json", "w"))
print("programmes admissibles écrits ; courses :", n)
