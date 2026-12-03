# -*- coding: utf-8 -*-
"""DIAGNOSTIC DES 7 VARIABLES du script etude_pmu_suite.py.
Reproduit EXACTEMENT la construction de X du script de ChatGPT,
puis mesure, AVANT imputation : taux de NaN, nb de valeurs distinctes,
et part de la variance expliquee par l'imputation.
But : determiner quels coefficients sont mathematiquement identifiables."""
import json, zipfile, sys, numpy as np
from datetime import datetime, timezone

z = zipfile.ZipFile(sys.argv[1]); root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root + n))

features = ['mouvement_log','forme_historique','distance_historique','hippodrome_historique','age','corde','repos_historique']
races = []; nanstats = {f: [] for f in features}; nrows_total = 0
hippo_exact = 0; hippo_courses_nul = 0

for m in load('manifest.json'):
    p = [x for x in load(m['participants_file'])['participants'] if x.get('statut') == 'PARTANT']
    win = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
    if len(win) != 1: continue
    try:
        a, b = [np.array([float(x[k]['rapport']) for x in p]) for k in ('dernierRapportReference', 'dernierRapportDirect')]
        if not np.all(np.isfinite(a) & (a > 0) & np.isfinite(b) & (b > 0)): continue
    except (KeyError, ValueError, TypeError): continue
    date = datetime.strptime(m['date'], '%d%m%Y').replace(tzinfo=timezone.utc); cutoff = date.timestamp() * 1000 - 86400000
    hist = {x['numPmu']: x.get('coursesCourues', []) for x in load(m['perfdet_file'])['participants']}
    rows = []; hit_course = 0
    for i, x in enumerate(p):
        h = []
        for c in hist.get(x['numPmu'], []):
            if not isinstance(c.get('date'), (int, float)) or c['date'] >= cutoff: continue
            me = next((v for v in c.get('participants', []) if v.get('itsHim')), None)
            if not me: continue
            n = c.get('nbParticipants') or len(c['participants']); place = me.get('place', {}).get('place')
            score = 1 - (place - 1) / max(1, n - 1) if isinstance(place, int) and place > 0 else 0
            if c.get('hippodrome') == m['hippodrome']: hit_course += 1
            h.append((c, score))
        h.sort(key=lambda t: t[0]['date'], reverse=True)
        def avg(hh): return np.mean([s for c, s in hh]) if hh else np.nan
        rows.append([np.log(a[i] / b[i]), avg(h[:5]),
                     avg([(c, s) for c, s in h if abs((c.get('distance') or 0) - m['distance']) <= 300]),
                     avg([(c, s) for c, s in h if c.get('hippodrome') == m['hippodrome']]),
                     x.get('age', np.nan), x.get('placeCorde', np.nan),
                     np.log1p((date.timestamp() * 1000 - h[0][0]['date']) / 86400000) if h else np.nan])
    X = np.array(rows, float)
    for j in range(1, X.shape[1]): nanstats[features[j]].append(np.isnan(X[:, j]).sum())
    nrows_total += X.shape[0]
    if hit_course == 0: hippo_courses_nul += 1
    races.append((m['date'], -np.log(a), X, win[0]))

print(f"courses : {len(races)}   lignes (partants) : {nrows_total}")
print()
print(f"{'variable':24s} {'NaN':>7s} {'%':>7s} {'courses 100%NaN':>16s} {'valeurs distinctes apres imput.':>32s}")
for j, f in enumerate(features):
    if j == 0:
        print(f"{f:24s} {0:7d} {'0.0%':>7s} {0:16d} {'continu':>32s}"); continue
    tot_nan = int(np.nansum(np.array([np.isnan(np.array([]))if False else 0])))
    # recalcul global
    allcols = []
    for d, a, X, i in races: allcols.append(X[:, j])
    col = np.concatenate(allcols)
    n_nan = int(np.isnan(col).sum()); pct = 100 * n_nan / len(col)
    per_course_full = sum(1 for d, a, X, i in races if np.isnan(X[:, j]).all())
    ok = ~np.isnan(col); filled = col.copy()
    filled[~ok] = np.median(col[ok]) if ok.any() else 0
    print(f"{f:24s} {n_nan:7d} {pct:6.1f}% {per_course_full:16d} {len(np.unique(np.round(filled,6))):32d}")
print()
print(f"COURSES AVEC ZERO correspondance d'hippodrome : {hippo_courses_nul}/{len(races)}")
