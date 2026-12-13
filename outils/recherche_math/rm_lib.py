"""Bibliothèque commune des expériences (numpy seul). Lecture seule du jeu d'analyse."""
import json, numpy as np
R = "/home/user/recherche_math/corpus"
CR = ['forme','gains','record','cote','constance','victoires','discipline','distSpec','jockey','repos','hippo','entraineur','elo','terrain','divergence','poidsRel','progression','mouvCote','placeDepart']
JOUR_TEST = 48   # apprentissage : jours 0..47 (01/10 -> 17/11) ; épreuve : jours 48..71 (18/11 -> 11/12)

class Jeu: pass
def charger():
    J = json.load(open(R + "/extraits/jeu.json")); J.sort(key=lambda c: (c['jour'], c['key']))
    g = Jeu(); g.J = J; nR = len(J); nm = max(c['nPartants'] for c in J); g.nR, g.nm = nR, nm
    g.X = np.zeros((nR, nm, 19)); g.M = np.zeros((nR, nm), bool); g.W = np.zeros((nR, 19)); g.place = np.full((nR, nm), 99)
    g.cref = np.full((nR, nm), np.nan); g.cdir = np.full((nR, nm), np.nan); g.sIA = np.full((nR, nm), np.nan); g.num = np.zeros((nR, nm), int)
    g.jour = np.array([c['jour'] for c in J]); g.N = np.array([c['nPartants'] for c in J]); g.ins = np.array([c['nInscrits'] for c in J])
    g.disc = np.array([c['discipline'] for c in J]); g.adm = np.array([c['refAdmissible'] for c in J])
    for r, c in enumerate(J):
        g.W[r] = [c['poids'][k] for k in CR]
        for i, p in enumerate(sorted(c['partants'], key=lambda p: p['num'])):
            g.X[r, i] = [p['crit'][k] for k in CR]; g.M[r, i] = True; g.num[r, i] = p['num']
            if p['place'] is not None: g.place[r, i] = p['place']
            if p['coteRef']: g.cref[r, i] = p['coteRef']
            if p['coteDir']: g.cdir[r, i] = p['coteDir']
            g.sIA[r, i] = p['scoreIA']
        c['_ordre'] = sorted(c['partants'], key=lambda p: p['num'])
    g.Y = (g.place == 1).astype(float); g.Y /= g.Y.sum(1, keepdims=True)
    g.brut = np.einsum('rnk,rk->rn', g.X, g.W)
    g.tr = g.jour < JOUR_TEST; g.te = ~g.tr
    return g

def affiche(brut, M):
    """Normalisation de production (_normaliserScores), réimplémentée pour contrôle de fidélité."""
    out = brut.copy()
    for r in range(brut.shape[0]):
        v = brut[r, M[r]]; n = len(v)
        if n < 3: continue
        mn, mx = v.min(), v.max(); rg = mx - mn
        if rg <= 1.0: continue
        rn = 0.40 if n <= 6 else 0.60 if n <= 12 else 0.75
        out[r, M[r]] = np.clip((v - mn) / rg * 100, 0, 100) * rn + v * (1 - rn)
    return np.clip(out, 0, 100)

def softmax(u, M):
    u = np.where(M, u, -1e9); u = u - u.max(1, keepdims=True); p = np.exp(u) * M; return p / p.sum(1, keepdims=True)

def clogit(X, M, Y, l2=1e-3, it=100):
    K = X.shape[2]; th = np.zeros(K)
    for _ in range(it):
        p = softmax(X @ th, M); g = ((Y - p)[:, :, None] * X).sum((0, 1)) - l2 * th
        xb = (p[:, :, None] * X).sum(1); H = np.einsum('rn,rnk,rnl->kl', p, X, X) - xb.T @ xb + l2 * np.eye(K)
        st = np.linalg.solve(H, g); th = th + st
        if np.abs(st).max() < 1e-9: break
    return th, np.linalg.inv(H)

def ll_course(p, Y): return -(Y * np.log(np.clip(p, 1e-12, 1))).sum(1)
def top1_course(s, M, Y):
    s = np.where(M, s, -1e18); a = s.argmax(1); return (Y[np.arange(len(a)), a] > 0).astype(float)
def topk_place(s, M, place, k=3):
    """part des k premiers du classement présents dans les k premières places."""
    s = np.where(M, s, -1e18); o = np.argsort(-s, 1, kind='stable')[:, :k]
    return (np.take_along_axis(place, o, 1) <= k).mean(1)
def concordance(x, M, Y):
    """P(gagnant > perdant) + 0,5 P(égalité), par course."""
    out = np.full(x.shape[0], np.nan)
    for r in range(x.shape[0]):
        w = Y[r] > 0; l = M[r] & ~w
        if not l.any(): continue
        d = x[r, w][:, None] - x[r, l][None, :]; out[r] = ((d > 0) + 0.5 * (d == 0)).mean()
    return out
def ic_jours(v, jour, B=1000, seed=1, f=np.nanmean):
    """Intervalle à 95 % par rééchantillonnage des JOURS (grappes)."""
    rng = np.random.default_rng(seed); js = np.unique(jour); idx = [np.where(jour == j)[0] for j in js]; res = []
    for _ in range(B):
        t = np.concatenate([idx[i] for i in rng.integers(0, len(js), len(js))]); res.append(f(v[t]))
    return np.percentile(res, [2.5, 97.5])
def beta_softmax(s, M, Y):
    """Température d'un softmax à un paramètre (max. de vraisemblance)."""
    th, _ = clogit(s[:, :, None], M, Y, l2=0.0); return th[0]
