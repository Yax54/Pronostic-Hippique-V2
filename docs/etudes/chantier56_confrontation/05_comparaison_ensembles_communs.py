# -*- coding: utf-8 -*-
"""CHANTIER 56 - CONFRONTATION Genspark / ChatGPT.
Compare les deux methodes sur des ensembles de courses EXPLICITES.
La construction de X reprend a l'identique la logique de etude_pmu_suite.py."""
import json, zipfile, sys, numpy as np
from datetime import datetime, timezone
from scipy.special import logsumexp
from scipy.optimize import minimize
from scipy.stats import binomtest

z = zipfile.ZipFile(sys.argv[1])
root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root + n))

features = ['mouvement_log', 'forme_historique', 'distance_historique',
            'hippodrome_historique', 'age', 'corde', 'repos_historique']

R = {}
for m in load('manifest.json'):
    p = [x for x in load(m['participants_file'])['participants'] if x.get('statut') == 'PARTANT']
    win = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
    okodds = True
    try:
        a, b = [np.array([float(x[k]['rapport']) for x in p])
                for k in ('dernierRapportReference', 'dernierRapportDirect')]
        okodds = bool(np.all(np.isfinite(a) & (a > 0) & np.isfinite(b) & (b > 0)))
    except (KeyError, ValueError, TypeError):
        okodds = False
    R[m['key']] = dict(m=m, p=p, win=win, okodds=okodds, n=len(p))

S42 = {k for k, v in R.items() if len(v['win']) == 1 and v['okodds']}
MY42 = {k for k, v in R.items() if v['n'] >= 5}
S40 = S42 & MY42

print("=== A. PERIMETRES ===")
for nom, S in (('ChatGPT S42', S42), ('mon ensemble 42', MY42), ('intersection S40', S40)):
    print(f"  {nom:18s} {len(S):3d} courses  {sum(R[k]['n'] for k in S):4d} partants")
print("  ChatGPT seulement :", sorted(S42 - MY42))
print("  moi seulement     :", sorted(MY42 - S42))

def build(keys):
    races = []
    for k in sorted(keys):
        v = R[k]; m = v['m']; p = v['p']
        if not v['okodds']:
            continue
        a, b = [np.array([float(x[c]['rapport']) for x in p])
                for c in ('dernierRapportReference', 'dernierRapportDirect')]
        date = datetime.strptime(m['date'], '%d%m%Y').replace(tzinfo=timezone.utc)
        cutoff = date.timestamp() * 1000 - 86400000
        hist = {x['numPmu']: x.get('coursesCourues', [])
                for x in load(m['perfdet_file'])['participants']}
        rows = []
        for i, x in enumerate(p):
            h = []
            for c in hist.get(x['numPmu'], []):
                if not isinstance(c.get('date'), (int, float)) or c['date'] >= cutoff:
                    continue
                me = next((q for q in c.get('participants', []) if q.get('itsHim')), None)
                if not me:
                    continue
                n = c.get('nbParticipants') or len(c['participants'])
                place = me.get('place', {}).get('place')
                sc = 1 - (place - 1) / max(1, n - 1) if isinstance(place, int) and place > 0 else 0
                h.append((c, sc))
            h.sort(key=lambda t: t[0]['date'], reverse=True)
            def avg(hh): return np.mean([s for c, s in hh]) if hh else np.nan
            rows.append([np.log(a[i] / b[i]), avg(h[:5]),
                         avg([(c, s) for c, s in h if abs((c.get('distance') or 0) - m['distance']) <= 300]),
                         avg([(c, s) for c, s in h if c.get('hippodrome') == m['hippodrome']]),
                         x.get('age', np.nan), x.get('placeCorde', np.nan),
                         np.log1p((date.timestamp() * 1000 - h[0][0]['date']) / 86400000) if h else np.nan])
        X = np.array(rows, float)
        for j in range(1, X.shape[1]):
            col = X[:, j]; ok = np.isfinite(col)
            col[~ok] = np.median(col[ok]) if ok.any() else 0
            X[:, j] = (col - col.mean()) / (col.std() or 1)
        X[:, 0] -= X[:, 0].mean()
        races.append((m['date'], np.log(a), np.log(b), X, v['win'][0]))
    return races

