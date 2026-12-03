#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
17_exemples_chiffres.py — Chantier 56

OBJET
  Reproduire TOUS les exemples chiffrés cités dans le rapport final
  `docs/ETUDE_FINALE_E_ET_LAMBDA_CHANTIER56.md`.
  Aucun chiffre du rapport ne doit exister sans ce script.

USAGE
  python3 17_exemples_chiffres.py
  (aucune dépendance : ni numpy ni scipy ne sont utilisés)
"""
import math


def critere_D(cote):
    """Critère D — Cote, barème CONTINU du moteur (poids 0,08).
    ia_pronostic_engine.dart:604 — (95.0 - 28.0*log(cote)).clamp(10.0, 95.0)
    """
    c = max(1.0, min(999.0, cote))
    return max(10.0, min(95.0, 95.0 - 28.0 * math.log(c)))


def main():
    print("=" * 78)
    print("EXEMPLE 1 — Deux conventions d'application du poids 0,08 (critère D)")
    print("=" * 78)
    d8, d4 = critere_D(8), critere_D(4)
    print(f"  D(8) = 95 - 28*ln(8) = {d8:.4f}")
    print(f"  D(4) = 95 - 28*ln(4) = {d4:.4f}")
    dd = d4 - d8
    print(f"  Delta D = {dd:.4f}")
    conv_a = dd * 0.08            # poids brut de la table `defauts`
    conv_b = dd * 0.08 / 1.26     # poids normalisé à somme 1
    print(f"  Convention A — poids brut 0,08          : {conv_a:+.4f} pt")
    print(f"  Convention B — poids normalisé 1/1,26   : {conv_b:+.4f} pt")
    print(f"  Rapport A/B = {conv_a / conv_b:.6f}")
    print(f"  B est {(1 - conv_b / conv_a) * 100:.1f} % plus petit que A")
    print("  Les deux conventions coexistent dans le code : la table `defauts`")
    print("  somme à 1,26, mais projeter() impose somme = 1 à l'usage.")
    print("  Le corpus ne permet PAS de trancher : les paramètres du pronostic")
    print("  initial ne sont pas historisés.")

    print()
    print("=" * 78)
    print("EXEMPLE 2 — a_k et lambda ne sont pas conjointement identifiables")
    print("=" * 78)
    a = [0.5, 0.3, 0.2]
    q = [0.8, 1.0, 0.6]
    f = [0.7, -1.0, 0.5]
    lam = 2.0

    def E_de(a, q, f):
        return sum(ai * qi * fi for ai, qi, fi in zip(a, q, f))

    e0 = E_de(a, q, f)
    print(f"  a = {a}   lambda = {lam}   q = {q}   f = {f}")
    print(f"  E = {e0:+.6f}    ajustement lambda*E = {lam * e0:+.6f}")
    for kappa in (0.5, 2.0, 10.0):
        a2 = [x / kappa for x in a]
        l2 = lam * kappa
        e2 = E_de(a2, q, f)
        print(f"  kappa = {kappa:5.2f} -> a = {[round(x, 6) for x in a2]}, "
              f"lambda = {l2:6.2f} -> E = {e2:+.6f}, lambda*E = {l2 * e2:+.6f}")
    print("  RESULTAT : lambda*E est INVARIANT. Seul le produit lambda*a_k est")
    print("  identifiable. Une convention est donc OBLIGATOIRE.")

    print()
    print("=" * 78)
    print("EXEMPLE 3 — Échelle de référence : que vaut 1 point de score ?")
    print("=" * 78)
    k = 0.08 * 28.0
    print(f"  Facteur de conversion du critère Cote : 0,08 x 28 = {k:.2f} pt/ln")
    median_ln = 0.22314      # médiane mesurée des écarts entre rangs adjacents
    print(f"  Écart MÉDIAN entre deux chevaux adjacents au classement :")
    print(f"    {median_ln:.5f} ln(cote) = {median_ln * k:.4f} pt")
    print()
    print(f"  {'lambda':>8s} {'= ln(cote)':>12s} {'= x ecart median':>18s}")
    for lam in (0.25, 0.5, 1.0, 2.0, 3.0, 5.0):
        print(f"  {lam:8.2f} {lam / k:12.4f} {lam / (median_ln * k):18.2f}")
    print()
    print("  LECTURE : lambda = 1,00 pt vaut DÉJÀ deux fois l'écart médian entre")
    print("  deux rangs adjacents. Un lambda de 0,50 pt suffit à inverser la")
    print("  moitié des paires adjacentes.")

    print()
    print("=" * 78)
    print("EXEMPLE 4 — Sous la convention (C1), F_combine est une moyenne")
    print("=" * 78)
    print("  F_combine = (A + B + C + D + E)/5  =>  a_k = 1/5 pour les 5 signaux,")
    print("  donc somme des a_k = 1 : la convention (C1) est déjà respectée.")
    print(f"  {'lambda total':>14s} {'amplitude par signal':>24s}")
    for lam in (1.0, 3.0, 5.0, 8.0):
        print(f"  {lam:14.1f} {lam / 5.0:24.2f} pt")
    print()
    print("  Comparaison MESURÉE (LogLoss sur 40 courses, hors échantillon) :")
    print("    A_mouvement seul, lambda = 1,00 pt         -> 1,8547")
    print("    F_combine,       lambda = 5,00 pt          -> 1,8229")
    print(f"    soit {1.0:.2f} pt par signal dans les deux cas.")
    print("    F_combine reste MEILLEUR même à budget d'amplitude égal :")
    print("    le gain ne vient donc pas de l'amplitude mais du nombre de signaux.")
    print("    ATTENTION : ce gain n'est PAS significatif (McNemar p = 0,3075).")

    print()
    print("=" * 78)
    print("EXEMPLE 5 — Donnée manquante : q_k = 0 et réduction de l'amplitude")
    print("=" * 78)
    a = [1 / 3, 1 / 3, 1 / 3]
    q = [1.0, 0.0, 0.0]        # un seul champ disponible
    f = [0.8, 0.0, 0.0]
    e = E_de(a, q, f)
    print(f"  3 champs, a_k = 1/3 chacun, SEUL le premier est disponible.")
    print(f"  E = {e:+.6f}")
    print(f"  Amplitude maximale théorique : |E| <= somme(a_k) = {sum(a):.3f}")
    print(f"  Mais avec 2 champs sur 3 manquants, |E| ne peut atteindre que")
    print(f"  {max(a):.4f} au mieux (un seul terme non nul).")
    print(f"  Avec lambda = 2,00 pt, l'ajustement réel est {2 * e:+.4f} pt.")
    print("  CONSÉQUENCE : le manque de données RÉDUIT mécaniquement l'effet.")
    print("  Ce n'est pas neutre : un cheval peu renseigné est moins ajusté,")
    print("  donc structurellement favorisé par rapport à un cheval bien renseigné")
    print("  si tous les a_k sont positifs. Ce biais doit être traité (voir")
    print("  renormalisation conditionnelle, §9 du rapport final).")

    print()
    print("=" * 78)
    print("EXEMPLE 6 — Informations contradictoires : annihilation vs atténuation")
    print("=" * 78)
    for fv in ((+1.0, -1.0), (+0.6, -0.6), (+1.0, -0.4), (+1.0, +0.4)):
        e = sum(ai * 1.0 * fi for ai, fi in zip([0.5, 0.5], fv))
        if abs(e) < 1e-12:
            note = "annulation EXACTE"
        elif abs(e) < 0.5:
            note = "atténuation partielle"
        else:
            note = "renforcement"
        print(f"  f = {fv} -> E = {e:+.4f}   ({note})")
    print()
    print("  POINT IMPORTANT : la somme linéaire n'annule que les contradictions")
    print("  SYMÉTRIQUES. Deux avis opposés de poids inégaux laissent un résidu")
    print("  NON nul dans le sens du plus fort. Une formule quadratique (pénalité")
    print("  de désaccord) donnerait un résultat différent : c'est un CHOIX DE")
    print("  MODÈLE, pas une conséquence des données. Aucune des deux n'est")
    print("  démontrée par ce corpus.")

    print()
    print("=" * 78)
    print("EXEMPLE 7 — Le centrage intra-course détruit l'attribuabilité")
    print("=" * 78)
    n_chevaux = 10.50
    avec = 10.50
    sans = 5.12
    print(f"  Chevaux par course : {n_chevaux:.2f}")
    print(f"  AVEC centrage intra-course : {avec:.2f} chevaux non nuls "
          f"= {100 * avec / n_chevaux:.1f} %")
    print(f"  SANS centrage (9 marqueurs bruts) : {sans:.2f} chevaux non nuls "
          f"= {100 * sans / n_chevaux:.1f} %")
    print()
    print("  Le centrage force la somme intra-course à zéro, donc TOUS les")
    print("  chevaux reçoivent un ajustement. Le déplacement devient COLLECTIF")
    print("  et n'est plus attribuable à un cheval : toute aura devient")
    print("  ininterprétable. C'est le défaut principal des signaux centrés")
    print("  utilisés dans 12_calibration_lambda.py.")
    print("  CONCLUSION : la formule finale doit opérer sur des MARQUEURS BRUTS,")
    print("  jamais sur des signaux centrés sur la course.")


if __name__ == '__main__':
    main()
