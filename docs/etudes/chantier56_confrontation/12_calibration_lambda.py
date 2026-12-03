# -*- coding: utf-8 -*-
"""
CHANTIER 56 — CALIBRATION DE LAMBDA
Determination de lambda par validation leave-one-day-out, et conversion
des unites log-cote vers POINTS DE SCORE (unite du moteur).

Convention (C1)-(C3) de l'etude 11 :
  (C1) somme_k a_k = 1      -> a_k sont des PARTS
  (C2) |E| <= 1             -> q dans [0,1], f dans [-1,1]
  (C3) lambda en POINTS     -> lambda = ajustement maximal possible

Sous (C2), E est dans [-1,1], donc lambda*E est dans [-lambda,+lambda].
lambda se lit donc directement en POINTS DE SCORE : "au plus lambda points".
"""
import json, zipfile, sys, math, statistics as st
from collections import Counter
import numpy as np
from scipy.stats import binomtest

z = zipfile.ZipFile(sys.argv[1])
root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root + n))

def as_float(v):
    if v is None: return None
    if isinstance(v, bool): return 1.0 if v else 0.0
    if isinstance(v, (int, float)): return float(v)
    try: return float(str(v).replace(',', '.'))
    except Exception: return None

R = {}
for m in load('manifest.json'):
    p = [x for x in load(m['participants_file'])['participants'] if x.get('statut') == 'PARTANT']
    win = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
    ok = True
    try:
        a = [float(x['dernierRapportReference']['rapport']) for x in p]
        b = [float(x['dernierRapportDirect']['rapport']) for x in p]
        ok = all(math.isfinite(v) and v > 0 for v in a + b)
    except Exception: ok = False
    R[m['key']] = dict(m=m, p=p, win=win, ok=ok, n=len(p))

RACES = []
for k in sorted(R):
    v = R[k]
    if not (len(v['win']) == 1 and v['ok'] and v['n'] >= 5): continue
    p = v['p']
    ref = np.array([float(x['dernierRapportReference']['rapport']) for x in p])
    dir_ = np.array([float(x['dernierRapportDirect']['rapport']) for x in p])
    RACES.append(dict(key=k, date=v['m']['date'], p=p, win=v['win'][0], n=len(p),
                      ref=ref, dir=dir_, lref=np.log(ref), ldir=np.log(dir_)))
print(f"courses : {len(RACES)}   partants : {sum(r['n'] for r in RACES)}")

# ── Echelle : de combien de POINTS DE SCORE faut-il deplacer pour inverser un rang ?
# Le critere Cote vaut D = 95 - 28*ln(c), de poids 0.08 (table des defauts).
# Une variation delta de ln(c) deplace le score total de 0.08 * 28 * delta = 2.24*delta.
K_POINTS_PAR_LN = 0.08 * 28.0
print(f"\nFacteur de conversion ln(cote) -> points de score : 0.08 x 28 = {K_POINTS_PAR_LN}")

gaps_ln = []
for r in RACES:
    s = -r['lref']; o = np.argsort(-s, kind='stable')
    for j in range(len(o) - 1):
        gaps_ln.append(abs(s[o[j]] - s[o[j + 1]]))
g = np.array(gaps_ln)
print(f"\nECART ENTRE RANGS ADJACENTS (cote de reference seule)")
print(f"  n = {len(g)} paires")
print(f"  en ln(cote)   : mediane {np.median(g):.4f}  moyenne {g.mean():.4f}")
print(f"  en points de score : mediane {K_POINTS_PAR_LN*np.median(g):.3f}  "
      f"moyenne {K_POINTS_PAR_LN*g.mean():.3f}")
for thr in (0.25, 0.5, 1.0, 2.0, 3.0):
    in_pts = g * K_POINTS_PAR_LN
    print(f"  paires dont l'ecart < {thr:4.2f} pt : {100*(in_pts < thr).mean():5.1f}%")

