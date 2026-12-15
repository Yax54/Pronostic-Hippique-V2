#!/usr/bin/env python3
"""g40 — COMPLÉMENTS DE LA MISSION DE FINALISATION (exécution b1c2bd0e1108, bibliothèque figée g_lib.py).

A. Confirmation en SENS INVERSE : paramètres estimés sur X0 (août-septembre), appliqués FIGÉS à X1 (oct.-déc.).
   Rétrospectif par construction ; sert à trancher « coefficients libres contre poids projetés » et la calibration.
B. Calibration du favori : X1 hors échantillon, X0 figé, X1 en sens inverse.
C. Sensibilité à la régularisation ρ.
D. Fréquence de mise à jour et vitesse de convergence de V6.
E. Mouvement de cote CONNU à T−30 (nombreIndicateurTendance de la cote de référence) et borne de l'information tardive.
F. Tableau des 19 critères : concordance, saturation, coefficients, redondances.
G. Contrôle indépendant de deux chiffres de f40 (poids porté)."""
import sys, json, os, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from g_lib import *
X1 = charger('X1'); X0 = charger('X0'); r1, r0 = Rejeu(X1), Rejeu(X0)
T1 = np.ones(X1.nR, bool); T0 = np.ones(X0.nR, bool)
def S(g, w): return g.Xm @ w
def L(g, th): return (g.Xm / 10) @ th
Pd = projeter(DEF.copy())
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); w1 = poids_de(th1); I1 = information(X1.Xm / 10, X1.M, th1)
th0 = estimer(X0.Xm / 10, X0.M, X0.Y, 1e-2); w0 = poids_de(th0); I0 = information(X0.Xm / 10, X0.M, th0)
B = lambda g, s, sel=None: beta_softmax(s if sel is None else s[sel], g.M if sel is None else g.M[sel], g.Y if sel is None else g.Y[sel])
def favcal(g, s, p, sel=None):
    sel = np.ones(g.nR, bool) if sel is None else sel
    fav = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')[:, 0]; pf = p[g.ar, fav][sel]; y = (g.Y[g.ar, fav] > 0)[sel]
    lo, hi = ic_jours(pf - y, g.jour[sel], 1000)
    return "favori prévu %.1f %% observé %.1f %% (écart %+.1f pts [%+.1f ; %+.1f]%s)" % (100 * pf.mean(), 100 * y.mean(), 100 * (pf - y).mean(), 100 * lo, 100 * hi, '*' if lo > 0 or hi < 0 else '')
print("X1 : %d courses ; X0 : %d courses | bibliothèque g_lib (copie figée de f_lib, sha 900eca36)" % (X1.nR, X0.nR))

# ═══════════ A. sens inverse ═══════════
print("\n=== A. SENS INVERSE — tout paramètre estimé sur X0, appliqué FIGÉ à X1 (2 746 courses). Rétrospectif : X0 précède X1 dans le temps,")
print("    mais X1 a servi à choisir la méthode ; ce test n'est donc PAS une confirmation prospective, seulement une seconde épreuve indépendante des paramètres.")
WA1 = r1.actuelle(True)[0]; sA1 = np.einsum('rnk,rk->rn', X1.Xm, WA1); WA0 = r0.actuelle(True)[0]; sA0 = np.einsum('rnk,rk->rn', X0.Xm, WA0)
F = {}; N = {}
F['D'] = fiche(X1, S(X1, Pd), beta=B(X0, S(X0, Pd))); N['D'] = "R0 défauts (β de X0)"
F['A'] = fiche(X1, sA1, beta=B(X0, sA0)); N['A'] = "R1 apprentissage actuel sur X1 (β de X0)"
F['V'] = fiche(X1, S(X1, w0), beta=B(X0, S(X0, w0))); N['V'] = "R3 poids V6 PROJETÉS de X0, figés"
F['Lb'] = fiche(X1, L(X1, th0), p=softmax(L(X1, th0), X1.M)); N['Lb'] = "R3' coefficients V6 LIBRES de X0, figés"
for k in ('D', 'A', 'V', 'Lb'): print(ligne(N[k], F[k], X1, T1))
print(paire("V6 projeté(X0) − apprentissage actuel", F['V'], F['A'], X1, T1)); print(paire("V6 projeté(X0) − défauts", F['V'], F['D'], X1, T1))
print(paire("LIBRE − PROJETÉ (sens inverse)", F['Lb'], F['V'], X1, T1)); print(paire("libre(X0) − apprentissage actuel", F['Lb'], F['A'], X1, T1))
a1 = X1.adm; gam0 = B(X0, X0.lpm, X0.adm); FM = fiche(X1, X1.lpm, beta=gam0)
print("  marché T−30 (γ de X0 = %.3f), courses à cote admissible :" % gam0); print(ligne("marché seul", FM, X1, a1)); print(ligne(N['V'], F['V'], X1, a1)); print(ligne(N['Lb'], F['Lb'], X1, a1))
print(paire("V6 projeté(X0) − marché", F['V'], FM, X1, a1)); print(paire("V6 libre(X0) − marché", F['Lb'], FM, X1, a1)); print(paire("apprentissage actuel − marché", F['A'], FM, X1, a1))
print("  poids V6 projetés estimés sur X0 (%) : " + " ".join("%s=%.2f" % (c, 100 * w0[k]) for k, c in enumerate(CR)))
print("  écart absolu moyen entre poids projetés X1 et X0 : %.2f point ; maximal : %.2f point (%s)" % (100 * np.abs(w1 - w0).mean(), 100 * np.abs(w1 - w0).max(), CR[int(np.argmax(np.abs(w1 - w0)))]))

