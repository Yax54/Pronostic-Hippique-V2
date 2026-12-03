#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
19_centrage_lineaire_est_neutre.py — Chantier 56

OBJET
  Trancher PRÉCISÉMENT la proposition de l'utilisateur au §5 du brief :
    « Soustraire une constante identique aux scores de tous les chevaux ne
      modifie pas leur classement brut. »

  Le script 18 a mesuré 5,65 rangs changés avec centrage contre 5,50 sans :
  les deux ne sont donc PAS identiques. Il faut identifier la cause, et elle
  n'est pas le centrage — c'est la NON-LINÉARITÉ de tanh.

  Démonstration à vérifier ici :

  (1) Pour un signal LINÉAIRE s, le centrage s - moyenne(s) ajoute la MÊME
      constante -moyenne(s) à tous les chevaux. Donc le score final
      F = (1/5)·Σ(centrés) = F_brut - constante, et l'ORDRE est préservé
      EXACTEMENT. Nombre de rangs changés : identique, à l'unité près.

  (2) Pour un signal NON LINÉAIRE comme tanh, centrer AVANT tanh n'est PAS
      un décalage constant du résultat : tanh((x-c)/s) ≠ tanh(x/s) - k.
      Le centrage y modifie donc réellement la forme du signal.

  (3) L'attribution individuelle (auras) ne dépend pas du centrage mais de la
      PRÉSENCE d'un signal continu non nul pour tous : tanh(mr/s) est non nul
      pour chaque cheval, centré ou non.

USAGE
  python3 19_centrage_lineaire_est_neutre.py /home/user/archive_chatgpt/corpus.zip
"""
import json
import sys
import zipfile

import numpy as np

LAMBDA = 2.0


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


def rangs_changes(lr, apport):
    s0 = -lr
    s1 = s0 + apport
    o0 = np.argsort(-s0, kind='stable')
    o1 = np.argsort(-s1, kind='stable')
    r0 = {int(o0[j]): j + 1 for j in range(len(o0))}
    r1 = {int(o1[j]): j + 1 for j in range(len(o1))}
    return sum(1 for j in range(len(apport)) if r0[j] != r1[j])


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    courses = charger(sys.argv[1])
    print(f"courses exploitables : {len(courses)}\n")

    # ── Test 1 : décalage constant sur le score final ────────────────────
    print("=" * 78)
    print("TEST 1 — Decalage CONSTANT du score final : l'ordre doit etre preserve")
    print("=" * 78)
    tot_ref = tot_shift = 0
    for part, lr, ld in courses:
        apport = LAMBDA * np.zeros(len(part))
        tot_ref += rangs_changes(lr, apport)
        # on decale TOUS les scores de la meme constante : aucun rang ne bouge
        tot_shift += rangs_changes(lr, apport + 7.3)
    print(f"  rangs changes sans decalage : {tot_ref}")
    print(f"  rangs changes avec decalage : {tot_shift}")
    print("  -> identique : un decalage constant ne change JAMAIS l'ordre.")
    print("     Proposition de l'utilisateur : CONFIRMEE sur ce point.")

    # ── Test 2 : centrage de signaux LINEAIRES binaires ──────────────────
    print()
    print("=" * 78)
    print("TEST 2 — Centrage des signaux LINEAIRES (binaires) : ordre preserve ?")
    print("=" * 78)
    r_brut = r_centre = 0
    non_nul_brut = non_nul_centre = 0
    total_chevaux = 0
    for part, lr, ld in courses:
        B = np.array([1.0 if x.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0 for x in part])
        C = np.array([1.0 if x.get('poidsConditionMonteChange') is True else 0.0 for x in part])
        D = np.array([1.0 if x.get('indicateurInedit') is True else 0.0 for x in part])
        E = np.array([1.0 if x.get('avisEntraineur') == 'POSITIF'
                      else (-1.0 if x.get('avisEntraineur') == 'NEGATIF' else 0.0) for x in part])
        brut = (B + C + D + E) / 4.0
        centre = brut - brut.mean()          # decalage constant : ordre preserve
        r_brut += rangs_changes(lr, LAMBDA * brut)
        r_centre += rangs_changes(lr, LAMBDA * centre)
        non_nul_brut += int((np.abs(brut) > 1e-12).sum())
        non_nul_centre += int((np.abs(centre) > 1e-12).sum())
        total_chevaux += len(part)
    print(f"  rangs changes — signaux BRUTS    : {r_brut}")
    print(f"  rangs changes — signaux CENTRES  : {r_centre}")
    ecart = abs(r_brut - r_centre)
    print(f"  ecart : {ecart}")
    if ecart == 0:
        print("  -> IDENTIQUE. Le centrage de signaux LINEAIRES est EXACTEMENT")
        print("     neutre sur le classement. Proposition : CONFIRMEE.")
    else:
        print(f"  -> ecart de {ecart} : a expliquer (voir sortie brute).")
    print()
    print(f"  chevaux a ajustement non nul — BRUTS   : {non_nul_brut}/{total_chevaux}")
    print(f"  chevaux a ajustement non nul — CENTRES : {non_nul_centre}/{total_chevaux}")
    print("  -> c'est ICI que le centrage change quelque chose : il rend non nul")
    print("     TOUT cheval, y compris ceux sans aucune information. Ce n'est pas")
    print("     un probleme de classement, c'est un probleme d'ATTRIBUTION.")

    # ── Test 3 : le vrai responsable de l'attribution non nulle ──────────
    print()
    print("=" * 78)
    print("TEST 3 — Le vrai responsable : tanh du mouvement de cote est non nul partout")
    print("=" * 78)
    nn_tanh = nn_tanh_centre = 0
    for part, lr, ld in courses:
        mr = lr - ld
        sd = mr.std() or 1.0
        A = np.tanh(mr / sd)
        Ac = np.tanh((mr - mr.mean()) / sd)
        nn_tanh += int((np.abs(A) > 1e-12).sum())
        nn_tanh_centre += int((np.abs(Ac) > 1e-12).sum())
    print(f"  tanh(mr/sd)        : {nn_tanh}/{total_chevaux} chevaux non nuls "
          f"({100.0 * nn_tanh / total_chevaux:.1f}%)")
    print(f"  tanh((mr-m)/sd)    : {nn_tanh_centre}/{total_chevaux} chevaux non nuls "
          f"({100.0 * nn_tanh_centre / total_chevaux:.1f}%)")
    print()
    print("  -> L'attribution non nulle vient du SIGNAL CONTINU lui-meme, pas du")
    print("     centrage. Un signal continu non nul pour tous les chevaux rend")
    print("     l'ajustement non attribuable, qu'il soit centre ou non.")
    print()
    print("  CONSEQUENCE DE METHODE : la regle d'attribution des auras doit")
    print("  reposer sur un SEUIL d'amplitude (|delta| >= theta), pas sur la")
    print("  valeur nulle. Et le centrage reste autorise comme outil d'etude.")
    return 0


if __name__ == '__main__':
    sys.exit(main())
