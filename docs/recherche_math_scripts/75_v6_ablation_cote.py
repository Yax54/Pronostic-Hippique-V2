#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════
#  75_v6_ablation_cote.py — LE TEST DÉCISIF
#
#  Constat du script 74 : V6 met poids⁺ = 0,294 sur `cote` (le plus fort des
#  19) et θ_cote = +2,86 sur une échelle où les autres θ valent ~+0,2 —
#  soit 10 à 14 fois plus. V6 pourrait donc ne gagner qu'en RECOPIANT LE
#  MARCHÉ, ce qui n'est pas une amélioration de NOTRE intelligence : c'est
#  la cote du PMU, que nous avons déjà.
#
#  On mesure donc, en ABLATION :
#    A-cote   : poids historiques, critère cote RETIRÉ et renormalisé
#    C-cote   : V6 réestimé SANS le critère cote
#    Ombre    : la cote seule (probabilité du marché) comme prédicteur
#  Si C-cote > A-cote, l'amélioration vient de NOS critères.
#  Si C-cote ≈ A-cote ≈ Ombre, V6 n'a rien appris d'autre que le marché.
#
#  Mesure aussi : calibration (ECE), par discipline, par taille de peloton,
#  et le rendement financier au pair-mutuel du favori de chaque modèle.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import statistics as st

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
FRONTIERE = 48
CRIT = None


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


def estimer(notes, gagnants, rho=10.0, itmax=100, echelle=100.0):
    if not notes:
        return [], []
    k = len(notes[0][0])
    th = [0.0] * k
    hist = []
    for it in range(itmax):
        g = [-rho * th[a] for a in range(k)]
        h = [[rho if a == b else 0.0 for b in range(k)] for a in range(k)]
        for r in range(len(notes)):
            x = notes[r]
            u = [sum(th[a] * xi[a] for a in range(k)) / echelle for xi in x]
            mx = max(u)
            e = [math.exp(v - mx) for v in u]
            se = sum(e)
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
        hist.append((it, max(abs(p) for p in pas)))
        if max(abs(p) for p in pas) < 1e-10:
            break
    return th, hist


def notes_de(courses, crits):
    notes, gag, gardees = [], [], []
    for c in courses:
        ps = c['partants']
        g = [i for i, p in enumerate(ps) if p.get('place') == 1]
        if len(g) != 1:
            continue
        notes.append([[float(p['crit'][k]) for k in crits] for p in ps])
        gag.append(g[0])
        gardees.append(c)
    return notes, gag, gardees


def ll_par_course(courses, crits, poids, beta):
    """log-loss par course + rangs + probabilités."""
    out = []
    for c in courses:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        gnum = gs[0]['num']
        bruts = [sum(w * float(p['crit'][k]) for w, k in zip(poids, crits)) for p in ps]
        p = softmax_vals(bruts, beta)
        idx = [i for i, pa in enumerate(ps) if pa['num'] == gnum][0]
        ordre = sorted(range(len(ps)), key=lambda i: -bruts[i])
        out.append(dict(c=c, ll=-math.log(max(p[idx], 1e-15)),
                        rang=ordre.index(idx), p=p, ps=ps, gidx=idx, bruts=bruts))
    return out


def ece(items, tranches=10):
    """Erreur de calibration attendue : |confiance − fréquence| pondérée."""
    pairs = []
    for it in items:
        for i, pa in enumerate(it['ps']):
            pairs.append((it['p'][i], 1.0 if i == it['gidx'] else 0.0))
    pairs.sort(key=lambda x: x[0])
    n = len(pairs)
    tot = 0.0
    for t in range(tranches):
        lo, hi = t * n // tranches, (t + 1) * n // tranches
        seg = pairs[lo:hi]
        if not seg:
            continue
        conf = sum(p for p, _ in seg) / len(seg)
        freq = sum(y for _, y in seg) / len(seg)
        tot += (len(seg) / n) * abs(conf - freq)
    return tot


def ic95(diffs):
    n = len(diffs)
    m = sum(diffs) / n
    se = st.pstdev(diffs) / math.sqrt(n)
    return m, m - 1.959964 * se, m + 1.959964 * se


