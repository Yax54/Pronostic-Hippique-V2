#!/usr/bin/env python3
"""f40 — DISCIPLINE (ARB-A5), POIDS PORTÉ (ARB-RM1), CHAMPS EXTERNES ET MOUVEMENT DE COTE (priorités 3 et 4).

Estimation sur X1 (01/10 → 14/12/2026), confirmation FIGÉE sur X0 (01/08 → 30/09/2026, période indépendante).
Deux scores de référence : D = poids par défaut de production ; V = poids V6 projetés estimés sur X1."""
import sys, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from f_lib import *
X1 = charger('X1'); X0 = charger('X0')
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); w1 = poids_de(th1); Pd = projeter(DEF.copy())
def score(g, w, rempl=None):
    X = g.Xm.copy()
    for k, a in (rempl or {}).items(): X[:, :, K[k]] = np.where(g.M, a, 0.0)
    return X @ w
BET = {}
for nom, w in (('D', Pd), ('V', w1)): BET[nom] = beta_softmax(score(X1, w), X1.M, X1.Y)
def effet(g, w, bnom, rempl, sel, beta_fige=True):
    """Δ (variante − actuel) sur les courses sel ; β de la variante estimé sur X1, appliqué figé."""
    s0 = score(g, w); s1 = score(g, w, rempl); b0 = BET[bnom]
    r1 = {k: (v if g is X1 else None) for k, v in (rempl or {}).items()}
    b1 = beta_softmax(score(X1, w, VAR1[tuple(sorted(rempl))]), X1.M, X1.Y)
    d = (ll_course(softmax(b1 * s1, g.M), g.Y) - ll_course(softmax(b0 * s0, g.M), g.Y))[sel]; lo, hi = ic_jours(d, g.jour[sel], 2000)
    dt = (top1_course(s1, g.M, g.Y) - top1_course(s0, g.M, g.Y))[sel]; a, b = ic_jours(dt, g.jour[sel], 2000)
    ch = (np.argmax(np.where(g.M, s1, -1e18), 1) != np.argmax(np.where(g.M, s0, -1e18), 1))[sel].mean()
    return "Δlog-loss %+.4f [%+.4f ; %+.4f]%s  ΔTOP1 %+.2f pts [%+.2f ; %+.2f]%s  1er modifié dans %.1f %% des courses" % (d.mean(), lo, hi, '*' if lo > 0 or hi < 0 else ' ', 100 * dt.mean(), 100 * a, 100 * b, '*' if a > 0 or b < 0 else ' ', 100 * ch)
def conc(g, x, sel):
    cc = concordance(x, g.M, g.Y); lo, hi = ic_jours(cc[sel], g.jour[sel], 1000); return "%.3f [%.3f ; %.3f]" % (np.nanmean(cc[sel]), lo, hi)
def zpart(g, F, sel):
    th, cv = clogit(F[sel], g.M[sel], g.Y[sel]); return th, th / np.sqrt(np.diag(cv))

# ═════════════════════════ ARB-RM1 — poids porté ═════════════════════════
print("=== ARB-RM1. POIDS PORTÉ (critère poidsRel) — note actuelle : 50 si poids inconnu ; > 50 si le cheval est PLUS LÉGER que la moyenne du champ")
G = {}
for g in (X1, X0):
    pr = g.X[:, :, K['poidsRel']]; g.gal = np.isin(g.disc, ['PLAT', 'HAIE', 'STEEPLECHASE', 'CROSS']); g.plat = g.disc == 'PLAT'; g.obs = np.isin(g.disc, ['HAIE', 'STEEPLECHASE', 'CROSS'])
    g.hand = np.array(['handicap' in (c['categorie'] or '').lower() for c in g.J]); g.var = np.array([pr[r, g.M[r]].std() > 1e-9 for r in range(g.nR)])
    print("  %s : part des partants à 50 exactement — trot %.1f %% ; galop %.1f %% | courses de galop où le critère VARIE : %d / %d (plat %d ; obstacle %d ; handicaps %d)" %
          (g.nom, 100 * (pr[~g.gal][g.M[~g.gal]] == 50).mean(), 100 * (pr[g.gal][g.M[g.gal]] == 50).mean(), (g.gal & g.var).sum(), g.gal.sum(), (g.plat & g.var).sum(), (g.obs & g.var).sum(), (g.gal & g.var & g.hand).sum()))