# ═══════════ B. calibration du favori ═══════════
print("\n=== B. CALIBRATION DE LA PROBABILITÉ DE VICTOIRE DU FAVORI IA")
pli = (X1.jour * 5) // (X1.jour.max() + 1); sCV = np.zeros((X1.nR, X1.nm)); lCV = np.zeros((X1.nR, X1.nm))
for f in range(5):
    t = pli == f; th = estimer(X1.Xm[~t] / 10, X1.M[~t], X1.Y[~t], 1e-2); sCV[t] = X1.Xm[t] @ poids_de(th); lCV[t] = (X1.Xm[t] / 10) @ th
bV = B(X1, sCV); kap = B(X1, lCV)
print("  β (poids projetés, X1 hors échantillon) = %.4f ; facteur κ du modèle libre hors échantillon = %.3f (1 = aucune correction nécessaire)" % (bV, kap))
print("  PROJETÉ  X1 hors échantillon : " + favcal(X1, sCV, softmax(bV * sCV, X1.M)))
print("  PROJETÉ  X0 figé             : " + favcal(X0, S(X0, w1), softmax(bV * S(X0, w1), X0.M)))
print("  PROJETÉ  X1, sens inverse    : " + favcal(X1, S(X1, w0), F['V']['p']))
print("  LIBRE    X1 hors échantillon : " + favcal(X1, lCV, softmax(kap * lCV, X1.M)))
print("  LIBRE    X0 figé (κ·θ)       : " + favcal(X0, L(X0, th1), softmax(kap * L(X0, th1), X0.M)))
print("  LIBRE    X1, sens inverse    : " + favcal(X1, L(X1, th0), F['Lb']['p']))
print("  MARCHÉ   X0 (γ de X1)        : " + favcal(X0, X0.lpm, softmax(B(X1, X1.lpm, X1.adm) * X0.lpm, X0.M), X0.adm))
print("  MARCHÉ   X1 (γ de X0)        : " + favcal(X1, X1.lpm, FM['p'], X1.adm))
print("  DÉFAUTS  X0 (β de X1)        : " + favcal(X0, S(X0, Pd), softmax(B(X1, S(X1, Pd)) * S(X0, Pd), X0.M)))
print("  taux de victoire du favori du MARCHÉ : X1 %.1f %% ; X0 %.1f %% | nombre moyen de partants : X1 %.2f ; X0 %.2f" % (100 * FM['t1'][a1].mean(), 100 * top1_course(X0.lpm, X0.M, X0.Y)[X0.adm].mean(), X1.N.mean(), X0.N.mean()))

