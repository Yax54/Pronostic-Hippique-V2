#!/usr/bin/env python3
"""PC-04 (divergence), PC-05 (discipline, distance), PC-06 (musique, ELO, références de cotes), NA-20 (absents du classement).
Variantes ISOLÉES, calculées hors production à partir des mêmes données que le moteur."""
import numpy as np, sys, re, json, collections; sys.path.insert(0, "/home/user/recherche_math/scripts"); from rm_lib import *
g = charger(); X, M, Y, J = g.X, g.M, g.Y, g.J; nR = g.nR; K = {c: i for i, c in enumerate(CR)}
def col(f, default=np.nan):
    a = np.full((nR, g.nm), default, dtype=float)
    for r, c in enumerate(J):
        for i, p in enumerate(c['_ordre']): a[r, i] = f(p, c)
    return a
def conc(x, sel=None, B=400):
    cc = concordance(x, M, Y); s = np.ones(nR, bool) if sel is None else sel; lo, hi = ic_jours(cc[s], g.jour[s], B); return "%.3f [%.3f ; %.3f]" % (np.nanmean(cc[s]), lo, hi)
def partiel(F, noms, sel_tr, sel_te, base=None):
    """logit conditionnel sur l'apprentissage ; rend les z et, si base fourni, l'écart apparié de log-loss sur l'épreuve."""
    th, cv = clogit(F[sel_tr], M[sel_tr], Y[sel_tr]); z = th / np.sqrt(np.diag(cv)); l = ll_course(softmax(F @ th, M), Y)
    txt = ", ".join(f"{n} {t:+.3f} (z {zz:+.1f})" for n, t, zz in zip(noms, th, z))
    if base is not None:
        d = (l - base)[sel_te]; a, b = ic_jours(d, g.jour[sel_te], 1000); txt += " | Δlog-loss épreuve %+.4f [%+.4f ; %+.4f]" % (d.mean(), a, b)
    return l, txt
tr, te = g.tr & g.adm, g.te & g.adm
pm = np.where(np.isnan(g.cref), 1e-6, 1 / g.cref); lpm = np.log(pm); cote = np.where(np.isnan(g.cref), 99.0, g.cref)

# ───────────────────────── PC-06 musique ─────────────────────────
RE0 = r'(\()|(\))|([Aa][amhp])|([Dd][abmhp])|([Bb][amhp])|(0[amhp])|(1\d[amhp]|[2-9]\d[amhp]|[1-9][amhp])'
REV = r'(\()|(\))|([AaTtRr][amhpsco])|([Dd][abmhpsco])|([Bb][amhpsco])|(0[amhpsco])|(1\d[amhpsco]|[2-9]\d[amhpsco]|[1-9][amhpsco])'
def parse(mus, rx, zero_pos=None):
    out = []; inp = False
    for m in re.finditer(rx, mus or ''):
        if m.group(1): inp = True; continue
        if m.group(2): inp = False; continue
        if inp: continue
        if m.group(6): out.append((99, False, True) if zero_pos is None else (zero_pos, False, False))
        elif m.group(3) or m.group(4) or m.group(5): out.append((99, True, False))
        elif m.group(7): out.append((int(m.group(7)[:-1]), False, False))
    return out
WL = [1.0, .82, .66, .53, .42, .33, .26, .20, .15, .11, .08, .06]
def pts(p): return 100. if p == 1 else 78. if p == 2 else 60. if p == 3 else 46. if p == 4 else 35. if p == 5 else 26. if p == 6 else 18. if p <= 8 else 11. if p <= 10 else 6. if p <= 14 else 2.
def forme_long(mus, rx=RE0, zero_pos=None):
    if not mus: return 25.0
    s = parse(mus, rx, zero_pos)
    if not s: return 28.0
    tot = wt = pen = 0.0
    for i, (pos, isp, isnp) in enumerate(s[:12]):
        w = WL[i]
        if isnp: continue
        if isp: p = 0.0; pen += 15.0 * w
        else: p = pts(pos)
        tot += p * w; wt += w
    sc = (tot / wt if wt > 0 else 25.0) - pen
    v = [x for x in s if not x[1] and not x[2]][:12]
    if len(v) >= 4:
        mid = len(v) // 2; d = np.mean([x[0] for x in v[mid:]]) - np.mean([x[0] for x in v[:mid]]); sc += 8.0 if d >= 2 else -5.0 if d <= -2 else 2.0
    t3 = s[:3]
    if all((not a[1]) and (not a[2]) and a[0] <= 3 for a in t3): sc += 10.0
    elif all((not a[1]) and (not a[2]) and a[0] <= 5 for a in t3): sc += 5.0
    return float(min(100.0, max(0.0, sc)))
