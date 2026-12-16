#!/usr/bin/env python3
"""§5 — V6 sans les cotes : mesure des 3 modes (complet / sans cotes / réduit).

Logit conditionnel pénalisé, poids = softmax des θ positifs normalisés.
Mêmes définitions que `lib/services/recherche/v6_estimateur.dart`.
"""
import json, math, itertools

D = json.load(open("/home/user/recherche_math/corpus/extraits/jeu.json"))
CLES = None
for c in D:
    if c.get("partants"):
        CLES = list(c["partants"][0]["crit"].keys()); break
CLES = sorted(CLES)
SANS_COTES = [k for k in CLES if k not in ("cote", "mouvCote", "divergence")]
print(f"[§5] critères = {len(CLES)} · sans cotes = {len(SANS_COTES)}"
      f" (retirés : cote, mouvCote, divergence)")

def xvec(p, cles):
    return [p["crit"].get(k, 50.0)/10.0 for k in cles]

def newton(courses, cles, rho=1e-2, itermax=40):
    d = len(cles); th = [0.0]*d
    for it in range(itermax):
        g = [-rho*t for t in th]; H = [[0.0]*d for _ in range(d)]
        for c in courses:
            ps = c["partants"]; n = len(ps)
            if n < 2: continue
            gi = [i for i,p in enumerate(ps) if p.get("place")==1]
            if not gi: continue
            ub = gi[0]
            X = [xvec(p, cles) for p in ps]
            z = [sum(th[j]*X[i][j] for j in range(d)) for i in range(n)]
            m = max(z); e = [math.exp(v-m) for v in z]; Z = sum(e)
            pr = [v/Z for v in e]
            xb = X[ub]
            for j in range(d):
                g[j] += xb[j] - sum(pr[i]*X[i][j] for i in range(n))
            # Hessienne : Σ (diag(p) − p p^T) ⊗ x x^T  →  −Σ p (x−xbar)(x−xbar)^T
            xbar = [sum(pr[i]*X[i][j] for i in range(n)) for j in range(d)]
            for i in range(n):
                w = pr[i]
                if w < 1e-12: continue
                dx = [X[i][j]-xbar[j] for j in range(d)]
                for a in range(d):
                    wa = w*dx[a]
                    if abs(wa) < 1e-18: continue
                    Ha = H[a]
                    for b in range(a, d):
                        Ha[b] += wa*dx[b]
        for a in range(d):
            H[a][a] += rho
            for b in range(a+1, d):
                H[b][a] = H[a][b]
        # résolution (Gauss)
        A = [row[:] + [g[i]] for i,row in enumerate(H)]
        ok = True
        for col in range(d):
            piv = max(range(col, d), key=lambda r: abs(A[r][col]))
            if abs(A[piv][col]) < 1e-14: ok=False; break
            A[col], A[piv] = A[piv], A[col]
            pv = A[col][col]
            for r in range(d):
                if r==col: continue
                f = A[r][col]/pv
                if f==0: continue
                for cc in range(col, d+1): A[r][cc] -= f*A[col][cc]
        if not ok: break
        step = [A[i][d]/A[i][i] for i in range(d)]
        # line search
        def obj(t):
            v = 0.5*rho*sum(x*x for x in t)
            for c in courses:
                ps=c["partants"]; n=len(ps)
                if n<2: continue
                gi=[i for i,p in enumerate(ps) if p.get("place")==1]
                if not gi: continue
                X=[xvec(p,cles) for p in ps]
                z=[sum(t[j]*X[i][j] for j in range(d)) for i in range(n)]
                mx=max(z); v += (mx+math.log(sum(math.exp(u-mx) for u in z))) - z[gi[0]]
            return v
        f0 = obj(th); alpha = 1.0
        for _ in range(40):
            nt = [th[j]+alpha*step[j] for j in range(d)]
            if obj(nt) <= f0: th = nt; break
            alpha /= 2
        else:
            print(f"[§5] line search echoue a l'iteration {it}")
            break
        if max(abs(alpha*s) for s in step) < 1e-10: break
    return th

def poids(th):
    pos = [max(t,0.0) for t in th]; s = sum(pos)
    return [v/s for v in pos] if s > 0 else [1.0/len(th)]*len(th)

def classement(courses, cles, th):
    top1=top3=top5=0; n=0
    for c in courses:
        ps=c["partants"]
        if len(ps)<5: continue
        gi=[i for i,p in enumerate(ps) if p.get("place")==1]
        if not gi: continue
        X=[xvec(p,cles) for p in ps]
        sc=[sum(th[j]*X[i][j] for j in range(len(cles))) for i in range(len(ps))]
        ordre=sorted(range(len(ps)), key=lambda i:-sc[i])
        g=gi[0]; n+=1
        if ordre[0]==g: top1+=1
        if g in ordre[:3]: top3+=1
        if g in ordre[:5]: top5+=1
    return top1/n*100, top3/n*100, top5/n*100, n

app=[c for c in D if c.get("jour",0)<48]
epr=[c for c in D if c.get("jour",0)>=48]

def mode(nom, cles):
    th = newton(app, cles)
    p = poids(th)
    t1,t3,t5,n = classement(epr, cles, th)
    print(f"[§5] MODE {nom:12s} ({len(cles):2d} crit.) : "
          f"TOP1={t1:.2f}% TOP3={t3:.2f}% TOP5={t5:.2f}%  (n={n})")
    actifs = sum(1 for v in p if v > 1e-9)
    print(f"[§5]   iter ok, Σθ={sum(th):.4f} · poids non nuls={actifs}/{len(cles)} · "
          f"max poids={max(p):.6f}")
    return {"mode":nom,"n":n,"top1":t1,"top3":t3,"top5":t5,
            "sigma_theta":sum(th),"actifs":actifs}

res=[mode("complet", CLES), mode("sans_cotes", SANS_COTES)]
json.dump(res, open("/home/user/flutter_app/outils/resultat_74_s5.json","w"), indent=2)
