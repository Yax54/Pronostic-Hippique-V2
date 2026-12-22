"""Depuis la racine du projet, argument = répertoire privé recherche_math.
Rejeu indépendant. N'écrit aucun paramètre en production."""
from validation_d4_appariee import jeu, donnees, fit, key, wv, w0, inter
import numpy as np
from scipy.special import softmax
import re, math
from collections import Counter
import datetime

a,b=jeu('corpus_x0'),jeu('corpus_x1')
def date(c):return datetime.datetime.strptime(c['date'],'%d%m%Y')
assert max(map(date,a))<min(map(date,b))
assert len(set(t['key'] for t in a+b))==len(a+b)
w,beta=fit(a,'X0')
def contraste(x,y,m,c):
 return -(y*np.log(np.maximum(softmax(np.where(m,x@c,-np.inf),axis=1),1e-300))).sum(axis=1)
X,Y,M=donnees(b)
ll=contraste(X,Y,M,10*beta*w)
def comparer(n,v):
 delta=v-ll
 ci=inter([(z,1.) for z in delta],[r['date'] for r in b])
 print(n,'perte log',round(v.mean(),8),'delta',round(delta.mean(),8),'IC95 jours approx.',np.asarray(ci)/100)
def pred(v):
 return softmax(np.where(M,X@(10*.0871*v),-np.inf),axis=1)
u,v=pred(w0),pred(wv)
print('X1 changement premier, départ défaut vs initial V6, départs comparés sans réapprentissage',int((u.argmax(1)!=v.argmax(1)).sum()),'/',len(b))
print('X1 pertes descriptives départ brut projeté puis initial V6',contraste(X,Y,M,.871*w0).mean(),contraste(X,Y,M,.871*wv).mean())
def val(c,record,unite_fausse=False):
 g=re.fullmatch(r'''(\d+)'(\d{2})(?:["']?(\d))?''',record)
 if not g:return 50.,None
 sec=60*int(g[1])+int(g[2])+int(g[3] or 0)/10
 speed=(1000 if unite_fausse else c['distance'])/sec
 s=85 if speed>=12 else 70 if speed>=10.5 else 55 if speed>=9 else 40
 cat=c['categorie'].lower()
 if 'handicap' in cat:s*=.92
 elif 'reclam' in cat or 'claim' in cat:s*=.88
 elif any(t in cat for t in ('condition','listed','groupe','group')) and s>=70:s*=1.06
 return s,speed
counts=Counter()
zz=X.copy()
for i,c in enumerate(a+b):
 for j,p in enumerate(c['ps']):
  r=p['record']
  if r:counts['renseigné']+=1
  s,speed=val(c,r)
  faux,_=val(c,r,True)
  if speed:
   counts['chronos']+=1
   counts['palier supérieur']+=speed>=12
   counts['accord temps total']+=abs(s-p['crit']['discipline'])<1e-7
   counts['accord hypothèse 1000m']+=abs(faux-p['crit']['discipline'])<1e-7
  if i>=len(a):zz[i-len(a),j,key.index('discipline')]=faux/10
  cote=p['coteRef']
  if cote is not None and cote>=99:counts['coteRef>=99']+=1
  if cote==99:counts['coteRef==99']+=1
print('Qualité des données',dict(counts))
print('2100m à 75s/km',2100/(2.1*75),'m/s')
comparer('Hypothèse 1000/chrono, poids et beta X0 fixes',contraste(zz,Y,M,10*beta*w))
zz=X.copy();zz[:,:,key.index('discipline')]=5
comparer('Discipline neutralisée, poids et beta X0 fixes',contraste(zz,Y,M,10*beta*w))
# Aucune décision basée sur le futur. Aucun réajustement des références sur X1.
p=softmax(np.where(M,X@(10*beta*w),-np.inf),axis=1)
top=p.argmax(axis=1)
ok=Y[np.arange(len(b)),top]
unit=~np.array([t['exAequoTete'] for t in b])
probas=p.max(axis=1)[unit]
obs=ok[unit]
dates=np.array([date(c) for c in b])[unit]
def comparer_seuils(nom,idx):
 n=idx.sum()
 dif=abs((probas-obs)[idx].mean())
 a=.9/math.sqrt(n);d=2*a
 print(nom,n,'écart points',round(100*dif,5),'seuils pts',round(100*a,5),round(100*d,5),'déclenchements',dif>a,dif>d)
comparer_seuils('toute la validation chronologique',unit[unit])
comparer_seuils('après la médiane des dates',dates>=sorted(set(dates))[len(set(dates))//2])
for n in [600,1200,2000]:
 print('n',n,'bornes',.9/math.sqrt(n),1.8/math.sqrt(n),'probabilités théoriques hors seuil avec ET 0.45/sqrt(n)',math.erfc(2/math.sqrt(2)),math.erfc(4/math.sqrt(2)))
rng=np.random.default_rng(20261222)
# Sous modèle bien calibré, victoires indépendantes conditionnelles.
sim=[]
for _ in range(100):
 s=rng.integers(0,len(probas),size=(200,1200))
 a=probas[s]
 sim.extend(abs((a-(rng.random(a.shape)<a)).mean(axis=1)))
print('20 000 simulations à n=1200, quantile 95% et franchissements',np.quantile(sim,.95),sum(np.array(sim)>.9/math.sqrt(1200)),sum(np.array(sim)>1.8/math.sqrt(1200)))
# Même score, beta réestimé sur la première moitié de X1, décision limitée à la seconde.
from scipy.optimize import minimize_scalar
c=[t for t in b if not t['exAequoTete']]
X,Y,M=donnees(c)
rupt=sorted(set(dates))[len(set(dates))//2]
before=dates<rupt
candidate=minimize_scalar(lambda t:contraste(X[before],Y[before],M[before],10*t*w).mean(),bounds=(1e-6,1),method='bounded').x
delta=(contraste(X,Y,M,10*beta*w)-contraste(X,Y,M,10*candidate*w))[~before]
jours,ind=np.unique(dates[~before],return_inverse=True)
residus=np.bincount(ind,weights=delta-delta.mean())
et=(len(jours)/(len(jours)-1)*(residus@residus))**.5/len(delta)
print('Ajustement / contrôle, rupture',before.sum(),len(delta),rupt,'jours',len(jours),'beta candidat',candidate,'gain perte log',delta.mean(),'2ET regroupés par jour',2*et,'amélioration démontrée',delta.mean()>2*et)
