#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
18_centrage_et_classement.py — Chantier 56

OBJET
  Vérifier la proposition de l'utilisateur au §5 du brief :
    « Soustraire une constante identique aux scores de tous les chevaux ne
      modifie pas leur classement brut. »

  Le rapport final précédent affirmait que « le centrage est proscrit ». Cette
  affirmation est mathématiquement trop forte : le centrage PRÉSERVE l'ordre.
  Ce script mesure les deux choses séparément, pour ne plus les confondre :

    (a) le NOMBRE DE RANGS CHANGÉS par l'ajustement, avec et sans centrage ;
    (b) le NOMBRE DE CHEVAUX recevant un ajustement NON NUL, avec et sans
        centrage.

  Si (a) est identique et (b) diffère, alors l'utilisateur a raison : le centrage
  est neutre sur le classement et n'est problématique QUE pour l'attribution
  individuelle (auras, fenêtres explicatives).

USAGE
  python3 18_centrage_et_classement.py /home/user/archive_chatgpt/corpus.zip
"""
import json
import math
import sys
import zipfile

import numpy as np

LAMBDA = 2.0   # points ; valeur intermédiaire de la grille déjà calibrée


def charger(zip_path):
    z = zipfile.ZipFile(zip_path)
    root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'

    def load(n):
        return json.loads(z.read(root + n))

    courses = []
    for m in load('manifest.json'):
        part = [x for x in load(m['participants_file'])['participants']
                if x.get('statut') == 'PARTANT']
        try:
            lr = np.log([float(x['dernierRapportReference']['rapport']) for x in part])
            ld = np.log([float(x['dernierRapportDirect']['rapport']) for x in part])
            ok = all(np.isfinite(v) and v > 0 for v in np.concatenate([lr, ld]))
        except Exception:
            ok = False
        if not ok or len(part) < 5:
            continue
        courses.append((part, lr, ld))
    return courses


def signaux(part, lr, ld, centrer):
    """Les 5 signaux de F_combine, avec ou sans centrage intra-course."""
    n = len(part)
    mr = lr - ld
    sd = mr.std() or 1.0
    A = np.tanh((mr - mr.mean()) / sd) if centrer else np.tanh(mr / sd)
    B = np.array([1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0 for x in part])
    C = np.array([1.0 if x.get('poidsConditionMonteChange') is True else 0.0 for x in part])
    D = np.array([1.0 if x.get('indicateurInedit') is True else 0.0 for x in part])
    E = np.array([1.0 if x.get('avisEntraineur') == 'POSITIF'
                  else (-1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0) for x in part])
    if centrer:
        B = B - B.mean() if B.std() > 0 else np.zeros(n)
        C = C - C.mean() if C.std() > 0 else np.zeros(n)
        D = D - D.mean() if D.std() > 0 else np.zeros(n)
        E = E - E.mean() if E.std() > 0 else np.zeros(n)
    return (A + B + C + D + E) / 5.0


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    courses = charger(sys.argv[1])
    print(f"courses exploitables : {len(courses)}")
    print(f"lambda = {LAMBDA} pt\n")

    res = {}
    for centrer in (True, False):
        cle = 'AVEC centrage' if centrer else 'SANS centrage'
        rangs = 0
        non_nuls = 0
        total = 0
        for part, lr, ld in courses:
            apport = LAMBDA * signaux(part, lr, ld, centrer)
            s0 = -lr
            s1 = s0 + apport
            o0 = np.argsort(-s0, kind='stable')
            o1 = np.argsort(-s1, kind='stable')
            r0 = {int(o0[j]): j + 1 for j in range(len(o0))}
            r1 = {int(o1[j]): j + 1 for j in range(len(o1))}
            rangs += sum(1 for j in range(len(apport)) if r0[j] != r1[j])
            non_nuls += int((np.abs(apport) > 1e-12).sum())
            total += len(apport)
        res[cle] = (rangs / len(courses), non_nuls, total)

    print("=" * 78)
    print("(a) EFFET SUR LE CLASSEMENT")
    print("=" * 78)
    print(f"{'methode':<20s} {'rangs changes / course':>24s} {'chevaux / course':>20s}")
    for cle, (r, nn, tot) in res.items():
        print(f"{cle:<20s} {r:24.2f} {tot / len(courses):20.2f}")
    a = res['AVEC centrage'][0]
    b = res['SANS centrage'][0]
    print()
    print(f"  Ecart observe : {abs(a - b):.4f} rang / course")
    if abs(a - b) < 1e-9:
        print("  -> IDENTIQUE. Le centrage NE MODIFIE PAS le classement.")
        print("     La proposition de l'utilisateur est VERIFIEE.")
    else:
        print("  -> DIFFERENT. Le centrage modifie le classement sur ce jeu de donnees.")
        print("     Cause : le denominateur de renormalisation differe si l'on")
        print("     retire des chevaux ou si l'on ne centre pas tous les signaux")
        print("     de la meme facon. A examiner avant toute conclusion.")

    print()
    print("=" * 78)
    print("(b) EFFET SUR L'ATTRIBUTION INDIVIDUELLE")
    print("=" * 78)
    print(f"{'methode':<20s} {'chevaux a ajustement non nul':>32s} {'part':>9s}")
    for cle, (r, nn, tot) in res.items():
        print(f"{cle:<20s} {nn / len(courses):32.2f} {100.0 * nn / tot:8.1f}%")
    print()
    print("  LECTURE : si (a) est identique et (b) differe, alors le centrage")
    print("  est NEUTRE sur le classement et problematique UNIQUEMENT pour")
    print("  l'attribution individuelle (auras, fenetres explicatives).")
    print("  Il faut donc distinguer les usages, et non proscrire la transformation.")
    return 0


if __name__ == '__main__':
    sys.exit(main())