def constance(mus, rx=RE0, zero_pos=None):
    if not mus: return 25.0
    pos = [(99 if a[1] else a[0]) for a in parse(mus, rx, zero_pos) if not a[2]]
    if not pos: return 25.0
    r = pos[:6]; n = len(r); return float(min(100, max(0, (sum(p <= 5 for p in r) / n * 60 + sum(p <= 3 for p in r) / n * 40) - sum(p == 99 for p in r) / n * 30)))
def victoires(mus, rx=RE0, zero_pos=None): return float(min(100, 22.0 * sum(1 for a in parse(mus, rx, zero_pos)[:6] if not a[1] and not a[2] and a[0] == 1)))
print("=== PC-06a. MUSIQUE")
f0 = col(lambda p, c: forme_long(p['musique'])); c0 = col(lambda p, c: constance(p['musique'])); v0 = col(lambda p, c: victoires(p['musique']))
for nom, a, k in (("forme", f0, 'forme'), ("constance", c0, 'constance'), ("victoires", v0, 'victoires')):
    e = np.abs(a - X[:, :, K[k]])[M]; print(f"  fidélité de la réécriture Python de « {nom} » contre le moteur : écart max {e.max():.2e} ; écarts > 1e-6 : {(e > 1e-6).sum()} / {e.size}")
tok = collections.Counter(); tot_perf = 0; perdu = collections.Counter()
for r, c in enumerate(J):
    for p in c['partants']:
        mus = re.sub(r'\([^)]*\)', '', p['musique'] or '')
        for m in re.finditer(r'(\d+|[A-Za-z])([a-z])', mus):
            tot_perf += 1; t = m.group(1); cl = 'place 1-9' if t.isdigit() and t != '0' else ('0 (non placé, 10e et au-delà)' if t == '0' else t.upper()); tok[(cl, m.group(2))] += 1
            if not re.fullmatch(RE0, m.group(0)): perdu[(c['discipline'], m.group(2))] += 1
print("  performances lues dans les musiques :", tot_perf)
print("  par suffixe :", dict(collections.Counter({k: sum(v for (a, b), v in tok.items() if b == k) for k in set(b for a, b in tok)}).most_common()))
print("  par code   :", dict(collections.Counter({k: sum(v for (a, b), v in tok.items() if a == k) for k in set(a for a, b in tok)}).most_common()))
ig = sum(perdu.values()); print("  performances IGNORÉES par l'expression actuelle (ni lues ni comptées) : %d (%.1f %%)" % (ig, 100 * ig / tot_perf))
print("    par discipline de la course du jour :", {d: sum(v for (a, b), v in perdu.items() if a == d) for d in sorted(set(a for a, b in perdu))})
print("    par suffixe :", {s: sum(v for (a, b), v in perdu.items() if b == s) for s in sorted(set(b for a, b in perdu))})
n0 = sum(v for (a, b), v in tok.items() if a.startswith('0')); print("  jetons « 0 » : %d (%.1f %% des performances) — traités comme NON-PARTANT (ignorés) par _parserMusique" % (n0, 100 * n0 / tot_perf))
obst = np.isin(g.disc, ['HAIE', 'STEEPLECHASE', 'CROSS'])
var = {"V-M1 suffixes s,c,o et codes T,R acceptés": (REV, None), "V-M2 « 0 » = place 10 (au lieu d'ignoré)": (RE0, 10), "V-M3 = V-M1 + V-M2": (REV, 10)}
print("  concordance gagnant/perdant, par critère : toutes courses | courses d'obstacle (%d)" % obst.sum())
print(f"    {'actuel':44s} forme {conc(f0)} | {conc(f0, obst)} ; constance {conc(c0)} | {conc(c0, obst)}")
VF = {}
for nom, (rx, zp) in var.items():
    f1 = col(lambda p, c: forme_long(p['musique'], rx, zp)); c1 = col(lambda p, c: constance(p['musique'], rx, zp)); v1 = col(lambda p, c: victoires(p['musique'], rx, zp)); VF[nom] = (f1, c1, v1)
    print(f"    {nom:44s} forme {conc(f1)} | {conc(f1, obst)} ; constance {conc(c1)} | {conc(c1, obst)} ; notes modifiées : forme {100*(np.abs(f1-f0)[M]>1e-9).mean():.1f} %")