print("  CONCORDANCE gagnant/perdant de la note actuelle (0,5 = hasard ; < 0,5 = critère orienté À L'ENVERS), courses où le critère varie :")
for lab, f in (("galop, toutes", lambda g: g.gal & g.var), ("plat", lambda g: g.plat & g.var), ("obstacle", lambda g: g.obs & g.var), ("handicaps", lambda g: g.gal & g.var & g.hand), ("hors handicaps", lambda g: g.gal & g.var & ~g.hand)):
    print("    %-16s X1 (n=%4d) %s | X0 (n=%4d) %s" % (lab, f(X1).sum(), conc(X1, X1.X[:, :, K['poidsRel']], f(X1)), f(X0).sum(), conc(X0, X0.X[:, :, K['poidsRel']], f(X0))))
print("  COEFFICIENT de la note poidsRel/10 dans un logit conditionnel, courses de galop (signe − = « plus léger » va avec « perd ») :")
for lab, autres in (("seul", lambda g: []), ("à score IA par défaut donné", lambda g: [score(g, Pd)[:, :, None] / 10]), ("à score V6 donné", lambda g: [score(g, w1)[:, :, None] / 10]), ("à COTE de référence donnée", lambda g: [g.lpm[:, :, None]])):
    t = []
    for g in (X1, X0):
        sel = g.gal & (g.adm if 'COTE' in lab else True); F = np.concatenate(autres(g) + [g.Xm[:, :, [K['poidsRel']]] / 10], 2); th, z = zpart(g, F, sel); t.append("%s %+.4f (z %+.1f)" % (g.nom, th[-1], z[-1]))
    print("    %-30s %s" % (lab, " | ".join(t)))
print("  par discipline, à score V6 donné : " + " ; ".join("%s : %s" % (lab, " | ".join("%s %+.4f (z %+.1f)" % ((g.nom,) + tuple(x[-1] for x in zpart(g, np.concatenate([score(g, w1)[:, :, None] / 10, g.Xm[:, :, [K['poidsRel']]] / 10], 2), f(g)))) for g in (X1, X0))) for lab, f in (("plat", lambda g: g.plat), ("obstacle", lambda g: g.obs))))
VAR1 = {}; VAR0 = {}
def variantes(g):
    pr = g.X[:, :, K['poidsRel']]; dg = g.X[:, :, K['discipline']]; pl = g.plat[:, None] * np.ones((1, g.nm), bool); ob = g.obs[:, None] * np.ones((1, g.nm), bool)
    return {"P1 neutralisé (50 partout)": {'poidsRel': np.full_like(pr, 50.0)}, "P2 inversé (100 − note)": {'poidsRel': 100 - pr},
            "P3 inversé en plat, actuel en obstacle": {'poidsRel': np.where(pl, 100 - pr, pr)}, "P4 inversé en plat, neutre en obstacle": {'poidsRel': np.where(pl, 100 - pr, 50.0)},
            "P5 actuel en plat, inversé en obstacle": {'poidsRel': np.where(ob, 100 - pr, pr)}, "G1 discipline neutralisé (50 partout)": {'discipline': np.full_like(dg, 50.0)}}
v1, v0 = variantes(X1), variantes(X0)
print("  EFFET SUR LE PRONOSTIC des variantes, courses de GALOP (β de chaque variante estimé sur X1, appliqué figé) :")
for nomw, w, bn in (("poids PAR DÉFAUT de production (poidsRel pèse %.2f %%)" % (100 * Pd[K['poidsRel']]), Pd, 'D'), ("poids V6 projetés (poidsRel pèse %.2f %%, plancher)" % (100 * w1[K['poidsRel']]), w1, 'V')):
    print("    sous les %s" % nomw)
    for nom in list(v1)[:5]:
        VAR1[tuple(sorted(v1[nom]))] = v1[nom]
        print("      %-40s X1 : %s" % (nom, effet(X1, w, bn, v1[nom], X1.gal)))
        print("      %-40s X0 : %s" % ("", effet(X0, w, bn, v0[nom], X0.gal)))