# ── Calibration de lambda : grille en POINTS DE SCORE
# Modele : S = -lref + (lambda / K) * z,  car 1 point de score = 1/K en ln(cote)
# On travaille directement en points : bonus = lambda * E avec E dans [-1,1]
LAMBDAS = [0.0, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0, 12.0, 20.0, 30.0]

def signals(r):
    """Retourne un dict de vecteurs standardises dans [-1,1] (convention C2)."""
    p = r['p']; n = len(p)
    out = {}
    # A. mouvement de cote : tanh du log-ratio, borne dans [-1,1]
    mr = r['lref'] - r['ldir']            # >0 : cote qui baisse (cheval joue)
    sd = mr.std() or 1.0
    out['A_mouvement'] = np.tanh((mr - mr.mean()) / sd)
    # B. oeilleres classiques (nouvelle info, jamais lue par les 19 criteres)
    oec = np.array([1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0 for x in p])
    out['B_oeilleres_cls'] = oec - oec.mean() if oec.std() > 0 else np.zeros(n)
    # C. changement de poids condition monte
    pc = np.array([1.0 if x.get('poidsConditionMonteChange') is True else 0.0 for x in p])
    out['C_poids_change'] = pc - pc.mean() if pc.std() > 0 else np.zeros(n)
    # D. inedit
    ined = np.array([1.0 if x.get('indicateurInedit') is True else 0.0 for x in p])
    out['D_inedit'] = ined - ined.mean() if ined.std() > 0 else np.zeros(n)
    # E. avis entraineur positif (0 si absent -> neutre)
    av = np.array([1.0 if x.get('avisEntraineur') == 'POSITIF'
                   else (-1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0) for x in p])
    out['E_avis'] = av - av.mean() if av.std() > 0 else np.zeros(n)
    # F. combine (parts egales, somme a_k = 1)
    out['F_combine'] = (out['A_mouvement'] + out['B_oeilleres_cls']
                        + out['C_poids_change'] + out['D_inedit'] + out['E_avis']) / 5.0
    return out

def evaluate(races, sig_name, lam):
    ll = []; t1 = []; t3 = []
    for r in races:
        bonus = lam * signals(r)[sig_name]
        s = -r['lref'] + bonus
        i = r['win']
        rank = int(np.where(np.argsort(-s, kind='stable') == i)[0][0]) + 1
        mx = s.max(); q = np.exp(s - mx); q /= q.sum()
        ll.append(-math.log(q[i])); t1.append(rank == 1); t3.append(rank <= 3)
    return np.mean(ll), np.mean(t1), np.mean(t3)

SIGS = ['A_mouvement', 'B_oeilleres_cls', 'C_poids_change', 'D_inedit', 'E_avis', 'F_combine']

print("\n" + "="*100)
print("CALIBRATION DE LAMBDA — grille en POINTS DE SCORE")
print("="*100)
print(f"{'signal':18s} {'lambda':>7s} {'LogLoss':>9s} {'TOP1':>8s} {'TOP3':>8s}")
base = evaluate(RACES, 'A_mouvement', 0.0)
print(f"{'BASE (cote seule)':18s} {'0.00':>7s} {base[0]:9.4f} {100*base[1]:7.2f}% {100*base[2]:7.2f}%")
best = {}
for sg in SIGS:
    rows = []
    for lam in LAMBDAS:
        ll, t1, t3 = evaluate(RACES, sg, lam)
        rows.append((lam, ll, t1, t3))
        print(f"{sg:18s} {lam:7.2f} {ll:9.4f} {100*t1:7.2f}% {100*t3:7.2f}%")
    b = min(rows, key=lambda r: r[1])
    best[sg] = b
    print()

