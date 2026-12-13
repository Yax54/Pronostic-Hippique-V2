#!/usr/bin/env python3
"""Section A (19 critères), PC-20 (normalisation / taille du champ), égalités de scores (section B)."""
import numpy as np, sys; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import *
g = charger(); X, M, Y = g.X, g.M, g.Y; nR = g.nR
print("=== 0. JEU :", nR, "courses,", int(M.sum()), "partants ; apprentissage", int(g.tr.sum()), "courses ; épreuve", int(g.te.sum()), "; cote de référence admissible :", int(g.adm.sum()))
aff = affiche(g.brut, M); e = np.abs(aff - g.sIA)[M]
print("FIDÉLITÉ de la réimplémentation (brut pondéré + normalisation) contre scoreIA du moteur : écart max = %.3e ; > 1e-9 : %d / %d" % (e.max(), (e > 1e-9).sum(), e.size))
print("\n=== A1. ÉCHELLES (tous partants) et variabilité INTRA-COURSE")
print("critère       min    max   moy   σ_tot σ_intra  %neutre(val. modale) modes  %courses constantes")
xc = X - (X * M[:, :, None]).sum(1, keepdims=True) / M.sum(1)[:, None, None]
for k, c in enumerate(CR):
    v = X[:, :, k][M]; si = np.sqrt((xc[:, :, k][M] ** 2).mean()); u, n = np.unique(np.round(v, 6), return_counts=True); mo = u[n.argmax()]
    cst = np.mean([(np.ptp(X[r, M[r], k]) == 0) for r in range(nR)])
    print(f"{c:12s} {v.min():5.1f} {v.max():6.1f} {v.mean():5.1f} {v.std():6.1f} {si:6.1f}   {100*n.max()/v.size:5.1f} % ({mo:5.1f})  {len(u):6d}   {100*cst:5.1f} %")
print("\n=== A2. POUVOIR DISCRIMINANT par critère seul (toutes courses) : concordance gagnant/perdant, IC 95 % par jours ; taux du 1er = gagnant")
co = {}
for k, c in enumerate(CR):
    cc = concordance(X[:, :, k], M, Y); co[c] = cc; lo, hi = ic_jours(cc, g.jour, 400)
    t1 = top1_course(X[:, :, k] + 1e-7 * g.brut, M, Y)   # égalités départagées par le score brut
    print(f"{c:12s} concordance {np.nanmean(cc):.3f} [{lo:.3f} ; {hi:.3f}]   {'NUL' if lo <= 0.5 <= hi else ('+' if lo > 0.5 else 'INVERSE')}")
for nom, s in (("score IA brut", g.brut), ("marché 1/cote réf.", np.where(np.isnan(g.cref), 0, 1 / g.cref))):
    cc = concordance(s, M, Y); lo, hi = ic_jours(cc, g.jour, 400); print(f"{nom:20s} concordance {np.nanmean(cc):.3f} [{lo:.3f} ; {hi:.3f}]")
print("\n=== A3. CORRÉLATIONS INTRA-COURSE (valeurs centrées par course) : |r| ≥ 0,40")
Z = np.stack([xc[:, :, k][M] for k in range(19)], 1); sd = Z.std(0); ok = sd > 1e-9; C = np.corrcoef(Z[:, ok].T); noms = [c for c, o in zip(CR, ok) if o]
for i in range(len(noms)):
    for j in range(i + 1, len(noms)):
        if abs(C[i, j]) >= 0.40: print(f"   {noms[i]:11s} ~ {noms[j]:11s} r = {C[i, j]:+.3f}")
