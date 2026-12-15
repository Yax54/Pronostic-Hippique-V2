#!/usr/bin/env python3
"""Collecte des rapports définitifs (dividendes officiels) des courses du corpus. Lecture seule de l'API publique PMU.
Écrit corpus/rapports/{date}_R{r}C{c}_rapports.json tel que reçu. Reprise possible."""
import json, os, time, urllib.request, concurrent.futures as cf
BASE = "https://online.turfinfo.api.pmu.fr/rest/client/61/programme/"
R = "/home/user/recherche_math/corpus"; OUT = R + "/rapports"; os.makedirs(OUT, exist_ok=True)
man = json.load(open(R + "/admissible/manifest.json"))
def un(m):
    f = f"{OUT}/{m['key']}_rapports.json"
    if os.path.exists(f) or os.path.exists(f + ".absent"): return "deja"
    for k in range(3):
        try:
            rq = urllib.request.Request(BASE + f"{m['date']}/R{m['numR']}/C{m['numC']}/rapports-definitifs?specialisation=INTERNET", headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(rq, timeout=30) as r:
                b = r.read()
                if r.status == 200 and b: open(f, "wb").write(b); return "ok"
                open(f + ".absent", "w").write(str(r.status)); return "absent"
        except urllib.error.HTTPError as e:
            if e.code in (204, 404): open(f + ".absent", "w").write(str(e.code)); return "absent"
            time.sleep(1.5 * (k + 1))
        except Exception: time.sleep(1.5 * (k + 1))
    return "echec"
import collections
with cf.ThreadPoolExecutor(6) as ex: print(collections.Counter(ex.map(un, man)))
