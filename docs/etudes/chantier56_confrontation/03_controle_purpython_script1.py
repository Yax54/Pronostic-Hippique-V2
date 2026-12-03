# -*- coding: utf-8 -*-
"""Reproduction FIDELE de etude_pmu_calculs.py en Python pur (sans numpy),
   pour servir de controle independant. Logique identique, ligne par ligne."""
import json, zipfile, sys, math
from collections import Counter

z = zipfile.ZipFile(sys.argv[1])
root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root + n))

races = []; excluded = Counter()
for m in load('manifest.json'):
    p = [x for x in load(m['participants_file'])['participants'] if x.get('statut') == 'PARTANT']
    winners = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
    if len(winners) != 1:
        excluded['winner not unique'] += 1; continue
    try:
        a = [float(x['dernierRapportReference']['rapport']) for x in p]
        b = [float(x['dernierRapportDirect']['rapport']) for x in p]
        if not (all(math.isfinite(v) and v > 0 for v in a) and all(math.isfinite(v) and v > 0 for v in b)):
            raise ValueError()
    except (KeyError, TypeError, ValueError):
        excluded['missing/invalid odds'] += 1; continue
    races.append((m['date'], a, b, winners[0]))

print('usable', len(races), 'excluded', dict(excluded), 'runners', sum(len(a) for _, a, b, i in races))

def eval_race(r, w):
    _, a, b, i = r
    s = [-(1 - w) * math.log(a[j]) - w * math.log(b[j]) for j in range(len(a))]
    mx = max(s)
    ex = [math.exp(v - mx) for v in s]
    tot = sum(ex)
    q = [v / tot for v in ex]
    order = sorted(range(len(q)), key=lambda j: (-q[j], j))  # stable, equivalent a argsort(-q,'stable')
    rank = order.index(i) + 1
    return [-math.log(q[i]), int(rank == 1), int(rank <= 3), rank]

ws = [k / 10 for k in range(11)]
print(f"{'w':>4} {'logloss':>9} {'top1':>8} {'top3':>8} {'rang':>8}")
for w in ws:
    v = [eval_race(r, w) for r in races]
    n = len(v)
    print(f'{w:4.1f} {sum(x[0] for x in v)/n:9.4f} {sum(x[1] for x in v)/n:8.4f} {sum(x[2] for x in v)/n:8.4f} {sum(x[3] for x in v)/n:8.4f}')

base = [eval_race(r, 0) for r in races]; end = [eval_race(r, 1) for r in races]
print('top1 improved/worse', sum(1 for p, q in zip(end, base) if q[1] < p[1]), sum(1 for p, q in zip(end, base) if q[1] > p[1]))
print('rank improved/worse/same', sum(1 for p, q in zip(end, base) if p[3] < q[3]), sum(1 for p, q in zip(end, base) if p[3] > q[3]), sum(1 for p, q in zip(end, base) if p[3] == q[3]))

for d in sorted(set(r[0] for r in races)):
    train = [r for r in races if r[0] != d]; test = [r for r in races if r[0] == d]
    w = min(ws, key=lambda w: sum(eval_race(r, w)[0] for r in train) / len(train))
    print('heldout', d, len(test), w,
          round(sum(eval_race(r, w)[0] for r in test) / len(test), 4),
          round(sum(eval_race(r, 0)[0] for r in test) / len(test), 4))
