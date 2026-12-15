#!/usr/bin/env python3
"""Bibliothèque de la finalisation mathématique (15/12/2026). Lecture seule des corpus.

Réutilise rm_lib (bibliothèque d'origine, non modifiée) et reprend À L'IDENTIQUE, sous forme de
fonctions, le rejeu de l'apprentissage de 30_apprentissage.py (règle actuelle V1, V6 quotidien).
La fidélité de cette reprise est CONTRÔLÉE par f10 contre les chiffres publiés de 30_apprentissage.log.
"""
import json, sys, os, re, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/recherche_math")
import rm_lib
from rm_lib import CR, softmax, clogit, ll_course, top1_course, topk_place, concordance, ic_jours, beta_softmax, affiche
K = {c: i for i, c in enumerate(CR)}
RAC = {'O': "/home/user/recherche_math/corpus", 'X1': "/home/user/recherche_math/corpus_x1", 'X0': "/home/user/recherche_math/corpus_x0"}

def charger(nom, jour_test=None, cles=None):
    """nom : O (critères historiques, extraits le 13/12), X1 (mêmes courses, moteur actuel), X0 (août-septembre).
    cles : restreint aux courses dont la clé est donnée (populations identiques)."""
    rm_lib.R = RAC[nom]
    if cles is not None:
        vrai = json.load
        def filtre(f):
            d = vrai(f)
            return [c for c in d if c['key'] in cles] if isinstance(d, list) and d and isinstance(d[0], dict) and 'partants' in d[0] else d
        rm_lib.json.load = filtre
        try: g = rm_lib.charger()
        finally: rm_lib.json.load = vrai
    else: g = rm_lib.charger()
    g.nom = nom; g.R = RAC[nom]; g.arr = json.load(open(g.R + "/arrivees.json"))
    jt = jour_test if jour_test is not None else (48 if nom != 'X0' else int(round((g.jour.max() + 1) * 2 / 3)))
    g.jt = jt; g.tr = g.jour < jt; g.te = ~g.tr; g.ar = np.arange(g.nR)
    g.Xm = np.where(g.M[:, :, None], g.X, 0.0)
    g.pm = np.where(np.isnan(g.cref), 1e-6, 1 / g.cref); g.lpm = np.log(g.pm)
    g.keys = np.array([c['key'] for c in g.J])
    return g

# ───────────────────────── rejeu de l'apprentissage (reprise de 30_apprentissage.py) ─────────────────────────
BASE = ['forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline']; ENR = [c for c in CR if c not in BASE]
BORNES = {'forme': (.05, .55), 'gains': (.04, .40), 'record': (.03, .35), 'cote': (.05, .40), 'constance': (.03, .25), 'victoires': (.01, .15), 'discipline': (.01, .10),
          'distSpec': (.005, .18), 'jockey': (.005, .15), 'repos': (.005, .08), 'hippo': (.005, .10), 'entraineur': (.005, .08), 'elo': (.005, .10), 'terrain': (.005, .10),
          'divergence': (.005, .08), 'poidsRel': (.005, .07), 'progression': (.005, .08), 'mouvCote': (.005, .12), 'placeDepart': (.005, .07)}
LO = np.array([BORNES[c][0] for c in CR]); HI = np.array([BORNES[c][1] for c in CR]); iB = np.array([K[c] for c in BASE]); iE = np.array([K[c] for c in ENR])
DEF = np.array([.25, .13, .10, .08, .09, .04, .02, .08, .07, .03, .04, .04, .05, .05, .04, .03, .03, .06, .03])
FAC = np.array([1, 1, 1, 1, 1, 1, 1, .5, .5, .3, .4, .4, .5, .5, .4, .3, .4, .5, .3])
def remplir(w, idx, budget):
    lo, hi = LO[idx], HI[idx]
    if budget < lo.sum() - 1e-12 or budget > hi.sum() + 1e-12: return None
    f = lambda l: np.clip(l * w[idx], lo, hi).sum(); bas, haut = 0.0, 1.0; k = 0
    while f(haut) < budget and k < 64: haut *= 2; k += 1
    for _ in range(200):
        m = (bas + haut) / 2
        if f(m) < budget: bas = m
        else: haut = m
    return np.clip((bas + haut) / 2 * w[idx], lo, hi)
