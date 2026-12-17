# ═══════════════════════════════════════════════════════════════════════════
#  CONSIGNE H / §3 — LEVÉE DE L'INDISPONIBILITÉ DÉCLARÉE À TORT
#
#  ── CE QUI ÉTAIT ÉCRIT, ET CE QUI EST MESURÉ  ─────────────────────────────
#
#  `valid_d4_seuils.py` déclarait Couplé Gagnant et Tiercé « NON MESURABLES »
#  au motif que « le corpus ne conserve aucun ordre d'arrivée (div = SG + SP
#  seulement) ».
#
#  [MESURÉ] Cette conclusion portait sur `jeu.json` SEUL et ignorait
#  `recherche_math/corpus/arrivees.json`, qui porte
#  `ordreArrivee: [[1er], [2e], [3e], …]` (groupes, ex aequo explicites).
#
#      jointure par `key`        : 2 534 / 2 534 courses du jeu de mesure
#      profondeur minimale       : 2
#      ordre ≥ 2 (Couplé Gagnant): 2 534 / 2 534
#      ordre ≥ 3 (Tiercé)        : 2 533 / 2 534
#      numéro absent du champ    : 0
#
#  L'indisponibilité était donc FAUSSE. Ce script ne collecte rien de nouveau :
#  il refait EXACTEMENT la même validation chronologique, avec la donnée qui
#  existait déjà.
#
#  ── CE QUI N'EST PAS CHANGÉ (protections) ─────────────────────────────────
#
#   · même coupe chronologique au jour 48 ;
#   · même grandeur décisionnelle : score brut V6, Σw = 1, β = 0,0871 ;
#   · mêmes sept recalages Platt livrés ;
#   · mêmes seuils D4 verbatim (30/30/35/50/35/45/40 %) ;
#   · la convention de réussite du Tiercé reste CELLE DE L'APPLICATION
#     (`tierce_critere` = « au moins 2 des 3 premiers »), elle n'est pas
#     redéfinie ici pour faire monter le chiffre ;
#   · le Couplé Gagnant exige les DEUX joués parmi les DEUX premiers — sans
#     ordre, ce qui est la définition PMU du Couplé Gagnant.
#
#  ── HONNÊTETÉ SUR LE RENDEMENT ────────────────────────────────────────────
#
#  `arrivees.json` ne porte AUCUN rapport. Le rendement du Couplé Gagnant et
#  du Tiercé est donc déclaré NON MESURABLE, jamais estimé ni mis à 0.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import os
from itertools import permutations

CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
ARRIVEES = '/home/user/recherche_math/corpus/arrivees.json'
BETA = 0.0871
COUPE = 48

PLATT = {
    'simple_gagnant': (-0.2673, 0.7851),
    'simple_place_gp': (-0.2214, 0.5898),
    'couple_gagnant': (-0.5130, 0.8600),
    'couple_place': (-0.6801, 0.6508),
    'tierce_critere': (-0.3068431171703623, 0.8356968201868522),
}

SEUILS = {
    'Simple Gagnant': 0.30,
    'Gagnant+Place': 0.30,
    'Simple Place': 0.50,
    'Couple Gagnant': 0.35,
    'Couple Place': 0.45,
    'Tierce': 0.40,
}


def sigmoide(x):
    if x >= 0:
        return 1.0 / (1.0 + math.exp(-x))
    z = math.exp(x)
    return z / (1.0 + z)


def logit(p):
    p = min(max(p, 1e-15), 1.0 - 1e-15)
    return math.log(p / (1.0 - p))


def platt(h, evenement):
    ordonnee, pente = PLATT[evenement]
    return sigmoide(pente * logit(h) + ordonnee)


def softmax(scores, beta):
    m = max(scores.values())
    e = {k: math.exp(beta * (v - m)) for k, v in scores.items()}
    total = sum(e.values())
    return {k: v / total for k, v in e.items()}


