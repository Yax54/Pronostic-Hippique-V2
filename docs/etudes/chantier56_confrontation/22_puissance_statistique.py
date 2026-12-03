# Puissance du test de McNemar : nombre de paires discordantes necessaires
# n_disc ~ (z_a/2 + z_b)^2 / (4*(pi-0.5)^2)   [approximation normale]
za, zb = 1.959964, 0.841621   # alpha=0.05 bilateral, puissance 0.80
print("Puissance 0.80, alpha 0.05 bilateral — paires DISCORDANTES necessaires")
for pi in (0.60, 0.65, 0.70, 0.75, 0.80):
    n = (za+zb)**2/(4*(pi-0.5)**2)
    print(f"  taux d'amelioration parmi les discordants = {pi:.2f} -> {n:7.1f} paires")
print()
print("Taux MESURE de paires discordantes par course :")
mes = {'A_mouvement':13+7, 'B_oeilleres_cls':3+4, 'C_poids_change':2+1,
       'D_inedit':1+0, 'F_combine':15+9}
for k,v in mes.items():
    print(f"  {k:<16s} {v:3d} discordantes sur 40 courses = {v/40:.3f}/course")
print()
print("Nombre de COURSES necessaires (a 0.50 discordante/course, cas A_mouvement) :")
for pi in (0.65,0.70,0.75):
    n=(za+zb)**2/(4*(pi-0.5)**2)
    print(f"  pi={pi:.2f} : {n:6.1f} paires -> {n/0.50:7.1f} courses"
          f" -> {n/0.50/10:5.1f} journees de 10 courses")
print()
print("Contrainte du McNemar EXACT avec peu de discordantes (b+c fixe) :")
from math import comb
def p_exact(b,c):
    n=b+c
    if n==0: return 1.0
    k=min(b,c)
    s=sum(comb(n,i) for i in range(0,k+1))/2**n
    return min(1.0, 2*s)
for b,c in ((1,0),(2,1),(3,4),(4,1),(5,2),(6,1),(10,3),(13,7),(15,9)):
    print(f"  b={b:2d} c={c:2d} (n={b+c:2d}) -> p exact bilat = {p_exact(b,c):.4f}")