def score_avec(rempl):
    X2 = X.copy()
    for k, a in rempl.items(): X2[:, :, K[k]] = np.where(M, a, 0.0)
    return np.einsum('rnk,rk->rn', X2, g.W)
b0 = beta_softmax(g.brut[g.tr], M[g.tr], Y[g.tr]); l0 = ll_course(softmax(b0 * g.brut, M), Y); t0 = top1_course(g.brut, M, Y)
def effet(nom, s2, sel=g.te):
    b2 = beta_softmax(s2[g.tr], M[g.tr], Y[g.tr]); l2 = ll_course(softmax(b2 * s2, M), Y); d = (l2 - l0)[sel]; a, b = ic_jours(d, g.jour[sel], 1000)
    dt = (top1_course(s2, M, Y) - t0)[sel]; c, e = ic_jours(dt, g.jour[sel], 1000)
    print(f"    {nom:58s} Δlog-loss {d.mean():+.4f} [{a:+.4f} ; {b:+.4f}]  Δ1er=gagnant {100*dt.mean():+.2f} pts [{100*c:+.2f} ; {100*e:+.2f}]")
print("  effet sur le SCORE IA complet (mêmes poids), épreuve (%d courses) :" % g.te.sum())
for nom, (f1, c1, v1) in VF.items(): effet(nom, score_avec({'forme': f1, 'constance': c1, 'victoires': v1}))
print("  idem, courses d'obstacle de l'épreuve (%d) :" % (g.te & obst).sum())
for nom, (f1, c1, v1) in VF.items(): effet(nom, score_avec({'forme': f1, 'constance': c1, 'victoires': v1}), g.te & obst)

# ───────────────────────── PC-06b ELO ─────────────────────────
print("\n=== PC-06b. ELO (note = (rating − 1200)/8 ; inconnu = 50)")
er = col(lambda p, c: p['eloRating'], 0.0); en = col(lambda p, c: p['eloNb'], 0.0); elo0 = X[:, :, K['elo']]
connu = (er > 0) & M; print("  partants avec note ELO : %d / %d ; rating min/médiane/max : %.0f / %.0f / %.0f" % (connu.sum(), M.sum(), er[connu].min(), np.median(er[connu]), er[connu].max()))
print("  note moyenne du critère : connus %.1f ; inconnus %.1f ; part des connus dont la note est < 50 : %.1f %%" % (elo0[connu].mean(), elo0[M & ~connu].mean(), 100 * (elo0[connu] < 50).mean()))
gg = (g.place == 1) & connu; print("  chevaux connus qui GAGNENT : note moyenne %.1f ; part sous 50 : %.1f %%" % (elo0[gg].mean(), 100 * (elo0[gg] < 50).mean()))
mixte = np.array([connu[r].any() and (M[r] & ~connu[r]).any() for r in range(nR)]) & (g.jour >= 24)
eloV = np.where(connu, np.clip(50 + (er - 1500) / 8, 0, 100), 50.0)
tous = np.array([connu[r].sum() == M[r].sum() for r in range(nR)])
print("  concordance, courses MIXTES connus/inconnus à partir du jour 24 (%d) : actuel %s ; V-E1 neutre à 1500 %s" % (mixte.sum(), conc(elo0, mixte), conc(eloV, mixte)))
print("  concordance, courses où TOUS sont connus (%d) : actuel %s ; V-E1 %s (identiques par construction : transformation affine)" % (tous.sum(), conc(elo0, tous), conc(eloV, tous)))
wk = (Y > 0) & M; print("  dans les courses mixtes : fréquence de victoire des connus %.1f %% (n=%d) ; des inconnus %.1f %% (n=%d)" % (100 * wk[mixte][connu[mixte]].mean(), connu[mixte].sum(), 100 * wk[mixte][(M & ~connu)[mixte]].mean(), (M & ~connu)[mixte].sum()))
print("  effet sur le score IA complet, épreuve :"); effet("V-E1 ELO neutre à 1500 (50 + (rating − 1500)/8)", score_avec({'elo': eloV}))
F = np.stack([X[:, :, K['forme']] / 10, eloV / 10], 2); _, t = partiel(F, ['forme', 'eloV'], g.tr, g.te); print("  apport de l'ELO à forme donnée (apprentissage) :", t)

