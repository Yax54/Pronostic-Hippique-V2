#!/usr/bin/env python3
"""f30 — CALIBRATION ET SEPT SEUILS DÉCISIONNELS (priorité 2).

Tout paramètre est estimé sur X1 (01/10 → 14/12/2026) HORS ÉCHANTILLON (validation croisée par blocs de journées) et
appliqué FIGÉ à X0 (01/08 → 30/09/2026, période indépendante). Aucune valeur n'est choisie sur X0.

Quatre grandeurs, jamais confondues :
  S   score IA (note)                       p   probabilité de VICTOIRE = softmax(β·S)
  P_B probabilité de RÉUSSITE du pari B     ROI rendement réel aux dividendes OFFICIELS
Les paris à plusieurs chevaux ne sont PAS déduits de p par une formule admise sans preuve : le modèle de Plackett-Luce
(Harville) est simulé, CONFRONTÉ aux fréquences observées, puis corrigé par un recalage logistique à 2 paramètres mesuré."""
import sys, json, os, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from f_lib import *
X1 = charger('X1'); X0 = charger('X0'); r1, r0 = Rejeu(X1), Rejeu(X0)
def sc(g, W): return np.einsum('rnk,rk->rn', g.Xm, W)
lg = lambda p: np.log(np.clip(p, 1e-4, 1 - 1e-4) / (1 - np.clip(p, 1e-4, 1 - 1e-4)))

# ── 1. scores ──────────────────────────────────────────────────────────────────────────────────────────────────────────
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); w1 = poids_de(th1)
pli = (X1.jour * 5) // (X1.jour.max() + 1); sCV = np.zeros((X1.nR, X1.nm))
for f in range(5):
    t = pli == f; sCV[t] = X1.Xm[t] @ poids_de(estimer(X1.Xm[~t] / 10, X1.M[~t], X1.Y[~t], 1e-2))
b_in = beta_softmax(sc(X1, np.tile(w1, (X1.nR, 1))), X1.M, X1.Y); b_cv = beta_softmax(sCV, X1.M, X1.Y)
sV0 = sc(X0, np.tile(w1, (X0.nR, 1))); sA1 = sc(X1, r1.actuelle(True)[0]); sA0 = sc(X0, r0.actuelle(True)[0])
bA = beta_softmax(sA1, X1.M, X1.Y)
print("=== 1. TEMPÉRATURE β de la probabilité de victoire p = softmax(β·S), S = score aux poids V6 projetés")
print("  β estimé DANS l'échantillon (X1, poids estimés sur les mêmes courses) : %.4f   ← optimiste par construction" % b_in)
print("  β estimé HORS échantillon (X1, validation croisée 5 blocs de journées) : %.4f   ← valeur à retenir" % b_cv)
b_x0 = beta_softmax(sV0, X0.M, X0.Y); print("  β qui aurait été optimal sur X0 (connu après coup, NON utilisé)          : %.4f" % b_x0)
def calib(g, s, beta, nom):
    p = softmax(beta * s, g.M); fav = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')[:, 0]; pf = p[g.ar, fav]; y = (g.Y[g.ar, fav] > 0); t = []
    for a, b, lab in ((0, 7, "≤7"), (8, 12, "8-12"), (13, 99, "≥13")):
        k = (g.N >= a) & (g.N <= b); t.append("%s %.1f→%.1f" % (lab, 100 * pf[k].mean(), 100 * y[k].mean()))
    print("  %-44s log-loss %.4f ECE %.2f pt | 1er : prévu %.1f %% observé %.1f %% | par champ prévu→observé : %s" % (nom, ll_course(p, g.Y).mean(), 100 * ece(p, g.Y, g.M, np.ones(g.nR, bool)), 100 * pf.mean(), 100 * y.mean(), " ; ".join(t)))
    return p
calib(X0, sV0, b_in, "X0, β dans l'échantillon %.4f" % b_in); p0 = calib(X0, sV0, b_cv, "X0, β hors échantillon %.4f" % b_cv); calib(X0, sV0, b_x0, "X0, β optimal a posteriori %.4f" % b_x0)
p1 = softmax(b_cv * sCV, X1.M)
d = ll_course(softmax(b_cv * sV0, X0.M), X0.Y) - ll_course(softmax(b_in * sV0, X0.M), X0.Y); lo, hi = ic_jours(d, X0.jour, 2000)
print("  Δlog-loss sur X0 (β hors échantillon − β dans l'échantillon) : %+.4f [%+.4f ; %+.4f]%s" % (d.mean(), lo, hi, '*' if lo > 0 or hi < 0 else ''))

