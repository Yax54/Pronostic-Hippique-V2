#!/usr/bin/env python3
"""f20 — CONFIRMATION SUR UNE PÉRIODE RÉELLEMENT INDÉPENDANTE (priorité 1).

X0 = 01/08 → 30/09/2026. Ces courses n'ont servi NI à estimer un coefficient, NI à choisir une variante, NI à fixer un
paramètre : elles ont été collectées le 15/12/2026, après la publication de toutes les conclusions (13-14/12).
Tout ce qui est « figé » ci-dessous est estimé sur X1 (01/10 → 14/12/2026) et appliqué à X0 SANS AUCUN réajustement.
⚠️ X0 est ANTÉRIEURE à X1 : c'est une confirmation hors période, pas une prévision du futur. La stationnarité entre
   août-septembre et octobre-décembre est une hypothèse, ni plus ni moins forte dans un sens que dans l'autre.
⚠️ L'ELO repart de zéro au 01/08 dans X0, comme il repartait de zéro au 01/10 dans X1 (même protocole)."""
import sys, numpy as np
sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215"); from f_lib import *
X1 = charger('X1'); X0 = charger('X0'); r1, r0 = Rejeu(X1), Rejeu(X0)
def sc(g, W): return np.einsum('rnk,rk->rn', g.Xm, W)
print("X1 (estimation) : %d courses, %d partants, jours %d | X0 (confirmation) : %d courses, %d partants, jours %d ; dernier tiers (jours ≥ %d) : %d courses ; cote de référence admissible : %d" %
      (X1.nR, X1.M.sum(), X1.jour.max() + 1, X0.nR, X0.M.sum(), X0.jour.max() + 1, X0.jt, X0.te.sum(), X0.adm.sum()))
tout1 = np.ones(X1.nR, bool); tout0 = np.ones(X0.nR, bool)

# ── paramètres FIGÉS, estimés sur X1 entier ────────────────────────────────────────────────────────────────────────────
th1 = estimer(X1.Xm / 10, X1.M, X1.Y, 1e-2); I1 = information(X1.Xm / 10, X1.M, th1); w1 = poids_de(th1)
bV = beta_softmax(sc(X1, np.tile(w1, (X1.nR, 1))), X1.M, X1.Y)
Pd = projeter(DEF.copy()); bD = beta_softmax(sc(X1, np.tile(Pd, (X1.nR, 1))), X1.M, X1.Y)
WB1, wB1, wdB1 = r1.actuelle(True); bA = beta_softmax(sc(X1, WB1), X1.M, X1.Y)
gam = beta_softmax(X1.lpm[X1.adm], X1.M[X1.adm], X1.Y[X1.adm])
s1v = sc(X1, np.tile(w1, (X1.nR, 1))); Z1 = np.stack([s1v, s1v * np.log(X1.N / 12.0)[:, None]], 2); thN, _ = clogit(Z1, X1.M, X1.Y, l2=0.0)
print("FIGÉS (X1) : β défauts %.4f ; β apprentissage actuel %.4f ; β V6 %.4f ; β(N) V6 : b0 %.4f b1 %+.4f ; γ marché %.3f" % (bD, bA, bV, thN[0], thN[1], gam))
print("  poids V6 figés (%%) : " + " ".join("%s=%.2f" % (c, 100 * w1[k]) for k, c in enumerate(CR)))
print("  θ V6 figés (par 10 points) : " + " ".join("%s=%+.4f" % (c, th1[k]) for k, c in enumerate(CR)))
np.save("/home/user/recherche_math/resultats/f20_theta_X1_complet.npy", th1); np.save("/home/user/recherche_math/resultats/f20_info_X1_complet.npy", I1); np.save("/home/user/recherche_math/resultats/f20_poids_X1_complet.npy", w1)

