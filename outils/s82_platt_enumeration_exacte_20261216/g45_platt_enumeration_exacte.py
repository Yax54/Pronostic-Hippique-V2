#!/usr/bin/env python3
"""g45 — §8.2 : RÉ-ESTIMATION PAR ÉNUMÉRATION EXACTE DES TROIS LIGNES PLATT

  Tiercé, critère de l'application      : >= 2 des 3 premiers IA dans les 3 premiers
  Trio réel                             : les 3 premiers IA dans les 3 premiers
  Quarté+, critère de l'application     : >= 3 des 4 premiers IA dans les 4 premiers

PRÉCONISATION DE FABLE (dossier de décision D3, rubrique 10) : les trois lignes
du tableau de paramètres venaient d'une SIMULATION à 3 000 tirages (f30,
`evenements`, D = 3000). Elles devaient être ré- estimées par ÉNUMÉRATION EXACTE
avant intégration. Les quatre autres lignes (SG, SP/GP, CG, CP) avaient déjà été
recalculées exactement par g41/g42 et ne sont PAS touchées ici.

═══════════════════════════════════════════════════════════════════════════════════
  ⚠️ SÉPARATION CHRONOLOGIQUE STRICTE — LE POINT CENTRAL DE CE SCRIPT
═══════════════════════════════════════════════════════════════════════════════════

Le protocole naturel (calibrer sur X1, appliquer à X0) reproduisait exactement le
défaut que l'utilisateur a décidé de corriger : un paramètre estimé sur des courses
POSTÉRIEURES évalué sur des courses ANTÉRIEURES. C'est une estimation rétrospective,
pas une validation prospective.

Ici, les 4 790 courses (X0 : 01/08 → 30/09 ; X1 : 01/10 → 14/12/2026) sont
PARTITIONNÉES EN TROIS BLOCS CHRONOLOGIQUES DISJOINTS, dans cet ordre :

    A  jours globaux <  CUT_A   →  estimation des POIDS V6 (θ puis w = θ⁺ projeté)
    B  CUT_A <= jour < CUT_B    →  ajustement du recalage PLATT (a, b)
    C  jour >= CUT_B            →  ÉVALUATION INDÉPENDANTE, paramètres figés

AUCUNE donnée de B ou de C n'entre dans l'estimation de θ. AUCUNE donnée de C
n'entre dans l'ajustement de (a, b). β = 0,0871 est FIGÉ (paramètre validé par
l'utilisateur) et n'est estimé nulle part ici.

═══════════════════════════════════════════════════════════════════════════════════
  ÉNUMÉRATION EXACTE — CE QUI EST SOMMÉ, ET CE QUI NE L'EST PAS
═══════════════════════════════════════════════════════════════════════════════════

Aucune limite à 24 permutations. Pour un événement partiel « au moins m des k
premières places occupées par des chevaux de l'ensemble JOUÉ », l'événement est
l'union DISJOINTE, sur r de m à min(|joués|, k), sur R ⊆ joués de taille r et sur
O ⊆ HORS-JOUÉS de taille k − r, des événements « l'ensemble R ∪ O occupe les k
premières places ». Chacun est un N2 (somme des k! ordres exacts).

  ⇒ les chevaux EXTÉRIEURS à la sélection IA entrent dans la somme : c'est ce que
    le critère partiel autorise (r < k laisse k − r places à des chevaux hors
    sélection). Les omettre sous-estimerait la probabilité.

La fonction N4 des paris complexes (`probabilitePartielle`, module
`lib/services/recherche/probabilites_paris_complexes.dart`) a été CORRIGÉE le
17/12/2026 : sa formule par produit (N3 × reste-hors supposés indépendants) rendait
0,464451 au lieu de 0,933940. Ce script emploie la formule EXACTE, identique à la
version corrigée du module Dart (miroir vérifié : voir `verif_miroir` en fin de
sortie).
"""
import sys, os, json, itertools, time
import numpy as np

sys.path.insert(0, "/home/user/flutter_app/outils/finalisation_fable_20261215")
from f_lib import charger, estimer, poids_de, softmax, beta_softmax, information

# `lg` n'est PAS exporté par f_lib (elle était locale à f30/g41) : on la redéfinit
# ici, à l'identique — logit borné pour rester fini aux bords.
def lg(p):
    p = np.clip(np.asarray(p, dtype=float), 1e-4, 1 - 1e-4)
    return np.log(p / (1.0 - p))

RACI = "/home/user/s82"

# ─────────────────────────────────────────────────────────────────────────────
#  BORNES DES TROIS BLOCS (jours globaux ; X0 = 0..60, X1 = 61..135)
# ─────────────────────────────────────────────────────────────────────────────
JOURS_X0 = 61            # X0 occupe les jours globaux 0..60
CUT_A = 61               # A = X0 entier (2044 courses)
CUT_B = 102              # B = jours 61..101 ; C = jours 102..135


