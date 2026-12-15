#!/usr/bin/env python3
"""Section C (coefficients externes, λ), section E (probabilités, calibration, paiement, bénéfice, espérance),
section F (validité statistique du Laboratoire), section B (égalités et arrondis). Hors production, lecture seule."""
import numpy as np, sys, json; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import *
g = charger(); X, M, Y, J = g.X, g.M, g.Y, g.J; nR = g.nR; nm = g.nm; K = {c: i for i, c in enumerate(CR)}
tr, te = g.tr & g.adm, g.te & g.adm
pmk = np.where(np.isnan(g.cref), 1e-6, 1 / g.cref); lpm = np.log(pmk); cote = np.where(np.isnan(g.cref), 99.0, g.cref)
b0 = beta_softmax(g.brut[g.tr], M[g.tr], Y[g.tr])
def col(f):
    a = np.zeros((nR, nm))
    for r, c in enumerate(J):
        for i, p in enumerate(c['_ordre']): a[r, i] = f(p, c)
    return a
# ───────────────────────── C. champs externes ─────────────────────────
print("=== C. CHAMPS EXTERNES (admissibles : témoin L5, 0 différence avant/après course sauf driverChange 4/746)")
trot = lambda c: c['discipline'] in ('ATTELE', 'MONTE')
E = {
 'déferré des 4 (trot)':        col(lambda p, c: float(p['ext']['deferre'] == 'DEFERRE_ANTERIEURS_POSTERIEURS')),
 'déferré antérieurs (trot)':   col(lambda p, c: float(p['ext']['deferre'] == 'DEFERRE_ANTERIEURS')),
 'déferré postérieurs (trot)':  col(lambda p, c: float(p['ext']['deferre'] in ('DEFERRE_POSTERIEURS', 'PROTEGE_ANTERIEURS_DEFERRRE_POSTERIEURS'))),
 'protégé seul (trot)':         col(lambda p, c: float(p['ext']['deferre'] in ('PROTEGE_ANTERIEURS', 'PROTEGE_POSTERIEURS', 'PROTEGE_ANTERIEURS_POSTERIEURS'))),
 'œillères australiennes':      col(lambda p, c: float(p['ext']['oeilleres'] == 'OEILLERES_AUSTRALIENNES')),
 'œillères classiques':         col(lambda p, c: float(p['ext']['oeilleres'] == 'OEILLERES_CLASSIQUE')),
 'cheval inédit':               col(lambda p, c: float(bool(p['ext']['indicateurInedit']))),
 'changement de driver':        col(lambda p, c: float(bool(p['ext']['driverChange']))),
 'avis entraîneur POSITIF':     col(lambda p, c: float(p['ext']['avisEntraineur'] == 'POSITIF')),
 'avis entraîneur NEGATIF':     col(lambda p, c: float(p['ext']['avisEntraineur'] == 'NEGATIF')),
 'changement de poids':         col(lambda p, c: float(bool(p['ext']['poidsConditionMonteChange']))),
 'corde, plat ((n−1)/(N−1))':   col(lambda p, c: (p['ext']['placeCorde'] - 1) / max(1, c['nPartants'] - 1) if (p['ext']['placeCorde'] and c['discipline'] == 'PLAT') else 0.0),
 'recul au départ (trot)':      col(lambda p, c: float(bool(p['ext']['handicapDistance']) and trot(c) and p['ext']['handicapDistance'] > c['distance'])),
}
noms = list(E); FE = np.stack([E[n] * M for n in noms], 2); win = (Y > 0) & M
print("  constants dans le corpus (non mesurables) : supplement (0 partout), engagement (False partout), jumentPleine (False partout)")
print("  non présents dans les données lues : DATAHIPPIQUE, enjeux/masses, combinaisons PMU d'avant course")
A1, C1 = clogit(FE[g.tr], M[g.tr], Y[g.tr], l2=1e-6)
F2 = np.concatenate([g.brut[:, :, None] / 10, FE], 2); A2, C2 = clogit(F2[g.tr], M[g.tr], Y[g.tr], l2=1e-6)
F3 = np.concatenate([lpm[:, :, None], FE], 2); A3, C3 = clogit(F3[tr], M[tr], Y[tr], l2=1e-6)
print(f"  {'champ':28s} {'fréq.':>6s} {'gagne si présent':>17s} {'sinon':>7s} | seul: coef (z)   | à score IA donné: coef (z) | à cote donnée: coef (z)")
for k, n in enumerate(noms):
    x = FE[:, :, k]; pr = (x > 0) & M
    if 'corde' in n: fa, fb = float('nan'), float('nan')
    else:
        cs = np.array([pr[r].any() and (M[r] & ~pr[r]).any() for r in range(nR)]); fa = 100 * win[cs][pr[cs]].mean(); fb = 100 * win[cs][(M & ~pr)[cs]].mean()
    print(f"  {n:28s} {100*pr.sum()/M.sum():5.1f}% {fa:15.1f} % {fb:6.1f}% | {A1[k]:+.3f} ({A1[k]/np.sqrt(C1[k,k]):+5.1f}) | {A2[k+1]:+.3f} ({A2[k+1]/np.sqrt(C2[k+1,k+1]):+5.1f})          | {A3[k+1]:+.3f} ({A3[k+1]/np.sqrt(C3[k+1,k+1]):+5.1f})")
