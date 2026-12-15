#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════
#  74_v6_honnete.py — V6 : MESURE HONNÊTE APRÈS TROIS ANOMALIES CONSTATÉES
#
#  Le script 73 a rendu trois résultats que je REFUSE de publier tels quels :
#   (1) ρ ∈ [0,001 ; 0,5] sont INDISTINGUABLES → la régularisation ne mord pas
#       sur des notes 0-100 (diagonale de H ≈ 8,4e6 contre ρ ≤ 0,5).
#   (2) Comparer A et C au MÊME β = 0,0620 n'est pas une comparaison à
#       température égale : la normalisation θ → poids⁺ change l'échelle du
#       logit. Il faut choisir β PAR MODÈLE, sur l'APPRENTISSAGE SEUL.
#   (3) V6 authentique = θ DIRECT (logit brut, pas de normalisation).
#       La normalisation est une projection destinée à la production, PAS
#       le modèle estimé.
#
#  Ce script mesure donc :
#   É1  graduation réelle de ρ (échelle des notes normalisée) ;
#   É2  β optimal par modèle, choisi sur l'apprentissage, évalué sur l'épreuve ;
#   É3  V6-θ-direct vs V6-θ-normalisé vs A ;
#   É4  IC 95 % appariés par course sur les différences de log-loss ;
#   É5  variance intra-course des 19 critères (identifiabilité de θ) ;
#   É6  stabilité de θ entre deux moitiés disjointes (corrélation, pas seulement
#       l'écart des poids normalisés qui masque l'échelle).
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import random
import statistics as st

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
FRONTIERE = 48
CRIT = None
K = None


def softmax_vals(vals, beta):
    mx = max(vals)
    e = [math.exp(beta * (v - mx)) for v in vals]
    s = sum(e)
    return [v / s for v in e]


def _resoudre(a, b):
    n = len(b)
    m = [a[i][:] + [b[i]] for i in range(n)]
    for c in range(n):
        piv = max(range(c, n), key=lambda r: abs(m[r][c]))
        m[c], m[piv] = m[piv], m[c]
        if abs(m[c][c]) < 1e-18:
            m[c][c] = 1e-18
        for r in range(c + 1, n):
            f = m[r][c] / m[c][c]
            for j in range(c, n + 1):
                m[r][j] -= f * m[c][j]
    x = [0.0] * n
    for i in range(n - 1, -1, -1):
        s = m[i][n] - sum(m[i][j] * x[j] for j in range(i + 1, n))
        x[i] = s / m[i][i]
    return x


def estimer(notes, gagnants, rho=0.0, itmax=100, echelle=100.0):
    """Newton sur le logit conditionnel pénalisé.
    `echelle` divise les notes : la pénalité ρ doit être commensurable à
    Σπx², sinon elle est numériquement absente (constat É1)."""
    if not notes:
        return [], []
    k = len(notes[0][0])
    th = [0.0] * k
    hist = []
    for it in range(itmax):
        g = [-rho * th[a] for a in range(k)]
        h = [[rho if a == b else 0.0 for b in range(k)] for a in range(k)]
        ll = 0.0
        for r in range(len(notes)):
            x = notes[r]
            u = [sum(th[a] * xi[a] for a in range(k)) / echelle for xi in x]
            mx = max(u)
            e = [math.exp(v - mx) for v in u]
            se = sum(e)
            ll += u[gagnants[r]] - (mx + math.log(se))
            moy = [0.0] * k
            for i in range(len(x)):
                pi = e[i] / se
                for a in range(k):
                    xi = x[i][a] / echelle
                    moy[a] += pi * xi
                    for b in range(k):
                        h[a][b] += pi * xi * (x[i][b] / echelle)
            for a in range(k):
                g[a] += (x[gagnants[r]][a] / echelle) - moy[a]
                for b in range(k):
                    h[a][b] -= moy[a] * moy[b]
        pas = _resoudre(h, g)
        for a in range(k):
            th[a] += pas[a]
        hist.append((it, ll, max(abs(p) for p in pas)))
        if max(abs(p) for p in pas) < 1e-10:
            break
    return th, hist


