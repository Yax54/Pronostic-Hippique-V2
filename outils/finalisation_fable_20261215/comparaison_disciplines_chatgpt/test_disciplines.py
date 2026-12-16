import json,re,numpy as np
import argparse,tarfile
parser=argparse.ArgumentParser()
parser.add_argument("archive",help="A_RECHERCHE_MATH_complet.tar.gz")
parser.add_argument("--sans-cotes",action="store_true")
args=parser.parse_args()
from scipy.optimize import minimize,minimize_scalar
from datetime import datetime
from f_lib import CR,poids_de
from rm_lib import softmax,ll_course
D=['ATTELE','MONTE','PLAT','OBSTACLE'];R=re.compile(r'\(|\)|[AaTtRrDdBb][amhpsco]|0[amhpsco]|[1-9]\d[amhpsco]|[1-9][amhpsco]')
def const(m):
 p=[];par=False
 for s in R.findall(m or ''):
  if s=='(': par=True;continue
  if s==')': par=False;continue
  if par: continue
  p.append(10 if s[0]=='0' else int(s[:-1]) if s[0].isdigit() else 99)
  if len(p)==6: break
 return max(0,min(100,(60*sum(x<=5 for x in p)+40*sum(x<=3 for x in p)-30*sum(x==99 for x in p))/len(p))) if p else 25.
with tarfile.open(args.archive) as tar:
 a=[json.load(tar.extractfile(f"recherche_math/corpus_x{i}/extraits/jeu.json")) for i in (0,1)]
J=sorted([c for b in a for c in b if c['refAdmissible']],key=lambda c:(datetime.strptime(c['date'],'%d%m%Y'),c['key']))
n=len(J);nm=max(len(c['partants']) for c in J); X=np.zeros((n,nm,19)); M=np.zeros((n,nm),bool);Y=np.zeros((n,nm));d=np.array([D.index(c['discipline'] if c['discipline'] in D else 'OBSTACLE') for c in J]); day=np.array([(datetime.strptime(c['date'],'%d%m%Y')-datetime(2026,8,1)).days for c in J]); changed=0
for i,c in enumerate(J):
 for j,p in enumerate(sorted(c['partants'],key=lambda x:x['num'])):
  X[i,j]=[p['crit'][k] for k in CR]; M[i,j]=True;Y[i,j]=p['place']==1
  v=const(p['musique']);changed+=abs(v-X[i,j,4])>1e-8;X[i,j,4]=v
Y/=Y.sum(1,keepdims=True)
if args.sans_cotes: X[:,:, [3,14,17]]=50.0
print('N',n,'changed admitted',changed,'disc',[(D[k],int(sum((day<61)&(d==k))),int(sum((day>=61)&(d==k)))) for k in range(4)],flush=True)
Z=X/10.;Z-= (Z*M[:,:,None]).sum(1,keepdims=True)/M.sum(1)[:,None,None]; Z*=M[:,:,None]
def fit(sel,lam=.01,prior=None):
 z=Z[sel]; m=M[sel]; y=Y[sel]; zf=z.reshape(-1,19); t0=np.zeros(19) if prior is None else prior; target=(y.ravel()@zf)
 def fun(t):
  u=(zf@t).reshape(m.shape);u=np.where(m,u,-1e9); mx=u.max(1); e=np.exp(u-mx[:,None])*m; den=e.sum(1);p=e/den[:,None]; diff=t-t0
  return (mx+np.log(den)).sum()-target@t+.5*lam*(diff@diff), p.ravel()@zf-target+lam*diff
 r=minimize(fun,t0,jac=True,method='L-BFGS-B',options={'maxiter':600,'ftol':1e-13,'gtol':1e-6,'maxcor':20});
 if not r.success and np.max(np.abs(r.jac))>1e-3: print('WARN',r.message,np.max(np.abs(r.jac)),flush=True)
 return r.x
lams=[1,10,100,1000,10000];models=['global','special']+[str(l) for l in lams]
def predict(tr,te,mods):
 th=fit(tr);wg=poids_de(th);xx=X[te];dd=d[te];out={};weights={}
 for model in mods:
  if model=='global': w=np.tile(wg,(4,1))
  else: w=np.stack([poids_de(fit(tr&(d==i),.01 if model=='special' else float(model),None if model=='special' else th)) for i in range(4)])
  out[model]=np.einsum('rnk,rk->rn',xx,w[dd]);weights[model]=w
 return out,weights
scs={m:[] for m in models}; inds=[]
for start,end in [(28,42),(42,61)]:
 tr=day<start;te=(day>=start)&(day<end); s,_=predict(tr,te,models);inds.extend(np.flatnonzero(te))
 for m in models:scs[m].append(s[m])
 print('inner fold',start,end,flush=True)
inds=np.array(inds);betas={};val={}
for model in models:
 s=np.concatenate(scs[model]); y=Y[inds]; mm=M[inds]; f=lambda b: ll_course(softmax(b*s,mm),y).mean(); r=minimize_scalar(f,bounds=(.001,.3),method='bounded',options={'xatol':1e-10});betas[model]=r.x;val[model]=r.fun
print('inner',val,'beta',betas,flush=True)
hyb=min(map(str,lams),key=lambda m:val[m]); mods=['global','special',hyb];print('chosen',hyb,flush=True)
idx=np.flatnonzero(day>=61);out,w=predict(day<61,day>=61,mods)
weekly={m:[] for m in mods}
for start in range(61,136,7):
 te=(day>=start)&(day<start+7)
 if not te.any(): continue
 ss,_=predict(day<start,te,mods)
 for m in mods:weekly[m].append(ss[m])
 print('week',start,flush=True)
weekly={m:np.concatenate(s) for m,s in weekly.items()}
def measure(scores):
 result={}
 for m,s in scores.items():
  mm=M[idx]; y=Y[idx]; o=np.argsort(-np.where(mm,s,-1e9),axis=1,kind='stable'); p=softmax(betas[m]*s,mm)
  result[m]=np.stack([(np.take_along_axis(y,o[:,:k],1)>0).any(1) for k in (1,3,5)]+[ll_course(p,y),(((p-y)**2)*mm).sum(1)/mm.sum(1)],axis=1)
 return result
rng=np.random.default_rng(42)
def summarize(result,label):
 print('\n'+label,flush=True)
 for i in [-1,0,1,2,3]:
  sel=np.ones(len(idx),bool) if i<0 else d[idx]==i
  print('GROUP', 'all' if i<0 else D[i],sum(sel),flush=True)
  for m in mods: print(m,np.round(result[m][sel].mean(0),6).tolist(),flush=True)
  for m in mods[1:]:
   v=result[m][sel]-result['global'][sel];days=day[idx][sel]; j=np.unique(days); sums=np.stack([v[days==k].sum(0) for k in j]);counts=np.array([sum(days==k) for k in j]); bs=rng.integers(0,len(j),(5000,len(j)));boot=sums[bs].sum(1)/counts[bs].sum(1)[:,None];print('delta',m,np.round(v.mean(0),6).tolist(),'CI',np.round(np.percentile(boot,[2.5,97.5],axis=0),6).tolist(),flush=True)
summarize(measure(out),'FIXED');summarize(measure(weekly),'WEEKLY')
