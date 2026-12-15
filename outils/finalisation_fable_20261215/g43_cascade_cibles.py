#!/usr/bin/env python3
"""g43 — (exécution b1c2bd0e1108) CONSÉQUENCE de la règle « conseiller B si P_B recalée ≥ cible de réussite de B » sur le pari
UNIQUE conseillé par course. Ordre de la cascade ordinaire de production conservé (CG → CP → SG → G+P → SP → G+P → abstention).
Non repris : branches Quinté+/Quarté+, Tiercé, garde « équilibre » des couplés (remplacée par la probabilité du couplé).
Recalage (a, b) estimé sur X1 hors échantillon ; application FIGÉE à X0 ; dividendes officiels."""
import sys, io, contextlib, numpy as np
D = "/home/user/flutter_app/outils/finalisation_fable_20261215"; sys.path.insert(0, D)
src = open(D + "/g42_regles_et_sequentiel.py").read(); a_ = src.index("def rapports(g):"); b_ = src.index("for e, lab, cible, ok1, ok0 in")
with contextlib.redirect_stdout(io.StringIO()): exec(open(D + "/g41_placement_et_parametres.py").read().split("# ── B. variable de décision")[0]); exec(src[a_:b_].replace("T1, T0)", "None, None)"))
C = {}
for e, ok1 in (('SG', np.ones(X1.nR, bool)), ('SP', X1.ins >= 4), ('CG', X1.N >= 2), ('CP', X1.N >= 3)):
    a, b = recal(H1[e][ok1], Y1[e][ok1].astype(float)); C[e] = 1 / (1 + np.exp(-(a + b * lg(H0[e]))))
C['SP'] = np.where(X0.ins >= 4, C['SP'], 0); C['CP'] = np.where(X0.N >= 3, C['CP'], 0)
cote = X0.cref[X0.ar, o0[:, 0]]; cc = ~np.isnan(cote) & (cote > 0) & (cote < 99); cote = np.nan_to_num(cote, nan=99.0)
def cascade(tSG, tSP, tCG, tCP, tGP):
    cs = [C['CG'] >= tCG, C['CP'] >= tCP, cc & (C['SG'] >= tSG) & (cote <= 8), cc & (C['SG'] >= tSG), C['SP'] >= tSP, cc & (C['SP'] >= tGP)]
    lab = np.array(['CG', 'CP', 'SG', 'GP', 'SP', 'GP', 'ABS']); return lab[np.select(cs, list(range(6)), default=6)]
EV = {'SG': Y0['SG'], 'SP': Y0['SP'], 'GP': Y0['SP'], 'CG': Y0['CG'], 'CP': Y0['CP']}; RT = dict(ret0); RT['GP'] = (ret0['SG'] + ret0['SP']) / 2
NOM = {'SG': 'Simple Gagnant', 'GP': 'Gagnant+Placé', 'SP': 'Simple Placé', 'CG': 'Couplé Gagnant', 'CP': 'Couplé Placé'}
def bilan(titre, typ, cibles):
    print("  " + titre); tot = ok = 0; mise = gain = 0.0
    for t in ('SG', 'GP', 'SP', 'CG', 'CP'):
        s = typ == t; n = int(s.sum())
        if not n: print("    %-15s jamais conseillé" % NOM[t]); continue
        y = EV[t][s].astype(float); tot += n; ok += int(y.sum()); k = s & ~np.isnan(RT[t]); v = RT[t][k] - 1; txt = ""
        if k.sum() >= 30: lo, hi = ic_jours(v, X0.jour[k], 1000); txt = " ; ROI officiel %+6.1f %% [%+6.1f ; %+6.1f] (n=%d)" % (100 * v.mean(), 100 * lo, 100 * hi, k.sum()); mise += k.sum(); gain += v.sum()
        if n >= 30: lo, hi = ic_jours(y, X0.jour[s], 1000); ic = " [%4.1f ; %4.1f]" % (100 * lo, 100 * hi)
        else: ic = ""
        print("    %-15s %4d courses (%4.1f %%) ; réussite %5.1f %%%s pour une cible de %d %%%s" % (NOM[t], n, 100 * n / X0.nR, 100 * y.mean(), ic, cibles[t], txt))
    print("    → pari conseillé dans %.1f %% des courses ; ABSTENTION %.1f %% ; réussite d'ensemble %.1f %% ; ROI officiel d'ensemble (paris à dividende connu) %+.1f %%" % (100 * tot / X0.nR, 100 * (typ == 'ABS').mean(), 100 * ok / max(tot, 1), 100 * gain / max(mise, 1)))
print("=== CASCADE ORDINAIRE AVEC LA RÈGLE « P_B ≥ cible » — X0 (2 044 courses), poids V6 de X1 figés, β = %.4f" % beta)
bilan("R1. cibles ACTUELLES de l'application : SG 30, G+P 35, SP 50, CG 35, CP 45", cascade(.30, .50, .35, .45, .35), {'SG': 30, 'GP': 35, 'SP': 50, 'CG': 35, 'CP': 45})
bilan("R2. mêmes cibles, SANS repli Gagnant+Placé sur P_SP ≥ 35 %% (G+P seulement quand P_SG ≥ 30 %% et cote > 8)", cascade(.30, .50, .35, .45, 9.9), {'SG': 30, 'GP': 35, 'SP': 50, 'CG': 35, 'CP': 45})
print("  marges : P_SG ≥ 0,30 dans %.1f %% des courses ; P_SP ≥ 0,50 dans %.1f %% ; P_SP ≥ 0,35 dans %.1f %% ; P_CG ≥ 0,35 dans %.1f %% ; P_CP ≥ 0,45 dans %.1f %%" % tuple(100 * (C[e] >= t).mean() for e, t in (('SG', .30), ('SP', .50), ('SP', .35), ('CG', .35), ('CP', .45))))
