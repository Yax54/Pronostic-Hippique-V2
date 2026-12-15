#!/usr/bin/env python3
"""Contrôle de l'admissibilité temporelle du corpus brut, puis préparation du corpus
« admissible » rejoué par le producteur et le moteur réels.

Entrée  : corpus/brut (écrit par 01_collecte_corpus.py)
Sorties : corpus/admissible/{date}_R{r}C{c}_{participants,perfdet}.json, corpus/admissible/manifest.json,
          corpus/arrivees.json (vérité terrain, JAMAIS servie au producteur).
Transformations (toutes soustractives, aucune valeur fabriquée) :
  T1 retrait de `dernierRapportDirect` (postérieur au départ) -> le producteur lit `dernierRapportReference`
  T2 retrait des champs d'après course de /participants
  T3 retrait, dans l'historique détaillé, des courses datées du jour de la course ou après
"""
import json, glob, os, re, collections, statistics, hashlib
R = "/home/user/recherche_math/corpus"; B = R + "/brut"; A = R + "/admissible"; os.makedirs(A, exist_ok=True)
APRES = ["ordreArrivee", "tempsObtenu", "reductionKilometrique", "commentaireApresCourse", "incident", "dernierRapportDirect"]
manifest = []; arrivees = {}
st = collections.Counter(); dref = []; ddir = []; nb_hist_retire = 0; nb_hist = 0
vus = collections.defaultdict(list)   # idCheval/nom -> [(jour, nombreCourses, gainsCarriere, place)]
gagnants_vierges = 0; gagnants = 0
mus_prec = mus_jour = mus_cmp = 0
def jour_ms(d): 
    import datetime
    return int(datetime.datetime(int(d[4:]), int(d[2:4]), int(d[:2]), tzinfo=datetime.timezone.utc).timestamp() * 1000)
for fp in sorted(glob.glob(B + "/prog_*.json"), key=lambda f: (f[-9:-5], f[-11:-9], f[-13:-11])):
    d = re.search(r"prog_(\d{8})", fp).group(1)
    pr = json.load(open(fp))["programme"]
    for r in pr["reunions"]:
        if (r.get("pays") or {}).get("code") != "FRA": continue
        for c in r["courses"]:
            key = f"{d}_R{r['numOfficiel']}C{c['numOrdre']}"
            fpa = f"{B}/{key}_participants.json"; fpe = f"{B}/{key}_perfdet.json"
            st["courses_fra"] += 1
            if not os.path.exists(fpa): st["sans_participants"] += 1; continue
            parts = json.load(open(fpa)); ps = parts.get("participants", [])
            oa = c.get("ordreArrivee")
            if not oa or not isinstance(oa, list): st["sans_arrivee_programme"] += 1; continue
            hd = c["heureDepart"]
            partants = [p for p in ps if p.get("statut") != "NON_PARTANT"]
            # ---- contrôles d'admissibilité
            for p in partants:
                a = p.get("dernierRapportReference"); b = p.get("dernierRapportDirect")
                st["partants"] += 1
                if a and a.get("rapport"): st["avec_reference"] += 1; dref.append((a["dateRapport"] - hd) / 60000)
                if b and b.get("rapport"): st["avec_direct"] += 1; ddir.append((b["dateRapport"] - hd) / 60000)
                ident = p.get("idCheval") or p.get("nom")
                vus[ident].append((jour_ms(d), p.get("nombreCourses"), (p.get("gainsParticipant") or {}).get("gainsCarriere"), p.get("ordreArrivee")))
                if p.get("ordreArrivee") == 1:
                    gagnants += 1
                    if p.get("nombreVictoires") == 0: gagnants_vierges += 1
            perf = json.load(open(fpe)) if os.path.exists(fpe) else {}
            j0 = jour_ms(d)
            place_jour = {p["numPmu"]: p.get("ordreArrivee") for p in ps}
            for hp in perf.get("participants", []):
                cc = hp.get("coursesCourues", []) or []
                nb_hist += len(cc)
                gardees = [x for x in cc if x.get("date") is not None and x["date"] + (x.get("timezoneOffset") or 0) < j0]
                nb_hist_retire += len(cc) - len(gardees)
                hp["coursesCourues"] = gardees
                # musique : premier jeton contre place précédente / place du jour
                pp = next((p for p in ps if p["numPmu"] == hp["numPmu"]), None)
                if pp and gardees:
                    m = re.match(r"\s*(\d+|[A-Za-z])[a-z]", pp.get("musique") or "")
                    der = max(gardees, key=lambda x: x["date"])
                    moi = next((q for q in der.get("participants", []) if q.get("itsHim")), None)
                    if m and moi and (moi.get("place") or {}).get("place"):
                        pl = moi["place"]["place"]; t = m.group(1)
                        if t.isdigit():
                            tv = int(t); mus_cmp += 1
                            if tv == (pl if pl < 10 else 0): mus_prec += 1
                            pj = place_jour.get(hp["numPmu"])
                            if pj and tv == (pj if pj < 10 else 0): mus_jour += 1
            # ---- écriture du corpus admissible
            for p in ps:
                for k in APRES: p.pop(k, None)
            json.dump(parts, open(f"{A}/{key}_participants.json", "w"))
            json.dump(perf, open(f"{A}/{key}_perfdet.json", "w"))
            arr = [g for g in oa if isinstance(g, list) and g]
            arrivees[key] = {"ordreArrivee": arr, "nonPartants": [p["numPmu"] for p in ps if p.get("statut") == "NON_PARTANT"],
                             "nbDeclares": c.get("nombreDeclaresPartants"), "heureDepart": hd}
            hip = r.get("hippodrome") or {}
            manifest.append({"key": key, "date": d, "numR": r["numOfficiel"], "numC": c["numOrdre"], "discipline": c.get("discipline"),
                "specialite": c.get("specialite"), "distance": c.get("distance"), "hippodrome": hip.get("libelleCourt"),
                "hippodromeLong": hip.get("libelleLong"), "typePiste": c.get("typePiste"), "categorie": c.get("categorieParticularite"),
                "montantPrix": c.get("montantPrix"), "heureDepart": hd, "timezoneOffset": c.get("timezoneOffset"),
                "libelle": c.get("libelle"), "libelleCourt": c.get("libelleCourt"), "penetrometre": c.get("penetrometre"),
                "paris": [{"typePari": x.get("typePari")} for x in (c.get("paris") or [])], "nParticipants": len(ps), "nPartants": len(partants)})
            st["courses_retenues"] += 1
