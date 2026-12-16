# ═══════════════════════════════════════════════════════════════════════════
#  §4 — VALIDATION CHRONOLOGIQUE DES SEUILS D4 SUR LE CORPUS RÉEL
#
#  ── CE QUE CE SCRIPT EST, ET CE QU'IL N'EST PAS ────────────────────────────
#
#  Ce n'est PAS une nouvelle étude mathématique. C'est la validation exigée par
#  la condition d'activation écrite dans `seuils_decisionnels_d4.dart` :
#
#      « Ce basculement doit être accompagné d'une validation prospective sur
#        corpus réel. »
#
#  On mesure donc ce que produisent les décisions D4 lorsque la grandeur
#  décisionnelle est, comme arbitré au §2, le SCORE BRUT V6 (poids projetés,
#  Σw = 1) avec β = 0,0871.
#
#  ── PROTOCOLE ─────────────────────────────────────────────────────────────
#
#  · séparation CHRONOLOGIQUE par `jour`, jamais aléatoire (jour 48, la même
#    frontière que §8.2 / g45 — on réutilise la découpe existante) ;
#  · les poids employés sont ceux de LA COURSE (`c['poids']`), donc ceux
#    disponibles à l'instant considéré : aucun recalcul rétroactif ;
#  · une course dont les poids ne somment pas à 1 est EXCLUE, jamais corrigée :
#    ce n'est pas la configuration V6.
#
#  ── CE QUE LE CORPUS PERMET DE MESURER, ET CE QU'IL NE PERMET PAS ─────────
#
#  [MESURÉ] structure de `recherche_math/corpus/extraits/jeu.json` :
#    2 534 courses, jours 0..71, 72 dates distinctes ;
#    `div` ne contient que DEUX clés : `SG` (un gagnant) et `SP` (2 à 4
#    placés) ; AUCUN ordre d'arrivée complet n'est conservé.
#
#  CONSÉQUENCE, ET ELLE EST DIRIMANTE :
#    · Simple Gagnant .......... MESURABLE (le gagnant SG est connu) ;
#    · Simple Placé ............ MESURABLE (l'ensemble des placés SP est connu) ;
#    · Gagnant+Placé ........... MESURABLE (dérivé des deux précédents) ;
#    · Couplé Gagnant .......... NON MESURABLE — exige le gagnant ET le 2ᵉ
#                                de l'arrivée, que ce corpus ne porte pas ;
#    · Couplé Placé ............ MESURABLE PARTIELLEMENT (les deux joués
#                                doivent figurer parmi les SP, ce qui est
#                                exact au sens du paiement) ;
#    · Tiercé .................. NON MESURABLE — exige l'ordre des 3 premiers.
#
#  ⚠️ Une version antérieure de ce script comptait le Tiercé « gagné » quand
#     les trois joués figuraient dans les SP : c'est FAUX au sens de l'ordre,
#     et le taux de 4,2 % qu'elle produisait ne mesurait rien. Ce comptage a
#     été RETIRÉ, pas ajusté. On ne présente pas un chiffre invalide.
# ═══════════════════════════════════════════════════════════════════════════
import json
import math
import os

RACINE = os.path.dirname(os.path.abspath(__file__))
CORPUS = '/home/user/recherche_math/corpus/extraits/jeu.json'
BETA = 0.0871
COUPE = 48

# Sept recalages Platt LIVRÉS (§8.2), convention Dart :
#   sigmoide(pente * logit(p) + ordonnee).
PLATT = {
    'simple_gagnant': (-0.2673, 0.7851),
    'simple_place_gp': (-0.2214, 0.5898),
    'couple_gagnant': (-0.5130, 0.8600),
    'couple_place': (-0.6801, 0.6508),
    'tierce_critere': (-0.3068431171703623, 0.8356968201868522),
}

