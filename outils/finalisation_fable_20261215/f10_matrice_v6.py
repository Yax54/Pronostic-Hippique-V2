#!/usr/bin/env python3
"""f10 — MATRICE DES CONFIGURATIONS, POPULATIONS IDENTIQUES (priorité 1).

Population P : les 2 534 courses communes aux deux extractions du MÊME corpus admissible (01/10 → 11/12/2026) :
  O  = critères HISTORIQUES (moteur du 13/12, avant V-M3 / V-E1)          X1 = critères CORRIGÉS (moteur actuel)
Épreuve = jours ≥ 48 (18/11 → 11/12), 847 courses, comme dans la recherche d'origine. Tout est PRÉQUENTIEL : une course
est notée avec les poids connus le matin même. β (température) est estimé sur l'apprentissage seul.
Marché = cote de RÉFÉRENCE (T−30, antérieure au départ), jamais la cote finale. ROI = dividendes OFFICIELS."""
import sys, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from f_lib import *
O = charger('O'); X = charger('X1', cles=set(O.keys))
assert (O.keys == X.keys).all() and (O.M == X.M).all() and (O.jour == X.jour).all(), "populations non identiques"
print("POPULATION : %d courses communes, %d partants ; apprentissage %d (jours 0-47) ; épreuve %d (jours 48-71) ; épreuve à cote de référence admissible %d" % (O.nR, O.M.sum(), O.tr.sum(), O.te.sum(), (O.te & O.adm).sum()))
print("  critères dont la note diffère entre O et X1 : " + ", ".join("%s %.1f %%" % (c, 100 * (np.abs(O.X[:, :, k] - X.X[:, :, k])[O.M] > 1e-9).mean()) for k, c in enumerate(CR) if (np.abs(O.X[:, :, k] - X.X[:, :, k])[O.M] > 1e-9).any()))
rO, rX = Rejeu(O), Rejeu(X); te = O.te
def sc(g, W): return np.einsum('rnk,rk->rn', g.Xm, W)

print("\n=== 0. FIDÉLITÉ de la reprise du rejeu (référence : 30_apprentissage.log — V0 20.43 % / 2.3199 ; V1 23.49 % / 0.7050 / 2.2208 ; V6 26.33 % / 0.7320 / 2.1336)")
F = {}
F['A0'] = fiche(O, sc(O, rO.actuelle(False)[0])); WA, wA, wdA = rO.actuelle(True); F['A'] = fiche(O, sc(O, WA))
W6, s6, w6O, thO = rO.v6(); F['C'] = fiche(O, s6)
for k, n in (('A0', 'V0 défauts'), ('A', 'V1 actuelle'), ('C', 'V6 quotidien projeté')):
    print("  %-22s épreuve 1er %.2f %% conc %.4f log-loss %.4f" % (n, 100 * F[k]['t1'][te].mean(), np.nanmean(F[k]['conc'][te]), F[k]['ll'][te].mean()))

print("\n=== 1. MATRICE — épreuve (847 courses), préquentiel")
F['B0'] = fiche(X, sc(X, rX.actuelle(False)[0])); WB, wB, wdB = rX.actuelle(True); F['B'] = fiche(X, sc(X, WB))
W6x, s6x, w6X, thX = rX.v6(); F['D'] = fiche(X, s6x)
_, s7, _, _ = rO.v6(projete=False); F['C7'] = fiche(O, s7); _, s7x, _, th7 = rX.v6(projete=False); F['D7'] = fiche(X, s7x)
_, s6f, _, _ = rO.v6(fenetre=600); F['Cf'] = fiche(O, s6f); _, s6xf, w6Xf, _ = rX.v6(fenetre=600); F['Df'] = fiche(X, s6xf)
NOM = {'A0': "A0 défauts, sans apprentissage × historiques", 'A': "A  APPRENTISSAGE ACTUEL × critères historiques", 'B0': "B0 défauts, sans apprentissage × corrigés", 'B': "B  APPRENTISSAGE ACTUEL × critères corrigés",
       'C': "C  V6 quotidien projeté × historiques", 'D': "D  V6 quotidien projeté × corrigés", 'C7': "C' V6 coefficients libres × historiques", 'D7': "D' V6 coefficients libres × corrigés",
       'Cf': "C\" V6 fenêtre 600 courses × historiques", 'Df': "D\" V6 fenêtre 600 courses × corrigés"}