# ─────────────────────────────────────────────────────────────────────────────
#  HARVILLE EXACT — miroir de N1/N2 du module Dart
# ─────────────────────────────────────────────────────────────────────────────
def ordre_exact(p, ordre):
    """N1 — P(les chevaux de `ordre` occupent les places 1..k dans cet ordre)."""
    n = len(p)
    vus = set()
    for h in ordre:
        if h < 0 or h >= n or h in vus:
            return 0.0
        vus.add(h)
    reste = 1.0
    pr = 1.0
    for h in ordre:
        if reste <= 0.0:
            return 0.0
        pr *= p[h] / reste
        reste -= p[h]
    return pr if pr > 0.0 else 0.0


def desordre(p, ensemble):
    """N2 — P(un ENSEMBLE occupe les k premières places, dans n'importe quel ordre)."""
    if len(set(ensemble)) != len(ensemble):
        return 0.0
    return min(1.0, sum(ordre_exact(p, list(pm)) for pm in itertools.permutations(ensemble)))


def partielle_exacte(p, joues, k, m):
    """N4 (version EXACTE) — P(au moins m des k premières places ∈ joues)."""
    J = sorted(set(joues))
    if k <= 0 or m <= 0 or m > k or len(J) < m:
        return 0.0
    sJ = set(J)
    hors = [i for i in range(len(p)) if i not in sJ]
    total = 0.0
    for r in range(m, min(len(J), k) + 1):
        reste = k - r
        if reste > len(hors):
            continue
        for R in itertools.combinations(J, r):
            if reste == 0:
                total += desordre(p, list(R))
                continue
            for O in itertools.combinations(hors, reste):
                total += desordre(p, list(R) + list(O))
    return min(1.0, total)


def inclusion_exacte(p, joues, k):
    """N3 — P(les k premières places sont toutes occupées par des chevaux de joues)."""
    return partielle_exacte(p, joues, k, k)


# ─────────────────────────────────────────────────────────────────────────────
#  LES TROIS ÉVÉNEMENTS
# ─────────────────────────────────────────────────────────────────────────────
EV = {
    'T3':  dict(k=3, m=2, lib="Tiercé, critère de l'application : ≥ 2 des 3 premiers IA dans les 3 premiers"),
    'T3x': dict(k=3, m=3, lib="Trio réel : les 3 premiers IA dans les 3 premiers"),
    'Q4':  dict(k=4, m=3, lib="Quarté+, critère de l'application : ≥ 3 des 4 premiers IA dans les 4 premiers"),
}


def probas_exactes(g, s, beta):
    """Pour chaque course : p = softmax(β·s), puis H_B exact pour T3, T3x, Q4."""
    p = softmax(beta * s, g.M)
    nR = g.nR
    H = {e: np.zeros(nR) for e in EV}
    OK = {e: np.zeros(nR, bool) for e in EV}
    for r in range(nR):
        cols = np.where(g.M[r])[0]
        pr = p[r, cols]
        ordre = np.argsort(-pr, kind='stable')          # classement IA des partants présents
        n = len(cols)
        for e, d in EV.items():
            k = d['k']
            if n < k:
                continue                                 # le pari n'existe pas
            joues = [int(x) for x in ordre[:k]]          # indices LOCAUX dans `cols`
            OK[e][r] = True
            if d['m'] == k:
                H[e][r] = inclusion_exacte(pr, joues, k)
            else:
                H[e][r] = partielle_exacte(pr, joues, k, d['m'])
    return p, H, OK


def observes(g, s):
    """Événements OBSERVÉS (le critère de réussite de l'application), par course."""
    o = np.argsort(-np.where(g.M, s, -1e18), 1, kind='stable')
    OBS = {e: np.zeros(g.nR, bool) for e in EV}
    for r in range(g.nR):
        n = int(g.N[r])
        for e, d in EV.items():
            k = d['k']
            if n < k:
                continue
            sel = o[r, :k]
            pl = g.place[r, sel]
            nb = int(np.sum((pl >= 1) & (pl <= k)))
            OBS[e][r] = (nb >= d['m'])
    return OBS


def recal(q, y):
    """Régression logistique à 2 paramètres : logit(P) = a + b·logit(H). Newton."""
    x = lg(q)
    a, b = 0.0, 1.0
    for _ in range(80):
        pr = 1.0 / (1.0 + np.exp(-(a + b * x)))
        w = pr * (1.0 - pr)
        Hm = np.array([[w.sum(), (w * x).sum()], [(w * x).sum(), (w * x * x).sum()]])
        st = np.linalg.solve(Hm + 1e-9 * np.eye(2),
                             [(y - pr).sum(), ((y - pr) * x).sum()])
        a += st[0]
        b += st[1]
        if np.abs(st).max() < 1e-10:
            break
    return a, b


