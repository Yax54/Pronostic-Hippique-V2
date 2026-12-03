import json, statistics as st
from itertools import combinations

man=json.load(open('test/fixtures_corpus/manifest.json'))
courses=[]
for m in man:
    d=json.load(open('test/fixtures_corpus/'+m['participants_file']))
    rows=[]
    for p in ps if False else d['participants']:
        if p.get('statut')!='PARTANT': continue
        cote=(p.get('dernierRapportDirect') or {}).get('rapport')
        ref=(p.get('dernierRapportReference') or {}).get('rapport')
        rows.append({'num':p['numPmu'],'cote':cote,'ref':ref,'arr':p.get('ordreArrivee'),
                     'mus':p.get('musique'),'corde':p.get('placeCorde'),
                     'gains':(p.get('gainsParticipant') or {}).get('gainsCarriere'),
                     'gainsAn':(p.get('gainsParticipant') or {}).get('gainsAnneeEnCours'),
                     'red':p.get('reductionKilometrique'),'age':p.get('age'),
                     'nbC':p.get('nombreCourses'),'nbV':p.get('nombreVictoires'),
                     'nbP':p.get('nombrePlaces'),'def':p.get('deferre'),
                     'avis':p.get('avisEntraineur'),'poids':p.get('handicapDistance'),
                     'nom':p.get('nom'),'ent':p.get('entraineur'),'drv':p.get('driver'),
                     'temps':p.get('tempsObtenu')})
    if len(rows)>=5 and any(r['arr'] is not None for r in rows):
        courses.append({'key':m['key'],'disc':m['discipline'],'rows':rows,'n':len(rows)})

def spearman(x,y):
    n=len(x)
    if n<3: return None
    def rank(v):
        s=sorted(range(n),key=lambda i:v[i])
        r=[0]*n
        i=0
        while i<n:
            j=i
            while j+1<n and v[s[j+1]]==v[s[i]]: j+=1
            avg=(i+j)/2+1
            for k in range(i,j+1): r[s[k]]=avg
            i=j+1
        return r
    rx,ry=rank(x),rank(y)
    mx=sum(rx)/n; my=sum(ry)/n
    num=sum((rx[i]-mx)*(ry[i]-my) for i in range(n))
    dx=sum((rx[i]-mx)**2 for i in range(n))**0.5
    dy=sum((ry[i]-my)**2 for i in range(n))**0.5
    if dx==0 or dy==0: return None
    return num/(dx*dy)

# Corrélation intra-course (Spearman) entre signal et place d'arrivée
# Signe attendu : cote basse = bon ; gains haut = bon.
signaux = {
 'cote (bas=bon)':          (lambda r: r['cote'],  -1),
 'cote de référence (bas)': (lambda r: r['ref'],   -1),
 'gains carrière (haut)':   (lambda r: r['gains'], +1),
 'gains année (haut)':      (lambda r: r['gainsAn'],+1),
 'réduction km (bas=bon)':  (lambda r: r['red'],   -1),
 'nb victoires (haut)':     (lambda r: r['nbV'],   +1),
 'nb places (haut)':        (lambda r: r['nbP'],   +1),
 'nb courses (haut)':       (lambda r: r['nbC'],   +1),
 'âge':                     (lambda r: r['age'],    0),
 'poids (bas=bon)':         (lambda r: r['poids'], -1),
 'corde (bas=bon)':         (lambda r: r['corde'], -1),
}
print('=== CORRÉLATION INTRA-COURSE SIGNAL / RANG D\'ARRIVÉE (Spearman) ===')
print('   (signe orienté : positif = le signal va dans le sens de la performance)')
print(f"{'signal':28s} {'n cours':>8s} {'rho moy':>9s} {'médiane':>9s} {'rho>0':>7s}")
for nom,(f,sg) in signaux.items():
    rhos=[]
    for c in courses:
        pairs=[(f(r),r['arr']) for r in c['rows'] if f(r) is not None and r['arr'] is not None]
        if len(pairs)<5: continue
        if len(set(p[0] for p in pairs))<2: continue
        # rang d'arrivée : 1 = meilleur → on veut signal orienté
        rr=spearman([p[0] for p in pairs],[p[1] for p in pairs])
        if rr is None: continue
        rhos.append(-rr if sg>0 else rr if sg<0 else rr)
    if not rhos: print(f'{nom:28s} —'); continue
    pos=sum(1 for x in rhos if x>0)
    print(f'{nom:28s} {len(rhos):8d} {sum(rhos)/len(rhos):9.3f} {st.median(rhos):9.3f} {pos:4d}/{len(rhos)}')