# ═══════════ C. régularisation ═══════════
print("\n=== C. RÉGULARISATION ρ — estimation sur X1, application figée à X0 (notes/10)")
for rho in (1e-4, 1e-2, 1.0, 10.0, 100.0, 1000.0):
    th = estimer(X1.Xm / 10, X1.M, X1.Y, rho); w = poids_de(th); fp = fiche(X0, S(X0, w), beta=B(X1, S(X1, w))); fl = fiche(X0, L(X0, th), p=softmax(L(X0, th), X0.M))
    print("  ρ = %-7g ‖θ‖ = %.3f | projeté : log-loss %.4f TOP1 %.2f %% | libre : log-loss %.4f TOP1 %.2f %% | écart max. de poids projeté avec ρ=0,01 : %.2f pt" %
          (rho, np.linalg.norm(th), fp['ll'].mean(), 100 * fp['t1'].mean(), fl['ll'].mean(), 100 * fl['t1'].mean(), 100 * np.abs(w - w1).max()))
print("  plus petite valeur propre de l'information de X1 (critères non constants) : %.2f ; ρ = 0,01 est donc négligeable devant les données (il ne sert qu'à rendre le système inversible pour les 2 critères constants)" % np.sort(np.linalg.eigvalsh(I1))[2])

# ═══════════ D. fréquence et convergence ═══════════
print("\n=== D. FRÉQUENCE DE MISE À JOUR ET CONVERGENCE (X0, β figé de X1 = %.4f)" % bV)
def v6_rythme(g, rj, pas, theta0=None, P0=None, wini=None, jmin=1, l2=1e-2):
    w = Pd if wini is None else wini; sc = np.zeros((g.nR, g.nm)); nmaj = 0
    for j in range(int(g.jour.max()) + 1):
        cur = g.jour == j
        if not cur.any(): continue
        past = g.jour < j
        if j >= jmin and past.sum() >= 1 and (j - jmin) % pas == 0:
            w = poids_de(estimer(g.Xm[past] / 10, g.M[past], g.Y[past], l2, theta0, P0=P0)); nmaj += 1
        sc[cur] = g.Xm[cur] @ w
    return sc, nmaj
ref = fiche(X0, S(X0, w1), beta=bV)
print("  avec a priori X1 (θ0 = θ de X1, P0 = information de X1) :")
for pas, lab in ((1, "quotidienne"), (7, "hebdomadaire"), (30, "mensuelle")):
    sc, nm = v6_rythme(X0, r0, pas, th1, I1, w1); f = fiche(X0, sc, beta=bV); d = f['ll'] - ref['ll']; lo, hi = ic_jours(d, X0.jour, 2000); dt = f['t1'] - ref['t1']; a, b = ic_jours(dt, X0.jour, 2000)
    print("    mise à jour %-13s (%2d ré-estimations) : log-loss %.4f TOP1 %.2f %% | − poids figés : Δlog-loss %+.4f [%+.4f ; %+.4f]%s ΔTOP1 %+.2f [%+.2f ; %+.2f]" % (lab, nm, f['ll'].mean(), 100 * f['t1'].mean(), d.mean(), lo, hi, '*' if lo > 0 or hi < 0 else '', 100 * dt.mean(), 100 * a, 100 * b))
print("  DÉMARRAGE SANS A PRIORI (installation neuve sans paramètres livrés) — log-loss par tranche de journées de X0 :")
blocs = [(0, 4), (5, 9), (10, 19), (20, 29), (30, 40), (41, 60)]
cfg = [("défauts figés", fiche(X0, S(X0, Pd), beta=B(X1, S(X1, Pd)))), ("apprentissage actuel", fiche(X0, sA0, beta=B(X1, sA1))),
       ("V6 depuis zéro, 1re estimation au jour 10", fiche(X0, v6_rythme(X0, r0, 1, jmin=10)[0], beta=bV)), ("V6 depuis zéro, 1re estimation au jour 3", fiche(X0, v6_rythme(X0, r0, 1, jmin=3)[0], beta=bV)),
       ("V6 depuis zéro, jour 1, ρ=1 autour des défauts", None), ("poids V6 de X1 figés (paramètres livrés)", ref)]
thD = Pd * 0.0871 * 10   # θ équivalent aux poids par défaut à la température β : θ·x/10 = β·(w·x)
scz = np.zeros((X0.nR, X0.nm)); 
for j in range(int(X0.jour.max()) + 1):
    cur = X0.jour == j; past = X0.jour < j
    if not cur.any(): continue
    th = estimer(X0.Xm[past] / 10, X0.M[past], X0.Y[past], 1.0, thD) if past.any() else thD
    scz[cur] = L(X0, th)[cur]
