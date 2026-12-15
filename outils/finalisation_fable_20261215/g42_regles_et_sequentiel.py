#!/usr/bin/env python3
"""g42 — (exécution b1c2bd0e1108, g_lib figée)
A. D'où vient l'écart « libre − projeté » : poids = θ+ normalisés SANS bornes, dans les deux sens.
B. Mise à jour SÉQUENTIELLE compatible avec un historique borné (600 pronostics) : chaque semaine, seules les courses de la
   semaine sont utilisées, l'a priori (θ, P) portant tout le passé ; P ← P + information de la semaine.
C. Règle de décision sans valeur arbitraire : conseiller le pari B quand sa probabilité recalée P_B ≥ cible de réussite de B."""
import sys, io, json, os, contextlib, numpy as np
D = "/home/user/flutter_app/outils/finalisation_fable_20261215"; sys.path.insert(0, D)
src = open(D + "/g41_placement_et_parametres.py").read().split("# ── B. variable de décision")[0]
with contextlib.redirect_stdout(io.StringIO()): exec(src)          # réutilise X1, X0, P1, P0, H1, H0, Y1, Y0, o1, o0, recal, lg, beta, w1, th1
T1 = np.ones(X1.nR, bool); T0 = np.ones(X0.nR, bool); th0 = estimer(X0.Xm / 10, X0.M, X0.Y, 1e-2); w0 = poids_de(th0)

print("=== A. POIDS = θ+ NORMALISÉS SANS BORNES (ni plafonds par critère, ni plafond de 40 % de la part enrichie)")
for nom, ga, gb, tha, wa in (("X1 → X0", X1, X0, th1, w1), ("X0 → X1", X0, X1, th0, w0)):
    wn = np.clip(tha, 0, None); wn /= wn.sum(); sel = np.ones(gb.nR, bool)
    fp = fiche(gb, gb.Xm @ wa, beta=beta_softmax(ga.Xm @ wa, ga.M, ga.Y)); fn = fiche(gb, gb.Xm @ wn, beta=beta_softmax(ga.Xm @ wn, ga.M, ga.Y)); fl = fiche(gb, (gb.Xm / 10) @ tha, p=softmax((gb.Xm / 10) @ tha, gb.M))
    print("  [%s] poids sans bornes (%%) : %s" % (nom, " ".join("%s=%.1f" % (c, 100 * wn[k]) for k, c in enumerate(CR) if wn[k] > 0.005)))
    for n_, f in (("projeté (bornes de production)", fp), ("θ+ normalisés sans bornes", fn), ("libre (θ signés)", fl)): print("  " + ligne(n_, f, gb, sel))
    print(paire("sans bornes − projeté", fn, fp, gb, sel)); print(paire("libre − sans bornes", fl, fn, gb, sel))

print("\n=== B. MISE À JOUR SÉQUENTIELLE HEBDOMADAIRE sur X0, a priori = (θ, information) de X1 ; β figé %.4f" % beta)
I1 = information(X1.Xm / 10, X1.M, th1); th = th1.copy(); P = I1.copy(); w = w1.copy(); sc = np.zeros((X0.nR, X0.nm)); scc = np.zeros((X0.nR, X0.nm)); wc = w1.copy(); jm = int(X0.jour.max())
for j in range(jm + 1):
    cur = X0.jour == j
    if j >= 7 and j % 7 == 0:
        sem = (X0.jour >= j - 7) & (X0.jour < j)
        th = estimer(X0.Xm[sem] / 10, X0.M[sem], X0.Y[sem], 1e-2, th, P0=P); P = P + information(X0.Xm[sem] / 10, X0.M[sem], th); w = poids_de(th)
        past = X0.jour < j; wc = poids_de(estimer(X0.Xm[past] / 10, X0.M[past], X0.Y[past], 1e-2, th1, P0=I1))
    sc[cur] = X0.Xm[cur] @ w; scc[cur] = X0.Xm[cur] @ wc
fz = fiche(X0, X0.Xm @ w1, beta=beta); fs = fiche(X0, sc, beta=beta); fc = fiche(X0, scc, beta=beta)
for n_, f in (("poids livrés FIGÉS", fz), ("hebdomadaire CUMULATIVE (tout le passé relu)", fc), ("hebdomadaire SÉQUENTIELLE (semaine seule + a priori)", fs)): print("  " + ligne(n_, f, X0, T0))
print(paire("séquentielle − cumulative", fs, fc, X0, T0)); print(paire("séquentielle − figés", fs, fz, X0, T0))
print("  écart maximal entre poids séquentiels et cumulatifs en fin de période : %.3f point" % (100 * np.abs(w - wc).max()))

