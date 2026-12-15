#!/usr/bin/env python3
"""g41 — (exécution b1c2bd0e1108, bibliothèque figée g_lib.py)
A. Paris à plusieurs chevaux : Harville EXACT (énumération), Harville ATTÉNUÉ (exposants λ2, λ3 estimés sur X1) et recalage
   logistique, confrontés aux fréquences observées sur X0. Contrôle indépendant des chiffres de f30 (qui simule).
B. Contrôle indépendant de la variable de décision (f30 §7).
C. Paramètres finaux : estimation sur X1, sur X0, et sur les deux périodes réunies ; écrits dans resultats/g_parametres_finaux.json."""
import sys, json, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from g_lib import *
X1 = charger('X1'); X0 = charger('X0')
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); w1 = poids_de(th1)
pli = (X1.jour * 5) // (X1.jour.max() + 1); sCV = np.zeros((X1.nR, X1.nm))
for f in range(5):
    t = pli == f; sCV[t] = X1.Xm[t] @ poids_de(estimer(X1.Xm[~t] / 10, X1.M[~t], X1.Y[~t], 1e-2))
beta = beta_softmax(sCV, X1.M, X1.Y); s0 = X0.Xm @ w1; P1 = softmax(beta * sCV, X1.M); P0 = softmax(beta * s0, X0.M)
lg = lambda p: np.log(np.clip(p, 1e-4, 1 - 1e-4) / (1 - np.clip(p, 1e-4, 1 - 1e-4)))

# ── A. placement ──
def rangs(g):
    """Indices du 1er, 2e, 3e (−1 si absent ou ex æquo)."""
    out = np.full((g.nR, 3), -1)
    for r in range(g.nR):
        for k in (1, 2, 3):
            i = np.where(g.M[r] & (g.place[r] == k))[0]
            if len(i) == 1: out[r, k - 1] = i[0]
    return out
def vrais(g, P, R, lam, etape):
    """Log-vraisemblance moyenne du 2e (étape 2) ou du 3e (étape 3) observé, sachant les précédents, sous p^λ renormalisé."""
    v = []
    for r in range(g.nR):
        if (R[r, :etape] < 0).any(): continue
        q = np.where(g.M[r], P[r], 0.0) ** lam; q[~g.M[r]] = 0; q[R[r, :etape - 1]] = 0; v.append(np.log(q[R[r, etape - 1]] / q.sum()))
    return np.mean(v), len(v)
R1 = rangs(X1); R0 = rangs(X0); grid = np.round(np.arange(0.40, 1.21, 0.01), 2)
l2 = grid[np.argmax([vrais(X1, P1, R1, l, 2)[0] for l in grid])]; l3 = grid[np.argmax([vrais(X1, P1, R1, l, 3)[0] for l in grid])]
l2x = grid[np.argmax([vrais(X0, P0, R0, l, 2)[0] for l in grid])]; l3x = grid[np.argmax([vrais(X0, P0, R0, l, 3)[0] for l in grid])]
print("=== A. PARIS À PLUSIEURS CHEVAUX — modèle de Harville (Plackett-Luce) et Harville ATTÉNUÉ : au rang k, probabilités ∝ p^λk parmi les chevaux restants")
print("  λ2 (2e place) estimé sur X1 hors échantillon : %.2f ; λ3 (3e place) : %.2f   | pour contrôle, valeurs optimales a posteriori sur X0 : λ2 %.2f ; λ3 %.2f   (λ = 1 : Harville pur)" % (l2, l3, l2x, l3x))
for et, lam in ((2, l2), (3, l3)):
    a, n = vrais(X0, P0, R0, 1.0, et); b, _ = vrais(X0, P0, R0, lam, et); print("  X0, log-vraisemblance moyenne du %de observé (n=%d) : Harville pur %.4f ; atténué (λ figé de X1) %.4f ; gain %+.4f" % (et, n, a, b, b - a))