# ── 2. événements observés et probabilités de Plackett-Luce ────────────────────────────────────────────────────────────
def rapports(g):
    out = []
    for c in g.J:
        d = {'CG': {}, 'CP': {}, 'TR': {}}; f = "%s/rapports/%s_rapports.json" % (g.R, c['key'])
        if os.path.exists(f):
            for b in json.load(open(f)):
                t = {'E_COUPLE_GAGNANT': 'CG', 'E_COUPLE_PLACE': 'CP', 'E_TRIO': 'TR'}.get(b.get('typePari'))
                if not t or b.get('rembourse'): continue
                for r in b.get('rapports', []):
                    if 'NP' in (r.get('libelle') or '') or 'Rembours' in (r.get('libelle') or ''): continue
                    try: d[t][frozenset(int(x) for x in r['combinaison'].split('-'))] = r['dividendePourUnEuro'] / 100.0
                    except Exception: pass
        out.append(d)
    return out
EV = ['SG', 'SP', 'CG', 'CP', 'T3', 'T3x', 'Q4']
def evenements(g, rj, s, p, D=3000, seed=7):
    """Rend, par course : événements OBSERVÉS, probabilités PL simulées, retours officiels (mise incluse ; nan si pari non offert)."""
    nR = g.nR; rng = np.random.default_rng(seed); rap = rapports(g); o = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')
    obs = {e: np.zeros(nR, bool) for e in EV}; pl = {e: np.zeros(nR) for e in EV}; ret = {e: np.full(nR, np.nan) for e in ('SG', 'SP', 'GP', 'CG', 'CP', 'TR')}
    for r in range(nR):
        n = int(g.N[r]); idx = o[r, :min(4, n)]; rgr = rj.rg[r]; nums = g.num[r]; c = g.J[r]; kpl = 3 if g.ins[r] >= 8 else 2 if g.ins[r] >= 4 else 0
        i1 = idx[0]; dv = c['div']
        obs['SG'][r] = rgr[i1] == 1; obs['SP'][r] = str(nums[i1]) in dv['SP']
        if dv['SG']: ret['SG'][r] = dv['SG'].get(str(nums[i1]), 0.0)
        if dv['SP']: ret['SP'][r] = dv['SP'].get(str(nums[i1]), 0.0)
        if dv['SG'] and dv['SP']: ret['GP'][r] = (ret['SG'][r] + ret['SP'][r]) / 2
        lp = np.log(np.clip(p[r, g.M[r]], 1e-12, 1)); cols = np.where(g.M[r])[0]; loc = {int(cc): k for k, cc in enumerate(cols)}
        pos = np.argsort(np.argsort(-(lp[None, :] + rng.gumbel(size=(D, len(lp)))), 1), 1)
        a = pos[:, loc[int(i1)]]; pl['SG'][r] = (a == 0).mean(); pl['SP'][r] = (a < kpl).mean() if kpl else 0.0
        if n >= 2:
            i2 = idx[1]; b = pos[:, loc[int(i2)]]
            obs['CG'][r] = (1 <= rgr[i1] <= 2) and (1 <= rgr[i2] <= 2); obs['CP'][r] = (1 <= rgr[i1] <= 3) and (1 <= rgr[i2] <= 3)
            pl['CG'][r] = ((a < 2) & (b < 2)).mean(); pl['CP'][r] = ((a < 3) & (b < 3)).mean(); pr = frozenset((int(nums[i1]), int(nums[i2])))
            if rap[r]['CG']: ret['CG'][r] = rap[r]['CG'].get(pr, 0.0)
            if rap[r]['CP']: ret['CP'][r] = rap[r]['CP'].get(pr, 0.0)
        if n >= 3:
            i3 = idx[2]; k3 = sum(1 <= rgr[i] <= 3 for i in idx[:3]); c3 = (a < 3).astype(int) + (b < 3) + (pos[:, loc[int(i3)]] < 3)
            obs['T3'][r] = k3 >= 2; obs['T3x'][r] = k3 == 3; pl['T3'][r] = (c3 >= 2).mean(); pl['T3x'][r] = (c3 == 3).mean()
            if rap[r]['TR']: ret['TR'][r] = rap[r]['TR'].get(frozenset(int(nums[i]) for i in idx[:3]), 0.0)
        if n >= 4:
            k4 = sum(1 <= rgr[i] <= 4 for i in idx[:4]); c4 = sum((pos[:, loc[int(i)]] < 4).astype(int) for i in idx[:4]); obs['Q4'][r] = k4 >= 3; pl['Q4'][r] = (c4 >= 3).mean()
    return obs, pl, ret, o
o1, q1, t1, ord1 = evenements(X1, r1, sCV, p1); o0, q0, t0, ord0 = evenements(X0, r0, sV0, p0)
def recal(q, y):
    """Recalage logistique : logit(P) = a + b·logit(q). Deux paramètres, Newton."""
    x = lg(q); a, b = 0.0, 1.0
    for _ in range(50):
        z = a + b * x; pr = 1 / (1 + np.exp(-z)); w = pr * (1 - pr); g0 = (y - pr).sum(); g1 = ((y - pr) * x).sum(); H = np.array([[w.sum(), (w * x).sum()], [(w * x).sum(), (w * x * x).sum()]])
        st = np.linalg.solve(H + 1e-9 * np.eye(2), [g0, g1]); a += st[0]; b += st[1]
        if abs(st).max() < 1e-10: break
    return a, b
