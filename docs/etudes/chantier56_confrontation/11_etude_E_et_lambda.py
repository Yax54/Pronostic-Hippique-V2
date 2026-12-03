# -*- coding: utf-8 -*-
"""
CHANTIER 56 — ETUDE FINALE : calcul de E et determination de lambda.

Objet : definir E_i(t), les coefficients a_k, et lambda.
Methode en 4 niveaux d'exigence croissante :
  N1  DISPONIBILITE   — la donnee existe-t-elle ? est-elle pre-course ?
  N2  REDONDANCE      — est-elle deja portee par la cote / un proxy IA ?
  N3  APPORT          — ajoutee a la cote, ameliore-t-elle le classement ?
  N4  IDENTIFIABILITE — a_k et lambda sont-ils separables ?

Principe de prudence : la reference est la COTE, pas le ScoreBrut IA.
Comme l'IA consomme deja 19 criteres dont la cote, tout apport mesure
au-dela de la cote seule est une BORNE SUPERIEURE de l'apport reel.

Aucune modification du moteur. Aucune formule integree.
"""
import json, zipfile, sys, math, statistics as st
from collections import Counter
import numpy as np
from scipy.stats import spearmanr, binomtest
from scipy.special import logsumexp
from scipy.optimize import minimize

z = zipfile.ZipFile(sys.argv[1])
root = z.namelist()[0].split('/')[0] + '/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root + n))

# ─────────────────────────────────────────────────────────────────────
# PERIMETRE : S42 (gagnant unique + cotes valides) = ensemble maximal evaluable
# ─────────────────────────────────────────────────────────────────────
def as_float(v):
    if v is None: return None
    if isinstance(v, bool): return 1.0 if v else 0.0
    if isinstance(v, (int, float)): return float(v)
    try: return float(str(v).replace(',', '.'))
    except Exception: return None

R = {}
for m in load('manifest.json'):
    parts = load(m['participants_file'])
    p = [x for x in parts['participants'] if x.get('statut') == 'PARTANT']
    win = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
    ok = True
    try:
        a = [float(x['dernierRapportReference']['rapport']) for x in p]
        b = [float(x['dernierRapportDirect']['rapport']) for x in p]
        ok = all(math.isfinite(v) and v > 0 for v in a + b)
    except Exception:
        ok = False
    R[m['key']] = dict(m=m, p=p, win=win, ok=ok, n=len(p))
S42 = [k for k, v in R.items() if len(v['win']) == 1 and v['ok']]
S42.sort()
print(f"Perimetre S42 : {len(S42)} courses, {sum(R[k]['n'] for k in S42)} partants")

REFS = ('dernierRapportReference', 'dernierRapportDirect')

def ratio_ok(p):
    for r in REFS:
        v = (p.get(r) or {}).get('rapport')
        if as_float(v) is None or as_float(v) <= 0: return False
    return True

# ─────────────────────────────────────────────────────────────────────
# DEFINITION DES CHAMPS EXTERNES
# Chaque entree : (nom, extracteur -> float|None, famille)
# famille : 'nouvelle' (pas dans les 19 criteres) / 'actualisation' / 'post-course'
# ─────────────────────────────────────────────────────────────────────
def nump(p, *path, default=None):
    cur = p
    for k in path:
        if not isinstance(cur, dict): return default
        cur = cur.get(k)
        if cur is None: return default
    return as_float(cur)