# ── configurations sur X0 ──────────────────────────────────────────────────────────────────────────────────────────────
F = {}; S = {}
S['E0'] = sc(X0, np.tile(Pd, (X0.nR, 1))); F['E0'] = fiche(X0, S['E0'], beta=bD)
WA0, wA0, wdA0 = r0.actuelle(True); S['E1'] = sc(X0, WA0); F['E1'] = fiche(X0, S['E1'])
_, S['E2'], w20, _ = r0.v6(); F['E2'] = fiche(X0, S['E2'])
S['E3'] = sc(X0, np.tile(w1, (X0.nR, 1))); F['E3'] = fiche(X0, S['E3'], beta=bV)
S['E3N'] = S['E3']; ZN = np.stack([S['E3'], S['E3'] * np.log(X0.N / 12.0)[:, None]], 2); F['E3N'] = fiche(X0, S['E3'], p=softmax(ZN @ thN, X0.M))
S['E3L'] = (X0.Xm / 10) @ th1; F['E3L'] = fiche(X0, S['E3L'], p=softmax(S['E3L'], X0.M))
_, S['E4'], w40, _ = r0.v6(theta0=th1, P0=I1, w0=w1, jmin=1); F['E4'] = fiche(X0, S['E4'], beta=bV)
DN0 = r0.DN; W5 = np.stack([wdB1.get(d, wB1) for d in DN0]); S['E5'] = sc(X0, W5); F['E5'] = fiche(X0, S['E5'], beta=bA)
FM = fiche(X0, X0.lpm, p=softmax(gam * X0.lpm, X0.M))
NOM = {'E0': "E0 défauts de production, FIGÉS", 'E1': "E1 APPRENTISSAGE ACTUEL, depuis zéro (préq.)", 'E2': "E2 V6 quotidien projeté, depuis zéro (préq.)", 'E3': "E3 poids V6 de X1, FIGÉS (aucun apprentissage)",
       'E3N': "E3 + calibration β(N) figée", 'E3L': "E3' coefficients V6 libres de X1, FIGÉS", 'E4': "E4 V6 quotidien + a priori X1 (préq.)", 'E5': "E5 état final de l'apprentissage actuel sur X1, FIGÉ"}
for titre, sel in (("TOUT X0 (les configurations « depuis zéro » y incluent leur phase de démarrage)", tout0), ("DERNIER TIERS de X0 (jours ≥ %d) — protocole de la recherche d'origine" % X0.jt, X0.te)):
    print("\n=== %s" % titre)
    for k in ('E0', 'E1', 'E2', 'E3', 'E3N', 'E3L', 'E4', 'E5'): print(ligne(NOM[k], F[k], X0, sel) + ("  β=%.4f" % F[k]['beta'] if F[k]['beta'] is not None else ""))
    print("  ÉCARTS APPARIÉS (IC 95 % par journées ; * = excluant zéro) :")
    for a, b, n in (('E1', 'E0', "apprentissage actuel − défauts"), ('E2', 'E1', "V6 depuis zéro − apprentissage actuel"), ('E3', 'E1', "poids V6 figés − apprentissage actuel"), ('E3', 'E0', "poids V6 figés − défauts"),
                    ('E3', 'E5', "poids V6 figés − état final actuel figé"), ('E5', 'E0', "état final actuel figé − défauts"), ('E4', 'E3', "V6 + a priori (préq.) − poids V6 figés"), ('E4', 'E2', "V6 + a priori − V6 depuis zéro"),
                    ('E4', 'E1', "V6 + a priori − apprentissage actuel"), ('E3L', 'E3', "coefficients libres − poids projetés"), ('E3N', 'E3', "calibration β(N) − β unique")):
        print(paire(n, F[a], F[b], X0, sel))

