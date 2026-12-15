#!/usr/bin/env python3
"""g44 — (exécution b1c2bd0e1108, g_lib figée) CONTRÔLE INDÉPENDANT de f30 §7 : le SCORE AFFICHÉ du premier (variable des seuils
actuels) prédit-il la réussite ? Seuil fixé sur X1 pour retenir c % des courses, appliqué FIGÉ à X0."""
import sys, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from g_lib import *
X1 = charger('X1'); X0 = charger('X0')
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); w1 = poids_de(th1)
pli = (X1.jour * 5) // (X1.jour.max() + 1); sCV = np.zeros((X1.nR, X1.nm))
for f in range(5):
    t = pli == f; sCV[t] = X1.Xm[t] @ poids_de(estimer(X1.Xm[~t] / 10, X1.M[~t], X1.Y[~t], 1e-2))
bV = beta_softmax(sCV, X1.M, X1.Y); sV0 = X0.Xm @ w1
sA1 = np.einsum('rnk,rk->rn', X1.Xm, Rejeu(X1).actuelle(True)[0]); sA0 = np.einsum('rnk,rk->rn', X0.Xm, Rejeu(X0).actuelle(True)[0]); bA = beta_softmax(sA1, X1.M, X1.Y)
def premier(g, s): return np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')[:, 0]
def aff1(g, s): return affiche(s, g.M)[g.ar, premier(g, s)]
def pr1(g, s, b): return softmax(b * s, g.M)[g.ar, premier(g, s)]
def rang(x):
    o = np.argsort(x, kind='stable'); r = np.empty(len(x)); r[o] = np.arange(len(x)); return r
def paye(g, s): return np.array([str(g.num[r, i]) in g.J[r]['div']['SP'] for r, i in enumerate(premier(g, s))])
for ev, lab in (('G', "le 1er GAGNE"), ('P', "le 1er est PAYÉ au Simple Placé")):
    print("— %s" % lab)
    for nom, v1, v0, s0 in (("apprentissage actuel, SCORE AFFICHÉ du 1er", aff1(X1, sA1), aff1(X0, sA0), sA0), ("apprentissage actuel, PROBABILITÉ du 1er (β=%.4f)" % bA, pr1(X1, sA1, bA), pr1(X0, sA0, bA), sA0),
                             ("poids V6, SCORE AFFICHÉ du 1er", aff1(X1, sCV), aff1(X0, sV0), sV0), ("poids V6, PROBABILITÉ du 1er (β=%.4f)" % bV, pr1(X1, sCV, bV), pr1(X0, sV0, bV), sV0)):
        y = (X0.Y[X0.ar, premier(X0, s0)] > 0) if ev == 'G' else paye(X0, s0); cells = []
        for c in (1, .75, .5, .25, .10):
            k = v0 >= (np.quantile(v1, 1 - c) if c < 1 else -1e9); cells.append("%3.0f %% → %4.1f %% (n=%4d)" % (100 * c, 100 * y[k].mean(), k.sum()))
        print("  %-52s %s | corrélation de rang %+.3f" % (nom, " ; ".join(cells), np.corrcoef(rang(v0), y.astype(float))[0, 1]))
a = aff1(X0, sV0); print("score affiché du 1er sous les poids V6 (X0) : médiane %.1f ; 10e-90e centiles %.1f à %.1f ; part ≥ 80 : %.1f %% ; part ≥ 50 : %.1f %%" % (np.median(a), np.percentile(a, 10), np.percentile(a, 90), 100 * (a >= 80).mean(), 100 * (a >= 50).mean()))
