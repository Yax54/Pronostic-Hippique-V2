#!/usr/bin/env python3
"""f20 — MATRICE A→H SUR POPULATION IDENTIQUE.

Population : les 2 534 courses du corpus d'origine (01/10 → 11/12/2026). Épreuve : jours ≥ 48 (847 courses), jamais
utilisée pour estimer ni pour choisir un réglage. O = notes du moteur du 13/12 (« anciens critères ») ; X1c = MÊMES
courses, MÊMES partants, notes du moteur actuel (« critères corrigés » : musique V-M3, ELO V-E1).
Toutes les performances sont PRÉQUENTIELLES : chaque course est notée avec ce qui était connu le matin.
Marché = cote de référence d'AVANT course (T−30). La cote finale (`coteDir`) est postérieure au départ : jamais utilisée.
ROI = dividendes OFFICIELS (rapports définitifs), 1 € sur le favori du modèle."""
import numpy as np, time, json
from f_lib import *
t0 = time.time(); O = charger("O"); X1 = charger("X1")
clesO = set(O.cle); Xc = sous_jeu(X1, np.array([k in clesO for k in X1.cle]))
assert Xc.nR == O.nR and (Xc.cle == O.cle).all() and (Xc.jour == O.jour).all() and (Xc.num == O.num).all() and (Xc.place == O.place).all(), "populations non identiques"
print("POPULATION IDENTIQUE vérifiée : %d courses, %d partants, mêmes clés, mêmes jours, mêmes numéros, mêmes arrivées." % (O.nR, O.M.sum()))
tr, te = O.tr, O.te; adm = O.adm; JMIN = 10; trv = tr & (O.jour >= JMIN)

print("\n═══ 1. RÉGLAGE DE ρ (V6) — décidé sur les jours %d à 47 SEULEMENT, performance préquentielle, épreuve non regardée" % JMIN)
RHOS = (1e-4, 0.3, 1.0, 3.0, 10.0, 30.0); choix = {}
for nom, g in (("anciens critères", O), ("critères corrigés", Xc)):
    best = None
    for rho in RHOS:
        _, s, _ = simuler_v6(g, rho, jours=range(JMIN, 48)); p, b = proba(g, s, trv); l = ll_course(p, g.Y)[trv].mean(); t1 = top1_course(s, g.M, g.Y)[trv].mean()
        print(f"  {nom:18s} ρ = {rho:7.4f} : log-loss {l:.4f}  TOP1 {100*t1:5.2f} %  (β = {b:.4f})")
        if best is None or l < best[0]: best = (l, rho)
    choix[nom] = best[1]; print(f"  ⇒ ρ retenu pour « {nom} » : {best[1]}")

print("\n═══ 2. LES HUIT CONFIGURATIONS — épreuve, %d courses (jours 48 à 71)" % te.sum())
R = {}
def conf(code, nom, g, s, tr_beta=tr, p=None):
    if p is None: p, b = proba(g, s, tr_beta)
    R[code] = mesurer(g, s, p, te); R[code]['_s'] = s; print(ligne(g, f"{code}. {nom}", R[code], te)); return R[code]
W0, _, _ = simuler_v1(O, apprendre=False); conf("A", "défauts SANS apprentissage, anciens crit.", O, np.einsum('rnk,rk->rn', O.Xm, W0))
W1o, w1o, _ = simuler_v1(O);  conf("B", "apprentissage ACTUEL (V1), anciens crit.", O, np.einsum('rnk,rk->rn', O.Xm, W1o))
W1x, w1x, _ = simuler_v1(Xc); conf("C", "apprentissage ACTUEL (V1), crit. corrigés", Xc, np.einsum('rnk,rk->rn', Xc.Xm, W1x))
W6o, s6o, THo = simuler_v6(O, choix["anciens critères"]);  conf("D", "V6 projeté (bornes), anciens crit.", O, s6o, trv)
W6x, s6x, THx = simuler_v6(Xc, choix["critères corrigés"]); conf("E", "V6 projeté (bornes), crit. corrigés", Xc, s6x, trv)
_, s7x, TH7 = simuler_v6(Xc, choix["critères corrigés"], projete=False)
conf("F", "V6 LIBRE θ direct, p = softmax(θ·x) β=1", Xc, s7x, p=softmax(s7x, Xc.M))
conf("F'", "V6 LIBRE + recalibrage β (app.)", Xc, s7x, trv)
pm, lpm, gm = marche(O, tr); R["G"] = mesurer(O, lpm, pm, te); R["G"]['_s'] = lpm

print("\n═══ 3. COMPARAISONS APPARIÉES PAR COURSE — IC 95 % par journées ; « * » = intervalle excluant zéro")
for nom, a, b in (("B − A  effet de l'apprentissage actuel", "B", "A"), ("C − B  effet des critères corrigés sous V1", "C", "B"), ("D − B  V6 contre V1, anciens critères", "D", "B"),
                  ("E − C  V6 contre V1, critères corrigés", "E", "C"), ("E − D  effet des critères corrigés sous V6", "E", "D"), ("E − B  V6+corrigés contre l'existant", "E", "B"),
                  ("F − E  coût des bornes (libre − projeté)", "F", "E"), ("F' − F apport du recalibrage β", "F'", "F")):
    print(paire(O, nom, R[a], R[b], te))