cfg[4] = (cfg[4][0], fiche(X0, scz, p=softmax(scz, X0.M)))
print("    %-48s %s" % ("courses déjà connues au début de la tranche", " | ".join("j%d-%d : %4d" % (a, b, (X0.jour < a).sum()) for a, b in blocs)))
for nom, f in cfg: print("    %-48s %s | tout X0 %.4f TOP1 %.2f %%" % (nom, " | ".join("%.4f" % f['ll'][(X0.jour >= a) & (X0.jour <= b)].mean() for a, b in blocs), f['ll'].mean(), 100 * f['t1'].mean()))
print(paire("V6 ρ=1 autour des défauts (libre, dès j1) − apprentissage actuel", cfg[4][1], cfg[1][1], X0, T0)); print(paire("V6 ρ=1 autour des défauts − V6 depuis zéro (j10)", cfg[4][1], cfg[2][1], X0, T0))
print(paire("poids V6 livrés figés − V6 ρ=1 autour des défauts", ref, cfg[4][1], X0, T0))

# ═══════════ E. mouvement de cote connu à T−30 ═══════════
print("\n=== E. MOUVEMENT DE COTE CONNU À T−30 — champ nombreIndicateurTendance de dernierRapportReference (variation en %% depuis le relevé précédent)")
def tendances(g):
    t = np.zeros((g.nR, g.nm)); fav = np.zeros((g.nR, g.nm)); gp = np.zeros((g.nR, g.nm)); connu = np.zeros((g.nR, g.nm), bool)
    for r, c in enumerate(g.J):
        f = "%s/brut/%s_participants.json" % (g.R, c['key'])
        if not os.path.exists(f): continue
        par = {p.get('numPmu'): p for p in json.load(open(f)).get('participants', [])}
        for i in range(g.nm):
            if not g.M[r, i]: continue
            rr = (par.get(int(g.num[r, i])) or {}).get('dernierRapportReference') or {}
            if rr.get('nombreIndicateurTendance') is not None: t[r, i] = rr['nombreIndicateurTendance'] / 100.0; connu[r, i] = True
            fav[r, i] = float(bool(rr.get('favoris'))); gp[r, i] = float(bool(rr.get('grossePrise')))
    return np.clip(t, -1, 1), fav, gp, connu
for g in (X1, X0):
    g.tend, g.favf, g.gpf, g.tc = tendances(g); v = g.tend[g.M & g.tc]
    dl = np.where(g.M & ~np.isnan(g.cdir) & ~np.isnan(g.cref), np.log(np.where(np.isnan(g.cdir), 1, g.cdir)) - np.log(np.where(np.isnan(g.cref), 1, g.cref)), 0)
    k = g.M & g.tc & (g.tend != 0) & g.adm[:, None]
    print("  %s : champ présent pour %.1f %% des partants ; non nul %.1f %% ; baisse (<0) %.1f %% ; hausse (>0) %.1f %% ; écart-type %.3f | corrélation avec le mouvement ULTÉRIEUR ln(cote finale/cote T−30) : %+.3f (n=%d)" %
          (g.nom, 100 * g.tc[g.M].mean(), 100 * (v != 0).mean(), 100 * (v < 0).mean(), 100 * (v > 0).mean(), v.std(), np.corrcoef(g.tend[k], dl[k])[0, 1], k.sum()))
def zc(g, Fs, sel):
    th, cv = clogit(np.stack(Fs, 2)[sel], g.M[sel], g.Y[sel], l2=1e-6); return th, th / np.sqrt(np.diag(cv))
for lab, base in (("à COTE T−30 donnée", lambda g: g.lpm), ("à score V6 donné", lambda g: S(g, w1) / 10), ("à score PAR DÉFAUT donné", lambda g: S(g, Pd) / 10)):
    out = []
    for g in (X1, X0):
        th, z = zc(g, [base(g), g.tend * g.M, g.favf * g.M, g.gpf * g.M], g.adm); out.append("%s : tendance %+.3f (z %+.1f) ; drapeau favoris %+.3f (z %+.1f) ; grossePrise %+.3f (z %+.1f)" % (g.nom, th[1], z[1], th[2], z[2], th[3], z[3]))
    print("  %-26s %s" % (lab, " | ".join(out)))
