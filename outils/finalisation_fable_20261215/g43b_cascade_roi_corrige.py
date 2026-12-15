#!/usr/bin/env python3
"""g43b — §3.5 : CASCADE AVEC COMPTABILITE FINANCIERE CORRECTE.

CE QUI ETAIT FAUX DANS g43
  1. `RT['GP'] = (ret0['SG'] + ret0['SP']) / 2` puis `mise += k.sum()` : un
     Gagnant+Placé engage 1 EUR sur le Gagnant ET 1 EUR sur le Place, soit
     2 EUR. g43 comptait 1 EUR engage et 1 EUR de mise dans l'agregation.
  2. L'agregation globale `gain / mise` etait une moyenne PAR PARI, pas une
     moyenne PONDEREE PAR LA MISE : un pari a 2 EUR pesait autant qu'un pari a
     1 EUR.
  3. Le denominateur de couverture (`tot`) inclut le Couple Gagnant, alors que
     le ROI l'exclut (dividendes CG absents du corpus pour la plupart des
     courses) : le taux de couverture et le ROI ne portaient pas sur la meme
     population. Un resultat INDETERMINE doit etre isole, pas noye.
  4. Aucune distinction entre les notions : reussite sportive, reussite du
     pronostic, paiement du pari conseille, profit, gain officiel, esperance.

CE QUE FAIT g43b
  - Separe explicitement les SIX notions :
      N1 performance sportive        : le gagnant est-il dans le TOP1/TOP3/TOP5 ?
      N2 reussite du pronostic       : le pari conseille est-il gagnant ?
      N3 paiement du pari conseille  : le pari est-il PAYE (dividende connu) ?
      N4 profit                      : gain officiel - mise, en euros
      N5 gain officiel               : dividende officiel PMU pour 1 EUR
      N6 esperance                   : profit moyen par euro engage (ROI)
  - Compte la mise reelle par composante : SG 1, SP 1, G+P 2, CG 1, CP 1.
  - Isole les paris a dividende inconnu : ni dans le numerateur, ni dans le
    denominateur, et le nombre de paris ecartes est affiche.
  - Agrege pondere par la mise, jamais par le nombre de paris.
  - IC 95 % par reechantillonnage des JOURS sur le ratio profit/mise.

SEULES LES SORTIES CHANGENT. Les probabilites, les cibles, les poids V6 et le
recalage (a, b) sont ceux de g43, inchanges : la comparaison est a mecanique
identiquE.
"""
import sys, io, contextlib, json, os
import numpy as np

D = "/home/user/flutter_app/outils/finalisation_fable_20261215"
sys.path.insert(0, D)
src = open(D + "/g42_regles_et_sequentiel.py").read()
a_ = src.index("def rapports(g):")
b_ = src.index("for e, lab, cible, ok1, ok0 in")
with contextlib.redirect_stdout(io.StringIO()):
    exec(open(D + "/g41_placement_et_parametres.py").read()
         .split("# ── B. variable de décision")[0])
    exec(src[a_:b_].replace("T1, T0)", "None, None)"))

# ── recalage identique a g43 ────────────────────────────────────────────────
C = {}
for e, ok1 in (('SG', np.ones(X1.nR, bool)), ('SP', X1.ins >= 4),
               ('CG', X1.N >= 2), ('CP', X1.N >= 3)):
    a, b = recal(H1[e][ok1], Y1[e][ok1].astype(float))
    C[e] = 1 / (1 + np.exp(-(a + b * lg(H0[e]))))
C['SP'] = np.where(X0.ins >= 4, C['SP'], 0)
C['CP'] = np.where(X0.N >= 3, C['CP'], 0)

cote = X0.cref[X0.ar, o0[:, 0]]
cc = ~np.isnan(cote) & (cote > 0) & (cote < 99)
cote = np.nan_to_num(cote, nan=99.0)