print("  seuil de Bonferroni pour 13 champs à 5 %% : |z| ≥ 2,89")
def evalue(nom, s, p, sel, ref=None):
    t = top1_course(s, M, Y)[sel]; l = ll_course(p, Y)[sel]; txt = f"    {nom:52s} 1er {100*t.mean():5.2f} %  log-loss {l.mean():.4f}"
    if ref is not None:
        d = l - ref[1]; a, b = ic_jours(d, g.jour[sel], 1000); dt = t - ref[0]; c, e = ic_jours(dt, g.jour[sel], 1000)
        txt += f"  | Δlog-loss {d.mean():+.4f} [{a:+.4f} ; {b:+.4f}]  Δ1er {100*dt.mean():+.2f} pts [{100*c:+.2f} ; {100*e:+.2f}]"
    print(txt); return t, l
print("  FORMULE S = C + λ·E, E = Σ aₖ·xₖ (aₖ estimés sur l'apprentissage, à score IA donné) — épreuve, toutes courses (%d) :" % g.te.sum())
ref = evalue("S = C (λ = 0, production)", g.brut, softmax(b0 * g.brut, M), g.te)
s2 = F2 @ A2; evalue("S = C + λE, λ et aₖ ajustés (13 champs)", s2, softmax(s2, M), g.te, ref)
sig = [k for k in range(len(noms)) if abs(A2[k + 1] / np.sqrt(C2[k + 1, k + 1])) >= 2.89]
if sig:
    F2s = np.concatenate([g.brut[:, :, None] / 10, FE[:, :, sig]], 2); As, _ = clogit(F2s[g.tr], M[g.tr], Y[g.tr], l2=1e-6); ss = F2s @ As
    evalue("idem, champs |z| ≥ 2,89 seulement : " + ", ".join(noms[k].split(' (')[0] for k in sig), ss, softmax(ss, M), g.te, ref)
print("  même question À COTE DONNÉE — épreuve à cote admissible (%d) :" % te.sum())
gm = beta_softmax(lpm[tr], M[tr], Y[tr]); refm = evalue("marché seul", lpm, softmax(gm * lpm, M), te)
s3 = F3 @ A3; evalue("marché + 13 champs externes", s3, softmax(s3, M), te, refm)
print("  ordre de grandeur : coefficient a en unités de logit ; l'équivalent en points de score IA est a / β = a / %.4f (ex. a = 0,30 ↔ %.1f points)" % (b0, 0.30 / b0))

# ───────────────────────── E. probabilités ─────────────────────────
print("\n=== E. PROBABILITÉS")
sm = np.where(M, pmk, 0).sum(1); print("  somme des 1/cote de référence par course : médiane %.3f (quantiles 5–95 %% : %.3f – %.3f) → 1/cote n'est PAS une probabilité ; retour théorique moyen 1/Σ = %.1f %%" % (np.median(sm[g.adm]), *np.percentile(sm[g.adm], [5, 95]), 100 * np.mean(1 / sm[g.adm])))
pN = softmax(lpm, M); pG = softmax(gm * lpm, M); pIA = softmax(b0 * g.brut, M)
F = np.stack([lpm, g.brut / 10], 2); thc, _ = clogit(F[tr], M[tr], Y[tr], l2=0); pC = softmax(F @ thc, M)
aff = affiche(g.brut, M)
def fiab(nom, p, sel, bins=(0, .03, .06, .10, .15, .20, .30, .45, 1.01)):
    m = M[sel]; pv = p[sel][m]; yv = win[sel][m].astype(float); ece = 0; lig = []
    for a, b in zip(bins[:-1], bins[1:]):
        s = (pv >= a) & (pv < b)
        if s.sum(): ece += s.sum() / len(pv) * abs(pv[s].mean() - yv[s].mean()); lig.append(f"[{100*a:.0f};{100*b:.0f}[ {100*pv[s].mean():4.1f}→{100*yv[s].mean():4.1f} (n={int(s.sum())})")
    br = ((pv - yv) ** 2).mean(); print(f"  {nom:40s} ECE {100*ece:.2f} pts  Brier {br:.5f}  log-loss/course {ll_course(p, Y)[sel].mean():.4f}\n      prévu→observé (%) : " + " ; ".join(lig))