# ───────────────────────── PC-06c références de cotes ─────────────────────────
print("\n=== PC-06c. COTES : référence T−30 contre cote finale (la cote finale est POSTÉRIEURE au départ : non admissible, borne d'information)")
ok = g.adm & np.array([not np.isnan(g.cdir[r, M[r]]).any() for r in range(nR)]); lpd = np.log(np.where(np.isnan(g.cdir), 1e6, 1 / np.where(np.isnan(g.cdir), 1e6, g.cdir)))
dl = np.where(M, np.log(cote) - np.log(np.where(np.isnan(g.cdir), cote, g.cdir)), 0)   # > 0 : la cote a baissé (soutenu)
print("  Δ = ln(cote réf.) − ln(cote finale) : écart-type %.3f ; quantiles 5/50/95 %% : %s" % (dl[M].std(), np.round(np.percentile(dl[M], [5, 50, 95]), 3)))
F = np.stack([lpm, dl], 2); th, cv = clogit(F[ok & g.tr], M[ok & g.tr], Y[ok & g.tr], l2=0); print("  logit [ln p_réf, Δ] : a = %.3f (z %.1f), d = %.3f (z %.1f) ; rapport d/a = %.2f (1 = le mouvement n'apporte rien de plus que le niveau final)" % (th[0], th[0] / np.sqrt(cv[0, 0]), th[1], th[1] / np.sqrt(cv[1, 1]), th[1] / th[0]))
rel = np.where(M, (np.where(np.isnan(g.cdir), cote, g.cdir) - cote) / cote, 0)
print("  asymétrie de la variation RELATIVE (formule actuelle du critère R) : 4,0 → 2,0 donne −50 %% ; 2,0 → 4,0 donne +100 %% ; en ln : −0,693 et +0,693")
print("  concordance du mouvement seul : −variation relative %s ; Δln %s" % (conc(-rel, ok), conc(dl, ok)))
lpf = np.where(M, lpm + dl, 0); th, cv = clogit(np.stack([lpf, dl], 2)[ok & g.tr], M[ok & g.tr], Y[ok & g.tr], l2=0)
print("  logit [ln p_finale, Δ] : niveau final %.3f (z %.1f), mouvement à niveau final donné %+.3f (z %+.1f)" % (th[0], th[0] / np.sqrt(cv[0, 0]), th[1], th[1] / np.sqrt(cv[1, 1])))

