#!/usr/bin/env python3
"""PC-07 / section D : rejeu FIDÈLE de la règle d'apprentissage (lecture de ia_memory_service.dart:4371-4712 et 4713-4898,
ia_memory_models.dart:1012-1090) sur le corpus, dans l'ordre chronologique, et variantes ISOLÉES. Aucune écriture en production.
Les 19 notes conservées ne dépendent pas des poids : la suite des « discriminations » est donc exogène, seuls les poids l'intègrent."""
import numpy as np, sys, json; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import *
g = charger(); X, M, J = g.X, g.M, g.J; nR = g.nR; K = {c: i for i, c in enumerate(CR)}
arr = json.load(open(R + "/arrivees.json"))
ordre = np.array(sorted(range(nR), key=lambda r: (g.jour[r], arr[J[r]['key']]['heureDepart'], J[r]['key'])))
# rang réel = position dans l'arrivée aplatie (comme arriveeStr.indexOf + 1) ; 0 si absent
rg = np.zeros((nR, g.nm), int)
for r, c in enumerate(J):
    plat = [int(n) for grp in arr[c['key']]['ordreArrivee'] for n in grp]; pos = {n: i + 1 for i, n in enumerate(plat)}
    for i, p in enumerate(c['_ordre']): rg[r, i] = pos.get(p['num'], 0)
Y = g.Y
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
P0 = projeter(DEF); ecart = np.abs(P0 - g.W[0]).max()
print("FIDÉLITÉ de la projection réécrite : écart max entre projeter(défauts) et les poids effectifs lus dans le moteur = %.2e" % ecart)
print("  somme brute des défauts = %.2f ; part enrichie brute %.4f → ramenée à 0,40 ; base 0,71 → 0,60" % (DEF.sum(), DEF[iE].sum() / DEF.sum()))
def ndisc(t):
    t = t.lower(); return 'trot_attele' if 'att' in t else 'trot_monte' if 'mont' in t else 'plat' if 'plat' in t else 'obstacle'
DN = np.array([ndisc(c['type']) for c in J])
Xm = np.where(M[:, :, None], X, 0.0); cf = np.clip(np.log10(np.maximum(g.N, 2)), .5, 1.4)
PB = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [1.0, .6, .5, .3], 0.0) * M
PM = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [0.0, .4, .5, .7], 1.0) * M
T3 = ((rg >= 1) & (rg <= 3)) & M; T5 = ((rg >= 4) & (rg <= 5)) & M
moyc = Xm.sum(1) / M.sum(1)[:, None]; Xc = np.where(M[:, :, None], X - moyc[:, None, :], 0.0)
BETA = 0.0620

def discr_global(win, mode, w_eff):
    """win : indices des courses, la plus récente d'abord. Rend le vecteur des 19 discriminations."""
    nb = len(win); rec = np.exp(-1.2 * np.arange(nb) / max(1, nb)); wr = (rec * cf[win])[:, None]
    pb, pm = PB[win].copy(), PM[win].copy()
    if mode == 'sans_absents': a = (rg[win] == 0); pb[a] = 0; pm[a] = 0
    if mode == 'logit':
        s = np.einsum('rnk,k->rn', Xm[win], w_eff); p = softmax(BETA * s, M[win])
        d = ((Y[win] - p)[:, :, None] * Xm[win]).sum(1); return (rec[:, None] * d).sum(0) / rec.sum() / 100.0, 99, 99
    x = Xc[win] if mode == 'centre' else Xm[win]
    nbon, nmau = int((pb > 0).sum()), int((pm > 0).sum())
    sb = (x * (wr * pb)[:, :, None]).sum((0, 1)); sm = (x * (wr * pm)[:, :, None]).sum((0, 1))
    if mode in ('prod', 'sans_absents'):
        mb = np.clip(sb / max(nbon, 1), 0, 100); mm = np.clip(sm / max(nmau, 1), 0, 100)       # division par le NOMBRE d'entrées
    else:
        mb = sb / (wr * pb).sum(); mm = sm / (wr * pm).sum()                                  # division par la SOMME des coefficients
    return (mb - mm) / 100.0, nbon, nmau