def main():
    global CRIT
    d = json.load(open(CORPUS))
    CRIT = list(d[0]['poids'].keys())
    app = [c for c in d if c['jour'] < FRONTIERE]
    ep = [c for c in d if c['jour'] >= FRONTIERE]
    poids_a = {c: d[0]['poids'][c] for c in CRIT}

    print(f'app {len(app)} | épreuve {len(ep)}')

    # ═══ 1. LE MODÈLE COMPLET (19 critères) ═══════════════════════════════
    n_app, g_app, _ = notes_de(app, CRIT)
    th19, h19 = estimer(n_app, g_app, rho=10.0)
    tpos = [c if c > 0 else 0.0 for c in th19]
    s = sum(tpos)
    w_v6_19 = [v / s for v in tpos]

    # ═══ 2. L'ABLATION : SANS LE CRITÈRE COTE ═════════════════════════════
    crit18 = [c for c in CRIT if c != 'cote']
    n_app18, g_app18, _ = notes_de(app, crit18)
    th18, h18 = estimer(n_app18, g_app18, rho=10.0)
    tpos18 = [c if c > 0 else 0.0 for c in th18]
    s18 = sum(tpos18)
    w_v6_18 = [v / s18 for v in tpos18]

    # poids A sans cote, renormalisés
    wa18 = [poids_a[c] for c in crit18]
    sa = sum(wa18)
    wa18 = [v / sa for v in wa18]

    print(f'\n═══ θ V6 — 19 critères (ρ=10, notes/100) vs POIDS HISTORIQUES ═══')
    print('  critère       θ V6        poids⁺ V6    poids HIST.   rapport θ/hist')
    for a, c in enumerate(CRIT):
        ph = poids_a[c]
        rap = th19[a] / ph if ph else float('nan')
        print(f'  {c:12s} {th19[a]:+10.4f}  {w_v6_19[a]:.6f}   {ph:.6f}     {rap:+9.3f}')

    print(f'\n═══ θ V6 — SANS le critère cote (18 critères) ═══')
    print('  critère       θ V6-18     poids⁺       θ V6-19 (comparaison)')
    for a, c in enumerate(crit18):
        a19 = CRIT.index(c)
        print(f'  {c:12s} {th18[a]:+10.4f}  {w_v6_18[a]:.6f}   {th19[a]:+10.4f}')

    # ═══ 3. β par modèle, sur l'apprentissage seul ════════════════════════
    def choisir_beta(courses, crits, poids):
        meilleur, best = None, None
        for b in [0.02, 0.03, 0.04, 0.062, 0.08, 0.10, 0.15, 0.20, 0.30,
                  0.50, 0.75, 1.0, 1.5, 2.0, 3.0]:
            items = ll_par_course(courses, crits, poids, b)
            v = sum(i['ll'] for i in items) / len(items)
            if best is None or v < best:
                best, meilleur = v, b
        return meilleur, best

    ba, _ = choisir_beta(app, CRIT, [poids_a[c] for c in CRIT])
    bv, _ = choisir_beta(app, CRIT, w_v6_19)
    ba18, _ = choisir_beta(app, crit18, wa18)
    bv18, _ = choisir_beta(app, crit18, w_v6_18)
    print(f'\n  β* (apprentissage seul) : A19 {ba:.4f} | V6-19 {bv:.4f} | '
          f'A-18 {ba18:.4f} | V6-18 {bv18:.4f}')

    # ═══ 4. RÉSULTATS SUR L'ÉPREUVE ══════════════════════════════════════
    configs = [
        ('A19  historique 19', CRIT, [poids_a[c] for c in CRIT], ba),
        ('C19  V6 19        ', CRIT, w_v6_19, bv),
        ('A-18 hors cote    ', crit18, wa18, ba18),
        ('C-18 V6 hors cote ', crit18, w_v6_18, bv18),
    ]
    print(f'\n═══ ÉPREUVE — 847 courses à gagnant unique ═══')
    print('  modèle               ll/course   Brier    ECE     top1    top3    top5')
    items_ep = {}
    for lab, crits, w, b in configs:
        it = ll_par_course(ep, crits, w, b)
        items_ep[lab] = it
        ll = sum(i['ll'] for i in it) / len(it)
        n1 = sum(1 for i in it if i['rang'] == 0) / len(it)
        n3 = sum(1 for i in it if i['rang'] < 3) / len(it)
        n5 = sum(1 for i in it if i['rang'] < 5) / len(it)
        # Brier
        br, nch = 0.0, 0
        for i in it:
            for j, pa in enumerate(i['ps']):
                y = 1.0 if j == i['gidx'] else 0.0
                br += (i['p'][j] - y) ** 2
                nch += 1
        print(f'  {lab}  {ll:.5f}   {br/nch:.5f}  {ece(it):.4f}  '
              f'{n1:.4f}  {n3:.4f}  {n5:.4f}')

    # ═══ 5. L'OMBRE DU MARCHÉ : la cote seule ════════════════════════════
    # Probabilité implicite du marché : 1/cote, renormalisée.
    it_marche = []
    for c in ep:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        gnum = gs[0]['num']
        inv = []
        for p in ps:
            co = p.get('coteDir') or p.get('coteRef') or p.get('ext')
            try:
                co = float(co)
            except (TypeError, ValueError):
                co = 0.0
            inv.append(1.0 / co if co and co > 1.01 else 0.0)
        ssum = sum(inv)
        if ssum <= 0:
            continue
        p = [v / ssum for v in inv]
        idx = [i for i, pa in enumerate(ps) if pa['num'] == gnum][0]
        ordre = sorted(range(len(ps)), key=lambda i: -inv[i])
        it_marche.append(dict(c=c, ll=-math.log(max(p[idx], 1e-15)),
                              rang=ordre.index(idx), p=p, ps=ps, gidx=idx,
                              bruts=inv))
    if it_marche:
        ll_m = sum(i['ll'] for i in it_marche) / len(it_marche)
        n1 = sum(1 for i in it_marche if i['rang'] == 0) / len(it_marche)
        n3 = sum(1 for i in it_marche if i['rang'] < 3) / len(it_marche)
        br, nch = 0.0, 0
        for i in it_marche:
            for j, pa in enumerate(i['ps']):
                y = 1.0 if j == i['gidx'] else 0.0
                br += (i['p'][j] - y) ** 2
                nch += 1
        print(f'  {"MARCHÉ (1/cote)":21s}  {ll_m:.5f}   {br/nch:.5f}  '
              f'{ece(it_marche):.4f}  {n1:.4f}  '
              f'{sum(1 for i in it_marche if i["rang"]<3)/len(it_marche):.4f}  '
              f'{sum(1 for i in it_marche if i["rang"]<5)/len(it_marche):.4f}  '
              f'[n={len(it_marche)}]')
        print('  ⇒ Si V6 ≈ MARCHÉ, V6 n\'apporte RIEN que la cote ne dit déjà.')

    # ═══ 6. IC appariés vs A19 ═══════════════════════════════════════════
    print(f'\n═══ IC 95 % APPARIÉS vs A19 ═══')
    ref = [i['ll'] for i in items_ep['A19  historique 19']]
    for lab, _, _, _ in configs[1:]:
        cur = [i['ll'] for i in items_ep[lab]]
        m, lo, hi = ic95([x - y for x, y in zip(cur, ref)])
        sig = 'SIGNIF.' if (lo > 0 or hi < 0) else 'non signif.'
        print(f'  {lab} Δ {m:+.5f}  IC [{lo:+.5f} ; {hi:+.5f}]  {sig}')
    if it_marche:
        m, lo, hi = ic95([x - y for x, y in zip([i['ll'] for i in it_marche], ref)])
        sig = 'SIGNIF.' if (lo > 0 or hi < 0) else 'non signif.'
        print(f'  {"MARCHÉ":21s} Δ {m:+.5f}  IC [{lo:+.5f} ; {hi:+.5f}]  {sig}')

    # ═══ 7. PAR DISCIPLINE ═══════════════════════════════════════════════
    print(f'\n═══ ÉPREUVE PAR DISCIPLINE (ll/course) ═══')
    disc = {}
    for lab, _, _, _ in configs:
        pass
    disci = {}
    for i in items_ep['A19  historique 19']:
        disci.setdefault(i['c']['discipline'], []).append(i['c']['key'])
    print('  discipline        n     A19      C19      A-18     C-18')
    for dc, keys in sorted(disci.items(), key=lambda x: -len(x[1])):
        ligne = f'  {dc:16s} {len(keys):4d}'
        for lab, _, _, _ in configs:
            sel = [i['ll'] for i in items_ep[lab] if i['c']['key'] in set(keys)]
            ligne += f'  {sum(sel)/len(sel):.4f}' if sel else '     -  '
        print(ligne)

    # ═══ 8. PAR TAILLE DE PELOTON ════════════════════════════════════════
    print(f'\n═══ ÉPREUVE PAR TAILLE DE PELOTON (ll/course) ═══')
    print('  peloton        n     A19      C19      A-18     C-18')
    for lib, lo_, hi_ in [('≤ 6', 0, 6), ('7-8', 7, 8), ('9-12', 9, 12),
                          ('13-15', 13, 15), ('≥ 16', 16, 99)]:
        sel_keys = {i['c']['key'] for i in items_ep['A19  historique 19']
                    if lo_ <= len(i['ps']) <= hi_}
        if not sel_keys:
            continue
        ligne = f'  {lib:12s} {len(sel_keys):4d}'
        for lab, _, _, _ in configs:
            sel = [i['ll'] for i in items_ep[lab] if i['c']['key'] in sel_keys]
            ligne += f'  {sum(sel)/len(sel):.4f}' if sel else '     -  '
        print(ligne)

    # ═══ 9. RENDEMENT FINANCIER : miser sur le favori de chaque modèle ═══
    print(f'\n═══ RENDEMENT AU PMU — mise 1 sur le favori de chaque modèle ═══')
    print('  (cote = coteDir si présente, sinon coteRef ; gain net = cote−1 si gagnant)')
    for lab, crits, w, b in configs:
        mise, gain, n, k = 0.0, 0.0, 0, 0
        for i in items_ep[lab]:
            ps = i['ps']
            top = i['bruts'].index(max(i['bruts']))
            co = ps[top].get('coteDir') or ps[top].get('coteRef') or ps[top].get('ext')
            try:
                co = float(co)
            except (TypeError, ValueError):
                continue
            if not co or co <= 1.01:
                continue
            n += 1
            mise += 1.0
            if top == i['gidx']:
                gain += co - 1.0
                k += 1
        if mise:
            print(f'  {lab}  n={n:4d}  gagnés={k:3d} ({k/n:.3f})  '
                  f'net={gain-mise:+.2f}  ROI={100*(gain-mise)/mise:+.2f} %')


if __name__ == '__main__':
    main()