def proba(g, P, lam2, lam3):
    """Exact : P(1er IA dans les k premiers payés), P(couplé gagnant des 2 premiers IA), P(couplé placé)."""
    o = np.argsort(-np.where(g.M, P, -1), 1, kind='stable'); sp = np.zeros(g.nR); cg = np.zeros(g.nR); cp = np.zeros(g.nR)
    for r in range(g.nR):
        idx = np.where(g.M[r])[0]; p = P[r, idx]; n = len(p); loc = {int(c): k for k, c in enumerate(idx)}; i = loc[int(o[r, 0])]; j = loc[int(o[r, 1])] if n >= 2 else None
        kpl = 3 if g.ins[r] >= 8 else 2 if g.ins[r] >= 4 else 0; a2 = p ** lam2; a3 = p ** lam3
        Q = a2[None, :] / (a2.sum() - a2)[:, None]; np.fill_diagonal(Q, 0)             # Q[a,b] = P(b 2e | a 1er)
        pos1 = p; pos2 = (p[:, None] * Q).sum(0)                                       # P(x 1er), P(x 2e)
        J = p[:, None] * Q                                                              # J[a,b] = P(a 1er, b 2e)
        den = a3.sum() - a3[:, None] - a3[None, :]                                     # reste après a et b
        with np.errstate(divide='ignore', invalid='ignore'): T = np.where(den > 1e-15, J / den, 0.0)
        def troisieme(x):                                                               # P(x 3e)
            m = np.ones((n, n), bool); m[x, :] = False; m[:, x] = False; np.fill_diagonal(m, False); return a3[x] * T[m].sum()
        if kpl: sp[r] = pos1[i] + (pos2[i] if kpl >= 2 else 0) + (troisieme(i) if kpl >= 3 and n >= 3 else 0)
        if j is not None:
            cg[r] = J[i, j] + J[j, i]
            if n >= 3:
                m = np.ones(n, bool); m[[i, j]] = False
                # i et j parmi les 3 premiers : (i,j,x), (j,i,x), (i,x,j), (x,i,j), (j,x,i), (x,j,i)
                cp[r] = cg[r] + sum(J[a_, x] * (a3[b_] / den[a_, x]) + J[x, a_] * (a3[b_] / den[x, a_]) for a_, b_ in ((i, j), (j, i)) for x in np.where(m)[0] if den[a_, x] > 1e-15)
            else: cp[r] = 1.0
    return dict(SP=sp, CG=cg, CP=cp), o
def obs(g, o, R):
    sp = np.array([str(g.num[r, o[r, 0]]) in g.J[r]['div']['SP'] for r in range(g.nR)])
    i, j = o[:, 0], o[:, 1]; pl = g.place
    cg = np.array([(1 <= pl[r, i[r]] <= 2) and (1 <= pl[r, j[r]] <= 2) for r in range(g.nR)]); cp = np.array([(1 <= pl[r, i[r]] <= 3) and (1 <= pl[r, j[r]] <= 3) for r in range(g.nR)])
    return dict(SP=sp, CG=cg, CP=cp)
def recal(q, y):
    x = lg(q); a, b = 0.0, 1.0
    for _ in range(60):
        pr = 1 / (1 + np.exp(-(a + b * x))); w = pr * (1 - pr); H = np.array([[w.sum(), (w * x).sum()], [(w * x).sum(), (w * x * x).sum()]]); st = np.linalg.solve(H + 1e-9 * np.eye(2), [(y - pr).sum(), ((y - pr) * x).sum()]); a += st[0]; b += st[1]
    return a, b
def ece10(pr, y):
    return sum(len(ch) / len(pr) * abs(pr[ch].mean() - y[ch].mean()) for ch in np.array_split(np.argsort(pr), 10))
H1, o1 = proba(X1, P1, 1.0, 1.0); H0, o0 = proba(X0, P0, 1.0, 1.0); A1, _ = proba(X1, P1, l2, l3); A0, _ = proba(X0, P0, l2, l3); Y1 = obs(X1, o1, R1); Y0 = obs(X0, o0, R0)
print("  X0 — fréquence observée contre probabilité prévue, sur les courses où le pari existe (paramètres figés de X1) :")
for e, lab, ok1, ok0 in (('SP', "1er IA payé au Simple Placé", X1.ins >= 4, X0.ins >= 4), ('CG', "2 premiers IA aux 2 premières places", X1.N >= 2, X0.N >= 2), ('CP', "2 premiers IA dans les 3 premiers", X1.N >= 3, X0.N >= 3)):
    a, b = recal(H1[e][ok1], Y1[e][ok1].astype(float)); a2_, b2_ = recal(A1[e][ok1], Y1[e][ok1].astype(float)); y = Y0[e][ok0].astype(float)
    rc = 1 / (1 + np.exp(-(a + b * lg(H0[e][ok0])))); rc2 = 1 / (1 + np.exp(-(a2_ + b2_ * lg(A0[e][ok0]))))
    print("    %-38s n=%d observé %.1f %% | Harville pur %.1f %% (ECE %.2f) | atténué %.1f %% (ECE %.2f) | Harville + recalage (a=%+.3f b=%.3f) %.1f %% (ECE %.2f) | atténué + recalage (a=%+.3f b=%.3f) %.1f %% (ECE %.2f)" %
          (lab, ok0.sum(), 100 * y.mean(), 100 * H0[e][ok0].mean(), 100 * ece10(H0[e][ok0], y), 100 * A0[e][ok0].mean(), 100 * ece10(A0[e][ok0], y), a, b, 100 * rc.mean(), 100 * ece10(rc, y), a2_, b2_, 100 * rc2.mean(), 100 * ece10(rc2, y)))
    for nom, pr in (("Harville pur", H0[e][ok0]), ("atténué", A0[e][ok0]), ("Harville + recalage", rc)):
        print("        %-20s log-loss binaire %.4f | par quintile prévu→observé (%%) : %s" % (nom, -np.mean(y * np.log(np.clip(pr, 1e-9, 1)) + (1 - y) * np.log(np.clip(1 - pr, 1e-9, 1))), " ; ".join("%.1f→%.1f" % (100 * pr[ch].mean(), 100 * y[ch].mean()) for ch in np.array_split(np.argsort(pr), 5))))

