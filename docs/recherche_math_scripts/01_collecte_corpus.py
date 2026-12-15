#!/usr/bin/env python3
"""Collecte du corpus de recherche (lecture seule de l'API publique PMU).

Pour chaque jour de la plage et chaque course des réunions françaises :
  - programme du jour               -> corpus/brut/prog_{date}.json
  - /participants                   -> corpus/brut/{date}_R{r}C{c}_participants.json
  - /performances-detaillees/pretty -> corpus/brut/{date}_R{r}C{c}_perfdet.json
Aucune donnée n'est modifiée ni complétée. Les fichiers sont écrits tels que reçus.
Reprise possible : un fichier déjà présent n'est pas retéléchargé.
"""
import json, os, sys, time, urllib.request, datetime, concurrent.futures as cf
BASE = "https://online.turfinfo.api.pmu.fr/rest/client/61/programme/"
OUT = "/home/user/recherche_math/corpus/brut"
os.makedirs(OUT, exist_ok=True)

def get(u, essais=3):
    for k in range(essais):
        try:
            rq = urllib.request.Request(BASE + u, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(rq, timeout=30) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            if e.code in (204, 404): return e.code, b""
            time.sleep(1.5 * (k + 1))
        except Exception:
            time.sleep(1.5 * (k + 1))
    return 0, b""

def une_course(t):
    d, r, c = t
    res = []
    for suf, chemin in (("participants", "participants"), ("perfdet", "performances-detaillees/pretty")):
        f = f"{OUT}/{d}_R{r}C{c}_{suf}.json"
        if os.path.exists(f): res.append("deja"); continue
        st, b = get(f"{d}/R{r}/C{c}/{chemin}?specialisation=INTERNET")
        if st == 200 and b:
            open(f, "wb").write(b); res.append("ok")
        else:
            open(f + ".absent", "w").write(str(st)); res.append(f"absent{st}")
    return t, res

d0 = datetime.date.fromisoformat(sys.argv[1]); d1 = datetime.date.fromisoformat(sys.argv[2])
jour = d0; taches = []
while jour <= d1:
    d = jour.strftime("%d%m%Y"); f = f"{OUT}/prog_{d}.json"
    if not os.path.exists(f):
        st, b = get(f"{d}?specialisation=INTERNET")
        if st == 200 and b: open(f, "wb").write(b)
        else: print("PROGRAMME ABSENT", d, st, flush=True); jour += datetime.timedelta(days=1); continue
    pr = json.load(open(f))["programme"]
    for r in pr["reunions"]:
        if (r.get("pays") or {}).get("code") != "FRA": continue
        for c in r["courses"]:
            taches.append((d, r["numOfficiel"], c["numOrdre"]))
    jour += datetime.timedelta(days=1)
print("courses à collecter", len(taches), flush=True)
n = 0
with cf.ThreadPoolExecutor(6) as ex:
    for t, res in ex.map(une_course, taches):
        n += 1
        if n % 100 == 0: print(n, t, res, flush=True)
print("FIN", n, flush=True)