def ev(race, w):
    _, la, lb, X, i = race
    s = -(1 - w) * la - w * lb
    q = np.exp(s - s.max()); q /= q.sum()
    r = int(np.where(np.argsort(-q, kind='stable') == i)[0][0]) + 1
    return np.array([-np.log(q[i]), float(r == 1), float(r <= 3)])

def table(races, nom):
    print(f"\n=== B. METHODE COTES sur {nom} (n={len(races)}) ===")
    print(f"{'w':>4} {'logloss':>9} {'top1':>9} {'top3':>9}")
    for w in np.linspace(0, 1, 11):
        v = np.array([ev(r, w) for r in races]).mean(0)
        print(f"{w:4.1f} {v[0]:9.4f} {100*v[1]:8.2f}% {100*v[2]:8.2f}%")
    d = np.array([ev(r, 1)[0] - ev(r, 0)[0] for r in races])
    t1a = np.array([ev(r, 0)[1] for r in races]); t1b = np.array([ev(r, 1)[1] for r in races])
    imp = int(((t1b == 1) & (t1a == 0)).sum()); wor = int(((t1b == 0) & (t1a == 1)).sum())
    rng = np.random.default_rng(7)
    bs = [d[rng.integers(0, len(d), len(d))].mean() for _ in range(5000)]
    print(f"  LogLoss ref->direct : {d.mean():+.4f}  IC95 [{np.percentile(bs,2.5):+.4f} ; {np.percentile(bs,97.5):+.4f}]")
    p = 2 * binomtest(min(imp, wor), imp + wor, 0.5).pvalue if imp + wor else 1.0
    print(f"  TOP1 gagnees {imp} / perdues {wor} -> McNemar exact p = {p:.4f}")
    print(f"  1 course = {100/len(races):.2f} pt de TOP1")

A42 = build(S42); A40 = build(S40); AMY = build(MY42)
table(A42, 'S42 (ChatGPT)')
table(A40, 'S40 (intersection)')
table(AMY, 'mon ensemble de 42')

def topr(races, col=None, w=0.30):
    t1 = t3 = 0
    for _, la, lb, X, i in races:
        s = -la if col is None else -la + w * X[:, col]
        r = int(np.where(np.argsort(-s, kind='stable') == i)[0][0]) + 1
        t1 += r == 1; t3 += r <= 3
    return 100 * t1 / len(races), 100 * t3 / len(races)

print("\n=== C. APPORT MARGINAL ajoute a la cote de reference, w=0.30 ===")
for nom, races in (('S42 (ChatGPT)', A42), ('mon ensemble 42', AMY)):
    b1, b3 = topr(races)
    print(f"\n  -- {nom} (n={len(races)}) BASE top1 {b1:.2f}%  top3 {b3:.2f}%")
    for j, f in enumerate(features[1:], start=1):
        o1, o3 = topr(races, j)
        print(f"     {f:24s} top1 {o1:6.2f}% ({o1-b1:+5.2f})  top3 {o3:6.2f}% ({o3-b3:+5.2f})")

def fit(rs, cols, lam=4):
    def obj(w):
        return sum(logsumexp(-la + X[:, cols] @ w) - (-la + X[:, cols] @ w)[i]
                   for d, la, lb, X, i in rs) + lam / 2 * np.dot(w, w)
    return minimize(obj, np.zeros(len(cols)), method='BFGS').x

print("\n=== D. COEFFICIENTS : MEME ALGORITHME, PERIMETRES DIFFERENTS ===")
print(f"{'variable':24s} {'S42 (ChatGPT)':>15s} {'S40 (commun)':>14s} {'mon 42':>12s}")
for j, f in enumerate(features):
    print(f"{f:24s} {fit(A42,[j])[0]:15.3f} {fit(A40,[j])[0]:14.3f} {fit(AMY,[j])[0]:12.3f}")