# ── Validation leave-one-day-out
print("="*100)
print("VALIDATION LEAVE-ONE-DAY-OUT (le lambda est choisi sur 3 journees, evalue sur la 4e)")
print("="*100)
days = sorted({r['date'] for r in RACES})
print(f"journees : {days}")
print(f"\n{'signal':18s} {'jours':>6s}  {'lambda choisi par pli':38s} {'LogLoss hors-ech.':>17s} {'ref':>8s}")
for sg in SIGS:
    chosen = []; ll_out = []; ll_ref = []
    for d in days:
        train = [r for r in RACES if r['date'] != d]
        test = [r for r in RACES if r['date'] == d]
        if not test: continue
        lam = min(LAMBDAS, key=lambda L: evaluate(train, sg, L)[0])
        chosen.append(lam)
        ll_out.append(evaluate(test, sg, lam)[0])
        ll_ref.append(evaluate(test, sg, 0.0)[0])
    if not ll_out: continue
    gain = np.mean(ll_out) - np.mean(ll_ref)
    print(f"{sg:18s} {len(days):6d}  {str([round(c,2) for c in chosen]):38s} "
          f"{np.mean(ll_out):17.4f} {np.mean(ll_ref):8.4f}   gain {gain:+.4f}")

# ── Stabilite du gain : sur combien de courses le resultat change-t-il ?
print("\n" + "="*100)
print("STABILITE — sur combien de COURSES le classement du gagnant change-t-il ?")
print("="*100)
for sg in SIGS:
    lam = best[sg][0]
    if lam == 0: 
        print(f"{sg:18s} lambda optimal = 0 -> aucun changement"); continue
    gagne = perdu = 0
    for r in RACES:
        b = lam * signals(r)[sg]
        r0 = int(np.where(np.argsort(-(-r['lref']), kind='stable') == r['win'])[0][0]) + 1
        r1 = int(np.where(np.argsort(-(-r['lref'] + b), kind='stable') == r['win'])[0][0]) + 1
        if r1 < r0: gagne += 1
        elif r1 > r0: perdu += 1
    n = len(RACES)
    # ATTENTION (corrige le 2026-12-03) : binomtest renvoie DEJA un p BILATERAL.
    # L'ancien code appliquait un 2x supplementaire et publiait des p doubles
    # (A_mouvement 0.5264 au lieu de 0.2632 ; F_combine 0.6149 au lieu de 0.3075).
    p = binomtest(min(gagne, perdu), gagne + perdu, 0.5).pvalue if (gagne + perdu) else 1.0
    print(f"{sg:18s} lambda={lam:4.2f}  rang ameliore {gagne:2d} / degrade {perdu:2d} / "
          f"inchange {n-gagne-perdu:2d}   McNemar p={p:.4f}   (1 course = {100/n:.2f} pt)")

# ── Combien de chevaux bougent au total (attribution des auras) ?
print("\n" + "="*100)
print("ATTRIBUTION DES AURAS — part des chevaux dont le score bouge, selon lambda")
print("="*100)
print("  Un ajustement non nul sur TOUS les chevaux rend l'aura inattribuable.")
print("  On mesure la part des chevaux dont l'ajustement DEPASSE un seuil lisible.")
print()
print(f"{'lambda':>7s} {'|ajust|>0':>10s} {'>=0.25pt':>10s} {'>=0.50pt':>10s} {'>=1.00pt':>10s} {'moy/course >=0.5pt':>20s}")
for lam in LAMBDAS:
    tot = 0; c0 = 0; c25 = 0; c50 = 0; c100 = 0; per = []
    for r in RACES:
        b = np.abs(lam * signals(r)['F_combine'])
        tot += len(b)
        c0 += int((b > 1e-9).sum()); c25 += int((b >= 0.25).sum())
        c50 += int((b >= 0.50).sum()); c100 += int((b >= 1.00).sum())
        per.append(int((b >= 0.50).sum()))
    print(f"{lam:7.2f} {100*c0/tot:9.1f}% {100*c25/tot:9.1f}% {100*c50/tot:9.1f}% {100*c100/tot:9.1f}% {np.mean(per):20.2f}")