print("  Fiabilité sur l'ÉPREUVE à cote admissible (paramètres ajustés sur l'apprentissage) :")
fiab("score affiché / 100 (lecture naïve)", aff / 100, te)
fiab("IA : softmax(β·score brut)", pIA, te); fiab("marché : (1/cote) normalisé", pN, te); fiab("marché : (1/cote)^γ normalisé, γ=%.3f" % gm, pG, te); fiab("marché + score IA", pC, te)
print("  Biais favori/outsider et rendement réel (1 € Simple Gagnant, dividendes officiels, toutes courses à cote admissible) :")
for a, b in ((1, 2), (2, 3), (3, 5), (5, 8), (8, 12), (12, 20), (20, 40), (40, 999)):
    rs, js, pv = [], [], []
    for r in np.where(g.adm)[0]:
        for i, p in enumerate(J[r]['_ordre']):
            if a <= cote[r, i] < b: rs.append(J[r]['div']['SG'].get(str(p['num']), 0.0) - 1); js.append(g.jour[r]); pv.append(pN[r, i])
    rs, js = np.array(rs), np.array(js); lo, hi = ic_jours(rs, js, 500)
    print(f"    cote [{a:3d};{b:3d}[ n={len(rs):5d}  p marché {100*np.mean(pv):5.1f} %  gagne {100*(rs > -1).mean():5.1f} %  ROI {100*rs.mean():+6.1f} % [{100*lo:+6.1f} ; {100*hi:+6.1f}]")
# probabilité de PAIEMENT au Simple Placé
def harville(p, k, d=1.0):
    q = p ** d; q = q / q.sum(); P = p.copy()
    if k >= 2:
        P = P + q * ((p / (1 - q)).sum() - p / (1 - q)) if d == 1.0 else P + np.array([sum(p[j] * q[i] / (1 - q[j]) for j in range(len(p)) if j != i) for i in range(len(p))])
    if k >= 3 and d == 1.0:
        A = np.outer(p, p) / (1 - p)[:, None]; D = np.clip(1 - p[:, None] - p[None, :], 1e-12, None); T = A / D; np.fill_diagonal(T, 0); P = P + p * (T.sum() - T.sum(1) - T.sum(0))
    return np.clip(P, 0, 1)
kp = np.where(g.ins >= 8, 3, np.where(g.ins >= 4, 2, 0)); paye = np.zeros((nR, nm), bool)
for r, c in enumerate(J):
    for i, p in enumerate(c['_ordre']): paye[r, i] = str(p['num']) in c['div']['SP']
def place_prob(pw):
    out = np.zeros((nR, nm))
    for r in range(nR):
        if kp[r]: out[r, M[r]] = harville(pw[r, M[r]], kp[r])
    return out
print("  Probabilité de PAIEMENT au Simple Placé (2 places de 4 à 7 inscrits, 3 à partir de 8), modèle de Harville, épreuve à cote admissible :")
for nom, pw in (("depuis le marché (1/cote)^γ", pG), ("depuis l'IA softmax", pIA)):
    pp = place_prob(pw); m = M[te]; pv = pp[te][m]; yv = paye[te][m].astype(float); lig = []; ece = 0
    for a, b in ((0, .1), (.1, .2), (.2, .35), (.35, .5), (.5, .7), (.7, 1.01)):
        s = (pv >= a) & (pv < b)
        if s.sum(): ece += s.sum() / len(pv) * abs(pv[s].mean() - yv[s].mean()); lig.append(f"[{100*a:.0f};{100*b:.0f}[ {100*pv[s].mean():4.1f}→{100*yv[s].mean():4.1f} (n={int(s.sum())})")
    print(f"    {nom:30s} ECE {100*ece:.2f} pts ; prévu→payé (%) : " + " ; ".join(lig))