EXT = {
    # ── champs jamais lus par les 19 criteres ──────────────────────────
    'oeilleres_aus':   (lambda p: 1.0 if p.get('oeilleres') == 'OEILLERES_AUSTRALIENNES' else 0.0, 'nouvelle'),
    'oeilleres_cls':   (lambda p: 1.0 if p.get('oeilleres') == 'OEILLERES_CLASSIQUE' else 0.0, 'nouvelle'),
    'inedit':          (lambda p: 1.0 if p.get('indicateurInedit') is True else 0.0, 'nouvelle'),
    'driver_change':   (lambda p: 1.0 if p.get('driverChange') is True else 0.0, 'nouvelle'),
    'avis_pos':        (lambda p: 1.0 if p.get('avisEntraineur') == 'POSITIF' else (0.0 if p.get('avisEntraineur') in ('NEUTRE','NEGATIF') else None), 'nouvelle'),
    'avis_neg':        (lambda p: 1.0 if p.get('avisEntraineur') == 'NEGATIF' else (0.0 if p.get('avisEntraineur') in ('NEUTRE','POSITIF') else None), 'nouvelle'),
    'deferre_ant':     (lambda p: 1.0 if str(p.get('deferre') or '').startswith('DEFERRE_ANTERIEURS') else (0.0 if p.get('deferre') else None), 'nouvelle'),
    'deferre_prot':    (lambda p: 1.0 if str(p.get('deferre') or '').startswith('PROTEGE_ANTERIEURS') else (0.0 if p.get('deferre') else None), 'nouvelle'),
    'supplement':      (lambda p: as_float(p.get('supplement')), 'constante'),
    'poids_change':    (lambda p: 1.0 if p.get('poidsConditionMonteChange') is True else 0.0, 'nouvelle'),
    'engagement':      (lambda p: as_float(p.get('engagement')), 'constante'),
    # ── actualisations d'informations deja presentes ───────────────────
    'mouv_log':        (lambda p: math.log(as_float(p['dernierRapportReference']['rapport']) /
                                           as_float(p['dernierRapportDirect']['rapport'])), 'actualisation'),
    'cote_ref':        (lambda p: as_float(p['dernierRapportReference']['rapport']), 'actualisation'),
    # ── champs post-course (a exclure, mesures pour le prouver) ────────
    'incident':        (lambda p: 0.0 if p.get('incident') in (None,'',[]) else 1.0, 'post-course'),
    'commentaire':     (lambda p: 0.0 if p.get('commentaireApresCourse') in (None,'',[]) else 1.0, 'post-course'),
}

# ─────────────────────────────────────────────────────────────────────
# NIVEAU 1 — DISPONIBILITE ET DISTRIBUTION
# ─────────────────────────────────────────────────────────────────────
print("\n" + "="*104)
print("NIVEAU 1 — DISPONIBILITE, DISTRIBUTION, NATURE TEMPORELLE")
print("="*104)
rows_all = []
for k in S42:
    v = R[k]
    for i, p in enumerate(v['p']):
        rows_all.append((k, i, p, v['p'][v['win'][0]]))
N = len(rows_all)
print(f"{'champ':17s} {'famille':14s} {'dispo':>8s} {'%':>7s} {'distinct':>9s} {'dominante':>22s}")
N1 = {}
for name, (f, fam) in EXT.items():
    vals = []
    for k, i, p, w in rows_all:
        try: vals.append(f(p))
        except Exception: vals.append(None)
    ok = [x for x in vals if x is not None]
    N1[name] = dict(vals=vals, ok=ok, fam=fam, n_ok=len(ok))
    if not ok:
        print(f"{name:17s} {fam:14s} {'0':>8s} {'0.0':>6s}% {'-':>9s} {'-':>22s}")
        continue
    c = Counter(round(x, 6) for x in ok)
    dom, nd = c.most_common(1)[0]
    print(f"{name:17s} {fam:14s} {len(ok):5d}/{N:<3d} {100*len(ok)/N:6.1f}% "
          f"{len(c):9d} {str(dom)+' x'+str(nd):>22s}")

# Preuve de fuite : incident n'est renseigne que sur des non-arrives
print("\nPreuve de fuite temporelle :")
for k in S42:
    for p in R[k]['p']:
        pass
n_inc = sum(1 for k, i, p, w in rows_all if p.get('incident') not in (None,'',[]))
n_inc_arr = sum(1 for k, i, p, w in rows_all if p.get('incident') not in (None,'',[]) and p.get('ordreArrivee') is not None)
print(f"  'incident' renseigne : {n_inc} | dont avec ordreArrivee : {n_inc_arr}"
      f"  -> {'POST-COURSE (fuite)' if n_inc_arr == 0 and n_inc else 'a verifier'}")
n_com = sum(1 for k, i, p, w in rows_all if p.get('commentaireApresCourse') not in (None,'',[]))
n_com_arr = sum(1 for k, i, p, w in rows_all if p.get('commentaireApresCourse') not in (None,'',[]) and p.get('ordreArrivee') is not None)
print(f"  'commentaireApresCourse' renseigne : {n_com} | dont avec ordreArrivee : {n_com_arr}"
      f"  -> {'POST-COURSE (fuite)' if n_com_arr == 0 and n_com else 'partiellement post-course'}")

# ─────────────────────────────────────────────────────────────────────
# NIVEAU 2 — REDONDANCE AVEC LA COTE (intra-course, Spearman)
# ─────────────────────────────────────────────────────────────────────
print("\n" + "="*104)
print("NIVEAU 2 — REDONDANCE : correlation intra-course du champ avec le RANG D'ARRIVEE")
print("="*104)
print("  lecture : |rho| eleve = le champ porte deja l'information du marche.")
print("  Un champ redondant avec la cote n'apporte rien en E (deja compte dans C).")
print(f"\n{'champ':17s} {'n cours':>8s} {'rho moy':>9s} {'mediane':>9s} {'|rho|>=0.30':>12s}")

