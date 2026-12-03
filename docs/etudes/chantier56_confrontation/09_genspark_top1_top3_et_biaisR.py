import json, statistics as st
man=json.load(open('test/fixtures_corpus/manifest.json'))
C=[]
for m in man:
    d=json.load(open('test/fixtures_corpus/'+m['participants_file']))
    rows=[]
    for p in d['participants']:
        if p.get('statut')!='PARTANT': continue
        rows.append({'num':p['numPmu'],
          'cote':(p.get('dernierRapportDirect') or {}).get('rapport'),
          'ref':(p.get('dernierRapportReference') or {}).get('rapport'),
          'arr':p.get('ordreArrivee'),
          'gainsAn':(p.get('gainsParticipant') or {}).get('gainsAnneeEnCours'),
          'mus':p.get('musique')})
    if len(rows)>=5 and any(r['arr'] is not None for r in rows) and sum(1 for r in rows if r['arr'] is not None)>=3:
        C.append(rows)

def top1(sel):
    ok=0; ok3=0; n=0
    for rows in C:
        r2=[r for r in rows if r['arr'] is not None and sel(r)[0] is not None]
        if len(r2)<4: n+=1; continue
        srt=sorted(r2,key=lambda r: sel(r)[0])
        if srt[0]['arr']==1: ok+=1
        if srt[0]['arr']<=3: ok3+=1
        n+=1
    return ok,n,ok3

tests={
 'cote seule (bas=bon)': lambda r:(r['cote'],),
 'cote de reference seule': lambda r:(r['ref'],),
 'gains annee (haut=bon)': lambda r:(-(r['gainsAn'] or 0),),
 'cote + ref moyenne': lambda r:((r['cote'] is not None and r['ref'] is not None) and ((r['cote']+r['ref'])/2) or None,),
}
print('=== DISCRIMINATION TOP-1 / TOP-3 (courses avec >=4 arrivées) ===')
print(f"{'selection':30s} {'n':>4s} {'top1%':>7s} {'top3%':>7s}")
for k,f in tests.items():
    try:
        ok,n,ok3=top1(f)
        print(f'{k:30s} {n:4d} {100*ok/max(n,1):6.1f}% {100*ok3/max(n,1):6.1f}%')
    except Exception as e: print(k,'ERR',e)

# Biais du critère R : écart cote/ref disponible sur 100% ?
print()
print('=== BIAIS DU CRITÈRE R ===')
ecarts=[]; dispo=0; tot=0
for rows in C:
    for r in rows:
        tot+=1
        if r['cote'] and r['ref']:
            dispo+=1
            ecarts.append((r['cote']-r['ref'])/r['ref']*100)
print(f'participations: {tot} | cote ET ref disponibles: {dispo} ({100*dispo/tot:.1f}%)')
print(f'écart relatif (%) : moyenne {st.mean(ecarts):+.2f} | médiane {st.median(ecarts):+.2f} | écart-type {st.pstdev(ecarts):.2f}')
print(f'|écart| >= 10% : {sum(1 for e in ecarts if abs(e)>=10)} / {len(ecarts)}')
print(f'|écart| >= 20% : {sum(1 for e in ecarts if abs(e)>=20)} / {len(ecarts)}')
print(f'|écart| == 0   : {sum(1 for e in ecarts if e==0)} / {len(ecarts)}')