print("\n=== C. RÈGLE « P_B recalée ≥ cible de réussite de B » — paramètres de recalage estimés sur X1 hors échantillon, appliqués figés à X0")
def rapports(g):
    out = []
    for c in g.J:
        d = {'CG': {}, 'CP': {}}; f = "%s/rapports/%s_rapports.json" % (g.R, c['key'])
        if os.path.exists(f):
            for b in json.load(open(f)):
                t = {'E_COUPLE_GAGNANT': 'CG', 'E_COUPLE_PLACE': 'CP'}.get(b.get('typePari'))
                if not t or b.get('rembourse'): continue
                for r in b.get('rapports', []):
                    if 'NP' in (r.get('libelle') or '') or 'Rembours' in (r.get('libelle') or ''): continue
                    try: d[t][frozenset(int(x) for x in r['combinaison'].split('-'))] = r['dividendePourUnEuro'] / 100.0
                    except Exception: pass
        out.append(d)
    return out
def retours(g, o):
    rap = rapports(g); ret = {k: np.full(g.nR, np.nan) for k in ('SG', 'SP', 'CG', 'CP')}
    for r in range(g.nR):
        dv = g.J[r]['div']; n1 = int(g.num[r, o[r, 0]]); pr = frozenset((n1, int(g.num[r, o[r, 1]])))
        if dv['SG']: ret['SG'][r] = dv['SG'].get(str(n1), 0.0)
        if dv['SP']: ret['SP'][r] = dv['SP'].get(str(n1), 0.0)
        for k in ('CG', 'CP'):
            if rap[r][k]: ret[k][r] = rap[r][k].get(pr, 0.0)
    return ret
H1['SG'] = P1[X1.ar, o1[:, 0]]; H0['SG'] = P0[X0.ar, o0[:, 0]]; Y1['SG'] = X1.Y[X1.ar, o1[:, 0]] > 0; Y0['SG'] = X0.Y[X0.ar, o0[:, 0]] > 0; ret0 = retours(X0, o0)
for e, lab, cible, ok1, ok0 in (('SG', "Simple Gagnant", .30, T1, T0), ('SP', "Simple Placé", .50, X1.ins >= 4, X0.ins >= 4), ('CG', "Couplé Gagnant", .35, X1.N >= 2, X0.N >= 2), ('CP', "Couplé Placé", .45, X1.N >= 3, X0.N >= 3)):
    a, b = recal(H1[e][ok1], Y1[e][ok1].astype(float)); c1 = 1 / (1 + np.exp(-(a + b * lg(H1[e])))); c0 = 1 / (1 + np.exp(-(a + b * lg(H0[e]))))
    brut_equiv = 1 / (1 + np.exp(-((np.log(cible / (1 - cible)) - a) / b)))
    print("  %-15s cible %2.0f %% ; recalage a=%+.4f b=%.4f ; la règle équivaut à « probabilité de Harville brute ≥ %.3f »" % (lab, 100 * cible, a, b, brut_equiv))
    for tau, nomt in ((cible, "P ≥ cible"), (cible - .05, "P ≥ cible − 5 pts"), (cible + .05, "P ≥ cible + 5 pts")):
        s1 = ok1 & (c1 >= tau); s0 = ok0 & (c0 >= tau)
        if s0.sum() < 20: print("      %-18s X1 : %4.1f %% des courses | X0 : %d courses (trop peu)" % (nomt, 100 * s1.mean(), s0.sum())); continue
        y = Y0[e][s0].astype(float); lo, hi = ic_jours(y, X0.jour[s0], 1000); k = s0 & ~np.isnan(ret0[e]); v = ret0[e][k] - 1; rl, rh = ic_jours(v, X0.jour[k], 1000)
        print("      %-18s X1 : %4.1f %% des courses, réussite %4.1f %% | X0 : %4.1f %% des courses (n=%d), réussite %4.1f %% [%4.1f ; %4.1f], prévue %4.1f %% ; ROI officiel %+5.1f %% [%+5.1f ; %+5.1f] (n=%d)" %
              (nomt, 100 * s1.mean(), 100 * Y1[e][s1].mean() if s1.any() else float('nan'), 100 * s0.mean(), s0.sum(), 100 * y.mean(), 100 * lo, 100 * hi, 100 * c0[s0].mean(), 100 * v.mean(), 100 * rl, 100 * rh, k.sum()))