def gain_fige(nom, base, feats):
    """Coefficients (base [+ variables]) estimés sur X1 admissible, appliqués figés à X0 admissible."""
    s1, s0 = X1.adm, X0.adm; b1 = np.stack([base(X1)], 2); b0 = np.stack([base(X0)], 2); tb = estimer(b1[s1], X1.M[s1], X1.Y[s1], 1e-6); fb = fiche(X0, (b0 @ tb), p=softmax(b0 @ tb, X0.M))
    f1 = np.stack([base(X1)] + [f(X1) * X1.M for f in feats], 2); f0 = np.stack([base(X0)] + [f(X0) * X0.M for f in feats], 2); tf = estimer(f1[s1], X1.M[s1], X1.Y[s1], 1e-6); ff = fiche(X0, f0 @ tf, p=softmax(f0 @ tf, X0.M))
    print("  %s" % nom); print("   " + ligne("sans", fb, X0, s0)); print("   " + ligne("avec", ff, X0, s0)); print(paire("avec − sans", ff, fb, X0, s0))
tend = lambda g: g.tend
gain_fige("X0, à COTE T−30 donnée : + tendance", lambda g: g.lpm, [tend])
gain_fige("X0, à score V6 donné : + tendance", lambda g: S(g, w1) / 10, [tend])
gain_fige("X0, à score PAR DÉFAUT donné : + tendance", lambda g: S(g, Pd) / 10, [tend])
print("  BORNE de l'information arrivée APRÈS T−30 (cote finale = postérieure au départ, INADMISSIBLE pour décider ; sert seulement de plafond) :")
for g, o in ((X1, X0), (X0, X1)):
    ok = g.adm & np.array([not np.isnan(g.cdir[r, g.M[r]]).any() and not np.isnan(g.cref[r, g.M[r]]).any() for r in range(g.nR)]); oko = o.adm & np.array([not np.isnan(o.cdir[r, o.M[r]]).any() and not np.isnan(o.cref[r, o.M[r]]).any() for r in range(o.nR)])
    lf = np.where(g.M, np.log(1 / np.where(np.isnan(g.cdir), 1e6, g.cdir)), 0); lfo = np.where(o.M, np.log(1 / np.where(np.isnan(o.cdir), 1e6, o.cdir)), 0)
    fT = fiche(g, g.lpm, beta=B(o, o.lpm, oko)); fF = fiche(g, lf, beta=B(o, lfo, oko)); d = (fF['ll'] - fT['ll'])[ok]; lo, hi = ic_jours(d, g.jour[ok], 1000)
    print("    %s (n=%d) : marché T−30 log-loss %.4f TOP1 %.2f %% | cote finale log-loss %.4f TOP1 %.2f %% | Δ %+.4f [%+.4f ; %+.4f]" % (g.nom, ok.sum(), fT['ll'][ok].mean(), 100 * fT['t1'][ok].mean(), fF['ll'][ok].mean(), 100 * fF['t1'][ok].mean(), d.mean(), lo, hi))

# ═══════════ F. tableau des critères ═══════════
print("\n=== F. LES 19 CRITÈRES — concordance gagnant/perdant (0,5 = hasard), saturation, coefficients du logit conditionnel (par 10 points), poids")
se1 = np.sqrt(np.diag(np.linalg.inv(I1 + 1e-2 * np.eye(19)))); se0 = np.sqrt(np.diag(np.linalg.inv(I0 + 1e-2 * np.eye(19))))
print("  %-12s conc.X1  conc.X0 | part à la valeur modale (X1) | θ X1 (z)        θ X0 (z)       | seul : X1 (z) ; X0 (z)        | défaut → V6(X1) / V6(X0) projetés" % "critère")
for k, c in enumerate(CR):
    x1 = X1.X[:, :, k]; x0 = X0.X[:, :, k]; vals, cnt = np.unique(np.round(x1[X1.M], 1), return_counts=True); cst = len(vals) == 1
    if cst: u = "—"
    else:
        a, za = zc(X1, [X1.Xm[:, :, k] / 10], T1); b, zb = zc(X0, [X0.Xm[:, :, k] / 10], T0); u = "%+.3f (%+5.1f) ; %+.3f (%+5.1f)" % (a[0], za[0], b[0], zb[0])
    print("  %-12s %.3f    %.3f   | %5.1f %% à %5.1f               | %+.4f (%+5.1f)  %+.4f (%+5.1f) | %-29s | %5.2f → %5.2f / %5.2f %%" %
          (c, np.nanmean(concordance(x1, X1.M, X1.Y)), np.nanmean(concordance(x0, X0.M, X0.Y)), 100 * cnt.max() / cnt.sum(), vals[cnt.argmax()], th1[k], 0 if cst else th1[k] / se1[k], th0[k], 0 if cst else th0[k] / se0[k], u, 100 * Pd[k], 100 * w1[k], 100 * w0[k]))
