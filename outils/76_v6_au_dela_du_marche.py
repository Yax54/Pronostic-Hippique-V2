#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════
#  76_v6_au_dela_du_marche.py — LA QUESTION QUI DÉCIDE
#
#  Constat du script 75, que je refuse d'enjoliver :
#     MARCHÉ (1/cote)  log-loss 1,9614 | top1 0,2967 | top3 0,6442
#     V6 19 critères   log-loss 2,1209 | top1 0,2589 | top3 0,5721
#  ⇒ notre IA est BATTUE PAR LA COTE SEULE. V6 gagne surtout en recopiant
#    le marché (poids⁺_cote = 0,405).
#
#  LA question qui décide de la valeur de notre IA n'est donc pas
#  « V6 > A ? » (oui, démontré) mais :
#     « NOS 19 CRITÈRES APPORTENT-ILS DE L'INFORMATION AU-DELÀ DU MARCHÉ ? »
#
#  Modèle à décalage (offset) : u_j = ln m_j + θ·x_j, où m_j = 1/cote
#  normalisée. θ = 0 ⇒ nos critères n'ajoutent rien au marché.
#  On estime θ par Newton, on compare la log-loss à celle du marché seul,
#  et on teste Δ par IC 95 % apparié par course.
#
#  Mesure aussi :
#   - le ROI de miser le favori du marché (référence de rentabilité) ;
#   - la redondance divergence ↔ cote (ARB-A4) ;
#   - le canal de gain : quel critère ajoute le plus au-delà du marché.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import statistics as st

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
FRONTIERE = 48
CRIT = None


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


def cote_de(p):
    co = p.get('coteDir') or p.get('coteRef') or p.get('ext')
    try:
        co = float(co)
    except (TypeError, ValueError):
        return None
    return co if co and co > 1.01 else None


def courses_avec_cote(courses):
    """Ne garde que les courses où TOUS les partants ont une cote valide,
    sinon l'offset ln(m) n'est pas défini pour les autres."""
    out = []
    for c in courses:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        cotes = [cote_de(p) for p in ps]
        if any(x is None for x in cotes):
            continue
        out.append((c, ps, gs[0]['num'], cotes))
    return out


def estimer_offset(courses, crits, rho=10.0, itmax=60, echelle=100.0):
    """Newton sur u_j = ln m_j + θ·x_j. L'offset ln m_j ne dépend pas de θ :
    il entre dans le gradient par la probabilité, pas par la dérivée."""
    if not courses:
        return [], []
    k = len(crits)
    th = [0.0] * k
    hist = []
    for it in range(itmax):
        g = [-rho * th[a] for a in range(k)]
        h = [[rho if a == b else 0.0 for b in range(k)] for a in range(k)]
        for (c, ps, gnum, cotes) in courses:
            inv = [1.0 / co for co in cotes]
            s = sum(inv)
            off = [math.log(v / s) for v in inv]
            X = [[float(p['crit'][x]) / echelle for x in crits] for p in ps]
            u = [off[i] + sum(th[a] * X[i][a] for a in range(k)) for i in range(len(ps))]
            mx = max(u)
            e = [math.exp(v - mx) for v in u]
            se = sum(e)
            moy = [0.0] * k
            for i in range(len(ps)):
                pi = e[i] / se
                for a in range(k):
                    moy[a] += pi * X[i][a]
                    for b in range(k):
                        h[a][b] += pi * X[i][a] * X[i][b]
            gi = [i for i, p in enumerate(ps) if p['num'] == gnum][0]
            for a in range(k):
                g[a] += X[gi][a] - moy[a]
                for b in range(k):
                    h[a][b] -= moy[a] * moy[b]
        pas = _resoudre(h, g)
        for a in range(k):
            th[a] += pas[a]
        hist.append(max(abs(p) for p in pas))
        if hist[-1] < 1e-9:
            break
    return th, hist


