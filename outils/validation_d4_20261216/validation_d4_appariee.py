"""Contrôle rétrospectif des événements D4. NumPy et SciPy, écriture sur stdout uniquement.
Lancer depuis le projet en donnant le chemin du répertoire recherche_math de l'archive A.
Sorties agrégées. Pas de calcul de ticket ni de recommandation en direct.
"""
import json, sys, re, math
from pathlib import Path
from functools import lru_cache
import numpy as np
from scipy.special import softmax, expit
from scipy.optimize import minimize_scalar
base=Path(sys.argv[1])
r=Path('.')
def load(p): return json.loads(next(r.glob(p)).read_text())
def rd(s):return next(r.glob('lib/**/'+s+'.dart')).read_text()
def num(d,p): return float(re.search(p+r'\s*=\s*([-\d.]+)',d)[1])
q=load('outils/final*/resultats/g_parametres_finaux.json')
key=q['criteres']
g=q['reunis']
m=rd('ia_memory_models')
co=rd('ia_memory_service').split('kThetaInitialV6 = <String, double>{')[1].split('};')[0]
th=np.array([float(re.search("'"+i+"'"+r':\s*([-\d.]+)',co)[1]) for i in key])
raw=np.array([num(m.split('class IaPoidsAdaptatifs {')[1],'this\\.'+i) for i in key])
bounds=np.array([list(map(float,re.search("'"+i+"'"+r':\s*<double>\[([\d.]+),\s*([\d.]+)',m).groups())) for i in key])
def project(a):
 w=a.clip(*bounds.T)
 x=np.clip(w[7:].sum()/w.sum(),0.18,.4)
 for sl,b in [(slice(None,7),1-x),(slice(7,None),x)]:
  l,h=0,10000
  for _ in range(90):
   mid=(l+h)/2
   if (w[sl]*mid).clip(*bounds[sl].T).sum()<b:l=mid
   else:h=mid
  w[sl]=(w[sl]*mid).clip(*bounds[sl].T)
 return w
def theta_proj(x):
 a=np.maximum(0,x)
 return project(a/a.sum())
w0=project(raw);wv=theta_proj(th);wr=theta_proj(g['theta'])
def jeu(dossier):
 a=base/dossier
 c=json.loads((a/'extraits/jeu.json').read_text())
 ar=json.loads((a/'arrivees.json').read_text())
 assert len(set(x['key'] for x in c))==len(c)
 for x in c:
  groupes=ar[x['key']]['ordreArrivee']
  rang={};i=1
  for gr in groupes:
   for num in gr:
    assert str(num) not in rang
    rang[str(num)]=i
   i+=len(gr)
  ps=sorted(x['partants'],key=lambda p:p['num'])
  assert len(ps)==len({p['num'] for p in ps})==x['nPartants']
  assert all(rang.get(str(p['num']))==p['place'] for p in ps)
  x['ps']=ps; x['groupes']=groupes
  x['x']=np.asarray([[p['crit'][c] for c in key] for p in ps],float)
  assert np.isfinite(x['x']).all()
 print(dossier,len(c),'dates',len(set(x['date'] for x in c)),c[0]['date'],c[-1]['date'],'ex æquo en tête',sum(x['exAequoTete'] for x in c))
 return c

def donnees(c):
 n=max(len(x['ps']) for x in c)
 X=np.zeros((len(c),n,19));Y=np.zeros((len(c),n));M=np.zeros_like(Y,bool)
 for i,x in enumerate(c):
  m=len(x['ps']);X[i,:m]=x['x']/10; M[i,:m]=True
  Y[i,:m]=[p['place']==1 for p in x['ps']]
 Y/=Y.sum(1,keepdims=True)
 return X,Y,M
def fit(c,name):
 X,Y,M=donnees(c);t=np.zeros(19)
 def evaluer(t):
  p=softmax(np.where(M,X@t,-np.inf),axis=1)
  return p,-(Y*np.log(np.maximum(p,1e-300))).sum()+.005*t@t
 for step in range(60):
  p,L=evaluer(t);gr=np.einsum('ij,ijk->k',p-Y,X)+.01*t
  if max(abs(gr))<2e-7:break
  A=np.einsum('ij,ijk->ik',p,X)
  H=np.einsum('ij,ijk,ijl->kl',p,X,X,optimize=True)-A.T@A+.01*np.eye(19)
  u=np.linalg.solve(H,gr)
  for j in range(32):
   nxt=t-u*(.5**j)
   if evaluer(nxt)[1]<=L+1.e-11:break
  else:raise ArithmeticError('Newton')
  t=nxt
 assert max(abs(gr))<1e-5
 w=theta_proj(t)
 def cost(beta):
  p=softmax(np.where(M,(X@w)*10*beta,-np.inf),axis=1)
  return -(Y*np.log(np.maximum(p,1e-300))).sum()
 bt=minimize_scalar(cost,bounds=(.000001,1),method='bounded',options={'xatol':1e-10}).x
 print(name,'gradient max',max(abs(gr)),'écart max theta et w vs Fable',max(abs(t-q[name]['theta'])),max(abs(w-q[name]['poids'])),'beta ajusté sur apprentissage',bt)
 return w,bt

