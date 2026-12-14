#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════
#  73_v6_maximum_vraisemblance.py — V6 : MESURE HONNÊTE, SANS SUREOTIMISME
#
#  Méthode EXACTEMENT celle de Fable 5.2 (§10.2), reprise telle quelle :
#      θ* = argmax Σ_r [θ·x_g(r) − ln Σ_j exp(θ·x_j(r))] − (ρ/2)‖θ‖²
#  Newton depuis zéro, fonction concave, optimum unique.
#
#  ── LES TROIS COMPARAISONS QUI COMPTENT, ET DANS QUEL ORDRE ──────────────
#  A. poids actuel (gradient) + critères historiques   ← référence
#  C. V6 + critères historiques                        ← V6 seul
#  D. V6 + critères corrigés                           ← V6 + corrections
#
#  ⚠️ La comparaison qui décide est la C : elle isole l'EFFET DE LA MÉTHODE.
#     Comparer V6 directement à A confondrait le changement de méthode avec
#     celui des critères. C'est la faute à ne pas commettre.
#
#  ⚠️ V6 est APPRIS sur l'apprentissage (jour < 48) et JUGÉ sur l'épreuve
#     (jour ≥ 48). Aucun hyperparamètre n'est choisi en regardant l'épreuve.
#     ρ est fixé a priori (0,01 comme Fable) puis balayé SÉPARÉMENT, et la
#     valeur retenue est celle qui gagne sur l'APPRENTISSAGE seul.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import sys

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
FRONTIERE = 48
CRIT = None


def softmax(scores, beta):
    mx = max(scores.values())
    e = {k: math.exp(beta * (v - mx)) for k, v in scores.items()}
    t = sum(e.values())
    return {k: v / t for k, v in e.items()}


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


def estimer(notes, gagnants, rho=0.01, itmax=100):
    """Newton sur le logit conditionnel pénalisé. Identique à la version Dart."""
    if not notes:
        return []
    k = len(notes[0][0])
    th = [0.0] * k
    hist = []
    for it in range(itmax):
        g = [-rho * th[a] for a in range(k)]
        h = [[rho if a == b else 0.0 for b in range(k)] for a in range(k)]
        ll = 0.0
        for r in range(len(notes)):
            x = notes[r]
            u = [sum(th[a] * xi[a] for a in range(k)) for xi in x]
            mx = max(u)
            e = [math.exp(v - mx) for v in u]
            se = sum(e)
            ll += u[gagnants[r]] - (mx + math.log(se))
            moy = [0.0] * k
            for i in range(len(x)):
                pi = e[i] / se
                for a in range(k):
                    moy[a] += pi * x[i][a]
                    for b in range(k):
                        h[a][b] += pi * x[i][a] * x[i][b]
            for a in range(k):
                g[a] += x[gagnants[r]][a] - moy[a]
                for b in range(k):
                    h[a][b] -= moy[a] * moy[b]
        pas = _resoudre(h, g)
        for a in range(k):
            th[a] += pas[a]
        hist.append((it, ll, max(abs(p) for p in pas)))
        if max(abs(p) for p in pas) < 1e-9:
            break
    return th, hist


def poids_positifs(th):
    t = [c if c > 0 else 0.0 for c in th]
    s = sum(t)
    return [v / s for v in t] if s > 0 else [0.0] * len(th)


def construire(courses, poids_vecteur):
    """Notes par course/partant, et indice du gagnant."""
    notes, gagnants = [], []
    for c in courses:
        ps = c['partants']
        g = [i for i, p in enumerate(ps) if p.get('place') == 1]
        if len(g) != 1:
            continue
        notes.append([[p['crit'][k] for k in CRIT] for p in ps])
        gagnants.append(g[0])
    return notes, gagnants


def evaluer(courses, poids_vecteur, beta=0.0620):
    """Log-loss, Brier, TOP1/3/5 sur TOUS les partants."""
    ll = 0.0
    brier = 0.0
    top1 = top3 = top5 = 0
    n = 0
    nch = 0
    for c in courses:
        ps = c['partants']
        gs = [p for p in ps if p.get('place') == 1]
        if len(gs) != 1:
            continue
        g = gs[0]['num']
        bruts = {p['num']: sum(w * p['crit'][k] for w, k in zip(poids_vecteur, CRIT))
                 for p in ps}
        p = softmax(bruts, beta)
        n += 1
        ll -= math.log(max(p[g], 1e-15))
        ordre = sorted(ps, key=lambda x: -bruts[x['num']])
        rangs = [i for i, x in enumerate(ordre) if x['num'] == g]
        if rangs and rangs[0] == 0:
            top1 += 1
        if rangs and rangs[0] < 3:
            top3 += 1
        if rangs and rangs[0] < 5:
            top5 += 1
        for pa in ps:
            y = 1.0 if pa['num'] == g else 0.0
            brier += (p[pa['num']] - y) ** 2
            nch += 1
    return dict(n=n, nch=nch, ll_course=ll / n, ll_cheval=ll / nch,
                brier=brier / nch, top1=top1 / n, top3=top3 / n, top5=top5 / n)