def rho_of(name, f):
    rs = []
    for k in S42:
        v = R[k]
        pa = []
        for p in v['p']:
            try: x = f(p)
            except Exception: x = None
            a = p.get('ordreArrivee')
            if x is None or a is None or not isinstance(a, int): continue
            pa.append((x, a))
        if len(pa) < 5 or len(set(x for x, _ in pa)) < 2: continue
        r = spearmanr([x for x, _ in pa], [a for _, a in pa]).statistic
        if not math.isnan(r): rs.append(r)
    return rs

N2 = {}
for name, (f, fam) in EXT.items():
    rs = rho_of(name, f)
    N2[name] = rs
    if not rs:
        print(f"{name:17s} {'-':>8s} {'-':>9s} {'-':>9s} {'-':>12s}")
        continue
    strong = sum(1 for r in rs if abs(r) >= 0.30)
    print(f"{name:17s} {len(rs):8d} {st.mean(rs):+9.3f} {st.median(rs):+9.3f} {strong:5d}/{len(rs):<6d}")

# ─────────────────────────────────────────────────────────────────────
# NIVEAU 3 — APPORT INCREMENTAL AU-DELA DE LA COTE
# ─────────────────────────────────────────────────────────────────────
print("\n" + "="*104)
print("NIVEAU 3 — APPORT INCREMENTAL au-dela de la cote de reference")
print("="*104)

def build_races(keys):
    out = []
    for k in keys:
        v = R[k]; m = v['m']
        p = [x for x in v['p'] if ratio_ok(x)]
        if len(p) < 5: continue
        win = [i for i, x in enumerate(p) if x.get('ordreArrivee') == 1]
        if len(win) != 1: continue
        a = np.array([float(x['dernierRapportReference']['rapport']) for x in p])
        out.append(dict(key=k, p=p, la=np.log(a), win=win[0], n=len(p)))
    return out

RACES = build_races(S42)
print(f"courses exploitables en niveau 3 : {len(RACES)}")

def standardise(cols):
    # cols : liste de k colonnes de longueur n -> matrice (n, k)
    M = np.array(cols, float).T if len(cols) else np.zeros((0, 0))
    if M.ndim == 1: M = M.reshape(-1, 1)
    for j in range(M.shape[1]):
        c = M[:, j]; ok = np.isfinite(c)
        if not ok.any(): M[:, j] = 0; continue
        c[~ok] = np.median(c[ok])
        sd = c.std()
        M[:, j] = (c - c.mean()) / sd if sd > 1e-12 else 0.0
    return M

def eval_metrics(order_scores, race):
    s, i = order_scores, race['win']
    r = int(np.where(np.argsort(-s, kind='stable') == i)[0][0]) + 1
    m = s.max(); q = np.exp(s - m); q = q / q.sum()
    return -np.log(q[i]), float(r == 1), float(r <= 3)

def run(cols_names, w_grid, label):
    rows = []
    for race in RACES:
        p = race['p']
        cols = []
        for nm in cols_names:
            f = EXT[nm][0]
            col = []
            for x in p:
                try: col.append(f(x))
                except Exception: col.append(None)
            cols.append([v if v is not None else np.nan for v in col])
        X = standardise(cols) if cols else np.zeros((len(p), 0))
        rows.append((race, X))
    best = None
    for w in w_grid:
        acc = []
        for race, X in rows:
            s = -race['la'] + (w * X.sum(1) if X.shape[1] else 0.0)
            acc.append(eval_metrics(s, race))
        arr = np.array(acc)
        rec = (w, arr[:, 0].mean(), arr[:, 1].mean(), arr[:, 2].mean())
        if best is None or rec[1] < best[1]: best = rec
        print(f"    {label:26s} w={w:5.2f}  LogLoss {rec[1]:7.4f}  TOP1 {100*rec[2]:5.2f}%  TOP3 {100*rec[3]:5.2f}%")
    return best

base = np.array([eval_metrics(-r['la'], r) for r in RACES])
print(f"\n  BASE — cote de reference seule : LogLoss {base[:,0].mean():.4f}  "
      f"TOP1 {100*base[:,1].mean():.2f}%  TOP3 {100*base[:,2].mean():.2f}%")