Xc = X1.Xm - (X1.Xm.sum(1, keepdims=True) / X1.N[:, None, None]); Xc = Xc[X1.M]; sd = Xc.std(0); ok = sd > 1e-9; Cc = np.corrcoef(Xc[:, ok].T); nomok = [c for c, o in zip(CR, ok) if o]
pr = sorted([(abs(Cc[i, j]), nomok[i], nomok[j], Cc[i, j]) for i in range(len(nomok)) for j in range(i)], reverse=True)[:12]
print("  REDONDANCES — corrélations intra-course les plus fortes (X1) : " + " ; ".join("%s↔%s %+.2f" % (a, b, r) for _, a, b, r in pr))
for a_, b_ in (('divergence', 'cote'), ('elo', 'forme'), ('progression', 'forme')):
    out = []
    for g in (X1, X0):
        th, z = zc(g, [g.Xm[:, :, K[a_]] / 10, g.Xm[:, :, K[b_]] / 10], np.ones(g.nR, bool)); out.append("%s : %s %+.3f (z %+.1f), %s %+.3f (z %+.1f)" % (g.nom, a_, th[0], z[0], b_, th[1], z[1]))
    print("  logit à deux critères [%s, %s] — %s" % (a_, b_, " | ".join(out)))
print("  RETRAIT d'un groupe de critères du modèle V6 libre (θ ré-estimé sur X1 sans eux, appliqué figé à X0) :")
fl = fiche(X0, L(X0, th1), p=softmax(L(X0, th1), X0.M))
for lab, grp in (("cote", ['cote']), ("divergence", ['divergence']), ("cote + divergence (IA sans le marché)", ['cote', 'divergence']), ("elo", ['elo']), ("progression", ['progression']), ("placeDepart", ['placeDepart']), ("forme", ['forme']),
                 ("les 8 critères |z| < 2 dans X1 ET X0 (constance, discipline, distSpec, jockey, hippo, terrain, poidsRel, gains)", ['constance', 'discipline', 'distSpec', 'jockey', 'hippo', 'terrain', 'poidsRel', 'gains'])):
    keep = np.array([c not in grp for c in CR]); th = estimer(X1.Xm[:, :, keep] / 10, X1.M, X1.Y, 1e-2); s = (X0.Xm[:, :, keep] / 10) @ th; f = fiche(X0, s, p=softmax(s, X0.M))
    d = f['ll'] - fl['ll']; lo, hi = ic_jours(d, X0.jour, 2000); dt = f['t1'] - fl['t1']; a, b = ic_jours(dt, X0.jour, 2000)
    print("    sans %-40s log-loss %.4f (Δ %+.4f [%+.4f ; %+.4f]%s) TOP1 %.2f %% (Δ %+.2f [%+.2f ; %+.2f]%s)" % (lab[:40], f['ll'].mean(), d.mean(), lo, hi, '*' if lo > 0 or hi < 0 else ' ', 100 * f['t1'].mean(), 100 * dt.mean(), 100 * a, 100 * b, '*' if a > 0 or b < 0 else ' '))

# ═══════════ G. contrôle indépendant de f40 ═══════════
print("\n=== G. CONTRÔLE INDÉPENDANT de deux chiffres de f40 (poids porté, galop)")
for g in (X1, X0):
    gal = np.isin(g.disc, ['PLAT', 'HAIE', 'STEEPLECHASE', 'CROSS']); pr_ = g.X[:, :, K['poidsRel']]; var = np.array([pr_[r, g.M[r]].std() > 1e-9 for r in range(g.nR)]); sel = gal & var
    th, z = zc(g, [S(g, w1) / 10, g.Xm[:, :, K['poidsRel']] / 10], gal)
    print("  %s : concordance de la note poidsRel, galop où elle varie (n=%d) : %.3f | coefficient à score V6 donné, galop : %+.4f (z %+.1f)" % (g.nom, sel.sum(), np.nanmean(concordance(pr_, g.M, g.Y)[sel]), th[1], z[1]))