def inter(v,dates):
 jours,ind=np.unique(dates,return_inverse=True)
 x=np.bincount(ind,weights=np.asarray(v)[:,0]);n=np.bincount(ind,weights=np.asarray(v)[:,1])
 r=np.random.default_rng(20261214).integers(0,len(jours),(2000,len(jours)))
 den=n[r].sum(1); ok=den>0
 if not ok.any():return []
 return np.round(100*np.quantile(x[r].sum(1)[ok]/den[ok],[.025,.975]),3).tolist()

def cross(c,params):
 w,bt=params; X,Y,M=donnees(c);s=(X@w)*10
 p=softmax(np.where(M,s*bt,-np.inf),axis=1);idx=np.argsort(-p,axis=1,kind='stable')
 print('hors ajustement, beta du train, top 1/3/5 gagnant',
       [float(round(100*np.mean(np.take_along_axis(Y,idx[:,:k],axis=1).sum(1)>0),4)) for k in (1,3,5)],
       'LL',-(Y*np.log(np.maximum(p,1e-300))).sum()/len(c))
 for typ in ('SG','SP'):
  pairs=[(x['div'][typ].get(str(x['ps'][a[0]]['num']),0)-1,x['date']) for x,a in zip(c,idx) if x['div'][typ]]
  print(typ,'n avec rapports',len(pairs),'ROI %',round(np.mean([x for x,_ in pairs])*100,4),inter([(x,1) for x,_ in pairs],[d for _,d in pairs]))

@lru_cache(None)
def triples(n):
 a,b,c=np.indices((n,n,n)).reshape(3,-1)
 z=(a!=b)&(a!=c)&(b!=c)
 return a[z],b[z],c[z]
def harville(p,k):
 a,b,c=triples(len(p))
 r=p[a]*p[b]/(1-p[a])*p[c]/(1-p[a]-p[b])
 assert abs(r.sum()-1)<1e-9
 return (p[0],r[(a==0)|(b==0)|((c==0)&(k==3))].sum(),
         r[(a<2)&(b<2)].sum(), r[((a<2).astype(int)+(b<2)+(c<2))==2].sum(),
         r[((a<3).astype(int)+(b<3)+(c<3))>=2].sum())
def pl(h,t):
 a,b={'SG':(-.2673,.7851),'SP':(-.2214,.5898),'CG':(-.513,.86),'CP':(-.6801,.6508),'T':(-.3068431171703623,.8356968201868522)}[t]
 return expit(a+b*math.log(h/(1-h)))

def analyse(c,mode):
 colonnes=['SG','GP','SP','CG','CP','T']
 compte={t:[] for t in colonnes}
 n=desaccord=0;poidsV6=0;dates=set()
 for x in c:
  ps=x['ps']; sg=x['div']['SG'];sp=x['div']['SP']; g=x['groupes']
  if x['jour']<48 or len(ps)<5 or not sg: continue
  if mode=='temps' and not all((p.get('coteRef') or 0)>0 and p.get('tRef') is not None and p['tRef']<=-10 for p in ps):continue
  w=np.array([x['poids'][k] for k in key])
  assert abs(w.sum()-1)<1e-9
  poidsV6+=int(np.max(abs(w-wv))<1e-8)
  ord0=sorted(range(len(ps)),key=lambda i:(-sum(x['x'][i]*w),str(ps[i]['num'])))
  ordv=sorted(range(len(ps)),key=lambda i:(-sum(x['x'][i]*wv),str(ps[i]['num'])))
  desaccord+=int(ord0[0]!=ordv[0])
  ordre=ord0 if mode in ('ancien','evenements') else ordv
  s=x['x'][ordre]@(w if mode in ('ancien','evenements') else wv)
  p=softmax(.0871*s)
  sel=[ps[i] for i in ordre[:3]];num=str(sel[0]['num'])
  cote=sel[0].get('coteRef'); connue=cote is not None and 0<cote<99
  k=3 if x['nInscrits']>=8 else 2
  assert x['nInscrits']>=4
  sg0,sp0,cg0,cp0,t0=harville(p,k)
  sg1=pl(sg0,'SG'); sp1=pl(sg0 if mode=='ancien' else sp0,'SP')
  seuils=[sg1>=.30 and (cote is not None if mode=='ancien' else connue) and cote<=8,
          (cote is not None and (sg1>=.30 if cote>8 else sp1>=.35)) if mode=='ancien' else ((connue and cote>8 and sg1>=.30) or sp1>=.35),
          sp1>=.50,pl(cg0,'CG')>=.35,pl(cg0 if mode=='ancien' else cp0,'CP')>=.45,pl(t0,'T')>=.4]
  r=[z['place'] or 999 for z in sel];m2=sum(t<=2 for t in r[:2]);m3=sum(t<=3 for t in r)
  ok=[r[0]==1,r[0]<=k,r[0]<=k,m2==2,all(t<=3 for t in r[:2]),m3>=2]
  if mode=='ancien':
   ok=[num==next(iter(sg)),(num==next(iter(sg)) if cote and cote>8 else num in sp),num in sp,
       all(z['num'] in sum(g[:2],[]) for z in sel[:2]),all(str(z['num']) in sp for z in sel[:2]),
       sum(z['num'] in sum(g[:3],[]) for z in sel)>=2]
  n+=1; dates.add(x['date'])
  for t,choix,y in zip(colonnes,seuils,ok):
   if not choix:continue
   if t in ('T','CP') and (len(g)<3 if mode=='ancien' else sum(map(len,g))<3):continue
   if t=='CG' and len(g)<2:continue
   mise=ret=None
   if t=='SG':mise=1;ret=sg.get(num,0)
   if t=='SP' and sp:mise=1;ret=sp.get(num,0)
   if t=='GP' and sp:
    mise=2;ret=sg.get(num,0)+sp.get(num,0)
    if mode=='ancien':mise=1;ret=(sg if cote>8 else sp).get(num,0)
   compte[t].append((x['date'],y,mise,ret))
 print(mode,'courses',n,'jours',len(dates),'premiers divergents',desaccord,'poids égaux au V6 initial',poidsV6)
 for t,v in compte.items():
  nb=sum(row[1] for row in v);fin=[(ret-mise,mise,d) for d,y,mise,ret in v if mise]
  print(t,nb,'/',len(v),'n financier',len(fin),'mise',sum(a[1] for a in fin),'net',round(sum(a[0] for a in fin),3) if fin else None,'ROI % et IC jours',
     (round(100*sum(a[0] for a in fin)/sum(a[1] for a in fin),3),inter([(x,y) for x,y,_ in fin],[d for _,_,d in fin]) if len(fin)>=30 else None) if fin else None)
 if mode=='ancien':assert [len(x) for x in compte.values()]==[248,246,21,9,0,469]