# ═════════════════════════ ARB-A5 — discipline ═════════════════════════
print("\n=== ARB-A5. CRITÈRE « discipline » (G) — confirmation sur la période indépendante")
for g in (X1, X0):
    dg = g.X[:, :, K['discipline']]; rec = np.zeros((g.nR, g.nm), bool)
    for r, c in enumerate(g.J):
        for i, p in enumerate(c['_ordre']): rec[r, i] = bool(p['record'])
    tout = np.ones(g.nR, bool); pres = dg[g.M & rec]
    print("  %s : record présent %.1f %% des partants ; valeurs de G quand le record est présent : %s ; quand absent : %s" % (g.nom, 100 * rec[g.M].mean(), {float(v): int(n) for v, n in zip(*np.unique(np.round(pres, 1), return_counts=True))}, np.unique(np.round(dg[g.M & ~rec], 1)).tolist()))
    print("       concordance : G %s ; indicatrice « un record existe » %s ; critère C (record) %s" % (conc(g, dg, tout), conc(g, rec.astype(float), tout), conc(g, g.X[:, :, K['record']], tout)))
    F = np.concatenate([g.Xm[:, :, [K['record']]] / 10, g.Xm[:, :, [K['discipline']]] / 10], 2); th, z = zpart(g, F, tout); print("       logit [record C, discipline G] : C %+.4f (z %+.1f) ; G %+.4f (z %+.1f)" % (th[0], z[0], th[1], z[1]))
VAR1[tuple(sorted(v1["G1 discipline neutralisé (50 partout)"]))] = v1["G1 discipline neutralisé (50 partout)"]
for nomw, w, bn in (("poids par défaut (G pèse %.2f %%)" % (100 * Pd[K['discipline']]), Pd, 'D'), ("poids V6 projetés (G pèse %.2f %%)" % (100 * w1[K['discipline']]), w1, 'V')):
    for g, vv in ((X1, v1), (X0, v0)): print("  G neutralisé, %-36s %s toutes courses : %s" % (nomw, g.nom, effet(g, w, bn, vv["G1 discipline neutralisé (50 partout)"], np.ones(g.nR, bool))))

# ═════════════════════════ champs externes (formule S = C + λ·E) ═════════════════════════
print("\n=== PRIORITÉ 4a. CHAMPS EXTERNES — coefficients estimés sur X1, appliqués FIGÉS à X0")
def externes(g):
    def col(f):
        a = np.zeros((g.nR, g.nm))
        for r, c in enumerate(g.J):
            for i, p in enumerate(c['_ordre']): a[r, i] = f(p, c)
        return a
    trot = lambda c: c['discipline'] in ('ATTELE', 'MONTE')
    E = {'déferré des 4 (trot)': col(lambda p, c: float(p['ext']['deferre'] == 'DEFERRE_ANTERIEURS_POSTERIEURS')), 'déferré antérieurs (trot)': col(lambda p, c: float(p['ext']['deferre'] == 'DEFERRE_ANTERIEURS')),
         'déferré postérieurs (trot)': col(lambda p, c: float(p['ext']['deferre'] in ('DEFERRE_POSTERIEURS', 'PROTEGE_ANTERIEURS_DEFERRRE_POSTERIEURS'))),
         'protégé seul (trot)': col(lambda p, c: float(p['ext']['deferre'] in ('PROTEGE_ANTERIEURS', 'PROTEGE_POSTERIEURS', 'PROTEGE_ANTERIEURS_POSTERIEURS'))),
         'œillères australiennes': col(lambda p, c: float(p['ext']['oeilleres'] == 'OEILLERES_AUSTRALIENNES')), 'œillères classiques': col(lambda p, c: float(p['ext']['oeilleres'] == 'OEILLERES_CLASSIQUE')),
         'cheval inédit': col(lambda p, c: float(bool(p['ext']['indicateurInedit']))), 'changement de driver': col(lambda p, c: float(bool(p['ext']['driverChange']))),
         'avis entraîneur POSITIF': col(lambda p, c: float(p['ext']['avisEntraineur'] == 'POSITIF')), 'avis entraîneur NEGATIF': col(lambda p, c: float(p['ext']['avisEntraineur'] == 'NEGATIF')),
         'changement de poids': col(lambda p, c: float(bool(p['ext']['poidsConditionMonteChange']))),
         'corde, plat ((n−1)/(N−1))': col(lambda p, c: (p['ext']['placeCorde'] - 1) / max(1, c['nPartants'] - 1) if (p['ext']['placeCorde'] and c['discipline'] == 'PLAT') else 0.0),
         'recul au départ (trot)': col(lambda p, c: float(bool(p['ext']['handicapDistance']) and trot(c) and p['ext']['handicapDistance'] > c['distance']))}
    cst = [k for k in ('supplement', 'engagement', 'jumentPleine') if len({str(p['ext'].get(k)) for c in g.J for p in c['partants']}) <= 1]
    return list(E), np.stack([E[n] * g.M for n in E], 2), cst