def discr_disc(win, mode, w_eff):
    nb = len(win); rw = np.exp(-1.2 * np.arange(nb) / max(1, nb))[:, None]
    if mode == 'logit':
        s = np.einsum('rnk,k->rn', Xm[win], w_eff); p = softmax(BETA * s, M[win]); d = ((Y[win] - p)[:, :, None] * Xm[win]).sum(1); return (rw * d).sum(0) / rw.sum() / 100.0, 9, 9
    t3, t5 = T3[win], T5[win]; au = M[win] & ~t3 & ~t5
    if mode == 'sans_absents': au = au & (rg[win] > 0)
    pb = rw * (t3 + .5 * t5); pm = rw * (au + .5 * t5); x = Xc[win] if mode == 'centre' else Xm[win]
    nbon, nmau = int((t3 | t5).sum()), int((au | t5).sum())
    sb = (x * pb[:, :, None]).sum((0, 1)); sm = (x * pm[:, :, None]).sum((0, 1))
    if mode in ('prod', 'sans_absents'): return (sb / max(nbon, 1) - sm / max(nmau, 1)) / 100.0, nbon, nmau
    return (sb / pb.sum() - sm / pm.sum()) / 100.0, nbon, nmau

def simuler(mode, apprendre=True, lr_mult=1.0, gel=True, trace=False):
    w = projeter(DEF.copy()); mom = np.zeros(19); wd = {}; corr = {}; faits = []; par_disc = {d: [] for d in set(DN)}
    Wj = np.zeros((nR, 19)); hist = []; dlast = None; jour_cour = -1; snap = None; nregles = 0; ngel = 0; dsum = np.zeros(19); nd = 0
    for t, r in enumerate(ordre):
        if g.jour[r] != jour_cour:
            jour_cour = g.jour[r]; snap = (w.copy(), {k: v.copy() for k, v in wd.items()})      # poids en vigueur au début de la journée
            if trace: hist.append((jour_cour, w.copy(), {k: v.copy() for k, v in wd.items()}))
        Wj[r] = snap[1].get(DN[r], snap[0])
        if not apprendre: continue
        faits.insert(0, r); par_disc[DN[r]].insert(0, r); n = len(faits)
        # ── _apprendreParGradient
        if n >= 10:
            win = np.array(faits[:50]); nb = len(win); d, nbon, nmau = discr_global(win, mode, w)
            if nbon >= 5 and nmau >= 5:
                lr = 0.08 * min(1.0, nb / 20.0) * (0.3 if n < 30 else 1.0) * lr_mult; geles = set()
                if gel and nb >= 50 and corr:
                    for (a, b), rr in corr.items():
                        if rr >= 0.85: geles.add(a if w[a] <= w[b] else b)
                    ngel += len(geles)
                for k in range(19):
                    if k in geles: mom[k] = 0.0; continue
                    gm = lr * d[k] + 0.3 * mom[k]; mom[k] = gm; w[k] += gm * FAC[k]
                w = projeter(w); dsum += d; nd += 1; dlast = d
        elif n >= 3: nregles += 1      # règles de base (9 premiers résultats) : non rejouées, voir le document
        # ── _apprendreParDiscipline
        pd = par_disc[DN[r]][:20]; nbd = len(pd)
        if nbd >= 5:
            cur = wd.get(DN[r], w.copy()); d, nbon, nmau = discr_disc(np.array(pd), mode, cur)
            if nbon >= 3 and nmau >= 3:
                lrd = (.09 if nbd < 8 else .07 if nbd < 16 else .045) * min(1.0, nbd / 12.0) * (.3 if nbd < 15 else 1.0) * lr_mult
                wd[DN[r]] = projeter(cur + lrd * d * FAC)
        # ── _detecterCorrelationsCriteres (tous chevaux confondus, 80 pronostics les plus récents, |r| ≥ 0,65)
        if gel and n >= 20 and (t % 5 == 0):
            w80 = np.array(faits[:80]); Z = X[w80][M[w80]]; sd = Z.std(0); ok = np.where(sd > 1e-9)[0]; C = np.abs(np.corrcoef(Z[:, ok].T)); corr = {}
            for i in range(len(ok)):
                for j in range(i + 1, len(ok)):
                    if C[i, j] >= 0.65: corr[(ok[i], ok[j])] = C[i, j]
    return dict(W=Wj, w=w, wd=wd, hist=hist, ngel=ngel, dmoy=dsum / max(nd, 1), corr=corr)

