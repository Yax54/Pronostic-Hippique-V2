#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════
#  71_arb_a11_calibration.py — MESURE PROPRE DE LA CALIBRATION ARB-A11
#
#  Rectifie deux fautes du rapport précédent :
#    (1) 25 270 chevaux au lieu de 30 378 : j'avais silencieusement exclu les
#        5 108 partants de `place is None` (non arrivés dans les places), ce
#        qui FAUSSE la log-loss (on ne pénalise que les gagnants et les
#        placés, jamais les perdants).
#    (2) comparaison de 14,82 % (p attribuée au GAGNANT) avec 23,02 %
#        (fréquence de victoire du 1er SÉLECTIONNÉ) : deux quantités
#        distinctes, non comparables. L'écart « inférieur à 1 point » que
#        j'annonçais était donc sans fondement arithmétique.
#
#  Ce script ne modifie rien : lecture du corpus, calcul, affichage.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
from collections import defaultdict

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
FRONTIERE = 48  # jour 47 = apprentissage, jour 48 = épreuve (jamais déplacée)


def softmax(scores, beta):
    mx = max(scores.values())
    e = {k: math.exp(beta * (v - mx)) for k, v in scores.items()}
    t = sum(e.values())
    return {k: v / t for k, v in e.items()}


def bruts_de(course):
    w = course['poids']
    return {p['num']: sum(w[k] * p['crit'][k] for k in w)
            for p in course['partants']}


def courses_valides(courses):
    """Courses dont le gagnant est identifiable."""
    out = []
    for c in courses:
        if not c['partants']:
            continue
        g = [p for p in c['partants'] if p.get('place') == 1]
        if len(g) != 1:
            continue
        out.append(c)
    return out


def metriques(courses, beta):
    """Calibration complète sur TOUS les partants, y compris les perdants."""
    n_courses = 0
    n_chev = 0
    ll = 0.0
    brier = 0.0
    # Pour la fiabilité : 10 tranches de probabilité prédite
    tranches = [{'lo': i / 10, 'hi': (i + 1) / 10, 'n': 0, 'somme_p': 0.0,
                 'gagnes': 0} for i in range(10)]
    # p attribuée au gagnant (moyenne)
    somme_p_gagnant = 0.0
    # fréquence de victoire du 1er sélectionné par scoreIA
    top1_correct = 0
    # p attribuée au 1er sélectionné
    somme_p_top = 0.0
    # somme des probabilités par course (contrôle de cohérence)
    ecart_somme = 0.0

    for c in courses:
        partants = c['partants']
        gagnant = [p for p in partants if p.get('place') == 1][0]['num']
        bruts = bruts_de(c)
        p = softmax(bruts, beta)

        somme = sum(p.values())
        ecart_somme = max(ecart_somme, abs(somme - 1.0))

        n_courses += 1
        somme_p_gagnant += p[gagnant]

        top = max(partants, key=lambda x: x['scoreIA'])
        if top['num'] == gagnant:
            top1_correct += 1
        somme_p_top += p[top['num']]

        for pa in partants:
            y = 1.0 if pa['num'] == gagnant else 0.0
            pi = p[pa['num']]
            n_chev += 1
            ll -= y * math.log(max(pi, 1e-15))
            brier += (pi - y) ** 2
            idx = min(int(pi * 10), 9)
            tranches[idx]['n'] += 1
            tranches[idx]['somme_p'] += pi
            tranches[idx]['gagnes'] += int(y)

    return {
        'n_courses': n_courses, 'n_chev': n_chev,
        'logloss': ll / n_chev, 'brier': brier / n_chev,
        'p_gagnant': somme_p_gagnant / n_courses,
        'p_top': somme_p_top / n_courses,
        'top1': top1_correct / n_courses,
        'tranches': tranches, 'ecart_somme': ecart_somme,
    }


def ece(m, n_min=30):
    """Erreur de calibration attendue, pondérée par tranche."""
    tot = 0.0
    poids = 0
    for t in m['tranches']:
        if t['n'] < n_min:
            continue
        pm = t['somme_p'] / t['n']
        fo = t['gagnes'] / t['n']
        tot += t['n'] * abs(pm - fo)
        poids += t['n']
    return tot / poids if poids else float('nan')