noms, FE1, c1 = externes(X1); _, FE0, c0 = externes(X0)
print("  champs constants (non mesurables) : X1 %s ; X0 %s" % (c1, c0))
print("  seuil de Bonferroni pour 13 champs à 5 %% : |z| ≥ 2,89")
print("  %-28s fréq. X1/X0   | à score V6 donné : X1 coef (z) ; X0 coef (z) | à COTE donnée : X1 coef (z) ; X0 coef (z)" % "champ")
t1 = np.ones(X1.nR, bool); t0 = np.ones(X0.nR, bool)
A1, Z1 = zpart(X1, np.concatenate([score(X1, w1)[:, :, None] / 10, FE1], 2), t1); A0, Z0 = zpart(X0, np.concatenate([score(X0, w1)[:, :, None] / 10, FE0], 2), t0)
C1, ZC1 = zpart(X1, np.concatenate([X1.lpm[:, :, None], FE1], 2), X1.adm); C0, ZC0 = zpart(X0, np.concatenate([X0.lpm[:, :, None], FE0], 2), X0.adm)
for k, n in enumerate(noms):
    print("  %-28s %4.1f / %4.1f %% | %+.3f (%+5.1f) ; %+.3f (%+5.1f) %s | %+.3f (%+5.1f) ; %+.3f (%+5.1f) %s" % (n, 100 * (FE1[:, :, k] > 0).sum() / X1.M.sum(), 100 * (FE0[:, :, k] > 0).sum() / X0.M.sum(),
          A1[k + 1], Z1[k + 1], A0[k + 1], Z0[k + 1], "CONFIRMÉ" if abs(Z1[k + 1]) >= 2.89 and abs(Z0[k + 1]) >= 2.89 and A1[k + 1] * A0[k + 1] > 0 else "        ",
          C1[k + 1], ZC1[k + 1], C0[k + 1], ZC0[k + 1], "CONFIRMÉ" if abs(ZC1[k + 1]) >= 2.89 and abs(ZC0[k + 1]) >= 2.89 and C1[k + 1] * C0[k + 1] > 0 else ""))