def main():
    global CRIT
    d = json.load(open(CORPUS))
    CRIT = list(d[0]['poids'].keys())
    k = len(CRIT)
    app = [c for c in d if c['jour'] < FRONTIERE]
    ep = [c for c in d if c['jour'] >= FRONTIERE]

    poids_actuel = [d[0]['poids'][c] for c in CRIT]
    print('═══ POIDS ACTUEL (descente de gradient) ═══')
    for c, w in zip(CRIT, poids_actuel):
        print(f'  {c:12s} {w:.6f}')
    print(f'  Σ = {sum(poids_actuel):.6f}')

    notes_app, gag_app = construire(app, None)
    print(f'\ncourses d\'apprentissage exploitables : {len(notes_app)}')

    # ── Balayage de ρ sur l'APPRENTISSAGE SEUL (jamais sur l'épreuve) ────
    print('\n═══ BALAYAGE DE ρ — décidé SUR L\'APPRENTISSAGE SEUL ═══')
    grille = [0.001, 0.01, 0.05, 0.1, 0.5]
    meilleur = None
    for rho in grille:
        th, hist = estimer(notes_app, gag_app, rho=rho)
        w = poids_positifs(th)
        m = evaluer(app, w)
        print(f'  ρ = {rho:<6} | log-loss/cheval (APP) {m["ll_cheval"]:.5f} | '
              f'itérations {len(hist):3d} | Σw⁺ = {sum(w):.4f}')
        if meilleur is None or m['ll_cheval'] < meilleur[1]:
            meilleur = (rho, m['ll_cheval'])
    rho_retenu = meilleur[0]
    print(f'  ⇒ ρ retenu = {rho_retenu} (meilleur sur l\'APPRENTISSAGE)')

    # ── Ajustement final avec le ρ retenu, puis évaluation sur l'épreuve ──
    th, hist = estimer(notes_app, gag_app, rho=rho_retenu)
    w_v6 = poids_positifs(th)
    print('\n═══ COEFFICIENTS V6 (ρ = %.3f) ═══' % rho_retenu)
    for c, t, w in zip(CRIT, th, w_v6):
        print(f'  {c:12s} θ = {t:+10.4f}   poids⁺ = {w:.6f}')
    print(f'  Σ poids⁺ = {sum(w_v6):.6f}')
    print(f'  convergence : {len(hist)} itérations, dernier pas = {hist[-1][2]:.2e}')

    print('\n═══ COMPARAISONS (A / C) — mêmes critères, méthodes différentes ═══')
    for lab, w in [('A. poids actuel', poids_actuel), ('C. V6', w_v6)]:
        ma = evaluer(app, w)
        me = evaluer(ep, w)
        print(f'{lab:18s} | APP ll/chev {ma["ll_cheval"]:.5f} '
              f'top1 {ma["top1"]:.4f} | ÉPREUVE ll/chev {me["ll_cheval"]:.5f} '
              f'Brier {me["brier"]:.5f} top1 {me["top1"]:.4f} '
              f'top3 {me["top3"]:.4f} top5 {me["top5"]:.4f}')

    # ── Stabilité : apprentissage sur deux moitiés disjointes de l'app. ──
    print('\n═══ STABILITÉ — deux moitiés disjointes de l\'APPRENTISSAGE ═══')
    moitie = len(notes_app) // 2
    th1, _ = estimer(notes_app[:moitie], gag_app[:moitie], rho=rho_retenu)
    th2, _ = estimer(notes_app[moitie:], gag_app[moitie:], rho=rho_retenu)
    w1, w2 = poids_positifs(th1), poids_positifs(th2)
    ecarts = []
    for c, a, b in zip(CRIT, w1, w2):
        d_ = abs(a - b)
        ecarts.append((c, a, b, d_))
    ecarts.sort(key=lambda x: -x[3])
    print('  écarts les plus instables (poids⁺) :')
    for c, a, b, dd in ecarts[:6]:
        print(f'    {c:12s} moitié1 {a:.4f}  moitié2 {b:.4f}  écart {dd:.4f}')
    moyenne_ecart = sum(e[3] for e in ecarts) / len(ecarts)
    print(f'  écart moyen sur les 19 poids : {moyenne_ecart:.4f}')

    # ── Mise en butée : combien de coefficients sont saturés ? ──────────
    print('\n═══ MISE EN BUTÉE ═══')
    n_neg = sum(1 for t in th if t <= 0)
    n_nul = sum(1 for w in w_v6 if w == 0.0)
    print(f'  θ négatifs ou nuls : {n_neg} / {k}')
    print(f'  poids⁺ nuls (critère neutralisé) : {n_nul} / {k}')
    print('  ⇒ un coefficient nul signifie que V6 JUGE ce critère inutile,')
    print('    pas qu\'il est mauvais : c\'est une information à confronter')
    print('    à la contribution mesurée par la recherche (§2.4).')


if __name__ == '__main__':
    main()