json.dump(manifest, open(A + "/manifest.json", "w")); json.dump(arrivees, open(R + "/arrivees.json", "w"))
q = lambda v: [round(z, 1) for z in (min(v), statistics.quantiles(v, n=100)[0], statistics.quantiles(v, n=4)[0], statistics.median(v), statistics.quantiles(v, n=4)[2], statistics.quantiles(v, n=100)[98], max(v))]
print("EFFECTIFS", dict(st))
print("L1 cote de REFERENCE - départ (min) [min p1 q1 med q3 p99 max] :", q(dref), "| part strictement avant le départ :", sum(x < 0 for x in dref), "/", len(dref))
print("L2 cote DIRECTE   - départ (min) [min p1 q1 med q3 p99 max] :", q(ddir), "| part après le départ :", sum(x > 0 for x in ddir), "/", len(ddir))
print("L3a gagnants du jour dont nombreVictoires == 0 dans la capture :", gagnants_vierges, "/", gagnants)
rep = [v for v in vus.values() if len(v) >= 2]; egal = plus = moins = 0
for v in rep:
    v.sort()
    for a, b in zip(v, v[1:]):
        if a[1] is None or b[1] is None or a[0] == b[0]: continue
        if b[1] == a[1]: egal += 1
        elif b[1] > a[1]: plus += 1
        else: moins += 1
print("L3b chevaux revus : nombreCourses identique entre deux dates / croissant / décroissant :", egal, plus, moins)
print("L3c musique : 1er jeton = place de la dernière course ANTERIEURE :", mus_prec, "/", mus_cmp, "; = place DU JOUR :", mus_jour, "/", mus_cmp)
print("L4 historique détaillé : lignes datées du jour ou après, retirées :", nb_hist_retire, "/", nb_hist)
h = hashlib.sha256()
for f in sorted(glob.glob(B + "/*.json")): h.update(os.path.basename(f).encode()); h.update(open(f, "rb").read())
print("SHA-256 du corpus brut (noms+contenus, ordre alphabétique) :", h.hexdigest(), "| fichiers :", len(glob.glob(B + "/*.json")))