def projeter(w):
    w = np.clip(np.where(np.isfinite(w), w, LO), LO, HI); se, sb = w[iE].sum(), w[iB].sum(); part = min(.40, max(.18, se / (se + sb)))
    e, b = remplir(w, iE, part), remplir(w, iB, 1 - part)
    if e is None or b is None: return w
    o = w.copy(); o[iE] = e; o[iB] = b; return o
def ndisc(t):
    t = t.lower(); return 'trot_attele' if 'att' in t else 'trot_monte' if 'mont' in t else 'plat' if 'plat' in t else 'obstacle'

class Rejeu:
    def __init__(s, g, X=None):
        s.g = g; J = g.J; nR = g.nR; s.X = g.X if X is None else X; M = g.M; s.M = M
        s.ordre = np.array(sorted(range(nR), key=lambda r: (g.jour[r], g.arr[J[r]['key']]['heureDepart'], J[r]['key'])))
        rg = np.zeros((nR, g.nm), int)
        for r, c in enumerate(J):
            plat = [int(n) for grp in g.arr[c['key']]['ordreArrivee'] for n in grp]; pos = {n: i + 1 for i, n in enumerate(plat)}
            for i, p in enumerate(c['_ordre']): rg[r, i] = pos.get(p['num'], 0)
        s.rg = rg; s.DN = np.array([ndisc(c['type']) for c in J])
        s.Xm = np.where(M[:, :, None], s.X, 0.0); s.cf = np.clip(np.log10(np.maximum(g.N, 2)), .5, 1.4)
        s.PB = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [1.0, .6, .5, .3], 0.0) * M
        s.PM = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [0.0, .4, .5, .7], 1.0) * M
        s.T3 = ((rg >= 1) & (rg <= 3)) & M; s.T5 = ((rg >= 4) & (rg <= 5)) & M
    def _dg(s, win):
        nb = len(win); rec = np.exp(-1.2 * np.arange(nb) / max(1, nb)); wr = (rec * s.cf[win])[:, None]; pb, pm = s.PB[win], s.PM[win]; x = s.Xm[win]
        nbon, nmau = int((pb > 0).sum()), int((pm > 0).sum())
        sb = (x * (wr * pb)[:, :, None]).sum((0, 1)); sm = (x * (wr * pm)[:, :, None]).sum((0, 1))
        return (np.clip(sb / max(nbon, 1), 0, 100) - np.clip(sm / max(nmau, 1), 0, 100)) / 100.0, nbon, nmau
    def _dd(s, win):
        nb = len(win); rw = np.exp(-1.2 * np.arange(nb) / max(1, nb))[:, None]; t3, t5 = s.T3[win], s.T5[win]; au = s.M[win] & ~t3 & ~t5
        pb = rw * (t3 + .5 * t5); pm = rw * (au + .5 * t5); x = s.Xm[win]; nbon, nmau = int((t3 | t5).sum()), int((au | t5).sum())
        return ((x * pb[:, :, None]).sum((0, 1)) / max(nbon, 1) - (x * pm[:, :, None]).sum((0, 1)) / max(nmau, 1)) / 100.0, nbon, nmau
    def actuelle(s, apprendre=True, w0=None):
        """V1 : règle ACTUELLE de production (gradient global + par discipline + gel par corrélation). V0 si apprendre=False."""
        g = s.g; nR = g.nR; w = projeter(DEF.copy()) if w0 is None else w0.copy(); mom = np.zeros(19); wd = {}; corr = {}; faits = []; par_disc = {d: [] for d in set(s.DN)}
        Wj = np.zeros((nR, 19)); jc = -1; snap = None
        for t, r in enumerate(s.ordre):
            if g.jour[r] != jc: jc = g.jour[r]; snap = (w.copy(), {k: v.copy() for k, v in wd.items()})
            Wj[r] = snap[1].get(s.DN[r], snap[0])
            if not apprendre: continue
            faits.insert(0, r); par_disc[s.DN[r]].insert(0, r); n = len(faits)
            if n >= 10:
                win = np.array(faits[:50]); nb = len(win); d, nbon, nmau = s._dg(win)
                if nbon >= 5 and nmau >= 5:
                    lr = 0.08 * min(1.0, nb / 20.0) * (0.3 if n < 30 else 1.0); geles = set()
                    if nb >= 50 and corr:
                        for (a, b), rr in corr.items():
                            if rr >= 0.85: geles.add(a if w[a] <= w[b] else b)
                    for k in range(19):
                        if k in geles: mom[k] = 0.0; continue
                        gm = lr * d[k] + 0.3 * mom[k]; mom[k] = gm; w[k] += gm * FAC[k]
                    w = projeter(w)
            pd = par_disc[s.DN[r]][:20]; nbd = len(pd)
            if nbd >= 5:
                cur = wd.get(s.DN[r], w.copy()); d, nbon, nmau = s._dd(np.array(pd))
                if nbon >= 3 and nmau >= 3:
                    lrd = (.09 if nbd < 8 else .07 if nbd < 16 else .045) * min(1.0, nbd / 12.0) * (.3 if nbd < 15 else 1.0)
                    wd[s.DN[r]] = projeter(cur + lrd * d * FAC)
            if n >= 20 and (t % 5 == 0):
                w80 = np.array(faits[:80]); Z = s.X[w80][s.M[w80]]; sd = Z.std(0); ok = np.where(sd > 1e-9)[0]; C = np.abs(np.corrcoef(Z[:, ok].T)); corr = {}
                for i in range(len(ok)):
                    for j in range(i + 1, len(ok)):
                        if C[i, j] >= 0.65: corr[(ok[i], ok[j])] = C[i, j]
        return Wj, w, wd
    def v6(s, projete=True, jmin=10, l2=1e-2, ech=10.0, theta0=None, w0=None, fenetre=None, P0=None):
        """V6 : maximum de vraisemblance ré-estimé chaque matin sur tout le passé, puis projection dans les bornes de production.
        theta0 : a priori (pénalité ρ/2·‖θ−θ0‖²) ; w0 : poids en vigueur avant jmin (défauts de production si absent)."""
        g = s.g; nR = g.nR; Wd = projeter(DEF.copy()) if w0 is None else w0; Wj = np.tile(Wd, (nR, 1)); sc = np.einsum('rnk,rk->rn', s.Xm, Wj); last = Wd; ths = []
        for j in range(jmin, int(g.jour.max()) + 1):
            past = g.jour < j; cur = g.jour == j
            if not cur.any(): continue
            if fenetre is not None:                      # les `fenetre` dernières courses connues (ordre chronologique)
                ip = [r for r in s.ordre if past[r]][-fenetre:]; past = np.zeros(nR, bool); past[ip] = True
            th = estimer(s.Xm[past] / ech, s.M[past], g.Y[past], l2, theta0, P0=P0)
            if projete:
                t = np.clip(th, 0, None); wv = projeter(t / t.sum()); Wj[cur] = wv; sc[cur] = np.einsum('rnk,k->rn', s.Xm[cur], wv); last = wv
            else: sc[cur] = (s.Xm[cur] / ech) @ th * ech
            ths.append(th)
        return Wj, sc, last, ths

