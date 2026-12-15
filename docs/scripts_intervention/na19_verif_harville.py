# Vérification INDÉPENDANTE (énumération brute de toutes les arrivées, Python)
# de la valeur contestée par PP-03.
from itertools import permutations
cotes = [2.5, 4.0, 5.0, 8.0, 10.0, 12.5, 20.0, 25.0]
inv = [1/c for c in cotes]
S = sum(inv)
p = [x/S for x in inv]
n = len(p)
def proba_prefixe(pref):
    reste = 1.0; pr = 1.0
    for i in pref:
        pr *= p[i]/reste
        reste -= p[i]
    return pr
def top_set(sel, k):
    tot = 0.0
    for pref in permutations(range(n), k):
        if set(sel) <= set(pref):
            tot += proba_prefixe(pref)
    return tot
print('somme inverses', S)
t  = top_set([0,1,2], 3)
q  = top_set([0,1,2,3], 4)
q5 = top_set([0,1,2,3,4], 5)
print('tierce  {1,2,3} = 3 premiers        :', t)
print('quarte  {1,2,3,4} = 4 premiers      :', q)
print('quinte  {1,2,3,4,5} = 5 premiers    :', q5)
print('ordre exact 1-2-3                   :', proba_prefixe([0,1,2]))
# contrôle : somme de toutes les arrivées complètes à 3 rangs = 1
print('somme des prefixes de 3             :', sum(proba_prefixe(x) for x in permutations(range(n),3)))