def evaluer_offset(courses, crits, theta, echelle=100.0):
    """log-loss par course avec offset + θ·x (θ = None ⇒ marché seul)."""
    out = []
    for (c, ps, gnum, cotes) in courses:
        inv = [1.0 / co for co in cotes]
        s = sum(inv)
        off = [math.log(v / s) for v in inv]
        if theta is None:
            u = off
        else:
            X = [[float(p['crit'][x]) / echelle for x in crits] for p in ps]
            u = [off[i] + sum(theta[a] * X[i][a] for a in range(len(crits)))
                 for i in range(len(ps))]
        mx = max(u)
        e = [math.exp(v - mx) for v in u]
        se = sum(e)
        p = [v / se for v in e]
        gi = [i for i, pa in enumerate(ps) if pa['num'] == gnum][0]
        ordre = sorted(range(len(ps)), key=lambda i: -u[i])
        out.append(dict(c=c, ll=-math.log(max(p[gi], 1e-15)),
                        rang=ordre.index(gi), p=p, ps=ps, gidx=gi))
    return out


def ic95(d):
    n = len(d)
    m = sum(d) / n
    se = st.pstdev(d) / math.sqrt(n)
    return m, m - 1.959964 * se, m + 1.959964 * se, se


def main():
    global CRIT
    d = json.load(open(CORPUS))
    CRIT = list(d[0]['poids'].keys())
    app = [c for c in d if c['jour'] < FRONTIERE]
    ep = [c for c in d if c['jour'] >= FRONTIERE]

    ca = courses_avec_cote(app)
    ce = courses_avec_cote(ep)
    print(f'app avec cote complète {len(ca)} | épreuve avec cote complète {len(ce)}')
    print(f'(sur {len(app)} app / {len(ep)} épreuve : les courses où un partant')
    print(f' n\'a pas de cote valide sont EXCLUES, l\'offset exige ln m défini)')

    # ── 1. θ conditionnel au marché ──────────────────────────────────────
    th, hist = estimer_offset(ca, CRIT, rho=10.0)
    print(f'\n═══ θ CONDITIONNEL AU MARCHÉ (19 critères, ρ=10) ═══')
    print(f'   {len(hist)} itérations, dernier pas {hist[-1]:.2e}')
    ordre = sorted(range(len(CRIT)), key=lambda a: -abs(th[a]))
    print('  critère           θ|marché     |θ| rang')
    for r, a in enumerate(ordre):
        print(f'  {CRIT[a]:14s} {th[a]:+10.5f}      {r+1}')

    # ── 2. Log-loss : marché seul vs marché + nos critères ───────────────
    m0 = evaluer_offset(ce, CRIT, None)
    m1 = evaluer_offset(ce, CRIT, th)
    ll0 = sum(i['ll'] for i in m0) / len(m0)
    ll1 = sum(i['ll'] for i in m1) / len(m1)
    delta, lo, hi, se = ic95([b['ll'] - a['ll'] for a, b in zip(m0, m1)])
    sig = 'SIGNIFICATIF' if (lo > 0 or hi < 0) else 'NON significatif'
    print(f'\n═══ NOS CRITÈRES APPORTENT-ILS AU-DELÀ DU MARCHÉ ? ═══')
    print(f'  marché seul          ll/course {ll0:.5f}  top1 '
          f'{sum(1 for i in m0 if i["rang"]==0)/len(m0):.4f}  top3 '
          f'{sum(1 for i in m0 if i["rang"]<3)/len(m0):.4f}')
    print(f'  marché + 19 critères ll/course {ll1:.5f}  top1 '
          f'{sum(1 for i in m1 if i["rang"]==0)/len(m1):.4f}  top3 '
          f'{sum(1 for i in m1 if i["rang"]<3)/len(m1):.4f}')
    print(f'  Δll/course {delta:+.5f}  IC 95 % [{lo:+.5f} ; {hi:+.5f}]  {sig}')
    if sig == 'SIGNIFICATIF' and delta < 0:
        print('  ⇒ NOS CRITÈRES AJOUTENT de l\'information que la cote ne contient pas.')
    elif sig == 'SIGNIFICATIF' and delta > 0:
        print('  ⇒ NOS CRITÈRES DÉGRADENT le marché : ils n\'ajoutent rien de valide.')
    else:
        print('  ⇒ Aucune preuve que nos critères ajoutent au marché.')

    # ── 3. Ablation : quel critère porte l\'apport au-delà du marché ? ────
    print(f'\n═══ APPORT INDIVIDUEL AU-DELÀ DU MARCHÉ (retrait un par un) ═══')
    print('  (plus Δ est GRAND, plus le critère est indispensable)')
    base = ll1
    resultats = []
    for c in CRIT:
        crits18 = [x for x in CRIT if x != c]
        th18, _ = estimer_offset(ca, crits18, rho=10.0)
        m = evaluer_offset(ce, crits18, th18)
        v = sum(i['ll'] for i in m) / len(m)
        resultats.append((c, v, v - base))
    resultats.sort(key=lambda x: -x[2])
    for c, v, dv in resultats:
        marque = ' ← indispensable' if dv > 0.005 else ''
        print(f'  sans {c:14s} ll {v:.5f}   Δ {dv:+.5f}{marque}')

    # ── 4. Redondance divergence ↔ cote (ARB-A4) ─────────────────────────
    print(f'\n═══ REDONDANCE divergence ↔ cote (ARB-A4) ═══')
    xs, ys = [], []
    for (c, ps, gnum, cotes) in ca:
        inv = [1.0 / co for co in cotes]
        s = sum(inv)
        for p, iv in zip(ps, inv):
            xs.append(float(p['crit']['divergence']))
            ys.append(iv / s)
    mx_, my_ = sum(xs) / len(xs), sum(ys) / len(ys)
    cx = [v - mx_ for v in xs]
    cy = [v - my_ for v in ys]
    r = sum(a * b for a, b in zip(cx, cy)) / (
        math.sqrt(sum(a * a for a in cx)) * math.sqrt(sum(b * b for b in cy)))
    print(f'  corrélation globale divergence ↔ probabilité marché : r = {r:+.4f}')
    print(f'  corrélation intra-course (moyenne) :')
    rr = []
    for (c, ps, gnum, cotes) in ca:
        inv = [1.0 / co for co in cotes]
        s = sum(inv)
        u = [float(p['crit']['divergence']) for p in ps]
        v = [iv / s for iv in inv]
        if len(u) < 3 or st.pvariance(u) < 1e-12 or st.pvariance(v) < 1e-12:
            continue
        mu, mv = sum(u) / len(u), sum(v) / len(v)
        cu = [a - mu for a in u]
        cv = [b - mv for b in v]
        rr.append(sum(a * b for a, b in zip(cu, cv)) / (
            math.sqrt(sum(a * a for a in cu)) * math.sqrt(sum(b * b for b in cv))))
    if rr:
        print(f'    r intra-course moyen = {sum(rr)/len(rr):+.4f}  (n={len(rr)} courses)')
        print('  ⇒ Si |r| élevé, le critère divergence MESURE LARGEMENT LA COTE :')
        print('    c\'est la redondance que ARB-A4 demande d\'instruire AVANT réintégration.')

    # ── 5. ROI de référence : miser le favori du marché ──────────────────
    print(f'\n═══ ROI DE RÉFÉRENCE — miser 1 sur le favori du MARCHÉ (épreuve) ═══')
    mise = gain = 0.0
    k = 0
    for (c, ps, gnum, cotes) in ce:
        top = cotes.index(min(cotes))
        mise += 1.0
        if ps[top]['num'] == gnum:
            gain += cotes[top] - 1.0
            k += 1
    print(f'  n={int(mise)}  gagnés={k} ({k/mise:.3f})  net={gain-mise:+.2f}  '
          f'ROI={100*(gain-mise)/mise:+.2f} %')
    print('  ⇒ Aucun de nos modèles ne dépasse cette référence si son ROI est')
    print('    supérieur (moins négatif). La rentabilité n\'est PAS démontrée.')


if __name__ == '__main__':
    main()