print("\n=== CALIBRATION sur X0 de la probabilité de victoire (paramètres figés) — premier du classement, par taille de champ ; puis par tranche de probabilité, tous partants")
for k in ('E0', 'E3', 'E3N', 'E3L'):
    f = F[k]; fav = np.argsort(-np.where(X0.M, f['p'], -1), 1)[:, 0]; pf = f['p'][X0.ar, fav]; t = []
    for a, b, lab in ((0, 7, "≤7"), (8, 12, "8-12"), (13, 99, "≥13")):
        s = (X0.N >= a) & (X0.N <= b); t.append("%s n=%d prévu %.1f %% observé %.1f %%" % (lab, s.sum(), 100 * pf[s].mean(), 100 * f['t1'][s].mean()))
    pp = f['p'][X0.M]; yy = (X0.Y > 0)[X0.M]; u = []
    for a, b in zip(BINS[:-1], BINS[1:]):
        s = (pp >= a) & (pp < b)
        if s.sum() >= 20: u.append("[%d;%d[ %.1f→%.1f (n=%d)" % (100 * a, min(100, 100 * b), 100 * pp[s].mean(), 100 * yy[s].mean(), s.sum()))
    print("  %-46s ECE %.2f pt | %s\n      prévu→observé (%%) : %s" % (NOM[k], 100 * ece(f['p'], X0.Y, X0.M, tout0), " ; ".join(t), " ; ".join(u)))

print("\n=== MARCHÉ et apport au-delà du marché sur X0 — courses à cote de référence admissible ; γ et coefficients FIGÉS sur X1")
a0 = X0.adm; print(ligne("F  MARCHÉ seul : (1/cote réf.)^γ", FM, X0, a0))
for k in ('E0', 'E1', 'E3', 'E3L', 'E4'): print(ligne(NOM[k], F[k], X0, a0))
print("  ÉCARTS APPARIÉS au marché :")
for k in ('E1', 'E3', 'E3L', 'E4'): print(paire("%s − marché" % k, F[k], FM, X0, a0))
a1 = X1.adm
for nom, f1, f0 in (("G3 marché + score V6 figé", s1v[:, :, None] / 10, S['E3'][:, :, None] / 10),
                    ("G4 marché + 15 critères hors cote", X1.Xm[:, :, [K[c] for c in CR if c not in ('cote', 'divergence', 'mouvCote', 'entraineur')]] / 10, X0.Xm[:, :, [K[c] for c in CR if c not in ('cote', 'divergence', 'mouvCote', 'entraineur')]] / 10)):
    Zt = np.concatenate([X1.lpm[:, :, None], f1], 2); th = estimer(Zt[a1], X1.M[a1], X1.Y[a1], 1e-2); Ze = np.concatenate([X0.lpm[:, :, None], f0], 2); f = fiche(X0, Ze @ th, p=softmax(Ze @ th, X0.M))
    print(ligne(nom, f, X0, a0)); print(paire("…  − marché seul", f, FM, X0, a0))

print("\n=== ÉTAT DES POIDS en fin de X0")
print("  critère       défauts   actuel(X0)   V6 zéro(X0)   V6 figé(X1)   V6+a priori(X0)   au plancher/plafond sous l'apprentissage actuel")
for k, c in enumerate(CR): print("  %-12s  %6.2f     %6.2f       %6.2f        %6.2f         %6.2f        %s" % (c, 100 * Pd[k], 100 * wA0[k], 100 * w20[k], 100 * w1[k], 100 * w40[k], 'PLANCHER' if abs(wA0[k] - LO[k]) < 1e-9 else 'PLAFOND' if abs(wA0[k] - HI[k]) < 1e-9 else ''))
thX0 = estimer(X0.Xm / 10, X0.M, X0.Y, 1e-2); ok = [k for k in range(19) if abs(th1[k]) > 1e-6 or abs(thX0[k]) > 1e-6]
print("  STABILITÉ des coefficients V6 entre X1 et X0 (estimations séparées) : corrélation %.3f ; signes opposés : %s" % (np.corrcoef(th1[ok], thX0[ok])[0, 1], ", ".join("%s (%+.3f / %+.3f)" % (CR[k], th1[k], thX0[k]) for k in ok if th1[k] * thX0[k] < 0) or "aucun"))
H0 = information(X0.Xm / 10, X0.M, thX0) + 1e-2 * np.eye(19); se0 = np.sqrt(np.diag(np.linalg.inv(H0))); H1 = I1 + 1e-2 * np.eye(19); se1 = np.sqrt(np.diag(np.linalg.inv(H1)))
print("  critère       θ X1 (z)          θ X0 (z)          écart en erreurs-types")
for k, c in enumerate(CR): print("  %-12s  %+.4f (%+5.1f)   %+.4f (%+5.1f)    %+5.1f" % (c, th1[k], th1[k] / se1[k], thX0[k], thX0[k] / se0[k], (th1[k] - thX0[k]) / np.hypot(se1[k], se0[k])))