def information(X, M, th):
    """Information de Fisher observée du logit conditionnel en θ : Σ_courses Var_p(x)."""
    p = softmax(X @ th, M); xb = (p[:, :, None] * X).sum(1); return np.einsum('rn,rnk,rnl->kl', p, X, X) - xb.T @ xb
def estimer(X, M, Y, l2=1e-2, theta0=None, it=100, P0=None):
    """Logit conditionnel pénalisé : argmax Σ[θ·x_g − ln Σ_j exp(θ·x_j)] − ½(θ−θ0)ᵀP(θ−θ0), P = ρ·I ou P0 (matrice).
    Newton ; fonction concave ⇒ optimum unique. Avec P0 = information de Fisher d'un corpus antérieur, c'est la mise à jour
    bayésienne gaussienne : le corpus antérieur compte exactement pour l'information qu'il contient, sans paramètre libre."""
    Kk = X.shape[2]; t0 = np.zeros(Kk) if theta0 is None else theta0; th = t0.copy(); P = l2 * np.eye(Kk) if P0 is None else P0 + l2 * np.eye(Kk)
    for _ in range(it):
        p = softmax(X @ th, M); gr = ((Y - p)[:, :, None] * X).sum((0, 1)) - P @ (th - t0)
        xb = (p[:, :, None] * X).sum(1); H = np.einsum('rn,rnk,rnl->kl', p, X, X) - xb.T @ xb + P
        st = np.linalg.solve(H, gr); th = th + st
        if np.abs(st).max() < 1e-9: break
    return th
