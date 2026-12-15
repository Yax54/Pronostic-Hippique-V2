#!/usr/bin/env python3
# 72_arb_a11_baseline.py — la même population, la référence "score/100 lu comme probabilité"
import json, math, sys
sys.path.insert(0, 'scripts')
from importlib import import_module
m71 = import_module('71_arb_a11_calibration')

d = json.load(open(m71.CORPUS))
ep = m71.courses_valides([c for c in d if c['jour'] >= m71.FRONTIERE])
app = m71.courses_valides([c for c in d if c['jour'] < m71.FRONTIERE])

def metriques_score(courses):
    n=0; ll=0.0; brier=0.0; s_g=0.0; s_top=0.0; top1=0; tr=[{'lo':i/10,'hi':(i+1)/10,'n':0,'sp':0.0,'g':0} for i in range(10)]
    for c in courses:
        ps=c['partants']; g=[p for p in ps if p.get('place')==1][0]['num']
        n+=1
        s_g += [p for p in ps if p['num']==g][0]['scoreIA']/100.0
        top=max(ps,key=lambda x:x['scoreIA'])
        if top['num']==g: top1+=1
        s_top += top['scoreIA']/100.0
        for p in ps:
            y=1.0 if p['num']==g else 0.0
            pi=p['scoreIA']/100.0
            ll -= y*math.log(max(pi,1e-15))
            brier += (pi-y)**2
            idx=min(int(pi*10),9)
            tr[idx]['n']+=1; tr[idx]['sp']+=pi; tr[idx]['g']+=int(y)
    nch=sum(t['n'] for t in tr)
    # ECE
    tot=0.0; w=0
    for t in tr:
        if t['n']<30: continue
        tot += t['n']*abs(t['sp']/t['n'] - t['g']/t['n']); w+=t['n']
    return dict(n=n,nch=nch,ll=ll/nch,brier=brier/nch,p_g=s_g/n,p_top=s_top/n,top1=top1/n,ece=tot/w if w else float('nan'),tr=tr)

def metriques_soft(courses,beta=0.0620):
    n=0; ll=0.0; brier=0.0; s_g=0.0; s_top=0.0; top1=0; tr=[{'lo':i/10,'hi':(i+1)/10,'n':0,'sp':0.0,'g':0} for i in range(10)]
    for c in courses:
        ps=c['partants']; g=[p for p in ps if p.get('place')==1][0]['num']
        bruts=m71.bruts_de(c); p=m71.softmax(bruts,beta)
        n+=1; s_g += p[g]
        top=max(ps,key=lambda x:x['scoreIA'])
        if top['num']==g: top1+=1
        s_top += p[top['num']]
        for pa in ps:
            y=1.0 if pa['num']==g else 0.0; pi=p[pa['num']]
            ll -= y*math.log(max(pi,1e-15)); brier += (pi-y)**2
            idx=min(int(pi*10),9); tr[idx]['n']+=1; tr[idx]['sp']+=pi; tr[idx]['g']+=int(y)
    nch=sum(t['n'] for t in tr)
    tot=0.0; w=0
    for t in tr:
        if t['n']<30: continue
        tot += t['n']*abs(t['sp']/t['n'] - t['g']/t['n']); w+=t['n']
    return dict(n=n,nch=nch,ll=ll/nch,brier=brier/nch,p_g=s_g/n,p_top=s_top/n,top1=top1/n,ece=tot/w if w else float('nan'),tr=tr)

for lab,pop in [('APPRENTISSAGE',app),('ÉPREUVE',ep)]:
    a=metriques_score(pop); b=metriques_soft(pop)
    print(f'═══ {lab} — même population, deux lectures ═══')
    print(f"courses {a['n']} · chevaux {a['nch']}")
    print(f"{'':34s} {'score/100':>12s} {'softmax 0,062':>14s}")
    print(f"{'log-loss (tous partants)':34s} {a['ll']:12.4f} {b['ll']:14.4f}")
    print(f"{'score de Brier':34s} {a['brier']:12.5f} {b['brier']:14.5f}")
    print(f"{'ECE (erreur de calibration)':34s} {a['ece']:12.4f} {b['ece']:14.4f}")
    print(f"{'p moyenne du GAGNANT':34s} {a['p_g']:12.4f} {b['p_g']:14.4f}")
    print(f"{'p moyenne du 1er SÉLECTIONNÉ':34s} {a['p_top']:12.4f} {b['p_top']:14.4f}")
    print(f"{'fréq. de victoire du 1er':34s} {a['top1']:12.4f} {b['top1']:14.4f}")
    print(f"{'écart p(1er) − fréq(1er)':34s} {a['p_top']-a['top1']:+12.4f} {b['p_top']-b['top1']:+14.4f}")
    print()
    print('  Fiabilité du score/100 (score lu comme probabilité) :')
    print('  tranche     | chevaux | p prédite | fréq. obs. | écart')
    for t in a['tr']:
        if t['n']==0: continue
        pm=t['sp']/t['n']; fo=t['g']/t['n']
        print(f"  [{t['lo']:.1f};{t['hi']:.1f}[  | {t['n']:7d} | {pm:9.4f} | {fo:10.4f} | {pm-fo:+8.4f}")
    print()