print("critères constants dans TOUTES les courses :", [c for c, o in zip(CR, ok) if not o])
ev = np.linalg.eigvalsh(C)[::-1]; print("valeurs propres de la matrice de corrélation intra-course : ", np.round(ev, 2), "| nombre effectif de dimensions (Σλ)²/Σλ² = %.1f sur %d" % (ev.sum() ** 2 / (ev ** 2).sum(), len(ev)))
print("\n=== A4. CONTRIBUTION EFFECTIVE : poids effectif × σ intra-course ; ablation (poids mis à 0) ; logit conditionnel multivarié")
wm = g.W.mean(0); infl = wm * np.sqrt((xc ** 2 * M[:, :, None]).sum((0, 1)) / M.sum()); infl /= infl.sum()
b0 = beta_softmax(g.brut[g.tr], M[g.tr], Y[g.tr]); ll0 = ll_course(softmax(b0 * g.brut, M), Y); t0 = top1_course(g.brut, M, Y); r0 = np.argsort(-np.where(M, g.brut, -1e18), 1)[:, 0]
th, cov = clogit(X[g.tr] / 10, M[g.tr], Y[g.tr]); se = np.sqrt(np.diag(cov))
print("critère      poids_eff  part_infl  ablation: %courses dont le 1er change  Δtop1(pts)  Δlogloss(épreuve)   coef. logit /10 pts (z)")
for k, c in enumerate(CR):
    W2 = g.W.copy(); W2[:, k] = 0; s2 = np.einsum('rnk,rk->rn', X, W2); r2 = np.argsort(-np.where(M, s2, -1e18), 1)[:, 0]
    b2 = beta_softmax(s2[g.tr], M[g.tr], Y[g.tr]); ll2 = ll_course(softmax(b2 * s2, M), Y)
    print(f"{c:12s} {100*wm[k]:5.1f} %   {100*infl[k]:5.1f} %    {100*np.mean(r2 != r0):5.1f} %   {100*(top1_course(s2, M, Y).mean() - t0.mean()):+5.2f}   {(ll2 - ll0)[g.te].mean():+.4f}      {th[k]:+.3f} ({th[k]/se[k]:+.1f})")
print("\n=== A5. COMPARAISON HORS ÉCHANTILLON (épreuve : %d courses, %d à cote admissible)" % (g.te.sum(), (g.te & g.adm).sum()))
pm = np.where(np.isnan(g.cref), 1e-6, 1 / g.cref); lpm = np.log(pm)
def rapport(nom, s, p, sel):
    t = top1_course(s, M, Y)[sel]; k3 = topk_place(s, M, g.place)[sel]; l = ll_course(p, Y)[sel]; j = g.jour[sel]
    a, b = ic_jours(t, j, 400); c, d = ic_jours(l, j, 400)
    print(f"{nom:44s} 1er=gagnant {100*t.mean():5.1f} % [{100*a:4.1f};{100*b:4.1f}]  top3 {100*k3.mean():5.1f} %  log-loss {l.mean():.4f} [{c:.4f};{d:.4f}]"); return t, l
sel = g.te & g.adm; unif = np.where(M, 1.0, 0); unif /= unif.sum(1, keepdims=True)
rapport("hasard (uniforme)", np.where(M, 0.0, -1) + 1e-9 * g.num, unif, sel)
tA, lA = rapport("IA actuelle : score brut, poids par défaut", g.brut, softmax(b0 * g.brut, M), sel)
sL = (X / 10) @ th; tL, lL = rapport("19 critères, poids par logit conditionnel", sL, softmax(sL, M), sel)
gm = beta_softmax(lpm[g.tr & g.adm], M[g.tr & g.adm], Y[g.tr & g.adm]); tM, lM = rapport("marché seul : (1/cote réf.)^γ, γ=%.3f" % gm, lpm, softmax(gm * lpm, M), sel)
nc = [k for k, c in enumerate(CR) if c not in ('cote', 'divergence', 'mouvCote')]
th2, _ = clogit(X[g.tr][:, :, nc] / 10, M[g.tr], Y[g.tr]); s2 = (X[:, :, nc] / 10) @ th2; rapport("17 critères SANS cote ni divergence (logit)", s2, softmax(s2, M), sel)
F = np.stack([lpm, g.brut / 10], 2); th3, cv3 = clogit(F[g.tr & g.adm], M[g.tr & g.adm], Y[g.tr & g.adm], l2=0); s3 = F @ th3
tC, lC = rapport("marché + score IA (a·ln p_m + b·S/10)", s3, softmax(s3, M), sel)
print("   coefficients : a = %.3f (z=%.1f), b = %.3f (z=%.1f)" % (th3[0], th3[0] / np.sqrt(cv3[0, 0]), th3[1], th3[1] / np.sqrt(cv3[1, 1])))
F4 = np.concatenate([lpm[:, :, None], X[:, :, nc] / 10], 2); th4, cv4 = clogit(F4[g.tr & g.adm], M[g.tr & g.adm], Y[g.tr & g.adm]); s4 = F4 @ th4
tD, lD = rapport("marché + 17 critères (logit)", s4, softmax(s4, M), sel)
print("   z des critères en présence du marché :", ", ".join(f"{CR[k]} {th4[i+1]/np.sqrt(cv4[i+1,i+1]):+.1f}" for i, k in enumerate(nc)))
j = g.jour[sel]
for nom, d in (("IA actuelle − marché", lA - lM), ("logit 19 − IA actuelle", lL - lA), ("(marché+IA) − marché", lC - lM), ("(marché+17) − marché", lD - lM)):
    a, b = ic_jours(d, j, 1000); print(f"   écart apparié de log-loss {nom:28s} : {d.mean():+.4f} [{a:+.4f} ; {b:+.4f}]")