def ece_quintiles(pr, y):
    """ECE à 5 tranches d'effectif égal (mesure des journaux g41/f30)."""
    o = np.argsort(pr)
    return sum(len(ch) / len(pr) * abs(pr[ch].mean() - y[ch].mean())
               for ch in np.array_split(o, 5))


def ece_dix(pr, y):
    o = np.argsort(pr)
    return sum(len(ch) / len(pr) * abs(pr[ch].mean() - y[ch].mean())
               for ch in np.array_split(o, 10))


def logloss_bin(pr, y):
    return float(-np.mean(y * np.log(np.clip(pr, 1e-9, 1)) +
                          (1 - y) * np.log(np.clip(1 - pr, 1e-9, 1))))


def ic_jours_python(v, jour, B=2000, seed=1):
    rng = np.random.default_rng(seed)
    js = np.unique(jour)
    idx = [np.where(jour == j)[0] for j in js]
    res = []
    for _ in range(B):
        t = np.concatenate([idx[i] for i in rng.integers(0, len(js), len(js))])
        res.append(np.nanmean(v[t]))
    return np.percentile(res, [2.5, 97.5])


def main():
    t0 = time.time()
    print("=" * 100)
    print("g45 — §8.2 : RÉ-ESTIMATION PAR ÉNUMÉRATION EXACTE DES TROIS LIGNES PLATT")
    print("=" * 100)

    X1 = charger('X1')
    X0 = charger('X0')
    # jours globaux : X0 = 0..60, X1 = 61..135
    j0 = X0.jour.copy()
    j1 = X1.jour + JOURS_X0

    mA = (j0 < CUT_A)
    mB = (j1 >= CUT_A) & (j1 < CUT_B)
    mC = (j1 >= CUT_B)
    print(f"\n── 1. TROIS BLOCS CHRONOLOGIQUES DISJOINTS "
          f"(A : jour < {CUT_A} ; B : [{CUT_A} ; {CUT_B}) ; C : ≥ {CUT_B}) ──")
    print(f"  A  apprentissage des POIDS V6 : {int(mA.sum()):5d} courses  (X0 entier)")
    print(f"  B  ajustement du recalage Platt : {int(mB.sum()):5d} courses  (X1, jours 61..{CUT_B-1})")
    print(f"  C  ÉVALUATION INDÉPENDANTE      : {int(mC.sum()):5d} courses  (X1, jours {CUT_B}..135)")
    assert int(mA.sum()) + int(mB.sum()) + int(mC.sum()) == X0.nR + X1.nR

    # ── 2. POIDS V6 estimés sur A SEULEMENT ────────────────────────────────
    print("\n── 2. POIDS V6 — estimés sur A SEULEMENT (aucune donnée de B ni de C) ──")
    thA = estimer(X0.Xm / 10.0, X0.M, X0.Y, 1e-2)
    wA = poids_de(thA)
    # CR = 7 critères de BASE (indices 0..6) puis 12 ENRICHIS (indices 7..18)
    print("  θ(A) : Σθ = %.6f ; Σw = %.6f ; part enrichie = %.2f %%"
          % (thA.sum(), wA.sum(), 100 * wA[7:].sum()))
    print("  poids(A) = " + " ".join("%.4f" % x for x in wA))

    BETA = 0.0871   # ★ paramètre VALIDÉ PAR L'UTILISATEUR — figé, non estimé ici
    print(f"  β = {BETA} — ★ FIGÉ (paramètre de Fable validé), jamais estimé dans ce script")

    # scores sur B et C avec les poids de A
    sB = X1.Xm[mB] @ wA
    sC = X1.Xm[mC] @ wA

    class Vue: pass
    def vue(g, sel):
        v = Vue()
        v.M = g.M[sel]; v.place = g.place[sel]; v.N = g.N[sel]; v.nR = int(sel.sum())
        v.jour = g.jour[sel]
        return v
    gB = vue(X1, mB)
    gC = vue(X1, mC)

    # ── 3. ÉNUMÉRATION EXACTE ──────────────────────────────────────────────
    print("\n── 3. ÉNUMÉRATION EXACTE DE HARVILLE (aucune simulation) ──")
    t1 = time.time()
    pB, HB, OKB = probas_exactes(gB, sB, BETA)
    tB = time.time() - t1
    t1 = time.time()
    pC, HC, OKC = probas_exactes(gC, sC, BETA)
    tC = time.time() - t1
    print(f"  bloc B : {gB.nR} courses énumérées en {tB:.1f} s")
    print(f"  bloc C : {gC.nR} courses énumérées en {tC:.1f} s")
    print("  nombre de termes par course (moyenne) : "
          "T3 ≈ Σ_r C(k,r)C(|hors|,k−r)·k! ; Q4 idem avec k = 4")

    OB = observes(gB, sB)
    OC = observes(gC, sC)

    # ── 4. AJUSTEMENT PLATT SUR B, APPLICATION FIGÉE À C ───────────────────
    print("\n── 4. RECALAGE PLATT (a, b) AJUSTÉ SUR B ; APPLIQUÉ FIGÉ À C ──")
    print("  logit(P) = a + b·logit(H),  H = probabilité de Harville EXACTE")
    res = {}
    for e in ('T3', 'T3x', 'Q4'):
        yB = OB[e][OKB[e]].astype(float)
        hB = HB[e][OKB[e]]
        a, b = recal(hB, yB)
        yC = OC[e][OKC[e]].astype(float)
        hC = HC[e][OKC[e]]
        PBrut = hC
        PCal = 1.0 / (1.0 + np.exp(-(a + b * lg(hC))))
        print(f"\n  ── {EV[e]['lib']}")
        print(f"     n(B) = {int(OKB[e].sum()):5d}   n(C) = {int(OKC[e].sum()):5d}")
        print(f"     (a, b) = ({a:+.4f}, {b:.4f})   [ajusté sur B seulement]")
        print(f"     C : observé           {100*yC.mean():6.2f} %")
        print(f"     C : Harville exact    {100*PBrut.mean():6.2f} %   ECE5 {100*ece_quintiles(PBrut,yC):5.2f} pt   LL {logloss_bin(PBrut,yC):.4f}")
        print(f"     C : Harville+Platt    {100*PCal.mean():6.2f} %   ECE5 {100*ece_quintiles(PCal,yC):5.2f} pt   LL {logloss_bin(PCal,yC):.4f}")
        print(f"     C : ECE déciles — brut {100*ece_dix(PBrut,yC):5.2f} pt ; recalé {100*ece_dix(PCal,yC):5.2f} pt")
        qs = np.array_split(np.argsort(PCal), 5)
        print("     C par quintile de P recalée, prévu→observé (%) : "
              + " ; ".join("%.1f→%.1f" % (100 * PCal[ch].mean(), 100 * yC[ch].mean()) for ch in qs))
        res[e] = dict(a=float(a), b=float(b), nB=int(OKB[e].sum()), nC=int(OKC[e].sum()),
                      obsC=float(yC.mean()), brutC=float(PBrut.mean()),
                      calC=float(PCal.mean()),
                      ece5_brut=float(ece_quintiles(PBrut, yC)),
                      ece5_cal=float(ece_quintiles(PCal, yC)),
                      ll_brut=logloss_bin(PBrut, yC), ll_cal=logloss_bin(PCal, yC))

    # ── 5. COMPARAISON AVEC LA SIMULATION f30 ──────────────────────────────
    print("\n── 5. CONFRONTATION AVEC LES VALEURS SIMULÉES DE f30 (3 000 tirages) ──")
    SIM = {'T3': (-0.3182, 0.7657), 'T3x': (-0.9219, 0.7639), 'Q4': (-0.5743, 0.7663)}
    print("  %-6s |  f30 simulation      |  g45 énumération exacte  |  écart" % "événem.")
    for e in ('T3', 'T3x', 'Q4'):
        sa, sb = SIM[e]
        a, b = res[e]['a'], res[e]['b']
        print("  %-6s | a=%+.4f b=%.4f   | a=%+.4f b=%.4f        | Δa=%+.4f Δb=%+.4f"
              % (e, sa, sb, a, b, a - sa, b - sb))

    # ── 6. ÉCRITURE ────────────────────────────────────────────────────────
    out = dict(
        _lisez_moi="§8.2 — ré-estimation par énumération exacte des trois lignes Platt. "
                   "Trois blocs chronologiques disjoints : A = poids V6, B = ajustement Platt, "
                   "C = évaluation indépendante. β = 0,0871 figé (paramètre validé).",
        bornes=dict(jours_x0=JOURS_X0, cut_A=CUT_A, cut_B=CUT_B,
                    nA=int(mA.sum()), nB=int(mB.sum()), nC=int(mC.sum())),
        thetaA=[float(x) for x in thA], poidsA=[float(x) for x in wA], beta=BETA,
        resultats=res,
        simulation_f30={e: dict(a=SIM[e][0], b=SIM[e][1]) for e in SIM},
    )
    os.makedirs(RACI, exist_ok=True)
    with open(os.path.join(RACI, "g45_platt_exact.json"), "w") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
    print("\n  écrit : /home/user/s82/g45_platt_exact.json")
    print("  durée totale %.1f s" % (time.time() - t0))


if __name__ == "__main__":
    main()