def ece2(pr, y, nb=10):
    o = np.argsort(pr); e = 0.0
    for ch in np.array_split(o, nb): e += len(ch) / len(pr) * abs(pr[ch].mean() - y[ch].mean())
    return e
LIB = {'SG': "Simple Gagnant : le 1er IA gagne", 'SP': "Simple Placé / Gagnant+Placé : le 1er IA est PAYÉ au Placé (dividende officiel)", 'CG': "Couplé Gagnant : les 2 premiers IA aux 2 premières places",
       'CP': "Couplé Placé : les 2 premiers IA dans les 3 premiers", 'T3': "Tiercé, critère de l'application : ≥ 2 des 3 premiers IA dans les 3 premiers", 'T3x': "Trio/Tiercé désordre RÉEL : les 3 premiers IA dans les 3 premiers",
       'Q4': "Quarté+, critère de l'application : ≥ 3 des 4 premiers IA dans les 4 premiers"}
print("\n=== 2. LE MODÈLE DE PLACKETT-LUCE (Harville) EST-IL JUSTIFIÉ ? — probabilité simulée contre fréquence observée")
print("  recalage logit(P) = a + b·logit(P_PL) estimé sur X1 hors échantillon ; (a, b) = (0, 1) signifierait un modèle exact")
PAR = {}; C0 = {}; C1 = {}
for e in EV:
    ok1 = X1.N >= (4 if e == 'Q4' else 3 if e in ('T3', 'T3x') else 2 if e in ('CG', 'CP') else 1); ok0 = X0.N >= (4 if e == 'Q4' else 3 if e in ('T3', 'T3x') else 2 if e in ('CG', 'CP') else 1)
    if e == 'SP': ok1 = ok1 & (X1.ins >= 4); ok0 = ok0 & (X0.ins >= 4)
    a, b = recal(q1[e][ok1], o1[e][ok1].astype(float)); PAR[e] = (a, b)
    C1[e] = np.where(ok1, 1 / (1 + np.exp(-(a + b * lg(q1[e])))), 0.0); C0[e] = np.where(ok0, 1 / (1 + np.exp(-(a + b * lg(q0[e])))), 0.0)
    print("  %-78s a=%+.3f b=%.3f | X0 : observé %.1f %% ; PL brut prévu %.1f %% (ECE %.2f pt) ; recalé prévu %.1f %% (ECE %.2f pt)" %
          (LIB[e][:78], a, b, 100 * o0[e][ok0].mean(), 100 * q0[e][ok0].mean(), 100 * ece2(q0[e][ok0], o0[e][ok0]), 100 * C0[e][ok0].mean(), 100 * ece2(C0[e][ok0], o0[e][ok0])))
    dec = np.array_split(np.argsort(C0[e][ok0]), 5); print("        X0 par quintile de P recalée, prévu→observé (%) : " + " ; ".join("%.1f→%.1f" % (100 * C0[e][ok0][ch].mean(), 100 * o0[e][ok0][ch].mean()) for ch in dec))

# ── 3. règles actuelles (marginales, seuils par défaut) contre règles proposées à COUVERTURE IDENTIQUE ─────────────────
def regles_actuelles(g, s):
    aff = affiche(s, g.M); o = np.argsort(-np.where(g.M, aff, -1e18), 1, kind='stable'); a1 = aff[g.ar, o[:, 0]]; a2 = np.where(g.N >= 2, aff[g.ar, o[:, 1]], 0.0)
    cote = g.cref[g.ar, o[:, 0]]; cc = ~np.isnan(cote) & (cote > 0) & (cote < 99); eq = (np.abs(a1 - a2) <= 15) & (a1 >= 60) & (a2 >= 50)
    return {'SG': cc & (a1 >= 80) & (cote <= 8), 'GP': cc & (a1 >= 50), 'SP': a1 >= 65, 'CG': eq & (a1 >= 75), 'CP': eq & (a1 >= 60), 'T3': a1 >= 35}, a1
R1, a11 = regles_actuelles(X1, sA1); R0, a10 = regles_actuelles(X0, sA0)
oA1, _, tA1, _ = evenements(X1, r1, sA1, softmax(bA * sA1, X1.M), D=1); oA0, _, tA0, _ = evenements(X0, r0, sA0, softmax(bA * sA0, X0.M), D=1)
TYPES = [('SG', 'SG', 'SG', 'Simple Gagnant', 30, "score ≥ 80 et cote ≤ 8"), ('GP', 'SP', 'GP', 'Gagnant+Placé', 35, "score ≥ 50, cote connue"), ('SP', 'SP', 'SP', 'Simple Placé', 50, "score ≥ 65"),
         ('CG', 'CG', 'CG', 'Couplé Gagnant', 35, "équilibre et score ≥ 75"), ('CP', 'CP', 'CP', 'Couplé Placé', 45, "équilibre et score ≥ 60"), ('T3', 'T3', 'TR', 'Tiercé', 40, "score ≥ 35")]