grid = [0.0, 0.05, 0.10, 0.20, 0.30, 0.50]
print("\n  Apport de chaque champ externe ajoute a la cote :")
N3 = {}
for name in ('mouv_log', 'avis_pos', 'avis_neg', 'inedit', 'driver_change',
             'oeilleres_aus', 'oeilleres_cls', 'deferre_ant', 'deferre_prot', 'poids_change'):
    if not N1[name]['ok']: 
        print(f"    {name:26s} (aucune valeur exploitable)"); continue
    best = run([name], grid, name)
    N3[name] = best

# ─────────────────────────────────────────────────────────────────────
# NIVEAU 4 — IDENTIFIABILITE DE a_k ET LAMBDA
# ─────────────────────────────────────────────────────────────────────
print("\n" + "="*104)
print("NIVEAU 4 — IDENTIFIABILITE : a_k et lambda sont-ils separables ?")
print("="*104)
print("""
  S = C + lambda * E,   E = somme_k a_k * q_k * f_k

  Soit kappa > 0. Le changement (a_k -> a_k/kappa, lambda -> lambda*kappa)
  laisse S inchange, car lambda*E -> (lambda*kappa)*(E/kappa) = lambda*E.

  => a_k et lambda ne sont PAS conjointement identifiables.
     Seul le PRODUIT lambda*a_k l'est. Il faut une CONVENTION.

  Convention proposee (analogue aux 19 poids, qui somment a 1.26) :
     (C1) somme_k a_k = 1      -> les a_k sont des PARTS
     (C2) |E| <= 1              -> q_k dans [0,1], f_k dans [-1,1], borne
     (C3) lambda en POINTS de score -> lambda = ajustement maximal possible

  Sous (C1)-(C3), lambda se lit directement : "au plus lambda points".
  C'est testable, borne, et interpretable sans ambiguite.
""")

# Echelle de reference : de combien faut-il deplacer un score pour changer un rang ?
print("  ECHELLE DE REFERENCE — ecart de score necessaire pour inverser deux rangs")
gaps = []
for r in RACES:
    s = -r['la']
    o = np.argsort(-s, kind='stable')
    for j in range(len(o) - 1):
        gaps.append(abs(s[o[j]] - s[o[j + 1]]))
gaps = np.array(gaps)
print(f"    n = {len(gaps)} paires adjacentes")
print(f"    minimum  {gaps.min():.5f}")
print(f"    mediane  {np.median(gaps):.5f}")
print(f"    moyenne  {gaps.mean():.5f}")
print(f"    |ecart| < 0.5  : {int((gaps < 0.5).sum()):5d} ({100*(gaps<0.5).mean():5.1f}%)")
print(f"    |ecart| < 1.0  : {int((gaps < 1.0).sum()):5d} ({100*(gaps<1.0).mean():5.1f}%)")
print(f"    |ecart| < 2.0  : {int((gaps < 2.0).sum()):5d} ({100*(gaps<2.0).mean():5.1f}%)")
print("""
    LECTURE : un lambda de 1 point suffit deja a inverser la majorite des
    paires adjacentes. Un lambda eleve rend le classement instable et rend
    les auras inattribuables (trop de chevaux bougent).
""")

# ─────────────────────────────────────────────────────────────────────
# SYNTHESE
# ─────────────────────────────────────────────────────────────────────
print("="*104)
print("SYNTHESE — statut de chaque information externe")
print("="*104)
print(f"{'champ':17s} {'dispo%':>7s} {'rho':>7s} {'best w':>7s} {'dLogLoss':>9s} {'dTOP1':>7s}  verdict")
for name, (f, fam) in EXT.items():
    d = N1[name]
    rs = N2.get(name, [])
    rho = f"{st.mean(rs):+.3f}" if rs else "  -  "
    if name in N3:
        w, ll, t1, t3 = N3[name]
        dll = ll - base[:, 0].mean(); dt1 = 100 * (t1 - base[:, 1].mean())
        if abs(dll) < 1e-6 and abs(dt1) < 1e-6: v = "sans effet mesurable"
        elif dll < -0.002: v = "apport faible (a confirmer)"
        else: v = "aucun apport / degrade"
        print(f"{name:17s} {100*d['n_ok']/N:6.1f}% {rho:>7s} {w:7.2f} {dll:+9.4f} {dt1:+7.2f}  {v}")
    else:
        why = {'post-course': 'EXCLU (fuite temporelle)',
               'constante': 'EXCLU (constante dans le corpus)',
               'actualisation': 'actualisation, pas information nouvelle'}.get(fam, 'non evaluable')
        print(f"{name:17s} {100*d['n_ok']/N:6.1f}% {rho:>7s} {'-':>7s} {'-':>9s} {'-':>7s}  {why}")