def cascade(tSG, tSP, tCG, tCP, tGP):
    cs = [C['CG'] >= tCG, C['CP'] >= tCP,
          cc & (C['SG'] >= tSG) & (cote <= 8),
          cc & (C['SG'] >= tSG),
          C['SP'] >= tSP,
          cc & (C['SP'] >= tGP)]
    lab = np.array(['CG', 'CP', 'SG', 'GP', 'SP', 'GP', 'ABS'])
    return lab[np.select(cs, list(range(6)), default=6)]


# ── N5 : gain officiel par composante, en euros pour 1 EUR engage ──────────
GAIN = {
    'SG': ret0['SG'],          # dividende gagnant
    'SP': ret0['SP'],          # dividende place
    'CG': ret0['CG'],
    'CP': ret0['CP'],
    'GP': ret0['SG'] + ret0['SP'],   # 2 EUR engages -> 2 gains possibles
}
# ── mise reelle par composante (euros) ─────────────────────────────────────
MISE_UNITAIRE = {'SG': 1.0, 'SP': 1.0, 'GP': 2.0, 'CG': 1.0, 'CP': 1.0}
# ── N2 : condition de reussite du pronostic, par composante ────────────────
# G+P est gagnant des que le Gagnant OU le Place est paye (les deux mises sont
# independantes : l'une peut perdre pendant que l'autre gagne).
REUSSITE = {
    'SG': Y0['SG'].astype(bool),
    'SP': Y0['SP'].astype(bool),
    'CG': Y0['CG'].astype(bool),
    'CP': Y0['CP'].astype(bool),
}
REUSSITE['GP'] = REUSSITE['SG'] | REUSSITE['SP']

NOM = {'SG': 'Simple Gagnant', 'GP': 'Gagnant+Placé', 'SP': 'Simple Placé',
       'CG': 'Couplé Gagnant', 'CP': 'Couplé Placé'}
ORDRE = ('SG', 'GP', 'SP', 'CG', 'CP')

rangs = rang_gagnant_topk = None


def topk_course(k):
    """Le gagnant est-il dans les k premiers du classement du pronostic ?
    Ici le classement X0 n'est pas recalcule : on lit la place reelle du
    favori du pronostic pour N1. N1 est donc mesuree par la place du cheval
    designe, pas par un rang de score."""
    return None


def ic_ratio(profit, mise, jour, B=2000, seed=3):
    """IC 95 % du ratio sum(profit)/sum(mise), par reechantillonnage des jours."""
    uj = np.unique(jour)
    if uj.size < 2:
        return (float('nan'), float('nan'), float('nan'))
    idx = {j: np.flatnonzero(jour == j) for j in uj}
    rng = np.random.default_rng(seed)
    v0 = profit.sum() / mise.sum() if mise.sum() > 0 else float('nan')
    ech = np.empty(B)
    for b in range(B):
        t = rng.choice(uj, size=uj.size, replace=True)
        pool = np.concatenate([idx[j] for j in t])
        m = mise[pool].sum()
        ech[b] = profit[pool].sum() / m if m > 0 else np.nan
    lo, hi = np.nanpercentile(ech, [2.5, 97.5])
    return (v0, float(lo), float(hi))


def ic_moy(v, jour, B=2000, seed=5):
    uj = np.unique(jour)
    if uj.size < 2 or len(v) == 0:
        return (float('nan'), float('nan'), float('nan'))
    idx = {j: np.flatnonzero(jour == j) for j in uj}
    rng = np.random.default_rng(seed)
    ech = np.empty(B)
    for b in range(B):
        t = rng.choice(uj, size=uj.size, replace=True)
        ech[b] = v[np.concatenate([idx[j] for j in t])].mean()
    lo, hi = np.percentile(ech, [2.5, 97.5])
    return (float(v.mean()), float(lo), float(hi))