for k in ('A0', 'A', 'B0', 'B', 'C', 'D', 'C7', 'D7', 'Cf', 'Df'): print(ligne(NOM[k], F[k], O, te) + "  β=%.4f" % F[k]['beta'])
print("  (TOP3/TOP5 = le GAGNANT est dans les 3/5 premiers du classement ; Brier = moyenne par course de l'erreur quadratique par partant ;")
print("   ROI = 1 € sur le premier du classement, dividendes officiels Simple Gagnant / Simple Placé ; * = IC 95 % par journées excluant zéro)")
print("\n  ÉCARTS APPARIÉS (mêmes courses) :")
for a, b, n in (('B0', 'A0', "critères corrigés, sans apprentissage"), ('B', 'A', "critères corrigés, sous l'apprentissage actuel"), ('D', 'C', "critères corrigés, sous V6"),
                ('A', 'A0', "apprentissage actuel (hist.)"), ('B', 'B0', "apprentissage actuel (corr.)"), ('C', 'A', "V6 − actuel, critères historiques"), ('D', 'B', "V6 − actuel, critères corrigés"),
                ('D', 'A', "V6+corrigés − actuel+historiques (total)"), ('D7', 'D', "coût des bornes de production (corr.)"), ('Df', 'D', "fenêtre 600 − cumul complet (corr.)"), ('Df', 'B', "V6 fenêtre 600 − actuel (corr.)")):
    print(paire(n, F[a], F[b], O, te))

print("\n=== 2. CALIBRATION (« V6 calibré ») — épreuve ; paramètres estimés sur l'apprentissage seul")
def cal_champ(g, s):
    """β par tranche de champ (≤ 7, 8-12, ≥ 13) : 3 paramètres, estimés sur l'apprentissage."""
    p = np.zeros_like(s); bs = []
    for a, b in ((0, 7), (8, 12), (13, 99)):
        t = (g.N >= a) & (g.N <= b); be = beta_softmax(s[g.tr & t], g.M[g.tr & t], g.Y[g.tr & t]); p[t] = softmax(be * s[t], g.M[t]); bs.append(be)
    return p, bs
def cal_puiss(g, s):
    """β(N) = b0 + b1·ln(N/12) : 2 paramètres (logit conditionnel sur [s, s·ln(N/12)])."""
    Z = np.stack([s, s * np.log(g.N / 12.0)[:, None]], 2); th, _ = clogit(Z[g.tr], g.M[g.tr], g.Y[g.tr], l2=0.0); return softmax(Z @ th, g.M), th
def tranche(g, f, sel):
    out = []
    for a, b in ((0, 7), (8, 12), (13, 99)):
        t = sel & (g.N >= a) & (g.N <= b); fav = np.argsort(-np.where(g.M, f['p'], -1), 1)[:, 0]; pf = f['p'][g.ar, fav]
        out.append("%s n=%d prévu %.1f %% observé %.1f %%" % ("≤7" if b == 7 else "8-12" if b == 12 else "≥13", t.sum(), 100 * pf[t].mean(), 100 * f['t1'][t].mean()))
    return " ; ".join(out)
for k, g, s in (('B', X, sc(X, WB)), ('D', X, s6x), ('D7', X, s7x)):
    f1 = F[k]; pc, bs = cal_champ(g, s); f2 = fiche(g, s, p=pc); pp, thp = cal_puiss(g, s); f3 = fiche(g, s, p=pp)
    print("  %s" % NOM[k]); 
    for nom, f, extra in (("softmax(β·S), 1 paramètre", f1, "β=%.4f" % f1['beta']), ("β par tranche de champ, 3 paramètres", f2, "β=" + "/".join("%.4f" % b for b in bs)), ("β(N)=b0+b1·ln(N/12), 2 paramètres", f3, "b0=%.4f b1=%+.4f" % tuple(thp))):
        print("     %-38s log-loss %.4f Brier %.5f ECE %.2f pt | 1er du classement : %s | %s" % (nom, f['ll'][te].mean(), f['br'][te].mean(), 100 * ece(f['p'], g.Y, g.M, te), tranche(g, f, te), extra))
    for nom, f in (("3 paramètres − 1 paramètre", f2), ("2 paramètres − 1 paramètre", f3)):
        d = (f['ll'] - f1['ll'])[te]; lo, hi = ic_jours(d, g.jour[te], 2000); print("        Δlog-loss %-28s %+.4f [%+.4f ; %+.4f]%s" % (nom, d.mean(), lo, hi, '*' if lo > 0 or hi < 0 else ''))