def taux(sel, y): return 100 * y[sel].mean() if sel.any() else float('nan')
def roi(sel, ret):
    k = sel & ~np.isnan(ret); return (100 * (ret[k].mean() - 1), int(k.sum())) if k.any() else (float('nan'), 0)
def ic_diff(g, selA, yA, selB, yB, B=2000, seed=1):
    rng = np.random.default_rng(seed); js = np.unique(g.jour); idx = [np.where(g.jour == j)[0] for j in js]; v = []
    for _ in range(B):
        t = np.concatenate([idx[i] for i in rng.integers(0, len(js), len(js))]); a = yA[t][selA[t]]; b = yB[t][selB[t]]
        if len(a) and len(b): v.append(100 * (b.mean() - a.mean()))
    return np.percentile(v, [2.5, 97.5])
print("\n=== 3. SEUILS : règle ACTUELLE (score affiché du 1er, seuils par défaut) contre règle PROPOSÉE (P_B recalée ≥ τ_B), à COUVERTURE IDENTIQUE")
print("  τ_B est fixé sur X1 de sorte que la règle proposée retienne LA MÊME PART de courses que la règle actuelle sur X1 ; il est appliqué FIGÉ à X0.")
print("  actuel = apprentissage actuel (préquentiel) + score affiché ; proposé = poids V6 (figés de X1 sur X0) + probabilité recalée. Réussite = critère de l'application.")
REC = {}
for t, e, rk, nom, cible, regle in TYPES:
    cov1 = R1[t].mean(); tau = np.quantile(C1[e], 1 - cov1) if 0 < cov1 < 1 else (0.0 if cov1 >= 1 else 1.0); n1 = C1[e] >= tau; n0 = C0[e] >= tau
    ra, na = roi(R0[t], tA0[rk]); rn, nn = roi(n0, t0[rk]); lo, hi = ic_diff(X0, R0[t], oA0[e].astype(float), n0, o0[e].astype(float))
    REC[t] = dict(tau=tau, cible=taux(n1, o1[e]), cov=cov1)
    print("  %-15s cible actuelle %2d %% | règle actuelle (%s)" % (nom, cible, regle))
    print("      X1 : actuelle %5.1f %% des courses, réussite %5.1f %% | proposée τ=%.3f : %5.1f %% des courses, réussite %5.1f %%" % (100 * cov1, taux(R1[t], oA1[e]), tau, 100 * n1.mean(), taux(n1, o1[e])))
    print("      X0 : actuelle %5.1f %% des courses, réussite %5.1f %%, ROI officiel %+6.1f %% (n=%d) | proposée %5.1f %% des courses, réussite %5.1f %%, ROI officiel %+6.1f %% (n=%d) | Δréussite %+.1f pts [%+.1f ; %+.1f]%s" %
          (100 * R0[t].mean(), taux(R0[t], oA0[e]), ra, na, 100 * n0.mean(), taux(n0, o0[e]), rn, nn, taux(n0, o0[e]) - taux(R0[t], oA0[e]), lo, hi, '*' if lo > 0 or hi < 0 else ''))

print("\n=== 4. OBJECTIFS DE RÉUSSITE RÉALISTES — règle proposée, seuil τ fixé sur X1 pour retenir c % des courses, appliqué figé à X0")
print("  lecture : « c % → taux de réussite observé sur X0 [dividende officiel moyen quand payé ; ROI officiel] »")
for t, e, rk, nom, cible, regle in TYPES + [('Q4', 'Q4', None, 'Quarté+', 35, "seuilQuarte SANS effet décisionnel (BL1-A15)")]:
    ligne_ = []
    for c in (1.0, .75, .50, .25, .10):
        tau = np.quantile(C1[e], 1 - c) if c < 1 else 0.0; s0 = (C0[e] >= tau) & (C0[e] > 0)
        if rk is None: ligne_.append("%3.0f %% → %.1f %%" % (100 * c, taux(s0, o0[e])))
        else:
            k = s0 & ~np.isnan(t0[rk]); pay = k & (t0[rk] > 0); ligne_.append("%3.0f %% → %.1f %% [%.2f ; %+.0f %%]" % (100 * c, taux(s0, o0[e]), t0[rk][pay].mean() if pay.any() else float('nan'), 100 * (t0[rk][k].mean() - 1) if k.any() else float('nan')))
    # cible actuelle : atteignable ? (au moins 100 courses de X1 retenues : erreur-type ≤ 5 points)
    oo = np.argsort(-C1[e]); cum = np.cumsum(o1[e][oo]) / np.arange(1, X1.nR + 1); ok = np.where((np.arange(1, X1.nR + 1) >= 100) & (100 * cum >= cible))[0]
    if len(ok):
        kmax = ok.max(); tau_c = C1[e][oo][kmax]; s0 = C0[e] >= tau_c; att = "ATTEIGNABLE : τ=%.3f retient %.1f %% des courses de X1 ; sur X0 : %.1f %% des courses, réussite %.1f %%" % (tau_c, 100 * (kmax + 1) / X1.nR, 100 * s0.mean(), taux(s0, o0[e]))
    else: att = "HORS D'ATTEINTE sur X1 (aucun seuil retenant ≥ 100 courses n'atteint %d %%) ; maximum observé avec ≥ 100 courses : %.1f %%" % (cible, 100 * cum[99:].max())
    print("  %-15s %s\n      cible actuelle %d %% : %s" % (nom, " | ".join(ligne_), cible, att))

