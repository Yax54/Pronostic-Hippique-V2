import json,zipfile,sys,numpy as np
from datetime import datetime,timezone
from scipy.optimize import minimize
from scipy.special import logsumexp
from scipy.stats import rankdata
z=zipfile.ZipFile(sys.argv[1]); root=z.namelist()[0].split('/')[0]+'/test/fixtures_corpus/'
def load(n):return json.loads(z.read(root+n))
features=['mouvement_log','forme_historique','distance_historique','hippodrome_historique','age','corde','repos_historique']
races=[]
for m in load('manifest.json'):
 p=[x for x in load(m['participants_file'])['participants'] if x.get('statut')=='PARTANT']; win=[i for i,x in enumerate(p) if x.get('ordreArrivee')==1]
 if len(win)!=1:continue
 try:
  a,b=[np.array([float(x[k]['rapport']) for x in p]) for k in ('dernierRapportReference','dernierRapportDirect')]
  if not np.all(np.isfinite(a)&(a>0)&np.isfinite(b)&(b>0)):continue
 except (KeyError,ValueError,TypeError):continue
 date=datetime.strptime(m['date'],'%d%m%Y').replace(tzinfo=timezone.utc); cutoff=date.timestamp()*1000-86400000 # conservative: strictly before previous UTC midnight
 hist={x['numPmu']:x.get('coursesCourues',[]) for x in load(m['perfdet_file'])['participants']}
 rows=[]
 for i,x in enumerate(p):
  h=[]
  for c in hist.get(x['numPmu'],[]):
   if not isinstance(c.get('date'),(int,float)) or c['date']>=cutoff:continue
   me=next((v for v in c.get('participants',[]) if v.get('itsHim')),None)
   if not me:continue
   n=c.get('nbParticipants') or len(c['participants']); place=me.get('place',{}).get('place'); score=1-(place-1)/max(1,n-1) if isinstance(place,int) and place>0 else 0
   h.append((c,score))
  h.sort(key=lambda t:t[0]['date'],reverse=True)
  def avg(hh):return np.mean([s for c,s in hh]) if hh else np.nan
  rows.append([np.log(a[i]/b[i]),avg(h[:5]),avg([(c,s) for c,s in h if abs((c.get('distance') or 0)-m['distance'])<=300]),avg([(c,s) for c,s in h if c.get('hippodrome')==m['hippodrome']]),x.get('age',np.nan),x.get('placeCorde',np.nan),np.log1p((date.timestamp()*1000-h[0][0]['date'])/86400000) if h else np.nan])
 X=np.array(rows,float)
 for j in range(1,X.shape[1]):
  col=X[:,j]; ok=np.isfinite(col); col[~ok]=np.median(col[ok]) if ok.any() else 0; X[:,j]=(col-col.mean())/(col.std() or 1)
 X[:,0]-=X[:,0].mean()
 races.append((m['date'], -np.log(a),X,win[0]))
# conditional logit, fixed reference market offset, ridge regularization on additional features.
def fit(rs,cols,lam=4):
 def objective(w):
  return sum(logsumexp(a+X[:,cols]@w)-(a+X[:,cols]@w)[i] for d,a,X,i in rs)+lam/2*np.dot(w,w)
 return minimize(objective,np.zeros(len(cols)),method='BFGS').x
def metrics(a,i):
 rank=int(np.where(np.argsort(-a,kind='stable')==i)[0][0])+1
 return np.array([logsumexp(a)-a[i],rank==1,rank<=3,rank],float)
def cv(cols):
 out=[]; ws=[]
 for d in sorted({r[0] for r in races}):
  train=[r for r in races if r[0]!=d]; val=[r for r in races if r[0]==d]; w=fit(train,cols); ws.append(w)
  out.extend(metrics(a+X[:,cols]@w,i) for _,a,X,i in val)
 return np.array(out).mean(0),np.array(ws)
base=np.mean([metrics(a,i) for _,a,X,i in races],axis=0); print('n',len(races),'base',base)
for j,f in enumerate(features):
 v,w=cv([j]); print(f,'CV',np.round(v,4),'w folds',np.round(w.ravel(),3),'full',np.round(fit(races,[j]),3))
for cols in [[0,1,2,3,4,5,6],[1,2,3,4,5,6],[0,1]]:
 v,w=cv(cols); print('joint',cols,'CV',np.round(v,4),'w folds',np.round(w,3),'full',np.round(fit(races,cols),3))
