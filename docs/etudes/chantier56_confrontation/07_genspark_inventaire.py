import json, statistics as st
man=json.load(open('test/fixtures_corpus/manifest.json'))
courses=[]
for m in man:
    d=json.load(open('test/fixtures_corpus/'+m['participants_file']))
    ps=d['participants']
    rows=[]
    for p in ps:
        if p.get('statut')!='PARTANT': continue
        cote=None
        if p.get('dernierRapportDirect'): cote=p['dernierRapportDirect'].get('rapport')
        ref=None
        if p.get('dernierRapportReference'): ref=p['dernierRapportReference'].get('rapport')
        rows.append({'num':p['numPmu'],'cote':cote,'ref':ref,'arr':p.get('ordreArrivee'),
                     'mus':p.get('musique'),'corde':p.get('placeCorde'),
                     'gains':(p.get('gainsParticipant') or {}).get('gainsCarriere'),
                     'red':p.get('reductionKilometrique'),'age':p.get('age'),
                     'nbC':p.get('nombreCourses'),'nbV':p.get('nombreVictoires'),
                     'nbP':p.get('nombrePlaces'),'def':p.get('deferre'),
                     'avis':p.get('avisEntraineur'),'oeil':p.get('oeilleres'),
                     'poids':p.get('handicapDistance'),'sexe':p.get('sexe'),
                     'nom':p.get('nom'),'ent':p.get('entraineur'),'drv':p.get('driver')})
    if len(rows)>=5:
        courses.append({'key':m['key'],'disc':m['discipline'],'dist':m['distance'],
                        'hippo':m['hippodrome'],'rows':rows,'n':len(rows)})
print('courses exploitables (>=5 partants):',len(courses))
print('participations:',sum(c['n'] for c in courses))
# répartition des arrivées disponibles
avec=[c for c in courses if any(r['arr'] is not None for r in c['rows'])]
print('courses avec arrivee:',len(avec))
