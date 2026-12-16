#!/usr/bin/env python3
"""§6 — β, Harville exact K places, recalibration logit, ECE App/Épreuve.

Frontière apprentissage / épreuve = jour 48 (jamais déplacée, cf. §17.4).
"""
import json, math, itertools

D = json.load(open("/home/user/recherche_math/corpus/extraits/jeu.json"))

def softmax(sc, b):
    m = max(sc); e = [math.exp(b*(s-m)) for s in sc]; z = sum(e)
    return [x/z for x in e]

def ll(courses, b):
    t=0.0; n=0
    for c in courses:
        ps=c["partants"]
        if len(ps)<2: continue
        g=[i for i,x in enumerate(ps) if x.get("place")==1]
        if not g: continue
        pr=softmax([x["scoreIA"] for x in ps], b)
        t += -math.log(max(pr[g[0]],1e-300)); n+=1
    return t/max(n,1)

ok=[]
for c in D:
    ps=c.get("partants",[])
    if len(ps)>=2 and any(x.get("place")==1 for x in ps): ok.append(c)

app=[c for c in ok if c.get("jour",0)<48]
epr=[c for c in ok if c.get("jour",0)>=48]
print(f"[§6] total={len(ok)} · apprentissage(jour<48)={len(app)} · epreuve={len(epr)}")

lo,hi=0.005,0.30; best=(1e9,0.0)
for _ in range(50):
    m1=lo+(hi-lo)/3; m2=hi-(hi-lo)/3
    l1=ll(app,m1); l2=ll(app,m2)
    if l1<l2: hi=m2; 
    else: lo=m1
    for m,l in ((m1,l1),(m2,l2)):
        if l<best[0]: best=(l,m)
B=best[1]
print(f"[§6] beta* (ajuste sur APPRENTISSAGE) = {B:.6f} · ll_app={best[0]:.6f}")
print(f"[§6] ll_app(beta=0.0620)={ll(app,0.0620):.6f} · ll_epr(beta*)={ll(epr,B):.6f}"
      f" · ll_epr(0.0620)={ll(epr,0.0620):.6f}")

def hv(p,i,K):
    n=len(p); tot=p[i]
    for r in (2,3):
        if r>K: break
        for pred in itertools.permutations([j for j in range(n) if j!=i], r-1):
            pr=1.0; reste=1.0; bad=False
            for j in pred:
                if reste<=0: bad=True; break
                pr*=p[j]/reste; reste-=p[j]
            if bad or reste<=0: continue
            tot += pr*p[i]/reste
    return tot

def collecte(courses, b):
    out=[]
    for c in courses:
        ps=c["partants"]; n=len(ps)
        if n<4: continue
        K=3 if n>=8 else 2
        pr=softmax([x["scoreIA"] for x in ps], b)
        for i,x in enumerate(ps):
            pl=x.get("place")
            out.append((hv(pr,i,K), 1 if (pl is not None and 1<=pl<=K) else 0))
    return out

A=collecte(app,B); E=collecte(epr,B)
print(f"[§6] partants app={len(A)} epr={len(E)}")

def ece(rows, K=10):
    bins={}
    for p,y in rows:
        k=min(int(p*K),K-1); d=bins.setdefault(k,[0.0,0,0]); d[0]+=p; d[1]+=y; d[2]+=1
    e=0.0; N=len(rows)
    for k,(s,o,n) in bins.items(): e += n/N*abs(s/n-o/n)
    return e

print(f"[§6] ECE brut app={ece(A):.4f} epr={ece(E):.4f}")

def logit(p):
    p=min(max(p,1e-6),1-1e-6); return math.log(p/(1-p))
def sig(x):
    if x>=0: return 1/(1+math.exp(-x))
    return math.exp(x)/(1+math.exp(x))

# Platt : logit(P_adj) = a*logit(P) + b, ajusté par Newton sur APPRENTISSAGE
a,b=1.0,0.0
for _ in range(200):
    g1=g2=0.0
    for p,y in A:
        z=logit(p); x=sig(a*z+b); w=x*(1-x)
        g1+=(x-y)*z; g2+=w*z*z
    if g2<=1e-12: break
    a-= g1/g2
    g1b=sum((sig(a*logit(p)+b)-y) for p,y in A)
    g2b=sum(sig(a*logit(p)+b)*(1-sig(a*logit(p)+b)) for p,y in A)
    if g2b>1e-12: b-= g1b/g2b
print(f"[§6] Platt a={a:.6f} b={b:.6f}")
Aa=[(sig(a*logit(p)+b),y) for p,y in A]
Ee=[(sig(a*logit(p)+b),y) for p,y in E]
print(f"[§6] ECE recalibre app={ece(Aa):.4f} epr={ece(Ee):.4f}")
for lbl,rows in (("app",Aa),("epr",Ee)):
    bins={}
    for p,y in rows:
        k=min(int(p*10),9); d=bins.setdefault(k,[0.0,0,0]); d[0]+=p; d[1]+=y; d[2]+=1
    print(f"[§6] -- {lbl} recalibre")
    for k in sorted(bins):
        s,o,n=bins[k]
        if n<50: continue
        print(f"[§6]   [{k/10:.1f},{(k+1)/10:.1f}) n={n:6d} prevu={s/n:.4f} obs={o/n:.4f} ecart={s/n-o/n:+.4f}")
json.dump({"beta":B,"platt_a":a,"platt_b":b,
           "ll_app_beta":best[0],"ll_epr_beta":ll(epr,B),
           "ll_app_062":ll(app,0.0620),"ll_epr_062":ll(epr,0.0620),
           "ece_brut_epr":ece(E),"ece_recal_epr":ece(Ee)},
          open("/home/user/flutter_app/outils/resultat_73_s6.json","w"), indent=2)