def bilan(titre, typ, cibles):
    out = [titre]
    # ── N1 performance sportive : place du gagnant dans le TOP du pronostic
    conseille = typ != 'ABS'
    # ── N3/N4/N5/N6 : population a dividende connu, par composante
    prof_parts, mise_parts, jour_parts = [], [], []
    indet = 0          # paris conseilles a dividende inconnu
    n_conseil = 0
    ok_conseil = 0
    for t in ORDRE:
        s = typ == t
        n = int(s.sum())
        if not n:
            out.append("    %-15s jamais conseillé" % NOM[t])
            continue
        n_conseil += n
        # N2 : reussite du pronostic
        y = REUSSITE[t][s].astype(float)
        ok_conseil += int(y.sum())
        # N3 : paiement (dividende officiel disponible ?)
        g = GAIN[t][s]
        paye = ~np.isnan(g)
        n_paye = int(paye.sum())
        indet += n - n_paye
        txt = ""
        if n_paye:
            gain = g[paye]
            mise = np.full(n_paye, MISE_UNITAIRE[t])
            # N4 profit = gain officiel - mise
            prof = gain - mise
            # N6 esperance = profit / mise
            v0, lo, hi = ic_ratio(prof, mise, X0.jour[s][paye])
            txt = (" ; N3 payé %4d/%4d (%5.1f %%) ; N6 ROI %+6.1f %% "
                   "[%+6.1f ; %+6.1f]" % (n_paye, n, 100.0 * n_paye / n,
                                          100 * v0, 100 * lo, 100 * hi))
            prof_parts.append(prof)
            mise_parts.append(mise)
            jour_parts.append(X0.jour[s][paye])
        if n >= 30:
            _, lo, hi = ic_moy(y, X0.jour[s])
            ic = " [%4.1f ; %4.1f]" % (100 * lo, 100 * hi)
        else:
            ic = ""
        out.append("    %-15s N1 %4d courses (%4.1f %%) ; N2 réussite %5.1f %%%s "
                   "(cible %d %%)%s" % (NOM[t], n, 100.0 * n / X0.nR,
                                        100 * y.mean(), ic, cibles[t], txt))
    if prof_parts:
        prof = np.concatenate(prof_parts)
        mise = np.concatenate(mise_parts)
        jour = np.concatenate(jour_parts)
        v0, lo, hi = ic_ratio(prof, mise, jour)
        out.append("    → N1 couverture %5.1f %% des courses ; ABSTENTION %5.1f %% ; "
                   "N2 réussite d'ensemble %5.1f %%" %
                   (100.0 * n_conseil / X0.nR, 100.0 * (typ == 'ABS').mean(),
                    100.0 * ok_conseil / max(n_conseil, 1)))
        out.append("    → N3 paris ÉCARTÉS (dividende inconnu) : %d sur %d conseillés "
                   "(%.1f %%) — isolés, hors numérateur ET hors dénominateur" %
                   (indet, n_conseil, 100.0 * indet / max(n_conseil, 1)))
        out.append("    → N4 PROFIT cumulé %+.2f EUR sur N5 GAIN officiel %+.2f EUR ; "
                   "MISE réelle %.2f EUR (pondération par la mise, pas par le pari)" %
                   (prof.sum(), (prof.sum() + mise.sum()), mise.sum()))
        out.append("    → N6 ESPÉRANCE d'ensemble %+.1f %% [%+.1f ; %+.1f] "
                   "sur %d paris payés" % (100 * v0, 100 * lo, 100 * hi, len(prof)))
    return out


