#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
15_prevalence_non_centree.py — Chantier 56

OBJET
  Mesurer la conséquence du CENTRAGE INTRA-COURSE des signaux sur
  l'attribuabilité des ajustements — et vérifier ce que devient cette
  attribuabilité si l'on n'applique AUCUN centrage.

  Constat à expliquer : `12_calibration_lambda.py` mesure que 100 % des chevaux
  reçoivent un ajustement non nul dès lambda = 0.25, avec F_combine. Or F_combine
  est une moyenne de signaux CENTRÉS SUR LA COURSE (x - moyenne(x)). Un centrage
  force la somme des signaux à zéro, donc presque tous les chevaux sont non nuls :
  l'ajustement n'est plus attribuable à un cheval identifié.

  Ici on compare, par course :
    (a) avec centrage   — part des chevaux dont le signal est non nul
    (b) sans centrage   — part des chevaux dont le marqueur binaire est actif

USAGE
  python3 15_prevalence_non_centree.py /home/user/archive_chatgpt/corpus.zip
"""
import json
import math
import sys
import zipfile

import numpy as np

MARQUEURS = [
    ('oeilleres_aus', lambda x: 1.0 if x.get('oeilleres') == 'OEILLERES_AUSTRALIENNES' else 0.0),
    ('oeilleres_cls', lambda x: 1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0),
    ('inedit',        lambda x: 1.0 if x.get('indicateurInedit') is True else 0.0),
    ('driver_change', lambda x: 1.0 if x.get('driverChange') is True else 0.0),
    ('poids_change',  lambda x: 1.0 if x.get('poidsConditionMonteChange') is True else 0.0),
    ('deferre_ant',   lambda x: 1.0 if str(x.get('deferre') or '').startswith('DEFERRE_ANTERIEURS') else 0.0),
    ('deferre_prot',  lambda x: 1.0 if str(x.get('deferre') or '').startswith('PROTEGE_ANTERIEURS') else 0.0),
    ('avis_pos',      lambda x: 1.0 if x.get('avisEntraineur') == 'POSITIF' else 0.0),
    ('avis_neg',      lambda x: 1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0),
]


def charger(zip_path):
    z = zipfile.ZipFile(zip_path)
    root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'

    def load(n):
        return json.loads(z.read(root + n))

    courses = []
    for m in load('manifest.json'):
        part = [x for x in load(m['participants_file'])['participants']
                if x.get('statut') == 'PARTANT']
        gagnants = [i for i, x in enumerate(part) if x.get('ordreArrivee') == 1]
        try:
            c = [float(x['dernierRapportReference']['rapport']) for x in part]
            ok = all(math.isfinite(v) and v > 0 for v in c)
        except Exception:
            ok = False
        if len(gagnants) == 1 and ok and len(part) >= 5:
            courses.append(part)
    return courses


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    courses = charger(sys.argv[1])
    n_part = sum(len(c) for c in courses)
    print(f"courses exploitables : {len(courses)}   partants : {n_part}\n")

    print("=" * 96)
    print("PREVALENCE GLOBALE DES MARQUEURS BINAIRES (aucun centrage)")
    print("=" * 96)
    print(f"{'marqueur':<16s} {'actifs':>7s} {'/partants':>11s} {'prevalence':>11s} "
          f"{'courses avec >=1 actif':>24s} {'max/course':>11s}")
    for nom, fonc in MARQUEURS:
        tot = 0
        n_courses_actives = 0
        maxi = 0
        for c in courses:
            k = sum(1 for x in c if fonc(x) > 0)
            tot += k
            if k > 0:
                n_courses_actives += 1
            maxi = max(maxi, k)
        print(f"{nom:<16s} {tot:7d} {n_part:11d} {100.0 * tot / n_part:10.2f}% "
              f"{n_courses_actives:>10d}/{len(courses):<13d} {maxi:11d}")

    print()
    print("=" * 96)
    print("EFFET DU CENTRAGE : part des chevaux a signal NON NUL, par course")
    print("=" * 96)
    print("  (a) AVEC centrage intra-course : x - moyenne(x)  -> la somme est nulle,")
    print("      donc presque tout le monde est non nul.")
    print("  (b) SANS centrage : le marqueur binaire brut, nul pour la grande majorite.")
    print()
    print(f"{'methode':<34s} {'chevaux non nuls/course':>24s} {'part':>9s}")

    # (a) avec centrage, sur mouv_log qui est continu (le pire cas)
    tot_nz = 0
    for c in courses:
        lr = np.array([math.log(float(x['dernierRapportReference']['rapport'])) for x in c])
        ld = np.array([math.log(float(x['dernierRapportDirect']['rapport'])) for x in c])
        mr = lr - ld
        z = mr - mr.mean()
        tot_nz += int((np.abs(z) > 1e-12).sum())
    print(f"{'mouv_log centre':<34s} {tot_nz / len(courses):24.2f} "
          f"{100.0 * tot_nz / n_part:8.1f}%")

    # (a bis) F_combine centre (moyenne de 5 signaux centres)
    tot_nz = 0
    for c in courses:
        n = len(c)
        lr = np.array([math.log(float(x['dernierRapportReference']['rapport'])) for x in c])
        ld = np.array([math.log(float(x['dernierRapportDirect']['rapport'])) for x in c])
        mr = lr - ld
        sd = mr.std() or 1.0
        A = np.tanh((mr - mr.mean()) / sd)
        B = np.array([1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0 for x in c])
        B = B - B.mean() if B.std() > 0 else np.zeros(n)
        C = np.array([1.0 if x.get('poidsConditionMonteChange') is True else 0.0 for x in c])
        C = C - C.mean() if C.std() > 0 else np.zeros(n)
        D = np.array([1.0 if x.get('indicateurInedit') is True else 0.0 for x in c])
        D = D - D.mean() if D.std() > 0 else np.zeros(n)
        E = np.array([1.0 if x.get('avisEntraineur') == 'POSITIF'
                      else (-1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0) for x in c])
        E = E - E.mean() if E.std() > 0 else np.zeros(n)
        F = (A + B + C + D + E) / 5.0
        tot_nz += int((np.abs(F) > 1e-12).sum())
    print(f"{'F_combine (5 signaux centres)':<34s} {tot_nz / len(courses):24.2f} "
          f"{100.0 * tot_nz / n_part:8.1f}%")

    # (b) sans centrage : union des marqueurs binaires actifs
    tot_nz = 0
    maxi = 0
    for c in courses:
        k = 0
        for x in c:
            if any(fonc(x) > 0 for _, fonc in MARQUEURS):
                k += 1
        tot_nz += k
        maxi = max(maxi, k)
    print(f"{'union des 9 marqueurs bruts':<34s} {tot_nz / len(courses):24.2f} "
          f"{100.0 * tot_nz / n_part:8.1f}%")

    print()
    print("  LECTURE : le centrage intra-course rend le signal non nul sur")
    print("  quasi tous les chevaux, ce qui detruit l'attribution individuelle")
    print("  (aura) et rend tout deplacement collectif. Sans centrage, seuls les")
    print("  chevaux effectivement concernes par une information bougent.")
    return 0


if __name__ == '__main__':
    sys.exit(main())
