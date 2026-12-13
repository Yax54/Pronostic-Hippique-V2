#!/usr/bin/env python3
"""Assemble le jeu d'analyse : critères extraits (moteur réel) + cote de référence d'avant course + cote finale
+ champs externes + arrivée + dividendes officiels. Lecture seule. Sortie : corpus/extraits/jeu.json"""
import json, os, re, collections
R = "/home/user/recherche_math/corpus"
man = {m["key"]: m for m in json.load(open(R + "/admissible/manifest.json"))}
arr = json.load(open(R + "/arrivees.json"))
jours = sorted({m["date"] for m in man.values()}, key=lambda d: (d[4:], d[2:4], d[:2])); jidx = {d: i for i, d in enumerate(jours)}
EXT = ["deferre", "oeilleres", "indicateurInedit", "driverChange", "avisEntraineur", "poidsConditionMonteChange", "supplement", "engagement", "placeCorde", "handicapDistance", "jumentPleine"]
out = []; st = collections.Counter()
for l in open(R + "/extraits/criteres.jsonl"):
    c = json.loads(l); k = c["key"]; m = man.get(k)
    if m is None or k not in arr: st["hors_manifeste"] += 1; continue
    brut = {p["numPmu"]: p for p in json.load(open(f"{R}/brut/{k}_participants.json"))["participants"]}
    rangs = {}
    for i, g in enumerate(arr[k]["ordreArrivee"]):
        pos = 1 + sum(len(x) for x in arr[k]["ordreArrivee"][:i])
        for n in g: rangs[int(n)] = pos
    div = {"SG": {}, "SP": {}}
    fr = f"{R}/rapports/{k}_rapports.json"
    if os.path.exists(fr):
        for b in json.load(open(fr)):
            t = {"E_SIMPLE_GAGNANT": "SG", "E_SIMPLE_PLACE": "SP"}.get(b.get("typePari"))
            if t and not b.get("rembourse"):
                for r in b.get("rapports", []):
                    if re.fullmatch(r"\d+", r.get("combinaison", "")): div[t][int(r["combinaison"])] = r["dividendePourUnEuro"] / 100.0
    hd = arr[k]["heureDepart"]; ps = []
    for p in c["partants"]:
        b = brut[int(p["num"])]; a = b.get("dernierRapportReference") or {}; d = b.get("dernierRapportDirect") or {}
        ps.append({"num": int(p["num"]), "nom": p["nom"], "crit": p["crit"], "scoreIA": p["scoreIA"], "rangIA": p["rang"],
                   "coteRef": a.get("rapport"), "tRef": (a["dateRapport"] - hd) / 60000 if a.get("dateRapport") else None,
                   "coteDir": d.get("rapport"), "place": rangs.get(int(p["num"])), "musique": p["musique"], "eloRating": p["eloRating"], "eloNb": p["eloNb"],
                   "joursRepos": p["joursRepos"], "record": p["record"], "statsHippo": p["statsHippo"], "statsJockey": p["statsJockey"],
                   "ext": {e: b.get(e) for e in EXT}, "nbCourses": b.get("nombreCourses"), "nbVict": b.get("nombreVictoires"), "age": b.get("age"), "sexe": b.get("sexe")})
    if not any(p["place"] == 1 for p in ps): st["sans_gagnant_parmi_les_partants"] += 1; continue
    out.append({"key": k, "jour": jidx[m["date"]], "date": m["date"], "type": c["type"], "discipline": m["discipline"], "distance": m["distance"],
                "categorie": c["categorie"], "nInscrits": m["nParticipants"], "nPartants": len(ps), "poids": c["poids"],
                "refAdmissible": all(p["tRef"] is not None and p["tRef"] < 0 and p["coteRef"] for p in ps),
                "nbClasses": len(rangs), "exAequoTete": len(arr[k]["ordreArrivee"][0]) > 1, "div": div, "partants": ps})
    st["courses"] += 1; st["partants"] += len(ps); st["refAdmissible"] += out[-1]["refAdmissible"]
json.dump(out, open(R + "/extraits/jeu.json", "w"))
ext = set(json.loads(l)["key"] for l in open(R + "/extraits/criteres.jsonl"))
manq = [m for k, m in man.items() if k not in ext]
print(dict(st)); print("courses du manifeste non rendues par le producteur :", len(manq), collections.Counter(m["hippodrome"] for m in manq).most_common(8))
print("jours :", len(jours), jours[0], "->", jours[-1])