# ── B. variable de décision ──
print("\n=== B. CONTRÔLE INDÉPENDANT — Simple Gagnant : seuil sur la probabilité du 1er (fixé sur X1 hors échantillon pour retenir c % des courses), appliqué figé à X0")
pf1 = P1[X1.ar, o1[:, 0]]; pf0 = P0[X0.ar, o0[:, 0]]; yg = (X0.Y[X0.ar, o0[:, 0]] > 0)
print("  " + " ; ".join("%3.0f %% : τ=%.3f → %.1f %% (n=%d)" % (100 * c, np.quantile(pf1, 1 - c), 100 * yg[pf0 >= np.quantile(pf1, 1 - c)].mean(), (pf0 >= np.quantile(pf1, 1 - c)).sum()) for c in (.75, .5, .25, .10)))

# ── C. paramètres finaux ──
print("\n=== C. PARAMÈTRES FINAUX")
nm = max(X1.nm, X0.nm)
def pad(a): 
    z = np.zeros((a.shape[0], nm) + a.shape[2:], a.dtype); z[:, :a.shape[1]] = a; return z
XR = np.concatenate([pad(X0.Xm), pad(X1.Xm)]); MR = np.concatenate([pad(X0.M), pad(X1.M)]); YR = np.concatenate([pad(X0.Y), pad(X1.Y)])
th0 = estimer(X0.Xm / 10, X0.M, X0.Y, 1e-2); thR = estimer(XR / 10, MR, YR, 1e-2); IR = information(XR / 10, MR, thR); wR = poids_de(thR); w0 = poids_de(th0)
bR = beta_softmax(XR @ wR, MR, YR); b0 = beta_softmax(X0.Xm @ w0, X0.M, X0.Y); seR = np.sqrt(np.diag(np.linalg.inv(IR + 1e-2 * np.eye(19))))
print("  %d courses réunies ; β(réunis) = %.4f ; β(X1 hors éch.) = %.4f ; β(X0) = %.4f" % (XR.shape[0], bR, beta, b0))
print("  %-12s θ réunis   (e.-t.)   z     | poids projetés : réunis   X1     X0   | défaut  borne" % "critère")
for k, c in enumerate(CR): print("  %-12s %+.4f  (%.4f) %+5.1f  |                  %5.2f  %5.2f  %5.2f | %5.2f  [%.1f ; %.1f]" % (c, thR[k], seR[k], thR[k] / seR[k] if seR[k] < 5 else 0, 100 * wR[k], 100 * w1[k], 100 * w0[k], 100 * projeter(DEF.copy())[k], 100 * LO[k], 100 * HI[k]))
print("  Σ poids réunis = %.6f ; part enrichie = %.2f %% ; écart max. réunis/X1 = %.2f pt" % (wR.sum(), 100 * wR[iE].sum(), 100 * np.abs(wR - w1).max()))
json.dump(dict(_lisez_moi="Exécution b1c2bd0e1108, g41. theta = coefficients du logit conditionnel PAR 10 POINTS de note (rho = 0,01). poids = parties positives de theta normalisées puis projetées (bornes de production). information = matrice de Fisher 19x19 des deux périodes réunies (a priori gaussien). NON ACTIVÉ : décision de l'utilisateur requise.",
               criteres=CR, rho=1e-2, echelle=10.0, attenuation_harville=dict(lambda2=float(l2), lambda3=float(l3)),
               X1=dict(courses=int(X1.nR), theta=[float(x) for x in th1], poids=[float(x) for x in w1], beta=float(beta)), X0=dict(courses=int(X0.nR), theta=[float(x) for x in th0], poids=[float(x) for x in w0], beta=float(b0)),
               reunis=dict(courses=int(XR.shape[0]), theta=[float(x) for x in thR], erreur_type=[float(x) for x in seR], poids=[float(x) for x in wR], beta=float(bR), information=[[float(x) for x in row] for row in IR])),
          open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/g_parametres_finaux.json", "w"), indent=1, ensure_ascii=False)
print("  écrit : resultats/g_parametres_finaux.json")
