#!/usr/bin/env python3
"""Section D / ARB-57 : sens de la boucle d'ajustement des seuils, règles de « bon conseil Placé » et effectifs inconnus. Lecture seule."""
import numpy as np, sys; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import *
g = charger(); X, M, Y, J = g.X, g.M, g.Y, g.J; nR = g.nR; ar = np.arange(nR)
aff = affiche(g.brut, M); fav = np.argsort(-np.where(M, aff, -1e18), 1)[:, 0]; sc = aff[ar, fav]; rf = g.place[ar, fav]; numf = g.num[ar, fav]
paye = np.array([str(numf[r]) in J[r]['div']['SP'] for r in range(nR)]); gagne = rf == 1; top3 = rf <= 3; ins = g.ins; N = g.N
print("=== D7. LE SEUIL AGIT-IL DANS LE BON SENS ? favori IA, selon son score affiché (variable comparée aux seuils)")
print("  score affiché   courses  inscrits moy.  gagne   payé au Placé   « bon » règle actuelle (rang ≤ 3)")
for a, b in ((0, 75), (75, 80), (80, 85), (85, 90), (90, 95), (95, 101)):
    s = (sc >= a) & (sc < b)
    if s.sum(): print(f"  [{a:3d};{b:3d}[      {int(s.sum()):5d}     {ins[s].mean():5.1f}      {100*gagne[s].mean():5.1f} %   {100*paye[s].mean():5.1f} %        {100*top3[s].mean():5.1f} %")
def pente(y):
    x = (sc - sc.mean()) / sc.std(); b = np.polyfit(x, y.astype(float), 1)[0]; rng = np.random.default_rng(1); js = np.unique(g.jour); idx = [np.where(g.jour == j)[0] for j in js]; v = []
    for _ in range(1000):
        t = np.concatenate([idx[i] for i in rng.integers(0, len(js), len(js))]); v.append(np.polyfit((sc[t] - sc[t].mean()) / sc[t].std(), y[t].astype(float), 1)[0])
    return 100 * b, 100 * np.percentile(v, 2.5), 100 * np.percentile(v, 97.5)
for nom, y in (("gagne", gagne), ("payé au Simple Placé", paye), ("« bon » règle actuelle", top3)):
    print("  pente de la fréquence « %s » par écart-type de score affiché : %+.2f pts [%+.2f ; %+.2f]" % ((nom,) + pente(y)))
print("  taux obtenu en ne retenant que les courses dont le score atteint le seuil :")
for s0 in (65, 70, 75, 80, 85, 90, 92):
    s = sc >= s0; print(f"    seuil {s0} : {int(s.sum()):4d} courses retenues ({100*s.mean():5.1f} %) ; gagne {100*gagne[s].mean():5.1f} % ; payé au Placé {100*paye[s].mean():5.1f} % ; « bon » actuel {100*top3[s].mean():5.1f} %")
print("  même lecture avec la probabilité softmax du favori (β = 0,0620) à la place du score affiché :")
p = softmax(0.0620 * g.brut, M)[ar, fav]
for s0 in (0.10, 0.15, 0.20, 0.25, 0.30, 0.40):
    s = p >= s0; print(f"    p ≥ {s0:.2f} : {int(s.sum()):4d} courses ({100*s.mean():5.1f} %) ; gagne {100*gagne[s].mean():5.1f} % ; payé au Placé {100*paye[s].mean():5.1f} %")
print("\n=== D8. BOUCLE FERMÉE du seuil (modèle simplifié : un type de pari, sélection = score ≥ seuil, taux cumulé, un ajustement par jour ; règle de mise à jour du code)")
def boucle(succes, cible, s0, lo, hi, nom):
    seuil = s0; ns = nb = 0; tr = [seuil]
    for j in range(int(g.jour.max()) + 1):
        d = (g.jour == j) & (sc >= seuil); ns += int(succes[d].sum()); nb += int(d.sum())
        if nb >= 3: seuil = float(np.clip(seuil + np.clip((cible - 100 * ns / nb) * 0.015, -2, 2), lo, hi))
        tr.append(seuil)
    print(f"  {nom:52s} seuil {s0:.0f} → j24 {tr[24]:.2f} → j48 {tr[48]:.2f} → fin {tr[-1]:.2f} (bornes [{lo:.0f};{hi:.0f}]) ; taux cumulé final {100*ns/max(nb,1):.1f} % pour une cible de {cible:.0f} %")
boucle(top3, 50, 65, 50, 80, "Simple Placé, règle ACTUELLE (rang ≤ 3)"); boucle(paye, 50, 65, 50, 80, "Simple Placé, places réellement payées")
boucle(gagne, 30, 80, 65, 92, "Simple Gagnant (rang = 1)")
print("  équilibre possible ? taux maximal atteignable en faisant varier le seuil dans ses bornes :")
for nom, y, lo, hi, cible in (("Simple Placé (payé)", paye, 50, 80, 50), ("Simple Placé (règle actuelle)", top3, 50, 80, 50), ("Simple Gagnant", gagne, 65, 92, 30)):
    v = [100 * y[sc >= s].mean() for s in range(lo, hi + 1) if (sc >= s).sum() >= 30]; print(f"    {nom:30s} taux entre {min(v):.1f} % et {max(v):.1f} % sur [{lo};{hi}] ; cible {cible} % {'ATTEIGNABLE' if min(v) <= cible <= max(v) else 'HORS D ATTEINTE : le seuil ira en butée'}")
print("\n=== D9. ARB-57 — règles de verdict « Placé » du favori IA comparées au paiement officiel (2 534 courses)")
k_ins = np.where(ins >= 8, 3, np.where(ins >= 4, 2, 0)); k_par = np.where(N >= 8, 3, np.where(N >= 4, 2, 0))
regles = {"R0 actuelle : rang ≤ 3": top3, "R1 réglementaire sur les INSCRITS": rf <= k_ins, "R2 substitut : partants analysés": rf <= k_par}
pc = ins <= 7
for nom, v in regles.items():
    fp = v & ~paye; fn = ~v & paye; print(f"  {nom:36s} taux {100*v.mean():5.2f} % (vrai : {100*paye.mean():.2f} %) ; comptés bons à tort {int(fp.sum()):3d} ; mauvais à tort {int(fn.sum()):3d} ; dans les champs de 4 à 7 inscrits : taux {100*v[pc].mean():.1f} % (vrai {100*paye[pc].mean():.1f} %), erreurs {int((fp|fn)[pc].sum())}/{int(pc.sum())}")
inc = (N <= 7) | (ins <= 7); v3 = (rf <= 3)[~inc]
print(f"  R3 abstention si le champ peut être petit (partants ≤ 7) : {int(inc.sum())} courses sans verdict ({100*inc.mean():.1f} %) ; sur les autres : taux {100*v3.mean():.2f} % (vrai {100*paye[~inc].mean():.2f} %), erreurs {int((v3 != paye[~inc]).sum())}")
print("  écarts résiduels de R1 :", int(((rf <= k_ins) != paye).sum()), "courses (ex æquo : places supplémentaires payées)")
print("  effet sur l'indice « réussite » (Δ3) si tous les conseils étaient des Simple Placé : Δ3 actuel %.4f ; réglementaire %.4f ; écart %+.4f → écart de mise à jour du poids par appel %+.6f (pas 0,01)" % (top3.mean(), paye.mean(), top3.mean() - paye.mean(), 0.01 * (top3.mean() - paye.mean())))