# ───────────────────────── PC-04 divergence ─────────────────────────
print("\n=== PC-04. DIVERGENCE forme/cote")
dv = X[:, :, K['divergence']]; fo = X[:, :, K['forme']]
print("  répartition des notes :", {float(v): int(n) for v, n in zip(*np.unique(dv[M], return_counts=True))})
print("  note moyenne de divergence par tranche de cote (réf.) : " + " ; ".join(f"[{a};{b}[ {dv[M & (cote >= a) & (cote < b)].mean():.1f}" for a, b in ((1, 2.5), (2.5, 4.4), (4.4, 8), (8, 15), (15, 30), (30, 999))))
print("  corrélation intra-course divergence ~ cote(note) : +0,573 (10_criteres) ; divergence ~ −ln(cote) tous partants : %.3f" % np.corrcoef(dv[M], -np.log(cote[M]))[0, 1])
base, t = partiel(lpm[:, :, None], ['ln p_marché'], tr, te); print("  marché seul :", t)
_, t = partiel(np.stack([lpm, dv / 10], 2), ['ln p_marché', 'divergence/10'], tr, te, base); print("  marché + divergence ACTUELLE :", t)
_, t = partiel(np.stack([lpm, fo / 10], 2), ['ln p_marché', 'forme/10'], tr, te, base); print("  marché + forme :", t)
nc = [K[c] for c in CR if c not in ('cote', 'divergence', 'mouvCote', 'entraineur')]
thm, _ = clogit(X[g.tr][:, :, nc] / 10, M[g.tr], Y[g.tr]); pmod = softmax((X[:, :, nc] / 10) @ thm, M); pmk = softmax(lpm, M)
dvV = np.where(M, np.log(np.clip(pmod, 1e-9, 1) / np.clip(pmk, 1e-9, 1)), 0)
_, t = partiel(np.stack([lpm, dvV], 2), ['ln p_marché', 'V-D1 ln(p_modèle/p_marché)'], tr, te, base); print("  marché + V-D1 (modèle = 16 critères hors cote, ajusté sur l'apprentissage) :", t)
def roi(sel, nom):
    """1 € Simple Gagnant sur chaque partant sélectionné ; dividende OFFICIEL ; IC par jours."""
    rs, js = [], []
    for r in np.where(te)[0]:
        c = J[r]
        for i, p in enumerate(c['_ordre']):
            if sel[r, i]: rs.append(c['div']['SG'].get(str(p['num']), 0.0) - 1.0); js.append(g.jour[r])
    rs, js = np.array(rs), np.array(js)
    if len(rs) < 30: print(f"    {nom:62s} n = {len(rs)} (trop peu)"); return
    a, b = ic_jours(rs, js, 1000); print(f"    {nom:62s} n = {len(rs):5d}  gagnants {100*(rs > -1).mean():5.1f} %  ROI {100*rs.mean():+6.1f} % [{100*a:+6.1f} ; {100*b:+6.1f}]")
print("  « Paris de valeur » — 1 € Simple Gagnant, dividendes officiels, épreuve à cote admissible (%d courses) :" % te.sum())
roi(M, "tous les partants (référence : prélèvement du PMU)")
roi(M & (dv >= 60), "divergence ACTUELLE ≥ 60 (règle de roi_value_service.dart:257)")
roi(M & (dv >= 80), "divergence ACTUELLE ≥ 80")
roi(M & (dv <= 38), "divergence ACTUELLE ≤ 38 (« faux favori »)")
for s in (0.2, 0.5, 0.8): roi(M & (dvV >= s), "V-D1 ln(p_modèle/p_marché) ≥ %.1f" % s)
roi(M & (dvV <= -0.5), "V-D1 ≤ −0,5")

# ───────────────────────── PC-05 discipline / distance ─────────────────────────
print("\n=== PC-05. DISCIPLINE (G) et DISTANCE (H)")
G = X[:, :, K['discipline']]; H = X[:, :, K['distSpec']]; rec = col(lambda p, c: 1.0 if p['record'] else 0.0, 0.0) > 0
def rsec(s):
    m = re.search(r"(\d+)'(\d{2})(?:[\"']?(\d))?", s or ''); return np.nan if not m else int(m.group(1)) * 60 + int(m.group(2)) + (int(m.group(3)) / 10 if m.group(3) else 0)
