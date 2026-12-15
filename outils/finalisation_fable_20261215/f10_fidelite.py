#!/usr/bin/env python3
"""f10 — CONTRÔLE DE FIDÉLITÉ. f_lib doit reproduire, sur le corpus d'ORIGINE, les chiffres déjà publiés
(30_apprentissage.log, 40_externes_probabilites_labo.log). Aucune mesure nouvelle n'est admise avant ce contrôle."""
import numpy as np, time
from f_lib import *
t0 = time.time(); g = charger("O"); tr, te = g.tr, g.te
print("corpus O : %d courses, %d partants ; apprentissage %d ; épreuve %d ; épreuve à cote admissible %d" % (g.nR, g.M.sum(), tr.sum(), te.sum(), (te & g.adm).sum()))
print("fidélité de la projection : écart max projeter(défauts) − poids lus dans le moteur = %.2e" % np.abs(projeter(DEF.copy()) - g.W[0]).max())
def une(nom, W=None, s=None):
    s = np.einsum('rnk,rk->rn', g.Xm, W) if s is None else s; p, b = proba(g, s, tr); m = mesurer(g, s, p, te)
    print(f"  {nom:44s} épreuve TOP1 {100*m['G1'][te].mean():5.2f} %  conc {np.nanmean(m['conc'][te]):.4f}  ll {m['ll'][te].mean():.4f}  (β = {b:.4f})"); return m
print("ATTENDU (30_apprentissage.log) : V0 20.43 % / 0.6584 / 2.3199 ; V1 23.49 % / 0.7050 / 2.2208 ; V6 26.33 % / 0.7320 / 2.1336")
W0, _, _ = simuler_v1(g, apprendre=False); m0 = une("V0 défauts, sans apprentissage", W0)
W1, w1, wd1 = simuler_v1(g); m1 = une("V1 règle actuelle (rejeu fidèle)", W1)
print("     poids V1 de fin enregistrés par Fable − recalculés : écart max %.2e" % np.abs(np.load(g.R + "/extraits/poids_fin_prod.npy") - w1).max())
W6, s6, _ = simuler_v6(g, rho=1e-4); m6 = une("V6 ρ=1e-4 sur notes/100 (= 1e-2 sur notes/10)", s=s6)
pm, lpm, gm = marche(g, tr); sel = te & g.adm; mm = mesurer(g, lpm, pm, sel)
print("ATTENDU (40_externes… ) : marché (1/cote)^γ, γ=1.029, épreuve admissible 787 : ll 2.0872")
print("  marché T−30 : γ = %.3f ; n = %d ; ll %.4f ; TOP1 %.2f %%" % (gm, sel.sum(), mm['ll'][sel].mean(), 100 * mm['G1'][sel].mean()))
print("durée %.0f s" % (time.time() - t0))