print("\n=== 5. PARAMÈTRES NUMÉRIQUES À REPRENDRE (tous estimés sur X1 hors échantillon)")
print("  β = %.4f (probabilité de victoire) ; domaine de validité : poids V6 projetés, notes 0-100, champs de 4 à 20 partants" % b_cv)
for e in EV: print("  recalage %-4s a = %+.4f  b = %.4f" % (e, PAR[e][0], PAR[e][1]))
for t, e, rk, nom, cible, regle in TYPES: print("  %-15s seuil τ = %.3f (probabilité recalée minimale) ; taux de réussite attendu à ce seuil (X1) = %.1f %% ; part de courses retenues = %.1f %%" % (nom, REC[t]['tau'], REC[t]['cible'], 100 * REC[t]['cov']))
json.dump(dict(beta=float(b_cv), recalage={e: [float(PAR[e][0]), float(PAR[e][1])] for e in EV}, seuils={t: {k: float(v) for k, v in REC[t].items()} for t in REC}, poids={c: float(w1[k]) for k, c in enumerate(CR)}, theta={c: float(th1[k]) for k, c in enumerate(CR)}),
          open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/parametres_recommandes.json", "w"), indent=1, ensure_ascii=False)

print("\n=== 6. RENDEMENT OFFICIEL DES SÉLECTIONS LES PLUS STRICTES sur X0 — IC 95 % par journées (un ROI ponctuel positif sans intervalle ne prouve rien)")
for t, e, rk, nom, cible, regle in TYPES:
    cells = []
    for c in (.50, .25, .10):
        tau = np.quantile(C1[e], 1 - c); k = (C0[e] >= tau) & ~np.isnan(t0[rk]); v = t0[rk] - 1.0; lo, hi = ic_jours(v[k], X0.jour[k], 2000)
        cells.append("%2.0f %% : n=%4d ROI %+6.1f %% [%+6.1f ; %+6.1f]%s" % (100 * c, k.sum(), 100 * v[k].mean(), 100 * lo, 100 * hi, ' ← IC > 0' if lo > 0 else ''))
    print("  %-15s %s" % (nom, " | ".join(cells)))

print("\n=== 7. LA VARIABLE DE DÉCISION, ISOLÉE DU CHANGEMENT DE POIDS — seuil fixé sur X1 pour retenir c % des courses, appliqué FIGÉ à X0")
print("  une variable de décision utile doit faire MONTER le taux de réussite quand on devient plus sélectif")
def prem(g, s, beta):
    o = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')[:, 0]; return softmax(beta * s, g.M)[g.ar, o]
VARS = [("PRODUCTION : apprentissage actuel, score AFFICHÉ du 1er", a11, a10, oA0), ("apprentissage actuel, PROBABILITÉ du 1er (β=%.4f)" % bA, prem(X1, sA1, bA), prem(X0, sA0, bA), oA0),
        ("poids V6, score AFFICHÉ du 1er", affiche(sCV, X1.M)[X1.ar, ord1[:, 0]], affiche(sV0, X0.M)[X0.ar, ord0[:, 0]], o0), ("PROPOSÉ : poids V6, PROBABILITÉ du 1er (β=%.4f)" % b_cv, prem(X1, sCV, b_cv), prem(X0, sV0, b_cv), o0)]
for e, lib in (('SG', "le 1er GAGNE"), ('SP', "le 1er est PAYÉ au Simple Placé")):
    print("  — %s" % lib)
    for nom, v1_, v0_, ob in VARS:
        cells = []
        for c in (1, .75, .5, .25, .10):
            tau = np.quantile(v1_, 1 - c) if c < 1 else -1e9; s = v0_ >= tau; cells.append("%3.0f %% → %4.1f %% (n=%4d)" % (100 * c, taux(s, ob[e]), s.sum()))
        rho = np.corrcoef(np.argsort(np.argsort(v0_)), ob[e].astype(float))[0, 1]
        print("    %-58s %s | corrélation de rang variable/réussite %+.3f" % (nom, " ; ".join(cells), rho))

print("\n=== 8. CONTRÔLES")
wf = [poids_de(estimer(X1.Xm[pli != f] / 10, X1.M[pli != f], X1.Y[pli != f], 1e-2)) for f in range(5)]
print("  β dans l'échantillon %.6f ; hors échantillon %.6f ; écart maximal d'un poids projeté entre les 5 blocs et l'estimation complète : %.3f point (la projection dans les bornes rend les poids presque insensibles au bloc retiré)" % (b_in, b_cv, 100 * max(np.abs(w - w1).max() for w in wf)))
print("  critères au PLAFOND de leur borne après projection : " + ", ".join("%s (%.0f %%)" % (c, 100 * HI[k]) for k, c in enumerate(CR) if abs(w1[k] - HI[k]) < 1e-9) + " | au PLANCHER : " + ", ".join(c for k, c in enumerate(CR) if abs(w1[k] - LO[k]) < 1e-9))
print("  part de base / part enrichie après projection : %.1f %% / %.1f %% (borne de la part enrichie : [18 ; 40] %%)" % (100 * w1[iB].sum(), 100 * w1[iE].sum()))
I1 = information(X1.Xm / 10, X1.M, th1)
P = json.load(open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/parametres_recommandes.json"))
P.update(dict(_lisez_moi="Paramètres estimés sur X1 (01/10 → 14/12/2026, 2 746 courses, critères du moteur 89dc60b). theta = coefficients du logit conditionnel par 10 points de note (rho = 0,01, notes/10). poids = theta+ normalisés puis projetés par IaPoidsAdaptatifs.projeter. information = matrice 19x19 (ordre des criteres ci-dessous) servant d'a priori gaussien. NON ACTIVÉS : validation de l'utilisateur requise.",
              criteres=CR, beta_par_jeu_de_poids={"poids_V6_projetes": float(b_cv), "poids_par_defaut_actuels": float(beta_softmax(sc(X1, np.tile(projeter(DEF.copy()), (X1.nR, 1))), X1.M, X1.Y)), "etat_de_l_apprentissage_actuel": float(bA)},
              rho=1e-2, echelle_notes=10.0, information=[[float(x) for x in row] for row in I1], corpus=dict(X1="01/10/2026 → 14/12/2026, 2 746 courses, 33 216 partants", X0="01/08/2026 → 30/09/2026, 2 044 courses, 23 165 partants (confirmation indépendante)")))
json.dump(P, open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/parametres_recommandes.json", "w"), indent=1, ensure_ascii=False)

print("\n=== 9. LA CASCADE RÉELLE (un seul pari conseillé par course) — X0, dividendes officiels")
print("  reprise de `_cascadeBrut` (recommandation_pari_service.dart) : branches Quinté+/Quarté+ officielles, puis cascade ordinaire. La branche « classique sans")
print("  multiple » (Groupes de plat ≥ 80 000 €) n'est pas reprise : ces courses passent par la cascade ordinaire. Tiercé : dividende du Trio (même événement).")
def drapeaux(g):
    man = {m['key']: {x['typePari'] for x in m['paris']} for m in json.load(open(g.R + "/admissible/manifest.json"))}
    qi = np.array(['E_QUINTE_PLUS' in man[c['key']] for c in g.J]); qa = np.array(['E_QUARTE_PLUS' in man[c['key']] for c in g.J]) & ~qi; return qi, qa
def touches(g, rj, o, m, k):
    cnt = np.zeros(g.nR, int)
    for j in range(m):
        rgj = rj.rg[g.ar, o[:, j]]; cnt += ((g.N > j) & (rgj >= 1) & (rgj <= k))
    return cnt
def cascade(g, s, o, cond):
    aff = affiche(s, g.M); a = [np.where(g.N > j, aff[g.ar, o[:, j]], 0.0) for j in range(4)]; a1, a2, a3, a4 = a
    cote = g.cref[g.ar, o[:, 0]]; cc = ~np.isnan(cote) & (cote > 0) & (cote < 99); cote = np.nan_to_num(cote, nan=99.0); qi, qa = drapeaux(g); od = ~qi & ~qa
    eq = (np.abs(a1 - a2) <= 15) & (a1 >= 60) & (a2 >= 50)
    cs = [qi & (a1 >= 75) & (a2 >= 60) & (a3 >= 55), qi & (a1 >= 65) & (a2 >= 55), qi & (a1 >= 55) & (a2 >= 50), qi & (a1 >= 45), qi,
          qa & (a1 >= 60) & (a2 >= 50) & (a3 >= 40) & (a4 >= 35), qa & (a1 >= 55) & (a2 >= 45) & (a3 >= 35), qa & (a1 >= 45), qa,
          od & eq & cond['CG'], od & eq & cond['CP'], od & cc & cond['SG'] & (cote <= 8), od & cc & cond['SG'], od & cond['SP'], od & cc & cond['GP'], od & cond['T3']]
    lab = ['Q5', 'Q4', 'T3', 'CG', 'ABS', 'Q4', 'T3', 'CG', 'ABS', 'CG', 'CP', 'SG', 'GP', 'SP', 'GP', 'T3']
    i = np.select(cs, list(range(len(lab))), default=-1); return np.array([lab[k] if k >= 0 else 'ABS' for k in i]), a1
CIB = {'SG': 30, 'GP': 35, 'SP': 50, 'CG': 35, 'CP': 45, 'T3': 40, 'Q4': 35, 'Q5': 40}
NOMT = {'SG': 'Simple Gagnant', 'GP': 'Gagnant+Placé', 'SP': 'Simple Placé', 'CG': 'Couplé Gagnant', 'CP': 'Couplé Placé', 'T3': 'Tiercé', 'Q4': 'Quarté+', 'Q5': 'Quinté+'}
def bilan(nom, g, rj, s, o, cond, ob, rt):
    typ, a1 = cascade(g, s, o, cond)
    ev = {'SG': ob['SG'], 'GP': ob['SG'] | ob['SP'], 'SP': ob['SP'], 'CG': ob['CG'], 'CP': ob['CP'], 'T3': ob['T3'], 'Q4': touches(g, rj, o, 4, 4) >= 3, 'Q5': touches(g, rj, o, 5, 5) >= 4}
    re = {'SG': rt['SG'], 'GP': rt['GP'], 'SP': rt['SP'], 'CG': rt['CG'], 'CP': rt['CP'], 'T3': rt['TR']}
    print("  %s" % nom); tot = ok = 0
    for t in ('SG', 'GP', 'SP', 'CG', 'CP', 'T3', 'Q4', 'Q5'):
        s_ = typ == t; n = int(s_.sum())
        if not n: print("    %-15s jamais conseillé" % NOMT[t]); continue
        tot += n; ok += int(ev[t][s_].sum()); txt = "    %-15s %4d courses (%4.1f %%) ; réussite (critère de l'application) %5.1f %% pour une cible de %d %%" % (NOMT[t], n, 100 * n / g.nR, 100 * ev[t][s_].mean(), CIB[t])
        if t in re:
            k = s_ & ~np.isnan(re[t]); v = re[t] - 1.0
            if k.sum() >= 30: lo, hi = ic_jours(v[k], g.jour[k], 2000); txt += " ; PAYÉ %5.1f %% ; ROI officiel %+6.1f %% [%+6.1f ; %+6.1f] (n=%d)" % (100 * (re[t][k] > 0).mean(), 100 * v[k].mean(), 100 * lo, 100 * hi, k.sum())
        print(txt)
    print("    → un pari est conseillé dans %.1f %% des courses (abstention %.1f %%) ; réussite d'ensemble %.1f %%" % (100 * tot / g.nR, 100 * (typ == 'ABS').mean(), 100 * ok / max(tot, 1)))
    return typ
ordA0 = np.argsort(-np.where(X0.M, sA0, -1e18), 1, kind='stable'); affA = affiche(sA0, X0.M)[X0.ar, ordA0[:, 0]]
SEUILS = {'SG': 80, 'GP': 50, 'SP': 65, 'CG': 75, 'CP': 60, 'T3': 35}
bilan("PRODUCTION ACTUELLE : apprentissage actuel + score affiché + seuils par défaut (80 / 50 / 65 / 75 / 60 / 35)", X0, r0, sA0, ordA0, {t: affA >= v for t, v in SEUILS.items()}, oA0, tA0)
affV = affiche(sV0, X0.M)[X0.ar, ord0[:, 0]]
bilan("POIDS V6 SEULS : poids V6 figés + score affiché + mêmes seuils (la variable de décision n'est pas changée)", X0, r0, sV0, ord0, {t: affV >= v for t, v in SEUILS.items()}, o0, t0)
PX = {'SG': 'SG', 'GP': 'SP', 'SP': 'SP', 'CG': 'CG', 'CP': 'CP', 'T3': 'T3'}
bilan("PROPOSÉ : poids V6 figés + probabilité recalée + seuils à fréquence égale (" + " / ".join("%.3f" % REC[t]['tau'] for t in ('SG', 'GP', 'SP', 'CG', 'CP', 'T3')) + ")", X0, r0, sV0, ord0, {t: C0[PX[t]] >= REC[t]['tau'] for t in PX}, o0, t0)

print("\n=== 10. ESPÉRANCE DE RENDEMENT p·cote − 1 (cote de référence d'avant course) CONTRE RENDEMENT OFFICIEL — X0, courses à cote admissible")
print("  la question : un pari dont l'espérance CALCULÉE est positive rapporte-t-il ? (Simple Gagnant, 1 € par cheval, dividende officiel)")
RET = np.zeros((X0.nR, X0.nm))
for r, c in enumerate(X0.J):
    for i, p in enumerate(c['_ordre']): RET[r, i] = c['div']['SG'].get(str(p['num']), 0.0)
mk = X0.M & X0.adm[:, None] & ~np.isnan(X0.cref); JJ = X0.jour[:, None] * np.ones((1, X0.nm), int); pd0 = softmax(beta_softmax(sc(X1, np.tile(projeter(DEF.copy()), (X1.nR, 1))), X1.M, X1.Y) * sc(X0, np.tile(projeter(DEF.copy()), (X0.nR, 1))), X0.M)
for nom, pp in (("p = softmax(β·score), poids PAR DÉFAUT (ce que calcule aujourd'hui le diagnostic PC-21)", pd0), ("p = softmax(β·score), poids V6", p0), ("p = marché normalisé (1/cote)^γ : témoin, espérance ≤ 0 par construction", softmax(1.018 * X0.lpm, X0.M))):
    e = pp * np.nan_to_num(X0.cref, nan=0.0) - 1.0; print("  %s" % nom)
    for a, b in ((-1.01, -.5), (-.5, -.2), (-.2, 0), (0, .2), (.2, .5), (.5, 99)):
        s_ = mk & (e >= a) & (e < b)
        if s_.sum() < 30: print("    espérance calculée [%+.1f ; %+.1f[ : n=%d (trop peu)" % (a, b, s_.sum())); continue
        v = RET[s_] - 1.0; lo, hi = ic_jours(v, JJ[s_], 1000)
        print("    espérance calculée [%+.1f ; %+.1f[ : n=%5d ; p moyenne %4.1f %% ; gagne %4.1f %% ; cote moyenne %5.1f ; RENDEMENT OFFICIEL %+6.1f %% [%+6.1f ; %+6.1f]" % (a, min(b, 9.9), s_.sum(), 100 * pp[s_].mean(), 100 * (X0.Y[s_] > 0).mean(), X0.cref[s_].mean(), 100 * v.mean(), 100 * lo, 100 * hi))

print("\n=== 11. CONTRÔLE DE LA SIMULATION par ÉNUMÉRATION EXACTE du modèle de Plackett-Luce, et valeurs de référence pour les tests Dart")
def exact(p, i1, i2, i3, kpl):
    n = len(p); D = np.outer(p, p) / (1 - p)[:, None]; np.fill_diagonal(D, 0.0)
    den = 1 - p[:, None] - p[None, :]; T = D[:, :, None] * p[None, None, :] / np.where(den > 1e-12, den, 1.0)[:, :, None]
    ii = np.arange(n); T[ii, ii, :] = 0; T[ii, :, ii] = 0; T[:, ii, ii] = 0
    inS = np.zeros(n); inS[[i1, i2, i3]] = 1; nb = inS[:, None, None] + inS[None, :, None] + inS[None, None, :]
    has = lambda i: (ii[:, None, None] == i) | (ii[None, :, None] == i) | (ii[None, None, :] == i)
    sp = T[has(i1)].sum() if kpl == 3 else (p[i1] + D[:, i1].sum()) if kpl == 2 else 0.0
    return dict(SG=float(p[i1]), SP=float(sp), CG=float(D[i1, i2] + D[i2, i1]), CP=float(T[has(i1) & has(i2)].sum()), T3=float(T[nb >= 2].sum()), T3x=float(T[nb == 3].sum()))
rng = np.random.default_rng(11); ech = rng.choice(np.where(X0.N >= 4)[0], 200, replace=False); ec = {e: [] for e in ('SG', 'SP', 'CG', 'CP', 'T3', 'T3x')}; REFS = []
for r in ech:
    cols = np.where(X0.M[r])[0]; loc = {int(c): k for k, c in enumerate(cols)}; pr = p0[r, cols]; i1, i2, i3 = (loc[int(x)] for x in ord0[r, :3]); kpl = 3 if X0.ins[r] >= 8 else 2 if X0.ins[r] >= 4 else 0
    ex = exact(pr, i1, i2, i3, kpl)
    for e in ec: ec[e].append(abs(ex[e] - q0[e][r]))
    if len(REFS) < 4: REFS.append(dict(course=X0.J[r]['key'], p=[float(x) for x in pr], rangs_ia=[int(i1), int(i2), int(i3)], places_payees=kpl, exact=ex))
print("  200 courses de X0 : écart |simulation (3 000 tirages) − énumération exacte|, en points — " + " ; ".join("%s moyen %.2f max %.2f" % (e, 100 * np.mean(v), 100 * np.max(v)) for e, v in ec.items()))
print("  (écart-type théorique d'une fréquence sur 3 000 tirages : ≤ 0,91 point ; un écart moyen de cet ordre valide la simulation)")
json.dump(REFS, open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/references_plackett_luce.json", "w"), indent=1)
