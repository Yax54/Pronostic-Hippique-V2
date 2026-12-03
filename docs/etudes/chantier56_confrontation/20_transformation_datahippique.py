#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
20_transformation_datahippique.py — Chantier 56

OBJET
  Vérifier la transformation proposée par l'utilisateur pour exploiter un
  pronostic DATAHIPPIQUE :

      X_i(DH) = 1 - 2 * (r_i - 1) / (n - 1)          avec n > 1

  et mesurer les deux problèmes qu'il signale lui-même :
    (a) la borne quand n est petit ;
    (b) le cas d'un pronostic PARTIEL, où un cheval absent ne doit PAS être
        assimilé au dernier d'un classement complet.

  Aucune donnée DATAHIPPIQUE n'existe dans le corpus actuel : ce script ne
  mesure donc AUCUNE performance. Il vérifie la COHÉRENCE ARITHMÉTIQUE de la
  transformation et quantifie l'ampleur du problème (b).

USAGE
  python3 20_transformation_datahippique.py
"""
import math


def X(r, n):
    """Transformation proposée, avec n > 1 exigé."""
    if n <= 1:
        raise ValueError("n doit être > 1")
    return 1.0 - 2.0 * (r - 1) / (n - 1)


def main():
    print("=" * 78)
    print("1. VALEURS PRODUITES PAR LA TRANSFORMATION PROPOSEE")
    print("=" * 78)
    for n in (2, 3, 5, 10, 16, 20):
        vals = [X(r, n) for r in range(1, n + 1)]
        print(f"  n = {n:2d} : r=1 -> {vals[0]:+.4f}   "
              f"r=n -> {vals[-1]:+.4f}   valeurs distinctes : {len(set(vals))}")
    print()
    print("  Propriétés vérifiées :")
    print("    • r = 1          -> X = +1 exactement (tête de sélection)")
    print("    • r = n          -> X = -1 exactement (dernier)")
    print("    • X est linéaire et strictement décroissante en r")
    print("    • si n est IMPAIR, r = (n+1)/2 donne X = 0 exactement (médiane)")
    for n in (3, 5, 11):
        r = (n + 1) // 2
        print(f"      n = {n:2d}, r = {r:2d} -> X = {X(r, n):+.1f}")
    print()
    print("  ⚠ POINT DE VIGILANCE : la valeur de X dépend de n. Un cheval 3e")
    print("    sur 5 n'a PAS la même valeur qu'un cheval 3e sur 16 :")
    for n in (5, 16):
        print(f"      r = 3, n = {n:2d} -> X = {X(3, n):+.4f}")

    print()
    print("=" * 78)
    print("2. LE CAS DU PRONOSTIC PARTIEL — le piège identifié par l'utilisateur")
    print("=" * 78)
    print("  Situation : la source ne classe que k chevaux sur n partants.")
    print("  DEUX traitements sont possibles et donnent des résultats OPPOSÉS :")
    print()
    n_partants = 16
    k_classes = 5
    print(f"  Hypothèse : {k_classes} chevaux classés sur {n_partants} partants")
    print()
    print("  (A) Traitement INTERDIT — assimiler l'absent au dernier :")
    absent_A = X(k_classes + 1, n_partants)   # on le met juste après le dernier classé
    absent_A2 = X(n_partants, n_partants)     # ou carrément dernier
    print(f"      cheval absent traité 'juste après le dernier classé' : X = {absent_A:+.4f}")
    print(f"      cheval absent traité 'dernier du classement complet' : X = {absent_A2:+.4f}")
    print("      -> cela AFFIRME une information défavorable que la source n'a")
    print("         jamais donnée. C'est une donnée fabriquée.")
    print()
    print("  (B) Traitement CORRECT — absence = absence d'information :")
    print(f"      q = 0 pour le cheval absent, donc X n'entre PAS dans E.")
    print(f"      Pour les {k_classes} classés : X calculé sur n = {k_classes} ?")
    for r in range(1, k_classes + 1):
        print(f"        r = {r} sur n = {k_classes} -> X = {X(r, k_classes):+.4f}")
    print()
    print("      Mais alors le 5e sur 5 vaut -1,00, ce qui est PLUS SÉVÈRE que")
    print("      le 5e sur 16 (-0,4667). Le pronostic partiel serait donc")
    print("      SUR-PONDÉRÉ par rapport à un pronostic complet.")
    print()
    print("  (C) Traitement RETENU — n = nombre de PARTANTS, k = nombre de classés :")
    for r in range(1, k_classes + 1):
        print(f"        r = {r} sur n = {n_partants} (partants) -> X = {X(r, n_partants):+.4f}")
    print(f"      Les {n_partants - k_classes} non classés restent q = 0 (aucune valeur).")
    print("      -> aucune valeur fabriquée, et l'échelle reste celle du champ complet.")

    print()
    print("=" * 78)
    print("3. CONSÉQUENCE SUR LA NORMALISATION (convention C2)")
    print("=" * 78)
    print("  Avec X ∈ [-1, +1], la borne |f_k| <= 1 est respectée :")
    print("    • r = 1  -> f = +1  (borne haute atteinte)")
    print("    • r = n  -> f = -1  (borne basse atteinte)")
    print("  Donc |E| <= 1 reste DÉMONTRÉ, sans nouvelle constante.")
    print()
    print("  ⚠ Mais un pronostic COMPLET sature la borne à chaque course, alors")
    print("    qu'un pronostic PARTIEL ne l'atteint que sur les premiers rangs.")
    print("    À a_k fixé, un pronostic complet pèsera donc davantage qu'un")
    print("    pronostic partiel. C'est cohérent avec l'idée que 'classer tout")
    print("    le monde' est une information plus riche que 'classer 5 chevaux',")
    print("    mais cela doit être DÉCLARÉ, pas subi.")

    print()
    print("=" * 78)
    print("4. CE QUE CE SCRIPT NE FAIT PAS")
    print("=" * 78)
    print("  • Aucune mesure de performance : le corpus ne contient AUCUN")
    print("    pronostic DATAHIPPIQUE.")
    print("  • Aucune estimation de a_k : impossible sans données.")
    print("  • Aucun choix de traitement : (A) est exclu, (B) et (C) sont")
    print("    présentés pour décision.")


if __name__ == '__main__':
    main()
