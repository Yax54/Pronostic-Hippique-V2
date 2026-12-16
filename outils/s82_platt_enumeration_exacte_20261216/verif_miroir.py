#!/usr/bin/env python3
"""Vérification du miroir Python ↔ Dart de la fonction N4 (probabilitePartielle).

Les trois valeurs de référence ci-dessous sont celles des tests Dart EXACTS de
`test/recherche/probabilites_paris_complexes_test.dart` (elles-mêmes vérifiées par
énumération exhaustive de tous les ordres sur les 5! = 120 permutations).
Si le miroir Python rend la même chose, l'énumération employée dans g45 est
numériquement identique à la fonction Dart corrigée.
"""
import itertools, sys
sys.path.insert(0, "/home/user/s82")
from g45_platt_enumeration_exacte import partielle_exacte, inclusion_exacte, desordre, ordre_exact

# ── Valeurs de référence des tests Dart ─────────────────────────────────────
CAS = [
    # (libellé, p, joués, k, m, attendu Dart)
    ("N4-A 3 premiers dans un jeu de 3 sur 5", [0.40, 0.25, 0.18, 0.10, 0.07], [0, 1, 2], 3, 2,
     0.9339404601068537),
    ("N4-B au moins 1 des 2 premiers, 1 joué", [0.50, 0.30, 0.20], [0], 2, 1,
     0.8392857142857143),
    ("N4-C Bonus 4 sur 5, 4 joués sur 5 partants", [0.50, 0.25, 0.12, 0.08, 0.05], [0, 1, 2, 3], 4, 3,
     1.0),
]

# ── Énumération EXHAUSTIVE indépendante (tous les ordres, aucune formule) ───
def exhaustive(p, joues, k, m):
    """Somme directe sur les n! ordres complets. Indépendante de `desordre`.
    On identifie les k premières places de chaque ordre complet et on teste
    le critère « au moins m des k premiers appartiennent à `joues` »."""
    n = len(p)
    sJ = set(joues)
    total = 0.0
    for perm in itertools.permutations(range(n)):
        pr = 1.0
        reste = 1.0
        for h in perm:
            pr *= p[h] / reste
            reste -= p[h]
            if reste <= 0 and h != perm[-1]:
                pr = 0.0
                break
        if pr == 0.0:
            continue
        nb = sum(1 for h in perm[:k] if h in sJ)
        if nb >= m:
            total += pr
    return total


ok = True
print("=" * 92)
print("VÉRIFICATION DU MIROIR — N4 g45 (Python) vs N4 Dart corrigée vs énumération exhaustive")
print("=" * 92)
for lib, p, joues, k, m, att in CAS:
    v_py = partielle_exacte(p, joues, k, m)
    v_ex = exhaustive(p, joues, k, m)
    ecart_dart = abs(v_py - att)
    ecart_ex = abs(v_py - v_ex)
    bon = ecart_dart < 1e-12 and ecart_ex < 1e-12
    ok &= bon
    print(f"\n  {lib}")
    print(f"    g45 (Python)         = {v_py!r}")
    print(f"    Dart (test exact)    = {att!r}   |Δ| = {ecart_dart:.3e}")
    print(f"    exhaustive n! ordres = {v_ex!r}   |Δ| = {ecart_ex:.3e}")
    print(f"    → {'CONFORME' if bon else '✗ DIVERGENCE'}")

# ── Loi totale : la somme des événements exhaustifs « exactement r joués » = 1 ──
p7 = [0.30, 0.22, 0.16, 0.12, 0.09, 0.07, 0.04]
J7 = [0, 0 + 1, 2, 3]
# P(exactement r joués dans les 4 premiers) = P(≥ r) − P(≥ r+1)
# NB : `partielle_exacte(..., m = 0)` rend 0,0 par GARDE (m <= 0) — ce n'est pas une
# probabilité, c'est un refus d'appel. P(≥ 0) = 1 par définition, on l'écrit à la main.
ge = [1.0] + [partielle_exacte(p7, J7, 4, r) for r in range(1, 5)]
exact = [ge[r] - (ge[r + 1] if r < 4 else 0.0) for r in range(0, 5)]
# et contrôle croisé : la somme doit être 1 (loi totale), et chaque terme ≥ 0
loi = sum(exact)
print(f"\n  Loi totale (7 partants, 4 joués, k=4) : Σ_r P(exactement r joués) = {loi:.15f}")
print(f"    tous les termes ≥ 0 : {all(x >= -1e-15 for x in exact)}  "
      f"termes = {['%.6f' % x for x in exact]}")
ok &= abs(loi - 1.0) < 1e-12

# ── N3 (inclusion_exacte) = N4 avec m = k : contrôlée par énumération ───────
p5 = [0.40, 0.25, 0.15, 0.12, 0.08]
vN3 = inclusion_exacte(p5, [0, 1, 2], 3)
vN3ex = exhaustive(p5, [0, 1, 2], 3, 3)
print(f"\n  N3 (inclusion, joués {{0,1,2}} / 5 partants, k=3)")
print(f"    g45 (Python)         = {vN3!r}")
print(f"    exhaustive 5! ordres = {vN3ex!r}   |Δ| = {abs(vN3 - vN3ex):.3e}")
print(f"    6 ordres de {{0,1,2}} à la main = 0.28608776844070966")
ok &= abs(vN3 - vN3ex) < 1e-12

# ── N3 = N2 quand |joués| = k (C(k,k) = 1 sous-ensemble) ────────────────────
for kk in (2, 3, 4):
    J = list(range(kk))
    a1 = inclusion_exacte(p5 if kk <= 5 else p7, J, kk)
    b1 = desordre(p5 if kk <= 5 else p7, J)
    print(f"    N3 == N2 avec |joués| = k = {kk} : |Δ| = {abs(a1 - b1):.3e}")
    ok &= abs(a1 - b1) < 1e-15

print("\n" + "=" * 92)
print("RÉSULTAT :", "MIROIR CONFORME — les deux implémentations coïncident à < 1e-12"
      if ok else "✗ DIVERGENCE DÉTECTÉE")
print("=" * 92)
sys.exit(0 if ok else 1)