for nom, d in (("IA actuelle − marché", tA - tM), ("logit 19 − IA actuelle", tL - tA)):
    a, b = ic_jours(d, j, 1000); print(f"   écart apparié du taux 1er=gagnant {nom:22s} : {100*d.mean():+.2f} pts [{100*a:+.2f} ; {100*b:+.2f}]")
print("\n=== PC-20. TAILLE DU CHAMP : score AFFICHÉ du 1er, étiquettes et seuils, contre fréquence réelle de victoire")
o = np.argsort(-np.where(M, aff, -1e18), 1)[:, 0]; a1 = aff[np.arange(nR), o]; b1 = g.brut[np.arange(nR), o]; w1 = (Y[np.arange(nR), o] > 0).astype(float)
p0 = softmax(b0 * g.brut, M); p1 = p0[np.arange(nR), o]
print("partants   courses  brut moy.  affiché moy.  %≥75  %≥80  gagne(%)   proba softmax moy.(%)")
for nom, s in (("≤6", g.N <= 6), ("7–12", (g.N >= 7) & (g.N <= 12)), ("≥13", g.N >= 13)):
    print(f"{nom:9s} {s.sum():6d}   {b1[s].mean():6.1f}    {a1[s].mean():6.1f}     {100*(a1[s]>=75).mean():5.1f} {100*(a1[s]>=80).mean():5.1f}   {100*w1[s].mean():5.1f}     {100*p1[s].mean():5.1f}")
print("Fréquence de victoire du 1er selon la tranche de score affiché, par taille de champ (effectif) :")
for lo, hi in ((0, 70), (70, 75), (75, 80), (80, 85), (85, 101)):
    t = (a1 >= lo) & (a1 < hi); print(f"  affiché [{lo:3d};{hi:3d}[ :", "  ".join(f"{nom} {100*w1[t&s].mean() if (t&s).sum() else float('nan'):5.1f} % (n={int((t&s).sum())})" for nom, s in (("≤6", g.N <= 6), ("7–12", (g.N >= 7) & (g.N <= 12)), ("≥13", g.N >= 13))))
print("Même lecture avec la probabilité softmax (β = %.4f ajusté sur l'apprentissage), courses d'épreuve :" % b0)
for lo, hi in ((0, .15), (.15, .25), (.25, .35), (.35, 1.01)):
    t = (p1 >= lo) & (p1 < hi) & g.te; print(f"  p [{lo:.2f};{hi:.2f}[ :", "  ".join(f"{nom} obs {100*w1[t&s].mean() if (t&s).sum() else float('nan'):5.1f} % / prévu {100*p1[t&s].mean() if (t&s).sum() else float('nan'):5.1f} % (n={int((t&s).sum())})" for nom, s in (("≤6", g.N <= 6), ("7–12", (g.N >= 7) & (g.N <= 12)), ("≥13", g.N >= 13))))
print("Biais de champ des critères relatifs (moyenne par taille de champ ≤6 / 7–12 / ≥13) :")
for c in ('gains', 'record', 'cote', 'forme'):
    k = CR.index(c); print(f"  {c:8s}", "  ".join(f"{X[s][:, :, k][M[s]].mean():5.1f}" for s in (g.N <= 6, (g.N >= 7) & (g.N <= 12), g.N >= 13)))
print("\n=== B-égalités. ÉCART de score brut entre le 1er et le 2e")
sb = -np.sort(-np.where(M, g.brut, -1e18), 1); d12 = sb[:, 0] - sb[:, 1]
print("  quantiles 5/25/50/75 % :", np.round(np.percentile(d12, [5, 25, 50, 75]), 3), "| égalité exacte :", int((d12 == 0).sum()), "| < 1e-9 :", int((d12 < 1e-9).sum()), "| < 0,05 :", int((d12 < 0.05).sum()), "| < 0,5 :", int((d12 < 0.5).sum()), "| < 1 :", int((d12 < 1).sum()), "sur", nR)
eg = sum(len(np.unique(np.round(g.brut[r, M[r]], 9))) < M[r].sum() for r in range(nR)); print("  courses avec au moins deux partants de score brut identique (9 décimales) :", eg)