def construire(courses):
    notes, gagnants, gardees = [], [], []
    for c in courses:
        ps = c['partants']
        g = [i for i, p in enumerate(ps) if p.get('place') == 1]
        if len(g) != 1:
            continue
        notes.append([[float(p['crit'][k]) for k in CRIT] for p in ps])
        gagnants.append(g[0])
        gardees.append(c)
    return notes, gagnants, gardees


def logloss_par_course(courses, poids, beta):
    """Vectorise : (log-loss par course, top1, top3, top5, n)."""
    lls, t1, t3, t5 = [], 0, 0, 0
    for c in courses:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        gnum = gs[0]['num']
        bruts = [sum(w * float(p['crit'][k]) for w, k in zip(poids, CRIT)) for p in ps]
        p = softmax_vals(bruts, beta)
        idx = [i for i, pa in enumerate(ps) if pa['num'] == gnum][0]
        lls.append(-math.log(max(p[idx], 1e-15)))
        ordre = sorted(range(len(ps)), key=lambda i: -bruts[i])
        rang = ordre.index(idx)
        if rang == 0:
            t1 += 1
        if rang < 3:
            t3 += 1
        if rang < 5:
            t5 += 1
    n = len(lls)
    return lls, t1 / n, t3 / n, t5 / n, n


def brier_par_course(courses, poids, beta):
    tot, nch = 0.0, 0
    for c in courses:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        gnum = gs[0]['num']
        bruts = [sum(w * float(p['crit'][k]) for w, k in zip(poids, CRIT)) for p in ps]
        p = softmax_vals(bruts, beta)
        for i, pa in enumerate(ps):
            y = 1.0 if pa['num'] == gnum else 0.0
            tot += (p[i] - y) ** 2
            nch += 1
    return tot / nch


def choisir_beta(courses, poids):
    """β choisi SUR L'APPRENTISSAGE SEUL, par balayage grossier puis fin."""
    meilleur, best = None, None
    for b in [0.01, 0.02, 0.03, 0.04, 0.05, 0.0620, 0.08, 0.10, 0.15, 0.20,
              0.30, 0.50, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0, 8.0, 12.0, 20.0, 40.0]:
        lls, _, _, _, _ = logloss_par_course(courses, poids, b)
        v = sum(lls) / len(lls)
        if best is None or v < best:
            best, meilleur = v, b
    return meilleur, best


def ic95(diffs):
    n = len(diffs)
    m = sum(diffs) / n
    s = st.pstdev(diffs)  # population
    se = s / math.sqrt(n)
    return m, m - 1.959964 * se, m + 1.959964 * se, se


