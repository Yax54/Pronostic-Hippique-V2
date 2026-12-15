#!/usr/bin/env python3
"""Contrôles complémentaires : (a) détail des performances ignorées par l'expression de musique ; (b) sens du jeton « 0 » ;
(c) poids finaux de la variante V3 (dénominateurs corrigés) pour expliquer sa dégradation."""
import json, re, collections, sys, io, contextlib, numpy as np
R = "/home/user/recherche_math/corpus"
RE0 = r'([Aa][amhp])|([Dd][abmhp])|([Bb][amhp])|(0[amhp])|(1\d[amhp]|[2-9]\d[amhp]|[1-9][amhp])'
J = json.load(open(R + "/extraits/jeu.json")); ign = collections.Counter(); tot = 0
for c in J:
    for p in c['partants']:
        for m in re.finditer(r'(\d+|[A-Za-z])([a-z])', re.sub(r'\([^)]*\)', '', p['musique'] or '')):
            tot += 1
            if not re.fullmatch(RE0, m.group(0)): ign[(m.group(1).upper() if not m.group(1).isdigit() else ('0' if m.group(1) == '0' else 'place'), m.group(2))] += 1
print("(a) performances ignorées, par (code, suffixe), sur", tot, ":", sorted(ign.items(), key=lambda t: -t[1])[:16])
# (b) premier jeton « 0 » contre la place réelle de la dernière course antérieure (historique détaillé brut)
import glob, os
n0 = ge10 = lt10 = sansplace = 0
for c in J[:1200]:
    fpe = f"{R}/admissible/{c['key']}_perfdet.json"
    if not os.path.exists(fpe): continue
    perf = json.load(open(fpe)); mus = {p['num']: p['musique'] for p in c['partants']}
    for hp in perf.get('participants', []):
        m = re.match(r"\s*0[a-z]", mus.get(hp['numPmu']) or ''); cc = hp.get('coursesCourues') or []
        if not m or not cc: continue
        der = max(cc, key=lambda x: x['date']); moi = next((q for q in der.get('participants', []) if q.get('itsHim')), None)
        if not moi: continue
        n0 += 1; pl = (moi.get('place') or {}).get('place'); st = (moi.get('place') or {}).get('statusArrivee')
        if pl is None or pl == 0: sansplace += 1
        elif pl >= 10: ge10 += 1
        else: lt10 += 1
print("(b) musiques commençant par « 0 » (1 200 premières courses) :", n0, "; dernière place antérieure ≥ 10 :", ge10, "; < 10 :", lt10, "; sans place chiffrée :", sansplace)
# (c) V3 : poids finaux
src = open("/home/user/recherche_math/scripts/30_apprentissage.py").read().split('print("\\n=== D1.')[0]
buf = io.StringIO()
with contextlib.redirect_stdout(buf): exec(src, globals())
r3 = simuler('denom'); r1 = simuler('prod')
print("(c) poids globaux en fin de rejeu (%)  V0 défaut | V1 actuelle | V3 dénominateurs")
for k, c in enumerate(CR): print(f"    {c:12s} {100*P0[k]:5.2f} | {100*r1['w'][k]:5.2f} | {100*r3['w'][k]:5.2f}   discr. moyenne V3 {r3['dmoy'][k]:+.4f}")
print("    V3 : critères au plafond :", [c for k, c in enumerate(CR) if abs(r3['w'][k] - HI[k]) < 1e-9], "; au plancher :", [c for k, c in enumerate(CR) if abs(r3['w'][k] - LO[k]) < 1e-9])
