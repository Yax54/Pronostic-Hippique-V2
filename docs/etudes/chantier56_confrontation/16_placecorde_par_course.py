#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
16_placecorde_par_course.py — Chantier 56

OBJET
  `placeCorde` (le numéro de corde / de départ) est distinct de la variable
  `corde` de l'étude ChatGPT. Les deux existent dans le corpus mais ne portent
  probablement pas la même sémantique, et leurs taux de renseignement diffèrent.

  Ce script mesure :
    - la disponibilité de `placeCorde` par course (nombre de partants renseignés,
      nombre de valeurs distinctes) ;
    - la répartition des courses où TOUS les partants sont renseignés, où AUCUN
      ne l'est, et où c'est PARTIEL ;
    - la répartition par journée, pour vérifier si la donnée est concentrée sur
      une seule date (ce qui était le défaut fatal de `corde`) ;
    - le rang de Spearman intra-course entre `placeCorde` et le rang d'arrivée,
      pour évaluer la redondance.

USAGE
  python3 16_placecorde_par_course.py /home/user/archive_chatgpt/corpus.zip
"""
import json
import math
import sys
import zipfile
from collections import Counter, defaultdict

import numpy as np


def spearman(a, b):
    """Corrélation de rang de Spearman, sans scipy (gère les ex aequo moyennés)."""
    def rangs(v):
        v = np.asarray(v, float)
        ordre = np.argsort(v, kind='stable')
        r = np.empty(len(v), float)
        r[ordre] = np.arange(1, len(v) + 1, dtype=float)
        # moyenne des rangs en cas d'égalité
        for val in np.unique(v):
            m = v == val
            if m.sum() > 1:
                r[m] = r[m].mean()
        return r
    ra, rb = rangs(a), rangs(b)
    ra -= ra.mean()
    rb -= rb.mean()
    d = math.sqrt((ra ** 2).sum() * (rb ** 2).sum())
    return float((ra * rb).sum() / d) if d > 1e-12 else 0.0


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    z = zipfile.ZipFile(sys.argv[1])
    root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'

    def load(n):
        return json.loads(z.read(root + n))

    complet = partiel = absent = 0
    par_date = defaultdict(lambda: [0, 0])   # date -> [courses renseignees, courses]
    rhos = []
    n_part_total = n_renseigne = 0

    for m in load('manifest.json'):
        part = [x for x in load(m['participants_file'])['participants']
                if x.get('statut') == 'PARTANT']
        renseignes = [x for x in part if x.get('placeCorde') not in (None, '')]
        n_part_total += len(part)
        n_renseigne += len(renseignes)
        par_date[m['date']][1] += 1
        if renseignes:
            par_date[m['date']][0] += 1

        if len(renseignes) == len(part) and part:
            complet += 1
            # correlation intra-course avec le rang d'arrivee
            avec_arrivee = [x for x in part if x.get('ordreArrivee') is not None]
            if len(avec_arrivee) >= 4:
                rhos.append(spearman(
                    [x['placeCorde'] for x in avec_arrivee],
                    [x['ordreArrivee'] for x in avec_arrivee],
                ))
        elif renseignes:
            partiel += 1
        else:
            absent += 1

    n_courses = complet + partiel + absent
    print(f"courses : {n_courses}")
    print(f"partants : {n_part_total}   dont placeCorde renseigne : {n_renseigne} "
          f"({100.0 * n_renseigne / n_part_total:.1f} %)")
    print()
    print("COURSES SELON LA COMPLETUDE DE placeCorde")
    print("-" * 60)
    for lab, c in (("TOUS les partants renseignes", complet),
                   ("PARTIELLEMENT renseigne", partiel),
                   ("AUCUN partant renseigne", absent)):
        print(f"  {lab:<32s} {c:4d}   {100.0 * c / n_courses:6.1f} %")
    print()
    print("REPARTITION PAR JOURNEE")
    print("-" * 60)
    print(f"  {'date':<12s} {'courses renseignees':>22s} {'/ total':>10s}")
    for d in sorted(par_date):
        a, t = par_date[d]
        print(f"  {d:<12s} {a:22d} {t:10d}")
    print()
    print("REDONDANCE : Spearman intra-course placeCorde <-> rang d'arrivee")
    print("-" * 60)
    if rhos:
        r = np.array(rhos)
        print(f"  n courses exploitables : {len(r)}")
        print(f"  rho moyen   : {r.mean():+.4f}")
        print(f"  rho median  : {np.median(r):+.4f}")
        print(f"  min / max   : {r.min():+.4f} / {r.max():+.4f}")
        print(f"  |rho| >= 0.30 : {int((np.abs(r) >= 0.30).sum())}/{len(r)}")
        print()
        print("  INTERPRETATION : un rho positif signifie que les petits numeros")
        print("  de corde arrivent mieux. Un rho proche de 0 signifie que la corde")
        print("  n'est pas liee au resultat sur ce corpus.")
    else:
        print("  aucune course avec placeCorde COMPLET et arrivee : non mesurable")

    # attention : la correlation ci-dessus ne porte que sur les courses COMPLETES
    print()
    print("NOTE : la mesure de redondance ci-dessus ne porte QUE sur les courses")
    print("       ou TOUS les partants sont renseignes, pour eviter qu'une")
    print("       imputation ne cree la correlation.")
    return 0


if __name__ == '__main__':
    sys.exit(main())
