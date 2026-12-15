#!/usr/bin/env python3
"""Démonstration du défaut d'admissibilité temporelle de la cote PMU.

Compare, sur les DEUX corpus, la cote que retenait le code d'origine
(`zone_turf_service.dart:1675-1683`, direct d'abord, sans date) à celle que
retient la règle d'admissibilité (bornes : instant de décision + verrou T-10).

Sortie : effectifs, taux d'inadmissibilité, et écart de cote.
Aucune valeur fabriquée : on ne fait que TRIER ce qui existe.
"""
import json, glob, collections

T10 = 10 * 60 * 1000   # verrou T-10 en ms

def ancien(p):
    d = p.get("dernierRapportDirect"); r = p.get("dernierRapportReference")
    v = 0.0
    if isinstance(d, dict): v = float(d.get("rapport") or 0)
    if v <= 0 and isinstance(r, dict): v = float(r.get("rapport") or 0)
    return v

def admissible(rep, num, hd, decision):
    if not isinstance(rep, dict): return None, "absent"
    if (rep.get("typePari") or "").strip() != "E_SIMPLE_GAGNANT": return None, "typePari"
    n1 = rep.get("numPmu1")
    if n1 is not None and str(n1).strip() != str(num).strip(): return None, "numero"
    m = rep.get("rapport")
    if m is None or float(m) <= 0: return None, "montant"
    dr = rep.get("dateRapport")
    if not isinstance(dr, (int, float)) or dr <= 0: return None, "date_absente"
    if dr > decision: return None, "posterieure_decision"
    if hd is None: return None, "depart_indetermine"
    if dr > hd - T10: return None, "posterieure_verrou"
    return float(m), "admissible"

def nouveau(p, hd, decision):
    num = p.get("numPmu")
    v, _ = admissible(p.get("dernierRapportDirect"), num, hd, decision)
    if v is not None: return v, "directe"
    v, _ = admissible(p.get("dernierRapportReference"), num, hd, decision)
    if v is not None: return v, "reference"
    return 0.0, "aucune"

def etudier(nom, fichiers, get_parts):
    tot = 0; chg = 0; vide_ancien = 0; vide_nouveau = 0
    src = collections.Counter(); motifs = collections.Counter(); ecarts = []
    for f in fichiers:
        parts, hd, decision = get_parts(f)
        for p in parts:
            if p.get("statut") == "NON_PARTANT": continue
            tot += 1
            a = ancien(p); n, s = nouveau(p, hd, decision)
            src[s] += 1
            if a <= 0: vide_ancien += 1
            if n <= 0: vide_nouveau += 1
            if abs(a - n) > 1e-9:
                chg += 1; ecarts.append(a / n if n > 0 else 0.0)
            if s == "aucune":
                _, m1 = admissible(p.get("dernierRapportDirect"), p.get("numPmu"), hd, decision)
                _, m2 = admissible(p.get("dernierRapportReference"), p.get("numPmu"), hd, decision)
                motifs["D:" + m1] += 1; motifs["R:" + m2] += 1
    print("=== %s ===" % nom)
    print("  partants (denominateur) : %d" % tot)
    print("  source retenue : %s" % dict(src))
    print("  cote VIDE avant / apres : %d (%.2f%%) / %d (%.2f%%)" % (
        vide_ancien, 100.0 * vide_ancien / max(tot, 1), vide_nouveau, 100.0 * vide_nouveau / max(tot, 1)))
    print("  cote CHANGEANTE : %d / %d (%.2f%%)" % (chg, tot, 100.0 * chg / max(tot, 1)))
    if ecarts:
        e = sorted(ecarts)
        print("  ratio ancien/nouveau : min %.3f med %.3f max %.3f" % (e[0], e[len(e) // 2], e[-1]))
    if motifs: print("  motifs d'exclusion : %s" % dict(motifs))

# --- corpus TEMOIN : captures authentiquement avant-course
def temoin(f):
    d = json.load(open(f))
    hd = d["heureDepart"]; cap = d["capture"]
    return d["p"].get("participants", []), hd, cap
etudier("TEMOIN avant-course (58 fichiers)", sorted(glob.glob("/home/user/recherche_math/corpus/temoin_avant_course/*.json")), temoin)

# --- corpus BRUT : captures faites APRES la course ; on evalue au depart
def brut(f):
    d = json.load(open(f))
    return d.get("participants", []), None, 0
# hd vient du manifeste : on le recharge
man = {}
for m in json.load(open("/home/user/recherche_math/corpus/admissible/manifest.json")):
    man[m["key"]] = m["heureDepart"]
import re
def brut2(f):
    d = json.load(open(f))
    k = re.search(r"(\d{8})_R(\d+)C(\d+)_participants\.json", f)
    key = "%s_R%sC%s" % (k.group(1), k.group(2), k.group(3))
    hd = man.get(key)
    return d.get("participants", []), hd, (hd if hd else 0)
etudier("BRUT (captures apres course, evaluees au depart)", sorted(glob.glob("/home/user/recherche_math/corpus/brut/*_participants.json")), brut2)