pp = place_prob(pG); s0 = g.brut; fav = np.argsort(-np.where(M, s0, -1e18), 1)[:, 0]; ar = np.arange(nR)
print("  PAIEMENT ≠ BÉNÉFICE — favori de l'IA, 1 € par pari, dividendes officiels, toutes courses (%d) :" % nR)
dsg = np.array([J[r]['div']['SG'].get(str(g.num[r, fav[r]]), 0.0) for r in range(nR)]); dsp = np.array([J[r]['div']['SP'].get(str(g.num[r, fav[r]]), 0.0) for r in range(nR)])
def lig(nom, ret, mise):
    net = ret - mise; a, b = ic_jours(net / mise, g.jour, 1000); print(f"    {nom:38s} payé {100*(ret > 0).mean():5.1f} %  bénéfice net > 0 : {100*(net > 1e-9).mean():5.1f} %  retour moyen {100*ret.mean()/mise:5.1f} %  ROI {100*net.mean()/mise:+6.1f} % [{100*a:+6.1f} ; {100*b:+6.1f}]")
lig("Simple Gagnant", dsg, 1.0); lig("Simple Placé", dsp, 1.0); lig("Gagnant+Placé (1 € + 1 €)", dsg + dsp, 2.0)
pl = dsp[dsp > 0]; print("    dividendes Simple Placé du favori IA quand il est payé : médiane %.2f ; ≤ 1,10 : %.1f %% ; ≤ 1,50 : %.1f %% ; placé SANS gagner en Gagnant+Placé → retour < mise dans %.1f %% des cas" % (np.median(pl), 100 * (pl <= 1.10).mean(), 100 * (pl <= 1.50).mean(), 100 * (dsp[(dsp > 0) & (dsg == 0)] < 2.0).mean()))
okd = g.adm & (dsg > 0); cr = cote[ar, fav]; print("  ESPÉRANCE : dividende final / cote de référence du gagnant (favori IA gagnant, n=%d) : médiane %.3f ; quantiles 10–90 %% : %.2f – %.2f → la cote lue à T−30 n'est pas le prix payé" % (okd.sum(), np.median(dsg[okd] / cr[okd]), *np.percentile(dsg[okd] / cr[okd], [10, 90])))
ev = pC * np.where(np.isnan(g.cref), 0, g.cref) - 1
for seuil in (0.0, 0.10, 0.25):
    rs, js = [], []
    for r in np.where(te)[0]:
        for i, p in enumerate(J[r]['_ordre']):
            if ev[r, i] > seuil: rs.append(J[r]['div']['SG'].get(str(p['num']), 0.0) - 1); js.append(g.jour[r])
    rs, js = np.array(rs), np.array(js)
    if len(rs) > 30: lo, hi = ic_jours(rs, js, 1000); print(f"    paris à espérance estimée p·cote − 1 > {seuil:.2f} (p = marché + IA) : n={len(rs)}  ROI réel {100*rs.mean():+.1f} % [{100*lo:+.1f} ; {100*hi:+.1f}]")
    else: print(f"    paris à espérance estimée > {seuil:.2f} : n={len(rs)} (trop peu)")

# ───────────────────────── F. Laboratoire ─────────────────────────
print("\n=== F. VALIDITÉ STATISTIQUE DU LABORATOIRE")
t0 = top1_course(g.brut, M, Y); k3 = topk_place(g.brut, M, g.place)
print("  « TOP3 » (part des 3 premiers de l'IA dans les 3 premières places) selon la taille du champ — IA | hasard (3/N) :")
for nom, s in (("≤6", g.N <= 6), ("7–9", (g.N >= 7) & (g.N <= 9)), ("10–12", (g.N >= 10) & (g.N <= 12)), ("13–15", (g.N >= 13) & (g.N <= 15)), ("≥16", g.N >= 16)):
    print(f"    {nom:6s} n={int(s.sum()):4d}  IA {100*k3[s].mean():5.1f} %  hasard {100*np.mean(3/g.N[s]):5.1f} %  rapport {k3[s].mean()/np.mean(3/g.N[s]):.2f}  | 1er=gagnant IA {100*t0[s].mean():5.1f} %  hasard {100*np.mean(1/g.N[s]):5.1f} %")