rs = col(lambda p, c: rsec(p['record'])); dist = np.array([c['distance'] for c in J], float)[:, None] * np.ones((1, g.nm)); vit = dist / rs
print("  « record » lu par le moteur (meilleure réduction kilométrique à distance identique), secondes : min %.1f ; médiane %.1f ; max %.1f" % (np.nanmin(rs[M]), np.nanmedian(rs[M]), np.nanmax(rs[M])))
print("  « vitesse » calculée par le critère (distance / record) : min %.1f ; médiane %.1f ; max %.1f ; paliers du code : 9 / 10,5 / 12 → part ≥ 12 : %.2f %%" % (np.nanmin(vit[M]), np.nanmedian(vit[M]), np.nanmax(vit[M]), 100 * np.nanmean(vit[M & rec] >= 12)))
for d in ('ATTELE', 'MONTE', 'PLAT', 'HAIE', 'STEEPLECHASE', 'CROSS'):
    s = (g.disc == d)[:, None] & M; print(f"  {d:13s} record (s) médiane {np.nanmedian(rs[s]):6.1f} [{np.nanmin(rs[s]):.1f} ; {np.nanmax(rs[s]):.1f}] ; distance/record médiane {np.nanmedian(vit[s]):5.1f} ; record présent {100*rec[s].mean():5.1f} % ; G | record présent : {dict(zip(*[x.tolist() for x in np.unique(np.round(G[s & rec], 1), return_counts=True)]))} ; G | absent : {np.unique(np.round(G[s & ~rec], 1)).tolist()}")
print("  concordance : G actuel %s ; indicatrice « un record existe » %s" % (conc(G), conc(rec.astype(float))))
md = col(lambda p, c: 1.0 if p.get('musDist') else 0.0, 0.0) if 'musDist' in J[0]['partants'][0] else None
fo5 = None
r1 = np.corrcoef(H[M], fo[M])[0, 1]; print("  H (distSpec) ~ forme, tous partants : r = %.3f" % r1)
ratio = np.where(fo > 1e-9, H / np.where(fo > 1e-9, fo, 1), np.nan)
# H = scoreForme(5 sorties) × 1,15 ou × 0,90 hors historique à ±100 m : on identifie les branches par le record
print("  part des partants selon la branche : record présent %.1f %% ; absent %.1f %%" % (100 * rec[M].mean(), 100 * (~rec)[M].mean()))
F = np.stack([fo / 10, X[:, :, K['constance']] / 10, H / 10], 2); _, t = partiel(F, ['forme', 'constance', 'distSpec'], g.tr, g.te); print("  apport de H à forme et constance données :", t)
F = np.stack([fo / 10, G / 10], 2); _, t = partiel(F, ['forme', 'discipline'], g.tr, g.te); print("  apport de G à forme donnée :", t)
# V-G1 : écart de la réduction kilométrique à la médiane du champ (s/km), 0 si absent ; V-G2 : indicatrice seule
zr = np.zeros_like(rs)
for r in range(nR):
    v = rs[r, M[r] & rec[r]]
    if len(v) >= 3: zr[r, M[r] & rec[r]] = np.median(v) - rs[r, M[r] & rec[r]]
print("  V-G1 = médiane du champ − ma réduction (s/km, 0 si record absent) : concordance %s ; courses avec ≥ 3 records : %d" % (conc(zr), sum((M[r] & rec[r]).sum() >= 3 for r in range(nR))))
print("  critère C (record, min-max du champ) pour comparaison : concordance %s" % conc(X[:, :, K['record']]))
F = np.stack([X[:, :, K['record']] / 10, zr], 2); _, t = partiel(F, ['record C/10', 'V-G1 (s/km)'], g.tr, g.te); print("  C et V-G1 ensemble :", t)
print("  effet sur le score IA complet, épreuve :")
effet("G neutralisé (50 partout)", score_avec({'discipline': np.full_like(G, 50.0)}))
effet("V-G1 : G = 50 + 5 × (médiane − ma réduction), borné [0;100]", score_avec({'discipline': np.clip(50 + 5 * zr, 0, 100)}))
effet("H neutralisé (50 partout)", score_avec({'distSpec': np.full_like(H, 50.0)}))