def gain(nom, g1, g0, base1, base0, feats, sel1, sel0):
    """Coefficients (base + champs) estimés sur X1[sel1] ; comparés, sur X0[sel0], à la base seule estimée de même."""
    Fb1 = base1[:, :, None]; Fb0 = base0[:, :, None]; tb = estimer(Fb1[sel1], g1.M[sel1], g1.Y[sel1], 1e-6); fb = fiche(g0, (Fb0 @ tb), p=softmax(Fb0 @ tb, g0.M))
    Ff1 = np.concatenate([Fb1, FE1[:, :, feats]], 2); Ff0 = np.concatenate([Fb0, FE0[:, :, feats]], 2); tf = estimer(Ff1[sel1], g1.M[sel1], g1.Y[sel1], 1e-6); ff = fiche(g0, Ff0 @ tf, p=softmax(Ff0 @ tf, g0.M))
    print("  %s" % nom); print("   " + ligne("sans les champs", fb, g0, sel0)); print("   " + ligne("avec les champs", ff, g0, sel0)); print(paire("avec − sans", ff, fb, g0, sel0))
tous = list(range(len(noms))); sig = [k for k in tous if abs(Z1[k + 1]) >= 2.89]
print("  FORMULE S = C + λ·E sur X0 (λ et aₖ figés de X1) — la question est : E apporte-t-il quelque chose AU SCORE, puis AU MARCHÉ ?")
gain("à score V6 donné, 13 champs", X1, X0, score(X1, w1) / 10, score(X0, w1) / 10, tous, t1, t0)
gain("à score V6 donné, champs |z| ≥ 2,89 sur X1 seulement : " + ", ".join(noms[k] for k in sig), X1, X0, score(X1, w1) / 10, score(X0, w1) / 10, sig, t1, t0)
gain("à score PAR DÉFAUT donné, 13 champs", X1, X0, score(X1, Pd) / 10, score(X0, Pd) / 10, tous, t1, t0)
gain("à COTE de référence donnée, 13 champs (courses à cote admissible)", X1, X0, X1.lpm, X0.lpm, tous, X1.adm, X0.adm)
sigc = [k for k in tous if abs(ZC1[k + 1]) >= 2.89]
if sigc: gain("à COTE donnée, champs |z| ≥ 2,89 sur X1 : " + ", ".join(noms[k] for k in sigc), X1, X0, X1.lpm, X0.lpm, sigc, X1.adm, X0.adm)
else: print("  à COTE donnée : AUCUN champ n'atteint |z| ≥ 2,89 sur X1")

# ═════════════════════════ mouvement de cote ═════════════════════════
print("\n=== PRIORITÉ 4b. MOUVEMENT DE COTE — données réellement disponibles")
for g in (X1, X0):
    mc = g.X[:, :, K['mouvCote']][g.M]; tref = np.array([p['tRef'] for c in g.J for p in c['partants'] if p['tRef'] is not None])
    ok = g.adm & np.array([not np.isnan(g.cdir[r, g.M[r]]).any() for r in range(g.nR)]); cote = np.where(np.isnan(g.cref), 99.0, g.cref); dl = np.where(g.M, np.log(cote) - np.log(np.where(np.isnan(g.cdir), cote, g.cdir)), 0)
    lpf = np.where(g.M, g.lpm + dl, 0); th, cv = clogit(np.stack([lpf, dl], 2)[ok], g.M[ok], g.Y[ok], l2=0); th2, cv2 = clogit(np.stack([g.lpm, dl], 2)[ok], g.M[ok], g.Y[ok], l2=0)
    print("  %s : critère mouvCote = 50 chez %.1f %% des partants (aucune série de cotes dans le rejeu) ; relevés par partant : 1 cote de référence (médiane %.0f min avant le départ ; 5e-95e centiles %.0f à %.0f min) + 1 cote finale (après le départ)" %
          (g.nom, 100 * (mc == 50).mean(), -np.median(tref), -np.percentile(tref, 95), -np.percentile(tref, 5)))
    print("       T−30 → départ, logit [niveau FINAL, mouvement] : niveau %.3f (z %.1f) ; mouvement %+.3f (z %+.1f)  |  logit [niveau T−30, mouvement] : niveau %.3f ; mouvement %+.3f (z %+.1f) ← mouvement POSTÉRIEUR à la décision, inutilisable" %
          (th[0], th[0] / np.sqrt(cv[0, 0]), th[1], th[1] / np.sqrt(cv[1, 1]), th2[0], th2[1], th2[1] / np.sqrt(cv2[1, 1])))
