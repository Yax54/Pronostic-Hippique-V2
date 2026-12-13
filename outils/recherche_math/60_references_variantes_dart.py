#!/usr/bin/env python3
"""Valeurs de référence INDÉPENDANTES (numpy) pour les tests des variantes Dart isolées
(lib/services/recherche/variantes_mathematiques.dart). Les attendus des tests viennent d'ici, pas du code Dart."""
import numpy as np, sys; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import softmax, clogit
np.set_printoptions(precision=12, suppress=True)
s = np.array([[62.0, 55.5, 48.0, 71.25, 40.0]]); M = np.ones_like(s, bool)
print("softmax beta=0.0620 :", softmax(0.0620 * s, M)[0])
def harville(p, k):
    n = len(p); P = np.zeros(n)
    for i in range(n):
        P[i] = p[i]
        if k >= 2: P[i] += sum(p[j] * p[i] / (1 - p[j]) for j in range(n) if j != i)
        if k >= 3: P[i] += sum(p[j] * p[l] / (1 - p[j]) * p[i] / (1 - p[j] - p[l]) for j in range(n) for l in range(n) if j != i and l != i and j != l)
    return P
p = np.array([0.40, 0.25, 0.15, 0.12, 0.08]); print("harville k=2 :", harville(p, 2), "somme", harville(p, 2).sum()); print("harville k=3 :", harville(p, 3), "somme", harville(p, 3).sum())
# jeu jouet pour l'estimateur : 6 courses, 3 notes (déjà divisées par 10), gagnant indiqué
X = np.zeros((6, 4, 3)); Mk = np.zeros((6, 4), bool); Y = np.zeros((6, 4))
courses = [([[7, 2, 5], [3, 6, 5], [5, 5, 1], [2, 1, 9]], 0), ([[4, 4, 4], [8, 1, 2], [6, 7, 3]], 1), ([[1, 9, 2], [5, 5, 5], [9, 2, 6], [3, 3, 3]], 2),
           ([[6, 6, 1], [2, 8, 7], [7, 3, 3]], 0), ([[5, 2, 8], [4, 9, 1], [8, 5, 5], [1, 1, 1]], 2), ([[3, 7, 4], [6, 2, 6], [2, 5, 9]], 1)]
for r, (xs, w) in enumerate(courses):
    for i, x in enumerate(xs): X[r, i] = x; Mk[r, i] = True
    Y[r, w] = 1
th, _ = clogit(X, Mk, Y, l2=0.01); print("clogit rho=0.01 :", th)
t = np.clip(th, 0, None); print("poids positifs normalisés :", t / t.sum())
print("effectif minimal d=0.10 delta=0.02 :", 7.85 * 0.10 / 0.02 ** 2)