def prob_partielle(p, joues, nb_premieres, minimum_requis):
    total = 0.0
    for perm in permutations(list(p.keys()), nb_premieres):
        q = dict(p)
        prob = 1.0
        for n in perm:
            s = sum(q.values())
            if s <= 0.0:
                prob = 0.0
                break
            prob *= q[n] / s
            del q[n]
        if prob == 0.0:
            continue
        if sum(1 for n in perm if n in joues) >= minimum_requis:
            total += prob
    return total


def gagnant_exaequo(groupe, joues):
    """Un groupe d'ex aequo contient-il un des numéros joués ?"""
    return any(n in joues for n in groupe)


def mesurer(courses, arrivees):
    app = [c for c in courses if c['jour'] < COUPE]
    eva = [c for c in courses if c['jour'] >= COUPE]
    resultat = {}
    for nom, selection, ignorer in (
            ('apprentissage', app, True), ('evaluation', eva, False)):
        stats = {t: {'decisions': 0, 'reussites': 0, 'mise': 0.0, 'retour': 0.0}
                 for t in SEUILS}
        exclus = 0
        sansArrivee = 0
        for c in selection:
            partants = c['partants']
            if len(partants) < 5:
                continue
            poids = c['poids']
            if abs(sum(poids.values()) - 1.0) > 1e-9:
                exclus += 1
                continue
            a = arrivees.get(c['key'])
            o = (a or {}).get('ordreArrivee') or []

            scores = {}
            for p in partants:
                s = 0.0
                for k, wk in poids.items():
                    s += p['crit'].get(k, 50.0) * wk
                scores[str(p['num'])] = s
            dist = softmax(scores, BETA)
            ordre = sorted(dist.items(), key=lambda kv: (-kv[1], kv[0]))
            top1 = ordre[0][0]
            top2 = [ordre[0][0], ordre[1][0]]
            top3 = [ordre[0][0], ordre[1][0], ordre[2][0]]

            div = c.get('div') or {}
            sg = div.get('SG') or {}
            sp = div.get('SP') or {}
            if not sg:
                continue
            gagnant = list(sg.keys())[0]
            places = set(sp.keys())

            # ── Couplé Gagnant : les DEUX joués parmi les DEUX premiers ────
            if len(o) >= 2:
                premiers2 = set(str(x) for x in o[0]) | set(str(x) for x in o[1])
                if len(o[0]) == 1 and len(o[1]) == 1:
                    gagne_cg = set(top2) == premiers2
                else:
                    gagne_cg = set(top2).issubset(premiers2)
                p_cg = prob_partielle(dist, set(top2), 2, 2)
                stats['Couple Gagnant']['decisions'] += 1
                if platt(p_cg, 'couple_gagnant') >= SEUILS['Couple Gagnant']:
                    stats['Couple Gagnant']['mise'] += 1.0
                    if gagne_cg:
                        stats['Couple Gagnant']['reussites'] += 1
            else:
                sansArrivee += 1

            # ── Tiercé : convention de l'APPLICATION (≥ 2 des 3 premiers) ──
            if len(o) >= 3:
                prem3 = []
                for g in o[:3]:
                    prem3.extend(str(x) for x in g)
                nb = sum(1 for t in top3 if t in prem3)
                p_t3 = prob_partielle(dist, set(top3), 3, 2)
                stats['Tierce']['decisions'] += 1
                if platt(p_t3, 'tierce_critere') >= SEUILS['Tierce']:
                    stats['Tierce']['mise'] += 1.0
                    if nb >= 2:
                        stats['Tierce']['reussites'] += 1

            # ── Les quatre déjà mesurés, INCHANGÉS ────────────────────────
            cote = None
            for p in partants:
                if str(p['num']) == top1:
                    cote = p.get('coteRef')
                    break
            if cote is not None:
                stats['Simple Gagnant']['decisions'] += 1
                if platt(dist[top1], 'simple_gagnant') >= SEUILS['Simple Gagnant'] \
                        and cote <= 8.0:
                    stats['Simple Gagnant']['mise'] += 1.0
                    if top1 == gagnant:
                        stats['Simple Gagnant']['reussites'] += 1
                        stats['Simple Gagnant']['retour'] += sg.get(top1, 0.0)

                p_sg = platt(dist[top1], 'simple_gagnant')
                p_sp = platt(dist[top1], 'simple_place_gp')
                decide = (p_sg >= 0.30) if cote > 8.0 else (p_sp >= 0.35)
                stats['Gagnant+Place']['decisions'] += 1
                if decide:
                    stats['Gagnant+Place']['mise'] += 1.0
                    if cote > 8.0:
                        if top1 == gagnant:
                            stats['Gagnant+Place']['reussites'] += 1
                            stats['Gagnant+Place']['retour'] += sg.get(top1, 0.0)
                    else:
                        if top1 in places:
                            stats['Gagnant+Place']['reussites'] += 1
                            stats['Gagnant+Place']['retour'] += sp.get(top1, 0.0)

            stats['Simple Place']['decisions'] += 1
            if platt(dist[top1], 'simple_place_gp') >= SEUILS['Simple Place']:
                stats['Simple Place']['mise'] += 1.0
                if top1 in places:
                    stats['Simple Place']['reussites'] += 1
                    stats['Simple Place']['retour'] += sp.get(top1, 0.0)

            p_cp = prob_partielle(dist, set(top2), 2, 2)
            stats['Couple Place']['decisions'] += 1
            if platt(p_cp, 'couple_place') >= SEUILS['Couple Place']:
                stats['Couple Place']['mise'] += 1.0
                if len(places) >= 2 and all(t in places for t in top2):
                    stats['Couple Place']['reussites'] += 1
        resultat[nom] = (stats, exclus, sansArrivee)
    return resultat