rng = np.random.default_rng(7)
def top1w(mult, idx): return top1_course(np.einsum('rnk,rk->rn', X[idx], g.W[idx] * mult), M[idx], Y[idx])
print("  Dispersion d'une mesure du taux « 1er = gagnant » selon la fenêtre (blocs consécutifs tirés dans le corpus) :")
for n in (50, 100, 250, 600):
    v = [t0[a:a + n].mean() for a in rng.integers(0, nR - n, 400)]; print(f"    fenêtre de {n:3d} courses : écart-type {100*np.std(v):.2f} pts ; intervalle à 95 % ± {196*np.std(v):.1f} pts")
print("  Comparaison APPARIÉE de deux réglages : part des courses où le 1er change (d) et effectif nécessaire pour établir un écart Δ (80 % de puissance, 5 % bilatéral, N ≈ 7,85·d/Δ²) :")
for d in (0.05, 0.10, 0.25):
    print(f"    d = {100*d:.0f} % : " + " ; ".join(f"Δ = {D} pt → {int(7.85 * d / (D/100)**2):6d} courses" for D in (1, 2, 5)))
dd = top1w(np.where(np.arange(19) == K['forme'], 0.0, 1.0), np.arange(nR)) - t0; iid = dd.std() / np.sqrt(nR); a, b = ic_jours(dd, g.jour, 2000); print("    exemple mesuré (forme × 0) : d = %.1f %% ; Δ = %+.2f pt ; erreur type indépendante %.2f pt ; par journées %.2f pt (facteur %.2f)" % (100 * (dd != 0).mean(), 100 * dd.mean(), 100 * iid, 100 * (b - a) / 3.92, (b - a) / 3.92 / iid))
print("  SURAPPRENTISSAGE : on tire 20 réglages au hasard (19 multiplicateurs dans [0,5 ; 1,5]), on garde le meilleur sur la fenêtre, on le mesure sur l'épreuve (300 répétitions) :")
ite = np.where(g.te)[0]; itr = np.where(g.tr)[0]; base_te = t0[ite].mean()
for n in (50, 100, 250, 600):
    gi, go = [], []
    for _ in range(300):
        a = rng.integers(0, len(itr) - n); idx = itr[a:a + n]; b_in = t0[idx].mean(); best, bm = -1, None
        for _ in range(20):
            m = rng.uniform(0.5, 1.5, 19); v = top1w(m, idx).mean()
            if v > best: best, bm = v, m
        gi.append(best - b_in); go.append(top1w(bm, ite).mean() - base_te)
    print(f"    fenêtre {n:3d} courses : gain APPARENT du réglage retenu {100*np.mean(gi):+.2f} pts ; gain RÉEL hors fenêtre {100*np.mean(go):+.2f} pts ; réglages retenus qui dégradent hors fenêtre : {100*np.mean(np.array(go) < 0):.0f} %")

# ───────────────────────── B. égalités et arrondis ─────────────────────────
print("\n=== B. FORMULE S = B + (C − B) + λE : égalités exactes de C et arrondis")
neg = 0; ntie = 0; nflip = 0; ncourses = 0
for r in range(nR):
    v = g.brut[r, M[r]]; u, cnt = np.unique(v, return_counts=True)
    if (cnt > 1).any():
        ncourses += 1
        for val in u[cnt > 1]:
            idx = np.where(v == val)[0]; ntie += len(idx)
            B = rng.uniform(20, 90, len(idx)); S = B + (val - B)     # B différents (scores de T₀ différents), même C(t)
            if len(np.unique(S)) > 1: nflip += 1
print("  courses avec au moins deux partants de score brut C STRICTEMENT égal : %d / %d (%d partants concernés)" % (ncourses, nR, ntie))
print("  groupes d'ex æquo dont S = B + (C − B) n'est plus égal après arrondi (B tirés entre 20 et 90) : %d ; l'ordre entre eux dépend alors de l'erreur d'arrondi (~1e-14) et non d'une règle" % nflip)
sb = -np.sort(-np.where(M, g.brut, -1e18), 1); print("  plus petit écart NON NUL entre deux rangs consécutifs, toutes courses : %.3e (à comparer à 1,4e-14 : aucun classement d'écart non nul ne peut être inversé par l'arrondi)" % np.min([np.diff(-sb[r, :g.N[r]])[np.diff(-sb[r, :g.N[r]]) > 0].min() for r in range(nR) if (np.diff(-sb[r, :g.N[r]]) > 0).any()]))