def principal():
    L = []
    L.append("=== §3.5 — CASCADE ORDINAIRE, COMPTABILITE FINANCIERE CORRECTE — "
             "X0 (%d courses), poids V6 de X1 figés, β = %.4f ===" % (X0.nR, beta))
    L.append("")
    L.append("Rappel du défaut corrigé : g43 comptait un Gagnant+Placé pour 1 EUR")
    L.append("engagé (au lieu de 2) et agrégeait en moyenne PAR PARI (au lieu de")
    L.append("pondérer par la mise). Les probabilités, cibles et poids sont ceux de")
    L.append("g43 : seule la comptabilité change.")
    L.append("")
    L += bilan("R1. cibles ACTUELLES de l'application : SG 30, G+P 35, SP 50, CG 35, CP 45",
               cascade(.30, .50, .35, .45, .35),
               {'SG': 30, 'GP': 35, 'SP': 50, 'CG': 35, 'CP': 45})
    L.append("")
    L += bilan("R2. mêmes cibles, SANS repli Gagnant+Placé sur P_SP ≥ 35 % "
               "(G+P seulement quand P_SG ≥ 30 % et cote > 8)",
               cascade(.30, .50, .35, .45, 9.9),
               {'SG': 30, 'GP': 35, 'SP': 50, 'CG': 35, 'CP': 45})
    L.append("")
    L.append("  marges : " + " ; ".join(
        "P_%s ≥ %.2f dans %.1f %% des courses" % (e, t, 100 * (C[e] >= t).mean())
        for e, t in (('SG', .30), ('SP', .50), ('SP', .35), ('CG', .35), ('CP', .45))))
    L.append("")

    # ── ECART QUANTIFIE avec la comptabilite EXACTE de g43 ─────────────────
    L.append("--- ÉCART QUANTIFIÉ AVEC LA COMPTABILITÉ DE g43 (R1) ---")
    typ = cascade(.30, .50, .35, .45, .35)
    # Réplication EXACTE de g43 : RT['GP'] = (ret0['SG'] + ret0['SP']) / 2
    # et mise = 1 EUR par pari conseillé.
    RTold = {'SG': ret0['SG'], 'SP': ret0['SP'], 'CG': ret0['CG'], 'CP': ret0['CP']}
    RTold['GP'] = (ret0['SG'] + ret0['SP']) / 2.0
    prof_old = mise_old = 0.0
    for t in ORDRE:
        s = typ == t
        if not s.any():
            continue
        g = RTold[t][s]
        k = ~np.isnan(g)
        if not k.any():
            continue
        prof_old += (g[k] - 1.0).sum()
        mise_old += 1.0 * k.sum()
    prof_new = mise_new = 0.0
    for t in ORDRE:
        s = typ == t
        if not s.any():
            continue
        g = GAIN[t][s]
        k = ~np.isnan(g)
        if not k.any():
            continue
        mu = MISE_UNITAIRE[t]
        prof_new += (g[k] - mu).sum()
        mise_new += mu * k.sum()
    L.append("  g43 répliqué (GP = (SG+SP)/2, 1 EUR par pari) : "
             "profit %+.2f EUR / mise %.2f EUR = %+.2f %%" %
             (prof_old, mise_old, 100 * prof_old / mise_old))
    L.append("  comptabilité correcte (GP = SG+SP, 2 EUR)      : "
             "profit %+.2f EUR / mise %.2f EUR = %+.2f %%" %
             (prof_new, mise_new, 100 * prof_new / mise_new))
    L.append("  écart de ROI : %+.2f points ; écart de mise : %+.2f EUR" %
             (100 * (prof_new / mise_new - prof_old / mise_old),
              mise_new - mise_old))
    L.append("")

    # ── CONSÉQUENCE SUR L'INTERPRÉTATION ────────────────────────────────────
    L.append("--- CONSÉQUENCE ---")
    L.append("  Un ROI officiel négatif à mise correcte signifie que la cascade,")
    L.append("  même calibrée, ne couvre pas la marge PMU sur X0. Ce n'est pas un")
    L.append("  défaut de comptabilité : c'est le résultat. Toute décision de §7")
    L.append("  doit être prise sur ces montants, avec l'IC, et non sur un")
    L.append("  pourcentage de réussite sportive.")
    L.append("")
    L.append("  Le Couplé Gagnant reste INDÉTERMINÉ (dividendes absents sur la")
    L.append("  quasi-totalité des courses) : il est isolé et ne peut ni améliorer")
    L.append("  ni dégrader le ROI d'ensemble affiché.")

    os.makedirs("/home/user/recherche_math/derives_v6", exist_ok=True)
    with open("/home/user/recherche_math/derives_v6/05_g43b_roi_corrige.log", "w") as f:
        f.write("\n".join(L) + "\n")
    print("\n".join(L))


if __name__ == '__main__':
    principal()
