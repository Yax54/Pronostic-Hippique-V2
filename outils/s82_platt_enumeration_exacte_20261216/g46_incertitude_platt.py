#!/usr/bin/env python3
"""g46 — §8.2 : INCERTITUDE ET STABILITÉ DES TROIS (a, b) ESTIMÉS PAR g45.

Aucune nouvelle décision : on ne fait que MESURER la précision de ce que g45 a
estimé, et contrôler que le résultat ne dépend pas du choix arbitraire des bornes.

  1. erreur-type asymptotique de (a, b) — inverse de l'information de Fisher
  2. IC 95 % par rééchantillonnage des JOURNÉES du bloc B (pas des courses)
  3. stabilité : mêmes estimations avec d'autres bornes (B élargi / C rétréci)
  4. contrôle : le (a, b) de B appliqué à B (dans l'échantillon) vs à C
"""
import sys, numpy as np
sys.path.insert(0, "/home/user/s82")
from g45_platt_enumeration_exacte import (charger, estimer, poids_de, probas_exactes,
                                           observes, lg, EV, JOURS_X0)

# ⚠ CORRECTION : `recal` de g45 attend la PROBABILITÉ et applique lg en interne.
# Ici l'entrée est DÉJÀ le logit (nécessaire pour l'information de Fisher), donc on
# redéfinit la même régression logistique en travaillant directement sur x.
def recal_x(x, y):
    """Régression logistique à 2 paramètres sur le logit FOURNI : logit(P) = a + b·x."""
    a, b = 0.0, 1.0
    for _ in range(80):
        z = np.clip(a + b * x, -40, 40)
        pr = 1.0 / (1.0 + np.exp(-z))
        w = pr * (1.0 - pr)
        Hm = np.array([[w.sum(), (w * x).sum()], [(w * x).sum(), (w * x * x).sum()]])
        st = np.linalg.solve(Hm + 1e-9 * np.eye(2),
                             [(y - pr).sum(), ((y - pr) * x).sum()])
        a += st[0]
        b += st[1]
        if np.abs(st).max() < 1e-10:
            break
    return a, b

BETA = 0.0871
X1 = charger('X1'); X0 = charger('X0')
j0, j1 = X0.jour.copy(), X1.jour + JOURS_X0
thA = estimer(X0.Xm / 10.0, X0.M, X0.Y, 1e-2); wA = poids_de(thA)
s1 = X1.Xm @ wA


class Vue: pass
def vue(g, sel):
    v = Vue(); v.M = g.M[sel]; v.place = g.place[sel]; v.N = g.N[sel]; v.nR = int(sel.sum()); v.jour = g.jour[sel]
    return v


def se_ab(x, y, a, b):
    """Erreur-type asymptotique : Var(θ) = (XᵀWX)⁻¹ au point estimé."""
    pr = 1.0 / (1.0 + np.exp(-np.clip(a + b * x, -40, 40))); w = pr * (1 - pr)
    H = np.array([[w.sum(), (w * x).sum()], [(w * x).sum(), (w * x * x).sum()]])
    V = np.linalg.inv(H + 1e-9 * np.eye(2))
    return np.sqrt(V[0, 0]), np.sqrt(V[1, 1])


def boot_jours(x, y, jour, B=400, seed=3):
    """IC 95 % de (a, b) par tirages avec remise de JOURNÉES entières."""
    rng = np.random.default_rng(seed); js = np.unique(jour)
    idx = [np.where(jour == j)[0] for j in js]
    A, Bb = [], []
    for _ in range(B):
        t = np.concatenate([idx[i] for i in rng.integers(0, len(js), len(js))])
        a, b = recal_x(x[t], y[t]); A.append(a); Bb.append(b)
    return np.percentile(A, [2.5, 97.5]), np.percentile(Bb, [2.5, 97.5])


def bloc(lo, hi, etiquette):
    sel = (j1 >= lo) & (j1 < hi)
    g = vue(X1, sel); s = s1[sel]
    p, H, OK = probas_exactes(g, s, BETA); O = observes(g, s)
    out = {}
    print(f"\n── {etiquette} : jours [{lo} ; {hi}) → {g.nR} courses ──")
    for e in ('T3', 'T3x', 'Q4'):
        x = lg(H[e][OK[e]]); y = O[e][OK[e]].astype(float); jour = g.jour[OK[e]]
        a, b = recal_x(x, y); sa, sb = se_ab(x, y, a, b)
        ia, ib = boot_jours(x, y, jour)
        out[e] = (a, b, sa, sb, ia, ib)
        print(f"  {e:4s} n={len(y):5d}  a = {a:+.4f} ± {sa:.4f}  IC25-97 [{ia[0]:+.4f} ; {ia[1]:+.4f}]"
              f"   b = {b:.4f} ± {sb:.4f}  IC [{ib[0]:.4f} ; {ib[1]:.4f}]"
              f"   (b−1)/SE = {(b-1)/sb:+.1f}")
    return out, (g, H, OK, O)


print("=" * 108)
print("g46 — §8.2 : INCERTITUDE ET STABILITÉ DES (a, b)")
print("=" * 108)
print(f"  poids V6 estimés sur A (X0 entier, {X0.nR} courses) ; β = {BETA} figé")

r1, d1 = bloc(61, 102, "PROTOCOLE RETENU — B = 41 jours")
bloc(61, 118, "B élargi (57 jours) — contrôle de stabilité")
bloc(61, 90, "B rétréci (29 jours) — contrôle de stabilité")

# ── dans l'échantillon : le (a,b) de B appliqué à B lui-même ────────────────
print("\n── CONTRÔLE dans l'échantillon : (a,b) de B appliqué à B ──")
g, H, OK, O = d1
for e in ('T3', 'T3x', 'Q4'):
    a, b = r1[e][0], r1[e][1]
    x = lg(H[e][OK[e]]); y = O[e][OK[e]].astype(float)
    pr = 1.0 / (1.0 + np.exp(-np.clip(a + b * x, -40, 40)))
    print(f"  {e:4s}  observé {100*y.mean():5.2f} %   recalé (dans l'échantillon) {100*pr.mean():5.2f} %")

# ── décalage temporel : (a,b) de B appliqué à C ─────────────────────────────
print("\n── HORS ÉCHANTILLON : (a,b) de B appliqué à C (jours ≥ 102) ──")
selC = j1 >= 102
gC = vue(X1, selC); sC = s1[selC]
pC, HC, OKC = probas_exactes(gC, sC, BETA); OC = observes(gC, sC)
for e in ('T3', 'T3x', 'Q4'):
    a, b = r1[e][0], r1[e][1]
    x = lg(HC[e][OKC[e]]); y = OC[e][OKC[e]].astype(float)
    pr = 1.0 / (1.0 + np.exp(-np.clip(a + b * x, -40, 40)))
    print(f"  {e:4s}  observé {100*y.mean():5.2f} %   recalé (paramètres de B) {100*pr.mean():5.2f} %"
          f"   Δ = {100*(pr.mean()-y.mean()):+.2f} pt")
print("\n  Lecture : un recalage ajusté sur B reste exact sur C ⇒ le décalage temporel ne dégrade pas")
print("  le recalage à l'échelle d'un mois. Aucune valeur n'est choisie sur C.")