def mesures(Wj, nom, ref=None):
    s = np.einsum('rnk,rk->rn', Xm, Wj); t1 = top1_course(s, M, Y); t3 = topk_place(s, M, g.place); cc = concordance(s, M, Y); out = {}
    b = beta_softmax(s[g.tr], M[g.tr], Y[g.tr]); ll = ll_course(softmax(b * s, M), Y)
    txt = f"{nom:58s}"
    for lab, sel in (("app.", g.tr), ("épreuve", g.te)):
        txt += f" | {lab} 1er {100*t1[sel].mean():5.2f} % top3 {100*t3[sel].mean():5.2f} % conc {np.nanmean(cc[sel]):.4f} ll {ll[sel].mean():.4f}"
    print(txt)
    if ref is not None:
        for lab, v, v0, sc in (("Δ1er (pts)", t1, ref[0], 100), ("Δconcordance", cc, ref[1], 1), ("Δlog-loss", ll, ref[2], 1)):
            d = (v - v0); a, b2 = ic_jours(d, g.jour, 1000); a2, b3 = ic_jours(d[g.te], g.jour[g.te], 1000)
            print(f"      {lab:14s} toutes courses {sc*np.nanmean(d):+.4f} [{sc*a:+.4f} ; {sc*b2:+.4f}]   épreuve seule {sc*np.nanmean(d[g.te]):+.4f} [{sc*a2:+.4f} ; {sc*b3:+.4f}]")
    return t1, cc, ll

print("\n=== D1. REJEU CHRONOLOGIQUE (2 534 mises à jour, une par résultat) — performance PRÉQUENTIELLE (chaque course est notée avec les poids du matin)")
fixe = simuler('prod', apprendre=False); ref = mesures(fixe['W'], "V0  poids par défaut, sans apprentissage")
res = {}; mes = {}
for mode, nom in (('prod', "V1  règle ACTUELLE (gradient global + par discipline)"), ('sans_absents', "V2  actuelle, absents de l'arrivée exclus (NA-20 large)"),
                  ('denom', "V3  moyennes divisées par la somme des coefficients"), ('centre', "V4  V3 + notes centrées par course"),
                  ('logit', "V5  signal = note du gagnant − note attendue (gradient vrai)")):
    res[mode] = simuler(mode, trace=(mode in ('prod', 'logit'))); mes[mode] = mesures(res[mode]['W'], nom, ref)
print("\n=== D2. TRAJECTOIRE DES POIDS sous la règle ACTUELLE (poids globaux projetés ; début → jour 24 → jour 48 → fin)")
h = res['prod']['hist']; sel = [0, 24, 48, len(h) - 1]
print("critère      " + "  ".join(f"j{h[i][0]:02d}  " for i in sel) + "  fin(global)  bornes        note moy.  discr. moyenne  attendu NA-06")
moyn = X[M].mean(0); dm = res['prod']['dmoy']; wf = res['prod']['w']
for k, c in enumerate(CR):
    print(f"{c:12s} " + "  ".join(f"{100*h[i][1][k]:5.2f}" for i in sel) + f"   {100*wf[k]:6.2f}    [{100*LO[k]:4.1f};{100*HI[k]:4.1f}] {'PLANCHER' if abs(wf[k]-LO[k])<1e-9 else 'PLAFOND ' if abs(wf[k]-HI[k])<1e-9 else '        '} {moyn[k]:5.1f}     {dm[k]:+.4f}")
ok = [k for k in range(19) if X[:, :, k][M].std() > 0]
print("  discriminations moyennes TOUTES NÉGATIVES : %d / 19 ; corrélation entre discrimination moyenne et note moyenne du critère : r = %.3f" % ((dm < 0).sum(), np.corrcoef(dm[ok], moyn[ok])[0, 1]))
co = np.array([np.nanmean(concordance(X[:, :, k], M, Y)) for k in range(19)])
print("  corrélation entre discrimination moyenne et pouvoir prédictif réel (concordance) : r = %.3f" % np.corrcoef(dm[ok], co[ok])[0, 1])
for mode in ('denom', 'centre', 'logit'):
    d2 = res[mode]['dmoy']; print(f"  variante {mode:7s}: discriminations négatives {int((d2 < 0).sum())}/19 ; corrélation avec la note moyenne r = {np.corrcoef(d2[ok], moyn[ok])[0, 1]:+.3f} ; avec le pouvoir prédictif r = {np.corrcoef(d2[ok], co[ok])[0, 1]:+.3f}")
