#!/usr/bin/env python3
"""§6 — Mesure de β du Softmax et du facteur de correction de Harville.

Corpus : /home/user/recherche_math/corpus/extraits/jeu.json (2534 courses).
Aucune écriture en production. Sortie : mesures + JSON des paramètres.
"""
import json, math, sys

CHEMIN = "/home/user/recherche_math/corpus/extraits/jeu.json"

def charger():
    with open(CHEMIN) as f:
        return json.load(f)

def softmax(scores, beta):
    m = max(scores)
    e = [math.exp(beta * (s - m)) for s in scores]
    z = sum(e)
    return [x / z for x in e]

def logloss(courses, beta):
    """Log-loss par partant (toutes les courses, tous les partants)."""
    tot = 0.0
    n = 0
    for c in courses:
        sc = [p["scoreIA"] for p in c["partants"]]
        pr = softmax(sc, beta)
        for p, q in zip(c["partants"], pr):
            n += 1
            if p.get("place") == 1:
                tot += -math.log(max(q, 1e-15))
            else:
                tot += -math.log(max(1.0 - q, 1e-15)) if False else 0.0
    return tot / max(n, 1)

def logloss_gagnant(courses, beta):
    """Log-loss classique : -log p(gagnant), par course."""
    tot = 0.0
    n = 0
    for c in courses:
        sc = [p["scoreIA"] for p in c["partants"]]
        if len(sc) < 2:
            continue
        pr = softmax(sc, beta)
        g = None
        for i, p in enumerate(c["partants"]):
            if p.get("place") == 1:
                g = i
                break
        if g is None:
            continue
        tot += -math.log(max(pr[g], 1e-300))
        n += 1
    return tot / max(n, 1)

def evaluer(courses, beta):
    return logloss_gagnant(courses, beta)

def main():
    data = charger()
    # Courses exploitables : >= 2 partants et un gagnant identifié
    ok = []
    for c in data:
        ps = c.get("partants", [])
        if len(ps) < 2:
            continue
        if not any(p.get("place") == 1 for p in ps):
            continue
        ok.append(c)
    print(f"[§6] courses totales = {len(data)} · exploitables = {len(ok)}")
    npart = sum(len(c["partants"]) for c in ok)
    print(f"[§6] partants = {npart}")

    # ── 1. GRID SEARCH de β (log-loss par course) ─────────────────────────
    meilleur_b = None
    meilleur_ll = 1e9
    lo, hi = 0.005, 0.30
    for _ in range(60):
        m1 = lo + (hi - lo) / 3
        m2 = hi - (hi - lo) / 3
        l1 = evaluer(ok, m1)
        l2 = evaluer(ok, m2)
        if l1 < l2:
            hi = m2
            if l1 < meilleur_ll:
                meilleur_ll, meilleur_b = l1, m1
        else:
            lo = m1
            if l2 < meilleur_ll:
                meilleur_ll, meilleur_b = l2, m2
    print(f"[§6] β optimal (recherche ternaire) = {meilleur_b:.6f} · "
          f"log-loss = {meilleur_ll:.6f}")

    # ── 2. Vérification sur la grille fine ────────────────────────────────
    grille = [0.02, 0.04, 0.05, 0.062, 0.07, 0.08, 0.0871, meilleur_b]
    for b in sorted(set(grille)):
        print(f"[§6]   β = {b:.6f} → log-loss = {evaluer(ok, b):.6f}")

    # ── 3. Harville : le biais sur les favoris ────────────────────────────
    # P(être dans les 2 premiers) par Harville à partir des p de victoire
    def harville_place2(p, i):
        n = len(p)
        v = p[i]
        for j in range(n):
            if j == i or p[j] >= 1.0:
                continue
            v += p[j] * p[i] / (1.0 - p[j])
        return v

    b = meilleur_b
    # Bins de probabilité prédite
    bins = {}
    tot_prevu = 0.0
    tot_observe = 0
    nb = 0
    for c in ok:
        ps = c["partants"]
        n = len(ps)
        if n < 4:
            continue
        nb_places = 3 if n >= 8 else 2
        sc = [p["scoreIA"] for p in ps]
        pr = softmax(sc, b)
        for i, p in enumerate(ps):
            ph = harville_place2(pr, i)
            place = p.get("place")
            paye = 1 if (place is not None and 1 <= place <= nb_places) else 0
            tot_prevu += ph
            tot_observe += paye
            nb += 1
            k = min(int(ph * 10), 9)
            d = bins.setdefault(k, [0.0, 0, 0])
            d[0] += ph
            d[1] += paye
            d[2] += 1
    print(f"\n[§6] Harville P(paiement) — {nb} partants, "
          f"{len(bins)} tranches")
    print("[§6] tranche | n | prévu | observé | écart")
    for k in sorted(bins):
        s, obs, cnt = bins[k]
        if cnt == 0:
            continue
        prev = s / cnt
        o = obs / cnt
        print(f"[§6]   {k/10:.1f}-{(k+1)/10:.1f} | {cnt:6d} | "
              f"{prev:.4f} | {o:.4f} | {prev-o:+.4f}")
    print(f"[§6] GLOBAL prévu = {tot_prevu/nb:.4f} · "
          f"observé = {tot_observe/nb:.4f} · "
          f"écart = {tot_prevu/nb - tot_observe/nb:+.4f}")

    # ── 4. Facteur de correction linéaire : observé ≈ a · prévu ───────────
    # a < 1 signifie que Harville surestime.
    xs = []
    ys = []
    ws = []
    for k in sorted(bins):
        s, obs, cnt = bins[k]
        if cnt < 30:
            continue
        xs.append(s / cnt)
        ys.append(obs / cnt)
        ws.append(cnt)
    if len(xs) >= 2:
        num = sum(w * x * y for x, y, w in zip(xs, ys, ws))
        den = sum(w * x * x for x, y, w in zip(xs, ys, ws))
        a = num / den if den > 0 else float("nan")
        print(f"[§6] facteur de correction a (observé ≈ a · Harville) = "
              f"{a:.6f}")
        print(f"[§6]   a < 1 ⇒ Harville SURESTIME de {(1-a)*100:.2f} %")

    json.dump({"beta": b, "logloss": meilleur_ll,
               "correction_a": (a if len(xs) >= 2 else None)},
              open("/home/user/flutter_app/outils/resultat_72_s6.json", "w"),
              indent=2)

if __name__ == "__main__":
    main()