def main():
    courses = json.load(open(CORPUS))
    arrivees = json.load(open(ARRIVEES))
    jointes = sum(1 for c in courses if c['key'] in arrivees)
    prof = [len((arrivees.get(c['key']) or {}).get('ordreArrivee') or [])
            for c in courses]
    n2 = sum(1 for d in prof if d >= 2)
    n3 = sum(1 for d in prof if d >= 3)

    print('=' * 74)
    print('CONSIGNE H / §3 — VALIDATION CHRONOLOGIQUE COMPLETE DES SEPT SEUILS D4')
    print('=' * 74)
    print(f"corpus              : {len(courses)} courses")
    print(f"jointure arrivees   : {jointes} / {len(courses)}")
    print(f"profondeur min/max  : {min(prof)} / {max(prof)}")
    print(f"ordre >= 2 (CG)     : {n2}")
    print(f"ordre >= 3 (Tierce) : {n3}")
    print(f"coupe chrono        : jour {COUPE}")
    print(f"grandeur            : score brut V6 = Somme w.note, Somme w = 1")
    print(f"beta                : {BETA}")
    print()
    resultat = mesurer(courses, arrivees)
    for bloc in ('apprentissage', 'evaluation'):
        stats, exclus, sans = resultat[bloc]
        print(f"-- bloc {bloc} (poids non conformes exclus : {exclus} ; "
              f"CG sans ordre >= 2 : {sans}) --")
        for typePari, s in stats.items():
            if s['mise'] <= 0:
                print(f"   {typePari:16s} aucune decision  (n={s['decisions']})")
                continue
            taux = 100.0 * s['reussites'] / s['mise']
            if s['retour'] > 0.0:
                rend = 100.0 * s['retour'] / s['mise']
                print(f"   {typePari:16s} decisions={int(s['mise']):4d}  "
                      f"reussite={taux:5.1f}%  rendement={rend:6.1f}%")
            else:
                print(f"   {typePari:16s} decisions={int(s['mise']):4d}  "
                      f"reussite={taux:5.1f}%  rendement=non mesurable "
                      f"(aucun rapport dans corpus/arrivees.json)")
        print()


main()
