#!/usr/bin/env python3
"""Témoin d'admissibilité L5 : capture /participants de courses NON ENCORE COURUES (mode 'avant'),
puis re-capture après la course (mode 'apres') et comparaison champ par champ.
Usage : 00_temoin_avant_apres.py avant|apres JJMMAAAA"""
import json, sys, os, time, urllib.request, collections
BASE = "https://online.turfinfo.api.pmu.fr/rest/client/61/programme/"; D = "/home/user/recherche_math/corpus/temoin_avant_course"
def get(u):
    try:
        with urllib.request.urlopen(urllib.request.Request(BASE + u, headers={"User-Agent": "Mozilla/5.0"}), timeout=30) as r: return json.load(r)
    except Exception: return None
mode, d = sys.argv[1], sys.argv[2]
CH = ["musique", "nombreCourses", "nombreVictoires", "nombrePlaces", "gainsParticipant", "deferre", "oeilleres", "indicateurInedit", "driverChange",
      "avisEntraineur", "poidsConditionMonteChange", "supplement", "engagement", "placeCorde", "handicapDistance", "handicapPoids", "statut", "driver", "entraineur", "dernierRapportReference"]
if mode == "avant":
    pr = get(f"{d}?specialisation=INTERNET")["programme"]; now = int(time.time() * 1000); n = 0
    for r in pr["reunions"]:
        if (r.get("pays") or {}).get("code") != "FRA": continue
        for c in r["courses"]:
            if c["heureDepart"] - now < 20 * 60000: continue          # au moins 20 min avant le départ
            p = get(f"{d}/R{r['numOfficiel']}/C{c['numOrdre']}/participants?specialisation=INTERNET")
            q = get(f"{d}/R{r['numOfficiel']}/C{c['numOrdre']}/performances-detaillees/pretty?specialisation=INTERNET")
            if p: json.dump({"capture": now, "heureDepart": c["heureDepart"], "p": p, "perfdet": q}, open(f"{D}/{d}_R{r['numOfficiel']}C{c['numOrdre']}.json", "w")); n += 1
    print("courses capturées avant départ :", n, "à", now)
else:
    diff = collections.Counter(); tot = collections.Counter(); ncourses = 0; refmin = []; hist = [0, 0]
    for f in sorted(os.listdir(D)):
        if not f.startswith(d): continue
        a = json.load(open(f"{D}/{f}")); k = f[:-5]; _, rc = k.split("_"); r, c = rc[1:].split("C")
        b = get(f"{d}/R{r}/C{c}/participants?specialisation=INTERNET")
        if not b or not any(x.get("ordreArrivee") for x in b["participants"]): continue
        ncourses += 1; pb = {x["numPmu"]: x for x in b["participants"]}
        for x in a["p"]["participants"]:
            y = pb.get(x["numPmu"]); 
            if not y: continue
            for ch in CH:
                tot[ch] += 1
                if x.get(ch) != y.get(ch): diff[ch] += 1
            ra = x.get("dernierRapportReference"); 
            if ra: refmin.append((ra["dateRapport"] - a["heureDepart"]) / 60000)
        qb = get(f"{d}/R{r}/C{c}/performances-detaillees/pretty?specialisation=INTERNET")
        if a.get("perfdet") and qb:
            ha = {x["numPmu"]: len(x.get("coursesCourues") or []) for x in a["perfdet"]["participants"]}
            for x in qb["participants"]:
                hist[1] += 1; hist[0] += ha.get(x["numPmu"]) != len(x.get("coursesCourues") or [])
    print("courses comparées (courues depuis la capture) :", ncourses)
    for ch in CH: print(f"  {ch:28s} différent : {diff[ch]:5d} / {tot[ch]}")
    print("  historique détaillé : nombre de lignes différent :", hist[0], "/", hist[1])
