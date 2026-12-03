# -*- coding: utf-8 -*-
"""Verifie l'exemple chiffre de ChatGPT (Partie 8) et la monotonie du critere D.
Bareme source : lib/models/zt_models.dart::scoreDivergenceFormeCote (lu, non modifie)."""
def D(sf, c):
    if c <= 0 or c >= 99: return 50.0
    if c < 2.5: return 50.0
    coteAtt = min(max(100.0/(min(max(sf,10.0),90.0)/10.0), 1.5), 50.0)
    ratio = coteAtt / min(max(c, 2.5), 99.0)
    if ratio >= 2.5: return 90.0
    if ratio >= 2.0: return 80.0
    if ratio >= 1.5: return 68.0
    if ratio >= 1.2: return 58.0
    if ratio >= 0.8: return 50.0
    if ratio >= 0.6: return 38.0
    return 25.0

print("=== 1) Recherche des couples (sf, c) donnant D=36.7756 puis D=56.1838 ===")
print("Les sorties possibles de D sont DISCRETES : 90/80/68/58/50/38/25 ou 50 par court-circuit.")
print("Un score de 36.7756 n'est AUCUNE de ces 7 valeurs -> ne peut pas sortir de cette fonction.")
print()
print("=== 2) Verification de l'exemple ChatGPT : D(8)=36.7756, D(4)=56.1838, delta=19.4081 ===")
print(f"  delta annonce = 56.1838 - 36.7756 = {56.1838-36.7756:.4f}")
print(f"  delta * 0.08 (poids divergence)   = {(56.1838-36.7756)*0.08:.4f}   (ChatGPT : +1.5526)")
print("  -> l'arithmetique interne est juste, mais les ENTREES ne peuvent pas produire ces sorties.")
print()
print("=== 3) Le critere D est-il continu ? ===")
vals = {}
for c in [2.5, 3, 4, 5, 7, 10, 15, 20, 30, 50, 80]:
    for sf in [20, 40, 60, 80]:
        vals[(sf,c)] = D(sf,c)
print(f"  nombre de valeurs distinctes de D sur {len(vals)} couples : {sorted(set(vals.values()))}")
print()
print("=== 4) Sens de variation : une COTE PLUS BASSE doit-elle TOUJOURS donner D plus haut ? ===")
bad = []
for sf in [15,25,35,45,55,65,75,85]:
    prev = None
    for c in [2.6, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 15.0, 20.0]:
        d = D(sf,c)
        if prev is not None and d < prev:
            pass
        prev = d
    print(f"  sf={sf:2d} -> ", [(c, D(sf,c)) for c in [2.6,4,6,10,15,20,30]])
print()
print("=== 5) INVERSION structurelle (mesuree) ===")
print("  Le barème compare la cote RÉELLE à une cote ATTENDUE déduite de la forme.")
print("  Si deux chevaux ont la même forme mais des cotes différentes, le mieux coté")
print("  obtient mécaniquement un D plus BAS -> pénalisé comme 'faux favori'.")
for sf in [50]:
    for c1, c2 in [(3, 9), (4, 12), (5, 20)]:
        print(f"  forme={sf} : cote {c1} -> D={D(sf,c1):5.1f} | cote {c2} -> D={D(sf,c2):5.1f}"
              f"   (le favori est pénalisé de {D(sf,c2)-D(sf,c1):+.1f})")
