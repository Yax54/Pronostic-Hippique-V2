import json, zipfile, sys, numpy as np
from collections import Counter
from scipy.stats import binomtest
z=zipfile.ZipFile(sys.argv[1]); root=z.namelist()[0].split('/')[0]+'/test/fixtures_corpus/'
def load(n): return json.loads(z.read(root+n))
races=[]; excluded=Counter()
for m in load('manifest.json'):
 p=[x for x in load(m['participants_file'])['participants'] if x.get('statut')=='PARTANT']; winners=[i for i,x in enumerate(p) if x.get('ordreArrivee')==1]
 if len(winners)!=1: excluded['winner not unique']+=1; continue
 try:
  a,b=[np.array([float(x[k]['rapport']) for x in p]) for k in ('dernierRapportReference','dernierRapportDirect')]
  if not (np.all(np.isfinite(a)&(a>0)) and np.all(np.isfinite(b)&(b>0))): raise ValueError()
 except (KeyError,TypeError,ValueError): excluded['missing/invalid odds']+=1; continue
 races.append((m['date'],a,b,winners[0]))
print('usable',len(races),'excluded',excluded,'runners',sum(len(a) for _,a,b,i in races))
def eval_race(r,w):
 _,a,b,i=r; s=-(1-w)*np.log(a)-w*np.log(b); q=np.exp(s-s.max()); q/=q.sum(); order=np.argsort(-q,kind='stable'); rank=int(np.where(order==i)[0][0])+1
 return [-np.log(q[i]),int(rank==1),int(rank<=3),rank]
ws=np.linspace(0,1,11)
for w in ws:
 v=np.array([eval_race(r,w) for r in races]); print(f'{w:.1f}',np.round(v.mean(0),4))
base=np.array([eval_race(r,0) for r in races]); end=np.array([eval_race(r,1) for r in races]); print('top1 improved/worse',sum(end[:,1]>base[:,1]),sum(end[:,1]<base[:,1])); print('rank improved/worse/same',sum(end[:,3]<base[:,3]),sum(end[:,3]>base[:,3]),sum(end[:,3]==base[:,3]));
for d in sorted(set(r[0] for r in races)):
 train=[r for r in races if r[0]!=d]; test=[r for r in races if r[0]==d]; w=min(ws,key=lambda w:np.mean([eval_race(r,w)[0] for r in train])); print('heldout',d,len(test),w,np.mean([eval_race(r,w)[0] for r in test]),np.mean([eval_race(r,0)[0] for r in test]))