print("  gels par corrélation appliqués (règle actuelle) : %d ; paires ≥ 0,85 tous chevaux confondus en fin de rejeu : %s" % (res['prod']['ngel'], [(CR[a], CR[b], round(v, 3)) for (a, b), v in res['prod']['corr'].items() if v >= .85]))
print("  poids PAR DISCIPLINE en fin de rejeu (règle actuelle) — critères au plancher/plafond :")
for dn, wv in res['prod']['wd'].items():
    print(f"    {dn:12s} " + " ".join(f"{c}={100*wv[k]:.1f}" for k, c in enumerate(CR) if c in ('forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'divergence', 'repos')) + " | au plancher : " + ",".join(c for k, c in enumerate(CR) if abs(wv[k] - LO[k]) < 1e-9) + " | au plafond : " + ",".join(c for k, c in enumerate(CR) if abs(wv[k] - HI[k]) < 1e-9))
print("  idem, variante V5 (gradient vrai) :")
for dn, wv in res['logit']['wd'].items():
    print(f"    {dn:12s} " + " ".join(f"{c}={100*wv[k]:.1f}" for k, c in enumerate(CR) if c in ('forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'divergence', 'repos')) + " | au plancher : " + ",".join(c for k, c in enumerate(CR) if abs(wv[k] - LO[k]) < 1e-9) + " | au plafond : " + ",".join(c for k, c in enumerate(CR) if abs(wv[k] - HI[k]) < 1e-9))
print("\n=== D3. STABILITÉ : variation moyenne des poids d'un jour au suivant (somme des |Δ|, en points de poids)")
for mode in ('prod', 'logit'):
    hh = res[mode]['hist']; v = [np.abs(hh[i + 1][1] - hh[i][1]).sum() * 100 for i in range(len(hh) - 1)]; print(f"  {mode:6s} global : moyenne {np.mean(v):.2f} ; 2e moitié {np.mean(v[len(v)//2:]):.2f} ; maximum {np.max(v):.2f}")
print("\n=== D4. SENSIBILITÉ AU PAS (V5), choisi sur l'apprentissage seulement")
for m in (0.25, 0.5, 1.0, 2.0):
    rr = simuler('logit', lr_mult=m); s = np.einsum('rnk,rk->rn', Xm, rr['W']); t1 = top1_course(s, M, Y); cc = concordance(s, M, Y)
    print(f"  pas × {m:4.2f} : apprentissage 1er {100*t1[g.tr].mean():.2f} % conc {np.nanmean(cc[g.tr]):.4f} | épreuve 1er {100*t1[g.te].mean():.2f} % conc {np.nanmean(cc[g.te]):.4f}")
np.save(R + "/extraits/poids_fin_prod.npy", res['prod']['w']); json.dump({k: v.tolist() for k, v in res['prod']['wd'].items()}, open(R + "/extraits/poids_disc_fin_prod.json", "w"))

print("\n=== D6. COMPARAISONS APPARIÉES ENTRE RÈGLES (préquentiel, épreuve seule ; IC 95 % par journées)")
def paire(nom, A, B):
    for lab, i, sc in (("Δ1er (pts)", 0, 100), ("Δconcordance", 1, 1), ("Δlog-loss", 2, 1)):
        d = (A[i] - B[i])[g.te]; a, b = ic_jours(d, g.jour[g.te], 1000); print(f"  {nom:52s} {lab:13s} {sc*np.nanmean(d):+.4f} [{sc*a:+.4f} ; {sc*b:+.4f}]")
paire("V2 (absents exclus) − V1 (actuelle)", mes['sans_absents'], mes['prod'])
paire("V3 (dénominateurs) − V1 (actuelle)", mes['denom'], mes['prod'])
paire("V5 (gradient vrai) − V1 (actuelle)", mes['logit'], mes['prod'])
r5 = simuler('logit', lr_mult=0.1, trace=True); m5 = mesures(r5['W'], "V5 lent : gradient vrai, pas × 0,1", ref); paire("V5 lent − V1 (actuelle)", m5, mes['prod'])
hh = r5['hist']; v = [np.abs(hh[i + 1][1] - hh[i][1]).sum() * 100 for i in range(len(hh) - 1)]; print("  stabilité V5 lent (global) : variation quotidienne moyenne %.2f points de poids ; 2e moitié %.2f" % (np.mean(v), np.mean(v[len(v)//2:])))
print("  poids par discipline en fin de rejeu, V5 lent :")
for dn, wv in r5['wd'].items(): print(f"    {dn:12s} " + " ".join(f"{c}={100*wv[k]:.1f}" for k, c in enumerate(CR) if wv[k] > 0.03))
# V6 : ré-estimation QUOTIDIENNE par maximum de vraisemblance sur tout le passé (fenêtre croissante), puis projection dans les bornes
def simuler_lot(projete=True, jmin=10):
    Wj = np.tile(projeter(DEF.copy()), (nR, 1)); sc = np.einsum('rnk,rk->rn', Xm, Wj); last = None
    for j in range(jmin, int(g.jour.max()) + 1):
        past = g.jour < j; th, _ = clogit(Xm[past] / 10, M[past], Y[past], l2=1e-2); cur = g.jour == j
        if projete:
            t = np.clip(th, 0, None); wv = projeter(t / t.sum()); Wj[cur] = wv; sc[cur] = np.einsum('rnk,k->rn', Xm[cur], wv); last = wv
        else: sc[cur] = (Xm[cur] / 10) @ th * 10
    return Wj, sc, last
def mes_score(s, nom):
    t1 = top1_course(s, M, Y); cc = concordance(s, M, Y); b = beta_softmax(s[g.tr], M[g.tr], Y[g.tr]); ll = ll_course(softmax(b * s, M), Y)
    print(f"{nom:58s} | épreuve 1er {100*t1[g.te].mean():5.2f} % conc {np.nanmean(cc[g.te]):.4f} ll {ll[g.te].mean():.4f}"); return t1, cc, ll
W6, s6, w6 = simuler_lot(True); m6 = mes_score(s6, "V6  maximum de vraisemblance quotidien, projeté dans les bornes"); paire("V6 − V1 (actuelle)", m6, mes['prod']); paire("V6 − V5", m6, mes['logit'])
_, s7, _ = simuler_lot(False); m7 = mes_score(s7, "V7  idem SANS bornes ni projection (coefficients libres)"); paire("V7 − V6 (coût des bornes)", m7, m6)
print("  poids V6 en fin de rejeu : " + " ".join(f"{c}={100*w6[k]:.1f}" for k, c in enumerate(CR)))
hv = [W6[g.jour == j][0] for j in range(10, int(g.jour.max()) + 1)]; v = [np.abs(hv[i + 1] - hv[i]).sum() * 100 for i in range(len(hv) - 1)]; print("  stabilité V6 : variation quotidienne moyenne %.2f points de poids ; 2e moitié %.2f" % (np.mean(v), np.mean(v[len(v)//2:])))
print("  INFLUENCE DE DONNÉES INCORRECTES : on inverse l'arrivée de 5 %% des courses (tirage fixe) avant apprentissage")
rngc = np.random.default_rng(3); bad = rngc.random(nR) < 0.05; rg_sav, Y_sav, PB_s, PM_s, T3_s, T5_s = rg.copy(), Y.copy(), PB.copy(), PM.copy(), T3.copy(), T5.copy()
for r in np.where(bad)[0]:
    k = rg[r] > 0; mx = rg[r][k].max(); rg[r][k] = mx + 1 - rg[r][k]
PB[:] = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [1.0, .6, .5, .3], 0.0) * M; PM[:] = np.select([rg == 1, rg == 2, rg == 3, (rg > 0) & (rg <= 5)], [0.0, .4, .5, .7], 1.0) * M
T3[:] = ((rg >= 1) & (rg <= 3)) & M; T5[:] = ((rg >= 4) & (rg <= 5)) & M; Yb = ((rg == 1) & M).astype(float); Yb /= np.maximum(Yb.sum(1, keepdims=True), 1); Y[:] = Yb
rb1 = simuler('prod'); rb5 = simuler('logit', lr_mult=0.1)
Y[:] = Y_sav; rg[:] = rg_sav; PB[:] = PB_s; PM[:] = PM_s; T3[:] = T3_s; T5[:] = T5_s
mb1 = mesures(rb1['W'], "V1 apprise sur données corrompues à 5 %, notée sur les vraies"); paire("V1 corrompue − V1 saine", mb1, mes['prod'])
mb5 = mesures(rb5['W'], "V5 lent apprise sur données corrompues à 5 %"); paire("V5 lent corrompue − V5 lent saine", mb5, m5)

print("\n=== D5. ARB-57 — places réellement payées, sur 2 534 courses à dividendes officiels")
nsp = np.array([len(c['div']['SP']) for c in J]); ins = g.ins
for a, b in ((2, 3), (4, 7), (8, 99)):
    s = (ins >= a) & (ins <= b); print(f"  inscrits {a}–{b} : {int(s.sum())} courses ; dividendes Simple Placé publiés : " + ", ".join(f"{k} → {int((nsp[s] == k).sum())}" for k in sorted(set(nsp[s]))))
regle = np.where(ins >= 8, 3, np.where(ins >= 4, 2, 0)); exa = np.array([any(len(grp) > 1 for grp in arr[c['key']]['ordreArrivee'][:3]) for c in J])
print("  règle « 2 places de 4 à 7 inscrits, 3 à partir de 8 » = nombre de dividendes publiés : %d / %d hors ex æquo dans les 3 premiers (%d courses avec ex æquo)" % (int(((nsp == regle) & ~exa).sum()), int((~exa).sum()), int(exa.sum())))
proxy = np.where(g.N >= 8, 3, np.where(g.N >= 4, 2, 0)); print("  SUBSTITUT « nombre de partants analysés » (seule donnée conservée par IaPronostic) : en désaccord avec la règle sur les inscrits dans %d courses (%.2f %%) ; parmi les courses de 4 à 7 PARTANTS : %d / %d" % (int((proxy != regle).sum()), 100 * (proxy != regle).mean(), int(((proxy != regle) & (g.N <= 7)).sum()), int((g.N <= 7).sum())))
s0 = np.einsum('rnk,rk->rn', Xm, fixe['W']); fav = np.argsort(-np.where(M, s0, -1e18), 1)[:, 0]; rf = g.place[np.arange(nR), fav]; numf = g.num[np.arange(nR), fav]
paye = np.array([str(numf[r]) in J[r]['div']['SP'] for r in range(nR)]); top3 = rf <= 3
pc = ins <= 7
print("  favori IA — compté « bon » par la règle actuelle (rang ≤ 3) : %.2f %% ; réellement payé au Simple Placé : %.2f %% ; écart %.2f pt" % (100 * top3.mean(), 100 * paye.mean(), 100 * (top3.mean() - paye.mean())))
print("    dont champs de 4 à 7 inscrits (%d courses, %.1f %%) : compté bon %.1f %% ; payé %.1f %% ; écart %.1f pts" % (int(pc.sum()), 100 * pc.mean(), 100 * top3[pc].mean(), 100 * paye[pc].mean(), 100 * (top3[pc].mean() - paye[pc].mean())))
print("    champs de 8 inscrits et plus : compté bon %.2f %% ; payé %.2f %% (écart résiduel : ex æquo, favori non classé payé, etc.)" % (100 * top3[~pc].mean(), 100 * paye[~pc].mean()))
b = top3.mean() - paye.mean()
print("  conséquence sur le seuil du Simple Placé : Δseuil par appel = (cible − taux) × 0,015 ; un taux surestimé de %.2f pt déplace chaque ajustement de %+.4f point de seuil ; sur 100 appels : %+.2f" % (100 * b, -100 * b * 0.015, -100 * b * 1.5))
print("  point d'équilibre du mécanisme : le seuil cesse de bouger quand taux mesuré = cible (50 %%). Avec la règle actuelle, il s'arrête quand le taux RÉEL de paiement vaut 50 − %.2f = %.2f %%" % (100 * b, 50 - 100 * b))
print("  si la mémoire ne contenait que des petits champs : équilibre à un taux réel de %.1f %% au lieu de 50 %%" % (50 - 100 * (top3[pc].mean() - paye[pc].mean())))