# Seuils D4, verbatim de la consigne.
SEUILS = {
    'Simple Gagnant': 0.30,
    'Gagnant+Place': 0.30,
    'Simple Place': 0.50,
    'Couple Place': 0.45,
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
    """N4 : P(au moins `minimum_requis` des `joues` parmi les `nb_premieres`).

    Énumération EXACTE par les probabilités d'ordre de Harville, sans limite
    arbitraire de permutations.
    """
    from itertools import permutations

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


def charger():
    return json.load(open(CORPUS))


def mesurer(courses):
    app = [c for c in courses if c['jour'] < COUPE]
    eva = [c for c in courses if c['jour'] >= COUPE]
    resultat = {}
    for nom, selection in (('apprentissage', app), ('evaluation', eva)):
        stats = {t: {'decisions': 0, 'reussites': 0, 'mise': 0.0, 'retour': 0.0}
                 for t in SEUILS}
        effectifExclu = 0
        for c in selection:
            partants = c['partants']
            if len(partants) < 5:
                continue
            poids = c['poids']
            if abs(sum(poids.values()) - 1.0) > 1e-9:
                effectifExclu += 1
                continue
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
            div = c.get('div') or {}
            sg = div.get('SG') or {}
            sp = div.get('SP') or {}
            if not sg:
                continue
            gagnant = list(sg.keys())[0]
            places = set(sp.keys())

            # ── Simple Gagnant : P_SG ≥ 30 % ET cote ≤ 8 ──────────────────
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

            # ── Gagnant+Placé : P_SG ≥ 30 % et cote > 8, sinon P_SP ≥ 35 % ─
            if cote is not None:
                p_sg = platt(dist[top1], 'simple_gagnant')
                p_sp = platt(dist[top1], 'simple_place_gp')
                if cote > 8.0:
                    decide = p_sg >= 0.30
                else:
                    decide = p_sp >= 0.35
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

            # ── Simple Placé : P_SP ≥ 50 % ───────────────────────────────
            stats['Simple Place']['decisions'] += 1
            if platt(dist[top1], 'simple_place_gp') >= SEUILS['Simple Place']:
                stats['Simple Place']['mise'] += 1.0
                if top1 in places:
                    stats['Simple Place']['reussites'] += 1
                    stats['Simple Place']['retour'] += sp.get(top1, 0.0)

            # ── Couplé Placé : P_CP ≥ 45 % ───────────────────────────────
            #    Mesurable : les deux joués doivent figurer parmi les placés,
            #    ce qui est exactement la condition de paiement d'un Couplé
            #    Placé. Le RAPPORT n'est pas dans ce corpus : le rendement
            #    n'est donc pas calculé, seule la réussite l'est.
            p_cp = prob_partielle(dist, set(top2), 2, 2)
            stats['Couple Place']['decisions'] += 1
            if platt(p_cp, 'couple_place') >= SEUILS['Couple Place']:
                stats['Couple Place']['mise'] += 1.0
                if len(places) >= 2 and all(t in places for t in top2):
                    stats['Couple Place']['reussites'] += 1
        resultat[nom] = (stats, effectifExclu)
    return resultat


def main():
    courses = charger()
    print('═' * 74)
    print('VALIDATION CHRONOLOGIQUE DES SEUILS D4 — corpus réel')
    print('═' * 74)
    print(f"corpus          : {len(courses)} courses")
    print(f"jours           : {min(c['jour'] for c in courses)}"
          f"..{max(c['jour'] for c in courses)}"
          f" ({len(set(c['date'] for c in courses))} dates)")
    print(f"coupe chrono    : jour {COUPE} "
          f"(même frontière que §8.2 / g45)")
    print(f"grandeur        : score brut V6 = Σ w·note, Σw = 1")
    print(f"β               : {BETA}")
    print(f"NON MESURABLE   : Couplé Gagnant, Tiercé — le corpus ne conserve")
    print(f"                  AUCUN ordre d'arrivée (div = SG + SP seulement)")
    print()
    resultat = mesurer(courses)
    for bloc in ('apprentissage', 'evaluation'):
        stats, exclus = resultat[bloc]
        print(f"── bloc {bloc} (poids non conformes exclus : {exclus}) ──")
        for typePari, s in stats.items():
            if s['mise'] <= 0:
                print(f"   {typePari:16s} aucune décision  (n={s['decisions']})")
                continue
            taux = 100.0 * s['reussites'] / s['mise']
            if s['retour'] > 0.0:
                rend = 100.0 * s['retour'] / s['mise']
                print(f"   {typePari:16s} décisions={int(s['mise']):4d}  "
                      f"réussite={taux:5.1f}%  rendement={rend:6.1f}%")
            else:
                print(f"   {typePari:16s} décisions={int(s['mise']):4d}  "
                      f"réussite={taux:5.1f}%  rendement=non mesurable")
        print()


main()