def poids_de(th):
    t = np.clip(th, 0, None); return projeter(t / t.sum())

# ───────────────────────── mesures ─────────────────────────
BINS = np.array([0, .03, .06, .10, .15, .20, .30, .45, 1.01])
def ece(p, Y, M, sel):
    pp = p[sel][M[sel]]; yy = (Y[sel] > 0)[M[sel]].astype(float); e = 0.0
    for a, b in zip(BINS[:-1], BINS[1:]):
        k = (pp >= a) & (pp < b)
        if k.any(): e += k.mean() * abs(pp[k].mean() - yy[k].mean())
    return e
def gagnant_dans(s, M, Y, k):
    o = np.argsort(-np.where(M, s, -1e18), 1, kind='stable')[:, :k]; return (np.take_along_axis(Y, o, 1) > 0).any(1).astype(float)
def div_fav(g, s, typ='SG'):
    """Retour brut (mise incluse) de 1 € sur le premier du classement s, au dividende OFFICIEL ; 0 si non payé."""
    fav = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')[:, 0]; num = g.num[g.ar, fav]
    return np.array([g.J[r]['div'][typ].get(str(num[r]), 0.0) for r in range(g.nR)])
def fiche(g, s, beta=None, p=None):
    """Toutes les mesures PAR COURSE d'un classement s. β estimé sur l'apprentissage SEUL si absent."""
    M, Y = g.M, g.Y
    if p is None:
        if beta is None: beta = beta_softmax(s[g.tr], M[g.tr], Y[g.tr])
        p = softmax(beta * s, M)
    yb = (Y > 0).astype(float)
    return dict(beta=beta, p=p, t1=top1_course(s, M, Y), t3=gagnant_dans(s, M, Y, 3), t5=gagnant_dans(s, M, Y, 5), c3=topk_place(s, M, g.place, 3),
                conc=concordance(s, M, Y), ll=ll_course(p, Y), br=(((p - yb) ** 2) * M).sum(1) / M.sum(1), sg=div_fav(g, s, 'SG') - 1.0, sp=div_fav(g, s, 'SP') - 1.0)
def ligne(nom, f, g, sel):
    return (f"{nom:46s} n={int(sel.sum()):4d} | TOP1 {100*f['t1'][sel].mean():5.2f} % TOP3 {100*f['t3'][sel].mean():5.2f} % TOP5 {100*f['t5'][sel].mean():5.2f} % "
            f"| conc {np.nanmean(f['conc'][sel]):.4f} | log-loss {f['ll'][sel].mean():.4f} Brier {f['br'][sel].mean():.5f} ECE {100*ece(f['p'], g.Y, g.M, sel):.2f} pt "
            f"| ROI SG {100*f['sg'][sel].mean():+6.1f} % SP {100*f['sp'][sel].mean():+6.1f} %")
def paire(nom, a, b, g, sel, B=2000):
    """Écarts APPARIÉS a − b, IC 95 % par rééchantillonnage des JOURNÉES. * = intervalle excluant zéro."""
    txt = f"   Δ {nom:42s}"
    for lab, k, sc in (("TOP1", 't1', 100), ("TOP3", 't3', 100), ("TOP5", 't5', 100), ("log-loss", 'll', 1), ("Brier", 'br', 1000), ("ROI SG", 'sg', 100)):
        d = (a[k] - b[k])[sel]; lo, hi = ic_jours(d, g.jour[sel], B); et = '*' if (lo > 0 or hi < 0) else ' '
        txt += f" | {lab} {sc*np.nanmean(d):+.3f} [{sc*lo:+.3f};{sc*hi:+.3f}]{et}"
    return txt