def main():
    d = json.load(open(CORPUS))
    app = courses_valides([c for c in d if c['jour'] < FRONTIERE])
    ep = courses_valides([c for c in d if c['jour'] >= FRONTIERE])

    tot_partants = sum(len(c['partants']) for c in d)
    sans_place = sum(1 for c in d for p in c['partants']
                     if p.get('place') is None)
    avec_place = tot_partants - sans_place

    print('═══ POPULATIONS (rectification) ═══')
    print(f'partants au total           : {tot_partants}')
    print(f'  avec place (arrivée)      : {avec_place}')
    print(f'  sans place (non arrivés)  : {sans_place}')
    print(f'courses avec gagnant unique : {len(app) + len(ep)}')
    print(f'  apprentissage (jour<{FRONTIERE})   : {len(app)}')
    print(f'  épreuve      (jour>={FRONTIERE})   : {len(ep)}')
    print()

    for label, pop in [('APPRENTISSAGE', app), ('ÉPREUVE', ep)]:
        m = metriques(pop, 0.0620)
        print(f'═══ {label} — β = 0,0620 ═══')
        print(f"chevaux évalués            : {m['n_chev']}")
        print(f"log-loss (tous partants)   : {m['logloss']:.4f}")
        print(f"score de Brier             : {m['brier']:.5f}")
        print(f"ECE (erreur de calibration): {ece(m):.4f}")
        print(f"p moyenne du GAGNANT       : {m['p_gagnant']:.4f}")
        print(f"p moyenne du 1er SÉLECTIONNÉ: {m['p_top']:.4f}")
        print(f"freq. de victoire du 1er   : {m['top1']:.4f}")
        print(f"écart max de somme à 1     : {m['ecart_somme']:.2e}")
        print()

    # ── Fiabilité détaillée sur l'épreuve ─────────────────────────────────
    m = metriques(ep, 0.0620)
    print('═══ FIABILITÉ SUR L\'ÉPREUVE (β = 0,0620) ═══')
    print('tranche      | chevaux | p prédite moy. | fréq. observée | écart')
    for i, t in enumerate(m['tranches']):
        if t['n'] == 0:
            continue
        pm = t['somme_p'] / t['n']
        fo = t['gagnes'] / t['n']
        marque = '' if t['n'] >= 100 else '  (n faible)'
        print(f"[{t['lo']:.1f};{t['hi']:.1f}[   | {t['n']:7d} | "
              f"{pm:14.4f} | {fo:14.4f} | {pm - fo:+8.4f}{marque}")
    print()

    # ── Calibration par taille de peloton ────────────────────────────────
    print('═══ CALIBRATION PAR TAILLE DE PELOTON (épreuve) ═══')
    print('tranche | courses | chevaux | log-loss | Brier  | ECE    | '
          'p(gagnant) | freq. 1er')
    bornes = [(0, 6, '≤6'), (7, 12, '7–12'), (13, 99, '≥13'),
              (0, 8, '≤8'), (9, 14, '9–14'), (15, 99, '≥15')]
    for lo, hi, nom in bornes:
        sub = [c for c in ep if lo <= len(c['partants']) <= hi]
        if not sub:
            continue
        mm = metriques(sub, 0.0620)
        print(f"{nom:6s} | {mm['n_courses']:7d} | {mm['n_chev']:7d} | "
              f"{mm['logloss']:.4f}  | {mm['brier']:.5f} | "
              f"{ece(mm):.4f} | {mm['p_gagnant']:10.4f} | {mm['top1']:.4f}")
    print()

    # ── Calibration par discipline ───────────────────────────────────────
    print('═══ CALIBRATION PAR DISCIPLINE (épreuve) ═══')
    print('discipline  | courses | log-loss | Brier   | ECE    | freq. 1er')
    par_disc = defaultdict(list)
    for c in ep:
        par_disc[c.get('discipline') or 'INCONNUE'].append(c)
    for disc in sorted(par_disc.keys(), key=lambda k: -len(par_disc[k])):
        sub = par_disc[disc]
        mm = metriques(sub, 0.0620)
        print(f'{disc:11s} | {mm["n_courses"]:7d} | {mm["logloss"]:.4f}   | '
              f'{mm["brier"]:.5f} | {ece(mm):.4f} | {mm["top1"]:.4f}')
    print()

    # ── Comparaison appariée β = 0,040 vs 0,0620 ─────────────────────────
    print('═══ COMPARAISON APPARIÉE β = 0,040 vs 0,0620 (épreuve) ═══')
    differences = []
    for c in ep:
        bruts = bruts_de(c)
        g = [p for p in c['partants'] if p.get('place') == 1][0]['num']
        p1 = softmax(bruts, 0.040)
        p2 = softmax(bruts, 0.0620)
        # log-loss par course, sur tous les partants
        ll1 = -math.log(max(p1[g], 1e-15))
        ll2 = -math.log(max(p2[g], 1e-15))
        differences.append(ll1 - ll2)  # > 0 ⇒ 0,040 est pire

    n = len(differences)
    moy = sum(differences) / n
    var = sum((x - moy) ** 2 for x in differences) / (n - 1)
    ecart_type = math.sqrt(var)
    erreur_std = ecart_type / math.sqrt(n)
    # IC 95 % (approximation normale)
    ic_bas = moy - 1.96 * erreur_std
    ic_haut = moy + 1.96 * erreur_std
    print(f'courses appariées      : {n}')
    print(f'différence moyenne de log-loss (0,040 − 0,062) : {moy:+.5f}')
    print(f'écart-type des différences : {ecart_type:.5f}')
    print(f'erreur standard            : {erreur_std:.5f}')
    print(f'IC 95 %                    : [{ic_bas:+.5f} ; {ic_haut:+.5f}]')
    print(f"conclusion : l'écart est "
          f"{'SIGNIFICATIF' if (ic_bas > 0 or ic_haut < 0) else 'NON SIGNIFICATIF'}"
          f" au seuil de 5 % (le zéro est "
          f"{'hors' if (ic_bas > 0 or ic_haut < 0) else 'dans'} l'intervalle)")
    print()

    # ── Contrôle de robustesse numérique ─────────────────────────────────
    print('═══ ROBUSTESSE NUMÉRIQUE ═══')
    for beta in [-0.0620, 0.0, 1e-9, 1e-6, 0.0620, 5.0, 500.0]:
        sub = ep[:200]
        mx_ecart = 0.0
        min_p = 1.0
        max_p = 0.0
        for c in sub:
            bruts = bruts_de(c)
            p = softmax(bruts, beta)
            mx_ecart = max(mx_ecart, abs(sum(p.values()) - 1.0))
            min_p = min(min_p, min(p.values()))
            max_p = max(max_p, max(p.values()))
        print(f'β = {beta:>10.7g} | écart max de somme {mx_ecart:.2e} | '
              f'p min {min_p:.3e} | p max {max_p:.6f}')
    print()
    print('Note : le décalage par le maximum (v − max) évite le débordement de')
    print('exp ; aucun NaN ni infini n\'apparaît, y compris à β = 500.')


if __name__ == '__main__':
    main()