sel = te & adm
print("\n═══ 4. FACE AU MARCHÉ — épreuve à cote de référence d'avant course complète : %d courses (γ = %.3f, ajusté sur l'apprentissage)" % (sel.sum(), gm))
print(ligne(O, "G. MARCHÉ seul (1/cote T−30)^γ", R["G"], sel))
for c, nom in (("B", "V1 anciens"), ("C", "V1 corrigés"), ("E", "V6 projeté corrigés"), ("F", "V6 libre corrigés")): print(ligne(O, f"{c}. {nom} (mêmes {sel.sum()} courses)", R[c], sel))
for nom, a in (("B − G  V1 anciens − marché", "B"), ("E − G  V6 projeté corrigés − marché", "E"), ("F − G  V6 libre corrigés − marché", "F")): print(paire(O, nom, R[a], R["G"], sel))
# H : le marché en décalage (offset) + l'IA. θ = 0 ⇔ l'IA n'ajoute rien à la cote.
tra = tr & adm; hors = [K[c] for c in CR if c != 'cote']
def H(code, nom, F, l2):
    th, cv = clogit(F[tra], O.M[tra], O.Y[tra], l2=l2); s = F @ th; p = softmax(s, O.M); R[code] = mesurer(O, s, p, sel); print(ligne(O, f"{code}. {nom}", R[code], sel)); print(paire(O, f"{code} − G", R[code], R["G"], sel)); return th, cv
th, cv = H("H1", "marché + score V6 libre (2 coefficients)", np.stack([lpm, np.where(O.M, s7x, 0.0)], 2), 0.0)
print("      coefficients : ln p_marché %+.3f (z %+.1f) ; score V6 %+.3f (z %+.1f)" % (th[0], th[0] / np.sqrt(cv[0, 0]), th[1], th[1] / np.sqrt(cv[1, 1])))
th, cv = H("H2", "marché + 18 critères corrigés hors cote", np.concatenate([lpm[:, :, None], Xc.Xm[:, :, hors] / ECH], 2), choix["critères corrigés"])
z = th / np.sqrt(np.diag(cv)); o = np.argsort(-np.abs(z[1:]))[:6]; print("      |z| les plus forts à cote donnée : " + " ; ".join(f"{CR[hors[i]]} {th[i+1]:+.3f} (z {z[i+1]:+.1f})" for i in o) + "   [Bonferroni 18 critères : |z| ≥ 2,99]")

print("\n═══ 5. CALIBRATION — prévu → observé (%), partants de l'épreuve")
for c, g in (("B", O), ("E", Xc), ("F", Xc), ("G", O)):
    s_ = sel if c == "G" else te; e, det = ece(g, R[c]['_p'], s_); print(f"  {c} ECE {e:.2f} pts : " + " ; ".join(f"[{100*a:.0f};{100*b:.0f}[ {x:.1f}→{y:.1f} (n={n})" for a, b, n, x, y in det))

print("\n═══ 6. PAR DISCIPLINE ET PAR TAILLE DE CHAMP — épreuve : TOP1 %% / log-loss")
def grp(nom, m):
    if (m & te).sum() >= 20: print(f"  {nom:16s} n={int((m&te).sum()):4d} | " + " | ".join(f"{c} {100*R[c]['G1'][m&te].mean():5.1f} / {R[c]['ll'][m&te].mean():.3f}" for c in ("A", "B", "C", "D", "E", "F")))
for d in ('ATTELE', 'MONTE', 'PLAT', 'HAIE', 'STEEPLECHASE'): grp(d, O.disc == d)
for a, b in ((2, 6), (7, 9), (10, 12), (13, 15), (16, 99)): grp(f"{a}–{b} partants", (O.N >= a) & (O.N <= b))

print("\n═══ 7. STABILITÉ ET COEFFICIENTS")
for nom, W in (("V1 anciens", W1o), ("V1 corrigés", W1x), ("V6 anciens", W6o), ("V6 corrigés", W6x)):
    js = [j for j in range(JMIN, 72) if (O.jour == j).any()]; h = [W[O.jour == j][0] for j in js]; v = [np.abs(h[i + 1] - h[i]).sum() * 100 for i in range(len(h) - 1)]
    print(f"  {nom:12s} variation quotidienne des poids : moyenne {np.mean(v):.2f} points ; 2e moitié {np.mean(v[len(v)//2:]):.2f} ; max {np.max(v):.2f}")
jf = max(THx); thf = THx[jf]; wf = poids_v6(thf)
print("  V6 corrigés, dernier jour (θ sur notes/100 ; poids projeté ; borne) :")
for k, c in enumerate(CR): print(f"    {c:12s} θ {thf[k]:+8.4f}   poids {100*wf[k]:6.2f} %   [{100*LO[k]:4.1f};{100*HI[k]:4.1f}] {'PLANCHER' if abs(wf[k]-LO[k])<1e-9 else 'PLAFOND' if abs(wf[k]-HI[k])<1e-9 else ''}   | V1 fin {100*w1x[k]:6.2f} %")
json.dump({"rho": choix, "jmin": JMIN}, open("/home/user/recherche_math/resultats/f20_reglages.json", "w"))
print("\ndurée %.0f s" % (time.time() - t0))