# ───────────────────────── poidsRel ─────────────────────────
print("\n=== A-bis. POIDS PORTÉ (poidsRel) : sens du critère")
pr = X[:, :, K['poidsRel']]; gal = np.isin(g.disc, ['PLAT', 'HAIE', 'STEEPLECHASE', 'CROSS'])
print("  concordance en galop (%d courses) : actuel %s ; inversé (100 − note) %s" % (gal.sum(), conc(pr, gal), conc(100 - pr, gal)))
_, t = partiel(np.stack([lpm, pr / 10], 2), ['ln p_marché', 'poidsRel/10'], tr & gal, te & gal, base); print("  à cote donnée, galop :", t)
print("  effet sur le score IA complet, épreuve galop (%d) :" % (g.te & gal).sum()); effet("poidsRel neutralisé (50)", score_avec({'poidsRel': np.full_like(pr, 50.0)}), g.te & gal); effet("poidsRel inversé (100 − note)", score_avec({'poidsRel': 100 - pr}), g.te & gal)

# ───────────────────────── NA-20 ─────────────────────────
print("\n=== NA-20. ABSENTS DU CLASSEMENT")
arr = json.load(open(R + "/arrivees.json")); man = {m['key']: m for m in json.load(open(R + "/admissible/manifest.json"))}
nnp = sum(len(arr[c['key']]['nonPartants']) for c in J); nins = sum(c['nInscrits'] for c in J); nonclasse = int((M & (g.place == 99)).sum())
print("  inscrits %d ; non-partants déclarés %d (%.2f %%) ; courses avec ≥ 1 non-partant : %d / %d" % (nins, nnp, 100 * nnp / nins, sum(bool(arr[c['key']]['nonPartants']) for c in J), nR))
print("  partants ayant couru SANS place à l'arrivée (disqualifiés, arrêtés, tombés…) : %d / %d (%.1f %%) ; par discipline : %s" % (nonclasse, M.sum(), 100 * nonclasse / M.sum(), {d: "%.1f %%" % (100 * (M & (g.place == 99))[g.disc == d].sum() / M[g.disc == d].sum()) for d in ('ATTELE', 'MONTE', 'PLAT', 'HAIE', 'STEEPLECHASE')}))
# notes des non-partants (critères tirés de la musique, recalculés par la réécriture fidèle) contre celles des « mauvais » réels
fn, cn, n_ = [], [], 0
for c in J:
    npn = set(arr[c['key']]['nonPartants'])
    if not npn: continue
    for p in json.load(open(f"{R}/brut/{c['key']}_participants.json"))['participants']:
        if p['numPmu'] in npn: fn.append(forme_long(p.get('musique') or '')); cn.append(constance(p.get('musique') or ''))
mauv = M & (g.place > 5)
print("  note moyenne — forme : non-partants %.1f (n=%d) ; classés 6e et au-delà ou non classés %.1f ; tous partants %.1f" % (np.mean(fn), len(fn), fo[mauv].mean(), fo[M].mean()))
print("  note moyenne — constance : non-partants %.1f ; « mauvais » %.1f ; tous %.1f" % (np.mean(cn), X[:, :, K['constance']][mauv].mean(), X[:, :, K['constance']][M].mean()))
f = nnp / mauv.sum(); print("  part maximale des non-partants dans la liste « mauvais » (si tous étaient déclarés après le pronostic) : %.2f %%" % (100 * f / (1 + f)))
for nom, moy_np, moy_m in (("forme", np.mean(fn), fo[mauv].mean()), ("constance", np.mean(cn), X[:, :, K['constance']][mauv].mean())):
    print("  déplacement maximal de la moyenne des « mauvais » pour %-9s : %+.3f point → discrimination %+.5f" % (nom, f / (1 + f) * (moy_np - moy_m), -f / (1 + f) * (moy_np - moy_m) / 100))
# favori IA non-partant tardif : fréquence observée dans le témoin
print("  témoin du 13/12 : 4 partants sur 746 déclarés non-partants entre la lecture du matin et l'arrivée (0,54 %)")
