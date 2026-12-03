#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
13_aura_mesurabilite.py — Chantier 56

OBJET
  Mesurer, en fonction de lambda, si les mécanismes d'aura (jaune / orange) et de
  déplacement de points restent OBSERVABLES sur le corpus actuel.

  Aura jaune (règle du code) : un cheval dont le score propre monte de
  Delta_i >= +theta (theta = 0.5 pt) MAIS dont le rang ne s'améliore pas
  (rang_apres >= rang_avant) ne reçoit PAS d'aura. C'est une aura "invisible".

  Conséquence : si lambda est trop faible, aucun cheval ne franchit +0.5 pt,
  donc AUCUNE aura n'est mesurable — ni positive, ni invisible. Le paramètre
  devient alors non identifiable par ce corpus.

ENTRÉE
  Le ZIP du corpus (même arborescence que <root>/test/fixtures_corpus/).

USAGE
  python3 13_aura_mesurabilite.py /home/user/archive_chatgpt/corpus.zip

SORTIE
  Table : lambda | % de chevaux déplacés de >= 0.5 pt | rangs changés / course |
          auras (visibles + invisibles) / course | chevaux / course
"""
import json
import math
import sys
import zipfile

import numpy as np

THETA = 0.5          # seuil d'aura du moteur, en points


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
            a = [float(x['dernierRapportReference']['rapport']) for x in part]
            b = [float(x['dernierRapportDirect']['rapport']) for x in part]
            ok = all(math.isfinite(v) and v > 0 for v in a + b)
        except Exception:
            ok = False
        if not (len(gagnants) == 1 and ok and len(part) >= 5):
            continue
        courses.append(dict(
            p=part,
            win=gagnants[0],
            lref=np.log([float(x['dernierRapportReference']['rapport']) for x in part]),
        ))
    return courses


def signal(r):
    """F_combine : moyenne de 5 signaux centrés (identiques à 12_calibration_lambda.py)."""
    p = r['p']
    n = len(p)
    mr = r['lref'] - np.log([float(x['dernierRapportDirect']['rapport']) for x in p])
    sd = mr.std() or 1.0
    A = np.tanh((mr - mr.mean()) / sd)
    oec = np.array([1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0 for x in p])
    B = oec - oec.mean() if oec.std() > 0 else np.zeros(n)
    pc = np.array([1.0 if x.get('poidsConditionMonteChange') is True else 0.0 for x in p])
    C = pc - pc.mean() if pc.std() > 0 else np.zeros(n)
    ined = np.array([1.0 if x.get('indicateurInedit') is True else 0.0 for x in p])
    D = ined - ined.mean() if ined.std() > 0 else np.zeros(n)
    av = np.array([1.0 if x.get('avisEntraineur') == 'POSITIF'
                   else (-1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0) for x in p])
    E = av - av.mean() if av.std() > 0 else np.zeros(n)
    return (A + B + C + D + E) / 5.0


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    courses = charger(sys.argv[1])
    print(f"courses exploitables : {len(courses)}")
    print(f"theta (seuil d'aura) : {THETA} pt")
    print()
    print(f"{'lambda':>7s} {'deplaces>=0.5':>14s} {'rangs changes':>14s} "
          f"{'auras/course':>13s} {'chevaux/course':>15s}")

    for lam in (0.5, 1.0, 1.5, 2.0, 3.0, 5.0):
        deplaces = 0
        rangs_changes = 0
        auras = 0
        total = 0
        for r in courses:
            apport = lam * signal(r)
            # score brut non normalisé : -ln(cote) est le terme dominant, croissant en qualité
            s0 = -r['lref']
            s1 = s0 + apport
            o0 = np.argsort(-s0, kind='stable')
            o1 = np.argsort(-s1, kind='stable')
            r0 = {int(o0[j]): j + 1 for j in range(len(o0))}
            r1 = {int(o1[j]): j + 1 for j in range(len(o1))}

            deplaces += int((np.abs(apport) >= THETA).sum())
            total += len(apport)
            rangs_changes += sum(1 for j in range(len(apport)) if r0[j] != r1[j])
            # aura = le score propre monte d'au moins theta MAIS le rang ne s'améliore pas
            auras += sum(1 for j in range(len(apport))
                         if apport[j] >= THETA and r1[j] >= r0[j])

        print(f"{lam:7.2f} {100.0 * deplaces / total:13.1f}% "
              f"{rangs_changes / len(courses):14.2f} "
              f"{auras / len(courses):13.2f} "
              f"{total / len(courses):15.2f}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