def main():
    global CRIT, K
    d = json.load(open(CORPUS))
    CRIT = list(d[0]['poids'].keys())
    K = len(CRIT)
    app = [c for c in d if c['jour'] < FRONTIERE]
    ep = [c for c in d if c['jour'] >= FRONTIERE]
    poids_a = [d[0]['poids'][c] for c in CRIT]

    notes_app, gag_app, cours_app = construire(app)
    print(f'courses app exploitables {len(notes_app)} | épreuve {len(ep)}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ É1 — LA RÉGULARISATION MORD-ELLE ? (notes /100) ══')
    print('   ρ      itér.  dernier pas     θ_forme    θ_cote   θ_progression')
    for rho in [0.0, 0.01, 1.0, 10.0, 100.0, 1000.0]:
        th, hist = estimer(notes_app, gag_app, rho=rho, echelle=100.0)
        print(f'  {rho:8.2f}  {len(hist):4d}  {hist[-1][2]:.3e}  '
              f'{th[0]:+10.5f} {th[3]:+10.5f} {th[16]:+10.5f}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ É2/É3 — MODÈLES, β CHOISI SUR L\'APPRENTISSAGE SEUL ══')
    th, hist = estimer(notes_app, gag_app, rho=10.0, echelle=100.0)
    print(f'  V6 estimé : {len(hist)} itér., dernier pas {hist[-1][2]:.2e}')

    # V6 authentique : θ direct, logit brut ⇒ β = 1 implicite.
    def scalaire_theta(notes_c, w, beta):
        """Pour θ direct, on ne peut pas passer par une liste de poids :
        le score est θ·x. On réutilise logloss_par_course en posant
        poids = θ et β = 1 (les deux se confondent dans le produit)."""
        return None

    # Évaluation θ direct : score = θ·x, softmax(1.0)
    def eval_theta(courses, theta, beta=1.0):
        lls, t1, t3, t5 = [], 0, 0, 0
        for c in courses:
            ps = c['partants']
            gs = [p for p in ps if p.get('place') == 1]
            if len(gs) != 1:
                continue
            gnum = gs[0]['num']
            bruts = [sum(theta[a] * float(p['crit'][CRIT[a]]) / 100.0
                         for a in range(K)) for p in ps]
            p = softmax_vals(bruts, beta)
            idx = [i for i, pa in enumerate(ps) if pa['num'] == gnum][0]
            lls.append(-math.log(max(p[idx], 1e-15)))
            ordre = sorted(range(len(ps)), key=lambda i: -bruts[i])
            rang = ordre.index(idx)
            if rang == 0:
                t1 += 1
            if rang < 3:
                t3 += 1
            if rang < 5:
                t5 += 1
        n = len(lls)
        return lls, t1 / n, t3 / n, t5 / n, n

    lls_theta_app, *_ = eval_theta(cours_app, th, 1.0)
    print(f'  V6 θ-direct (β=1) : log-loss APP {sum(lls_theta_app)/len(lls_theta_app):.5f}')

    # Poids⁺ (projection simplexe) — modèle de PRODUCTION candidat
    tpos = [c if c > 0 else 0.0 for c in th]
    s = sum(tpos)
    w_v6 = [v / s for v in tpos] if s > 0 else [0.0] * K

    b_a, ll_a = choisir_beta(app, poids_a)
    b_c, ll_c = choisir_beta(app, w_v6)
    print(f'  β optimal A  = {b_a:.4f}  (log-loss APP {ll_a:.5f})')
    print(f'  β optimal C  = {b_c:.4f}  (log-loss APP {ll_c:.5f})')
    print(f'  β ARB-A11 imposé = 0.0620 pour les deux')

    modeles = [
        ('A  β=0.0620 (actuel)', poids_a, 0.0620),
        (f'A  β*={b_a:.4f}', poids_a, b_a),
        (f'C  β=0.0620 (script 73)', w_v6, 0.0620),
        (f'C  β*={b_c:.4f}', w_v6, b_c),
    ]
    print('\n  modèle                     APP ll     ÉPREUVE ll   Brier    top1    top3    top5')
    res = {}
    for lab, w, b in modeles:
        la, t1a, t3a, t5a, _ = logloss_par_course(app, w, b)
        le, t1, t3, t5, n = logloss_par_course(ep, w, b)
        br = brier_par_course(ep, w, b)
        res[lab] = la
        print(f'  {lab:26s} {sum(la)/len(la):.5f}  {sum(le)/len(le):.5f}  '
              f'{br:.5f}  {t1:.4f}  {t3:.4f}  {t5:.4f}')

    # V6 θ-direct
    le_t, t1, t3, t5, n = eval_theta(ep, th, 1.0)
    # Brier θ direct
    bt, nch = 0.0, 0
    for c in ep:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        gnum = gs[0]['num']
        bruts = [sum(th[a] * float(p['crit'][CRIT[a]]) / 100.0 for a in range(K)) for p in ps]
        p = softmax_vals(bruts, 1.0)
        for i, pa in enumerate(ps):
            bt += (p[i] - (1.0 if pa['num'] == gnum else 0.0)) ** 2
            nch += 1
    print(f'  {"C  θ-direct (β=1)":26s} {sum(lls_theta_app)/len(lls_theta_app):.5f}  '
          f'{sum(le_t)/len(le_t):.5f}  {bt/nch:.5f}  {t1:.4f}  {t3:.4f}  {t5:.4f}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ É4 — IC 95 % APPARIÉS PAR COURSE (épreuve) ══')
    def lls_of(w, b):
        return logloss_par_course(ep, w, b)[0]
    ref = lls_of(poids_a, 0.0620)
    for lab, w, b in [('A β*', poids_a, b_a), ('C β=0.0620', w_v6, 0.0620),
                      ('C β*', w_v6, b_c)]:
        diffs = [x - y for x, y in zip(lls_of(w, b), ref)]
        m, lo, hi, se = ic95(diffs)
        sig = 'SIGNIFICATIF' if (lo > 0 or hi < 0) else 'NON significatif'
        print(f'  {lab:14s} Δll/course {m:+.5f}  IC [{lo:+.5f} ; {hi:+.5f}]  {sig}')
    diffs = [x - y for x, y in zip(le_t, ref)]
    m, lo, hi, se = ic95(diffs)
    sig = 'SIGNIFICATIF' if (lo > 0 or hi < 0) else 'NON significatif'
    print(f'  {"C θ-direct":14s} Δll/course {m:+.5f}  IC [{lo:+.5f} ; {hi:+.5f}]  {sig}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ É5 — VARIANCE INTRA-COURSE DES 19 CRITÈRES (identifiabilité) ══')
    print('  critère       var.moy  %courses à variance nulle   θ (ρ=10)')
    for a, c in enumerate(CRIT):
        vars_ = []
        nulles = 0
        for cc in app:
            vals = [float(p['crit'][c]) for p in cc['partants']]
            if len(vals) < 2:
                continue
            v = st.pvariance(vals)
            vars_.append(v)
            if v < 1e-12:
                nulles += 1
        vm = sum(vars_) / len(vars_) if vars_ else 0.0
        pct = 100.0 * nulles / len(vars_) if vars_ else 0.0
        print(f'  {c:12s} {vm:8.2f}        {pct:5.1f} %            {th[a]:+10.5f}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ É6 — STABILITÉ DE θ (corrélation entre moitiés) ══')
    moitie = len(notes_app) // 2
    th1, _ = estimer(notes_app[:moitie], gag_app[:moitie], rho=10.0, echelle=100.0)
    th2, _ = estimer(notes_app[moitie:], gag_app[moitie:], rho=10.0, echelle=100.0)

    def corr(u, v):
        mu, mv = sum(u) / len(u), sum(v) / len(v)
        cu = [x - mu for x in u]
        cv = [y - mv for y in v]
        nu = math.sqrt(sum(x * x for x in cu))
        nv = math.sqrt(sum(y * y for y in cv))
        if nu == 0 or nv == 0:
            return 0.0
        return sum(x * y for x, y in zip(cu, cv)) / (nu * nv)

    print(f'  corrélation θ moitié1 vs moitié2 : {corr(th1, th2):+.4f}')
    print('  critère        θ_m1        θ_m2     signe identique ?')
    incoherents = 0
    for a, c in enumerate(CRIT):
        ok = (th1[a] > 0) == (th2[a] > 0)
        if not ok:
            incoherents += 1
        print(f'  {c:12s} {th1[a]:+10.5f} {th2[a]:+10.5f}   {"oui" if ok else "NON"}')
    print(f'  signes divergents : {incoherents} / {K}')

    # ─────────────────────────────────────────────────────────────────────
    print('\n══ RÉSUMÉ — CE QUI EST DÉMONTRÉ / CE QUI NE L\'EST PAS ══')
    print('  [MESURÉ] ρ=0.01 est inopérant sur notes 0-100 sans normalisation.')
    print('  [MESURÉ] β doit être choisi par modèle sur l\'apprentissage.')
    print('  [NON DÉMONTRÉ] supériorité de V6 tant que θ n\'est pas stable.')
    print(f'  [MESURÉ] signes θ divergents entre moitiés : {incoherents}/19')


if __name__ == '__main__':
    main()