print("\n=== COMPLÉMENT 1. PEUT-ON GARDER LA RÈGLE D'APPRENTISSAGE ACTUELLE EN CHANGEANT SEULEMENT LES POIDS DE DÉPART ? (X0)")
W6_, w6f, wd6 = r0.actuelle(True, w0=w1); S['E6'] = sc(X0, W6_); F['E6'] = fiche(X0, S['E6']); NOM['E6'] = "E6 règle ACTUELLE démarrée depuis les poids V6"
for titre, sel in (("tout X0", tout0), ("dernier tiers", X0.te)):
    print("  [%s]" % titre); print("  " + ligne(NOM['E6'], F['E6'], X0, sel)); print("  " + ligne(NOM['E3'], F['E3'], X0, sel))
    print(paire("E6 − poids V6 figés (effet de la règle actuelle)", F['E6'], F['E3'], X0, sel)); print(paire("E6 − apprentissage actuel depuis les défauts", F['E6'], F['E1'], X0, sel))
print("  poids V6 de départ → poids en fin de X0 sous la règle actuelle (déplacement total %.1f points de poids) :" % (100 * np.abs(w6f - w1).sum()))
print("    " + " ".join("%s %.1f→%.1f%s" % (c, 100 * w1[k], 100 * w6f[k], '↓P' if abs(w6f[k] - LO[k]) < 1e-9 else '↑P' if abs(w6f[k] - HI[k]) < 1e-9 else '') for k, c in enumerate(CR)))
jj = [int(j) for j in np.unique(X0.jour)]; tr = [np.abs(W6_[X0.jour == j][0] - w1).sum() * 100 for j in jj]
print("    déplacement cumulé des poids GLOBAUX+DISCIPLINE vus par la 1re course du jour : j5 %.1f ; j10 %.1f ; j20 %.1f ; j40 %.1f ; fin %.1f points" % (tr[5], tr[10], tr[20], tr[40], tr[-1]))

print("\n=== COMPLÉMENT 2. MÊMES COMPARAISONS RESTREINTES AUX COURSES DONT LA COTE DE RÉFÉRENCE EST ANTÉRIEURE AU DÉPART (X0, n=%d)" % X0.adm.sum())
print("  (dans le rejeu, l'heure de départ est décalée au jour du rejeu : le contrôle RM-05 de la date du rapport y est donc inopérant ; les %d courses" % (~X0.adm).sum())
print("   dont au moins une cote de référence est datée après le départ réel sont écartées ici pour vérifier qu'elles ne portent pas le résultat)")
for a, b, n in (('E3', 'E1', "poids V6 figés − apprentissage actuel"), ('E3', 'E0', "poids V6 figés − défauts"), ('E4', 'E1', "V6 + a priori − apprentissage actuel"), ('E2', 'E1', "V6 depuis zéro − apprentissage actuel")):
    print(paire(n, F[a], F[b], X0, X0.adm))

print("\n=== COMPLÉMENT 3. VALIDATION DANS L'AUTRE SENS : poids V6 estimés sur X0 SEUL, appliqués FIGÉS à X1")
wX0 = poids_de(thX0); bX0 = beta_softmax(sc(X0, np.tile(wX0, (X0.nR, 1))), X0.M, X0.Y); bD0 = beta_softmax(S['E0'], X0.M, X0.Y)
R = {'V': fiche(X1, sc(X1, np.tile(wX0, (X1.nR, 1))), beta=bX0), 'A': fiche(X1, sc(X1, WB1)), 'D': fiche(X1, sc(X1, np.tile(Pd, (X1.nR, 1))), beta=bD0)}
for titre, sel in (("tout X1 (2 746 courses)", tout1), ("X1, jours ≥ 48 (l'apprentissage actuel y est installé)", X1.te)):
    print("  [%s]" % titre)
    for k, n in (('D', "défauts de production, figés"), ('A', "APPRENTISSAGE ACTUEL (préquentiel)"), ('V', "poids V6 de X0, FIGÉS (β=%.4f)" % bX0)): print("  " + ligne(n, R[k], X1, sel))
    print(paire("poids V6 de X0 figés − apprentissage actuel", R['V'], R['A'], X1, sel)); print(paire("poids V6 de X0 figés − défauts", R['V'], R['D'], X1, sel))