print("\n=== 3. MARCHÉ PMU (cote de référence T−30, admissible) et apport de l'IA AU-DELÀ du marché — épreuve à cote admissible")
adm = O.adm; tra, tea = O.tr & adm, O.te & adm
gam = beta_softmax(O.lpm[tra], O.M[tra], O.Y[tra]); FM = fiche(O, O.lpm, p=softmax(gam * O.lpm, O.M)); print(ligne("F  MARCHÉ seul : (1/cote réf.)^γ, γ=%.3f" % gam, FM, O, tea))
for k in ('A', 'B', 'C', 'D', 'D7'): print(ligne(NOM[k], F[k], O, tea))
print("  ÉCARTS APPARIÉS au marché :")
for k in ('A', 'B', 'D', 'D7'): print(paire("%s − marché" % k, F[k], FM, O, tea))
def au_dela(g, feats, nom):
    """logit = γ·ln p_marché + θ·x ; estimé sur l'apprentissage admissible ; comparé au marché seul sur l'épreuve admissible."""
    Z = np.concatenate([g.lpm[:, :, None]] + feats, 2); th = estimer(Z[tra], g.M[tra], g.Y[tra], l2=1e-2); f = fiche(g, Z @ th, p=softmax(Z @ th, g.M))
    print(ligne(nom, f, g, tea)); print(paire("…  − marché seul", f, FM, g, tea)); return th
au_dela(O, [sc(O, WA)[:, :, None] / 10], "G1 marché + score de l'apprentissage actuel (hist.)")
au_dela(X, [sc(X, WB)[:, :, None] / 10], "G2 marché + score de l'apprentissage actuel (corr.)")
au_dela(X, [s6x[:, :, None] / 10], "G3 marché + score V6 (corr.)")
nc = [K[c] for c in CR if c not in ('cote', 'divergence', 'mouvCote', 'entraineur')]
th = au_dela(X, [X.Xm[:, :, nc] / 10], "G4 marché + 15 critères corrigés hors cote, libres")
print("     coefficients G4 (par 10 points de note) : " + " ".join("%s %+.3f" % (CR[k], t) for k, t in zip(nc, th[1:])))
au_dela(O, [O.Xm[:, :, nc] / 10], "G5 marché + 15 critères historiques hors cote, libres")

print("\n=== 4. COEFFICIENTS V6 (critères corrigés) estimés sur les 2 534 courses, notes/10, ρ=0,01 — et poids projetés de production")
thF = estimer(X.Xm / 10, X.M, X.Y, 1e-2); wF = poids_de(thF); H = information(X.Xm / 10, X.M, thF) + 1e-2 * np.eye(19); se = np.sqrt(np.diag(np.linalg.inv(H)))
print("  critère       θ (par 10 pts)   z      poids V6 projeté   poids par défaut projeté   fin de rejeu actuel (corr.)")
Pd = projeter(DEF.copy())
for k, c in enumerate(CR): print("  %-12s  %+8.4f   %+6.1f      %6.2f %%            %6.2f %%                 %6.2f %%" % (c, thF[k], thF[k] / se[k], 100 * wF[k], 100 * Pd[k], 100 * wB[k]))
print("  critères constants (non estimables) : " + ", ".join(c for k, c in enumerate(CR) if X.X[:, :, k][X.M].std() < 1e-9))
np.save("/home/user/recherche_math/resultats/f10_theta_X1.npy", thF); np.save("/home/user/recherche_math/resultats/f10_info_X1.npy", information(X.Xm / 10, X.M, thF))