def compare_marche(train,test,parameters):
 # Intersection de champs complets sur la même course, cote de référence strictement antérieure ou égale à T-10.
 def strict(g):
  return [x for x in g if all(p.get('tRef') is not None and p['tRef']<=-10 and 0<(p.get('coteRef') or 0)<=999 for p in x['ps'])]
 def marche(g):
  x,y,m=donnees(g)
  s=np.zeros(y.shape)
  for i,t in enumerate(g):
   s[i,:len(t['ps'])]=-np.log([p['coteRef'] for p in t['ps']])
  return x,y,m,s
 def loss(y,p): return -(y*np.log(np.maximum(p,1e-300))).sum(axis=1)
 def prob(s,mask,beta):return softmax(np.where(mask,s*beta,-np.inf),axis=1)
 c0,c1=strict(train),strict(test)
 x0,y0,m0,s0=marche(c0)
 gamma=minimize_scalar(lambda g:loss(y0,prob(s0,m0,g)).mean(),bounds=(.00001,5),method='bounded',options={'xatol':1e-10}).x
 x,y,m,s=marche(c1)
 w,beta=parameters
 p=prob((x@w)*10,m,beta); pm=prob(s,m,gamma)
 dates=[t['date'] for t in c1]
 def ic_paire(v):
  days,idx=np.unique(dates,return_inverse=True)
  d=np.bincount(idx,weights=v);n=np.bincount(idx)
  choix=np.random.default_rng(20261214).integers(0,len(d),(2000,len(d)))
  return np.round(np.quantile(d[choix].sum(1)/n[choix].sum(1),[.025,.975]),7).tolist()
 print('Champs complets à T-10 ou avant, X0',len(c0),'X1',len(c1),'jours',len(set(dates)),'gamma X0',gamma)
 for nom,dist in [('V6',p),('marché γ ajusté sur X0',pm),('marché γ=1',prob(s,m,1.))]:
  assert np.max(abs(dist.sum(1)-1))<1e-12
  top=dist.argmax(1)
  print(nom,'logloss',loss(y,dist).mean(),'Brier multiclasse',np.square(y-dist).sum(1).mean(),
        'tête gagnante %',100*(y[np.arange(len(y)),top]>0).mean())
 for nom,delta in [('logloss',loss(y,p)-loss(y,pm)),('Brier', np.square(y-p).sum(1)-np.square(y-pm).sum(1))]:
  print('écart apparié V6 moins marché',nom,delta.mean(),'IC par jour',ic_paire(delta))

if __name__=='__main__':
 O=jeu('corpus');X0=jeu('corpus_x0');X1=jeu('corpus_x1')
 assert not {c['key'] for c in X0}&{c['key'] for c in X1}
 print('intersection O/X1',len({c['key'] for c in O}&{c['key'] for c in X1}))
 for mode in ('ancien','evenements','V6','temps'):analyse(O,mode)
 print('X0 vers X1');param=fit(X0,'X0');cross(X1,param); compare_marche(X0,X1,param)
 print('X1 vers X0');cross(X0,fit(X1,'X1'))
 fit(X0+X1,'reunis')