print("\n=== COMPLÉMENT 4. ESTIMATION FINALE SUR LES DEUX PÉRIODES RÉUNIES (01/08 → 14/12/2026)")
nmP = max(X1.nm, X0.nm)
def pad(a, nm): return np.concatenate([a, np.zeros((a.shape[0], nm - a.shape[1]) + a.shape[2:], a.dtype)], 1) if a.shape[1] < nm else a
XP = np.concatenate([pad(X0.Xm, nmP), pad(X1.Xm, nmP)]); MP = np.concatenate([pad(X0.M, nmP), pad(X1.M, nmP)]); YP = np.concatenate([pad(X0.Y, nmP), pad(X1.Y, nmP)])
thP = estimer(XP / 10, MP, YP, 1e-2); wP = poids_de(thP); IP = information(XP / 10, MP, thP); bP = beta_softmax(XP @ wP, MP, YP); seP = np.sqrt(np.diag(np.linalg.inv(IP + 1e-2 * np.eye(19))))
print("  %d courses, %d partants ; β = %.4f (pour mémoire : X1 seul %.4f ; X0 seul %.4f)" % (XP.shape[0], MP.sum(), bP, bV, bX0))
print("  critère       θ réunis (z)        poids RÉUNIS   poids X1 seul   poids X0 seul   borne [min ; max]   état")
for k, c in enumerate(CR): print("  %-12s  %+.4f (%+5.1f)     %6.2f %%       %6.2f %%        %6.2f %%        [%4.1f ; %4.1f]      %s" % (c, thP[k], thP[k] / seP[k], 100 * wP[k], 100 * w1[k], 100 * wX0[k], 100 * LO[k], 100 * HI[k], 'PLAFOND' if abs(wP[k] - HI[k]) < 1e-9 else 'plancher' if abs(wP[k] - LO[k]) < 1e-9 else ''))
print("  écart maximal entre poids réunis et poids X1 seul : %.2f point ; entre X1 seul et X0 seul : %.2f point" % (100 * np.abs(wP - w1).max(), 100 * np.abs(w1 - wX0).max()))
import json
json.dump(dict(_lisez_moi="Poids V6 : theta = coefficients du logit conditionnel par 10 points de note (rho = 0,01) ; poids = parties positives normalisees puis projetees par IaPoidsAdaptatifs.projeter ; information = matrice de Fisher 19x19 dans l'ordre de `criteres` (a priori gaussien de la mise a jour). NON ACTIVES : validation de l'utilisateur requise.",
               criteres=CR, rho=1e-2, echelle_notes=10.0,
               X1_seul=dict(periode="01/10/2026 -> 14/12/2026", courses=int(X1.nR), beta=float(bV), theta=[float(x) for x in th1], poids=[float(x) for x in w1], information=[[float(x) for x in r] for r in I1], statut="valides TELS QUELS sur X0 (periode independante)"),
               X0_seul=dict(periode="01/08/2026 -> 30/09/2026", courses=int(X0.nR), beta=float(bX0), theta=[float(x) for x in thX0], poids=[float(x) for x in wX0], statut="valides tels quels sur X1 (sens inverse)"),
               reunis=dict(periode="01/08/2026 -> 14/12/2026", courses=int(XP.shape[0]), beta=float(bP), theta=[float(x) for x in thP], poids=[float(x) for x in wP], information=[[float(x) for x in r] for r in IP], statut="procedure validee dans les deux sens ; ces valeurs exactes n'ont pas de periode d'epreuve propre")),
          open("/home/user/flutter_app/outils/finalisation_fable_20261215/resultats/parametres_poids_v6.json", "w"), indent=1, ensure_ascii=False)
