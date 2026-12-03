#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
14_repartition_avis_entraineur.py — Chantier 56

OBJET
  Établir la répartition COMPLÈTE des valeurs de `avisEntraineur` sur le corpus,
  et vérifier s'il existe des valeurs de chaîne autres que POSITIF / NEUTRE /
  NEGATIF (auquel cas la modalité « absente » serait mal définie).

  Le rapport de confrontation ne donnait que les trois modalités renseignées
  (26 positives, 9 négatives) sans le total ni la part manquante. Cette correction
  est explicitement demandée.

USAGE
  python3 14_repartition_avis_entraineur.py /home/user/archive_chatgpt/corpus.zip

SORTIE
  Distribution des 452 PARTANT (44 courses) et des 428 PARTANT du sous-ensemble
  S42 (42 courses exploitables avec cote valide et gagnant unique).
"""
import json
import math
import sys
import zipfile
from collections import Counter


def charger(zip_path):
    z = zipfile.ZipFile(zip_path)
    root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'

    def load(n):
        return json.loads(z.read(root + n))

    tous = []          # 44 courses, tous les PARTANT
    s42 = []           # sous-ensemble exploitable
    n_courses = 0
    for m in load('manifest.json'):
        n_courses += 1
        part = [x for x in load(m['participants_file'])['participants']
                if x.get('statut') == 'PARTANT']
        tous.extend(part)
        gagnants = [i for i, x in enumerate(part) if x.get('ordreArrivee') == 1]
        try:
            cotes = [float(x['dernierRapportReference']['rapport']) for x in part]
            ok = all(math.isfinite(v) and v > 0 for v in cotes)
        except Exception:
            ok = False
        if len(gagnants) == 1 and ok and len(part) >= 5:
            s42.extend(part)
    return n_courses, tous, s42


def afficher(titre, partants):
    n = len(partants)
    print(f"\n{titre}  —  n = {n} partants")
    print("-" * 72)
    brut = Counter(repr(x.get('avisEntraineur')) for x in partants)
    print("  Valeurs brutes observées (repr Python) :")
    for val, c in sorted(brut.items(), key=lambda kv: -kv[1]):
        print(f"    {val:<12s} {c:5d}   {100.0 * c / n:6.2f} %")
    print()
    print("  Regroupement en 4 modalités :")
    manquant = sum(1 for x in partants if x.get('avisEntraineur') in (None, ''))
    neutre = sum(1 for x in partants if x.get('avisEntraineur') == 'NEUTRE')
    pos = sum(1 for x in partants if x.get('avisEntraineur') == 'POSITIF')
    neg = sum(1 for x in partants if x.get('avisEntraineur') == 'NEGATIF')
    autres = n - manquant - neutre - pos - neg
    for lab, c in (("None / absent", manquant), ("NEUTRE", neutre),
                   ("POSITIF", pos), ("NEGATIF", neg), ("autre valeur", autres)):
        print(f"    {lab:<16s} {c:5d}   {100.0 * c / n:6.2f} %")
    print(f"    {'TOTAL':<16s} {manquant + neutre + pos + neg + autres:5d}")
    print()
    renseigne = n - manquant
    signal = pos + neg
    print(f"  Renseigné (≠ None)        : {renseigne:5d}   {100.0 * renseigne / n:6.2f} %")
    print(f"  Porteur d'un signal ≠ neutre : {signal:5d}   {100.0 * signal / n:6.2f} %")
    if renseigne:
        print(f"  Parmi les renseignés, part non neutre : "
              f"{100.0 * signal / renseigne:6.2f} %")
    return manquant, neutre, pos, neg, autres


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    n_courses, tous, s42 = charger(sys.argv[1])
    print(f"corpus : {n_courses} courses")
    afficher("TOUT LE CORPUS", tous)
    afficher("SOUS-ENSEMBLE S42 (42 courses exploitables)", s42)
    return 0


if __name__ == '__main__':
    sys.exit(main())
