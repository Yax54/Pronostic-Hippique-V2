import json, statistics as st, re
man=json.load(open('test/fixtures_corpus/manifest.json'))
C=[]
def perf_mus(mus):
    if not mus: return None
    m=re.match(r'^(\d+)[a-zA-Z]', mus)
    return int(m.group(1)) if m else None
for m in man:
    d=json.load(open('test/fixtures_corpus/'+m['participants_file']))
    rows=[]
    for p in d['participants']:
        if p.get('statut')!='PARTANT': continue
        g=p.get('gainsParticipant') or {}
        rows.append({'cote':(p.get('dernierRapportDirect') or {}).get('rapport'),
          'ref':(p.get('dernierRapportReference') or {}).get('rapport'),
          'arr':p.get('ordreArrivee'),'gainsAn':g.get('gainsAnneeEnCours'),
          'gainsC':g.get('gainsCarriere'),'mus1':perf_mus(p.get('musique')),
          'nbV':p.get('nombreVictoires'),'nbC':p.get('nombreCourses'),
          'nbP':p.get('nombrePlaces'),'avis':p.get('avisEntraineur'),
          'corde':p.get('placeCorde')})
    ok=sum(1 for r in rows if r['arr'] is not None)
    if len(rows)>=5 and ok>=4: C.append(rows)
print('courses retenues:',len(C))
def z(vals):
    vs=[v for v in vals if v is not None]
    if len(vs)<3: return {}
    mu=st.mean(vs); sd=st.pstdev(vs)
    if sd==0: return {}
    return {i:((v-mu)/sd) for i,v in enumerate(vals) if v is not None}
def eval_(extra=None,w=0.30):
    t1=t3=n=0
    for rows in C:
        zc=z([r['cote'] for r in rows])
        ze=z([extra(r) for r in rows]) if extra else {}
        s={}
        for i in range(len(rows)):
            if i not in zc: continue
            v=zc[i]
            if extra and i in ze: v=zc[i]-w*ze[i]
            s[i]=v
        pairs=[(v,rows[i]['arr']) for i,v in s.items() if rows[i]['arr'] is not None]
        if len(pairs)<4: continue
        pairs.sort(key=lambda p:p[0])
        n+=1
        if pairs[0][1]==1: t1+=1
        if pairs[0][1]<=3: t3+=1
    return t1,t3,n
a,b,n=eval_()
print(f'BASE cote seule          top1 {100*a/n:5.1f}%  top3 {100*b/n:5.1f}%  (n={n})')
sigs={'gains carriere':lambda r:r['gainsC'],'gains annee':lambda r:r['gainsAn'],
 'derniere perf musique':lambda r:(-r['mus1'] if r['mus1'] else None),
 'nb victoires':lambda r:r['nbV'],'nb places':lambda r:r['nbP'],
 'taux victoire V/C':lambda r:(r['nbV']/r['nbC'] if r['nbC'] else None),
 'cote de reference':lambda r:(-r['ref'] if r['ref'] else None),
 'avis entraineur':lambda r:(1 if r['avis']=='POSITIF' else 0 if r['avis'] else None),
 'corde':lambda r:(-r['corde'] if r['corde'] is not None else None)}
print('\nAPPORT MARGINAL au-dela de la cote (w=0.30) :')
for k,f in sigs.items():
    aa,bb,mm=eval_(f)
    if mm==0: continue
    print(f'  {k:22s} top1 {100*aa/mm:5.1f}% (base {100*a/n:.1f})  top3 {100*bb/mm:5.1f}% (base {100*b/n:.1f})')
print('\nSENSIBILITE w (cote + gains annee) :')
for w in [0,0.1,0.2,0.3,0.5,0.8,1.2]:
    aa,bb,mm=eval_(sigs['gains annee'],w)
    print(f'  w={w:.1f}  top1 {100*aa/mm:5.1f}%  top3 {100*bb/mm:5.1f}%')
