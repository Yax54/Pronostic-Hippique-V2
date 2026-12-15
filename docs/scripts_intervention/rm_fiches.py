#!/usr/bin/env python3
"""Mise à jour des fiches de suivi après la recherche mathématique. Ancres comptées ; AUCUNE ÉCRITURE si une ancre manque."""
import sys
R = "/home/user/flutter_app/docs/"
edits = []
# ── fiche de reprise
f1 = R + "SUIVI_REPRISE_CHANTIER56.md"; s1 = open(f1).read()
a1 = "| Tickets Placé déjà enregistrés : recensement en lecture seule ; onglet « Audit IA → 🎫 Paris Placé » ; arbitrage ARB-57 ouvert | `8877d54` | RT-01…09 ; groupe de 9 fichiers, `+50`, EXIT=0 |\n"
n1 = a1 + ("| Recherche mathématique (PC-14, PC-04, PC-05, PC-06, PC-07, PC-20, NA-20, sections A à F) : corpus admissible de 2 534 courses rejoué dans le producteur et le moteur réels ; "
           "variantes mesurées hors production ; **aucun mécanisme protégé modifié, rien d'activé** ; document `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md` | `484735c`, `b3b1d3c`, `2c5ff07` et suivant | "
           "journaux `outils/recherche_math/resultats/` ; fidélité au moteur 1,8·10⁻¹³ ; VM-01…18 (`+18`) |\n")
a2 = "6. PC-04, 05, 06, 07, 14, 20 ; NA-20.\n"
n2 = ("6. PC-04, 05, 06, 07, 14, 20 ; NA-20 : **étude faite** (`docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`). Restent les arbitrages du §16 de ce document\n"
      "   (ARB-A11 seuils en probabilité, ARB-RM4 cibles, ARB-A6 apprentissage et non-partants, ARB-57, ARB-A7 musique, ARB-A8 ELO, ARB-A4, ARB-A5, ARB-RM1, RM2, RM3)\n"
      "   puis leur intégration. Variantes Dart isolées prêtes : `lib/services/recherche/variantes_mathematiques.dart`. Travaux non terminés : §18 du même document.\n"
      "   Constat annexe RM-02 à corriger : `CAEN` et `CROISE LAROCHE` écartés à tort par `_estHippodromeFrancais` (80 courses sur 2 614 jamais chargées).\n")
edits.append((f1, s1, [(a1, n1), (a2, n2)]))
# ── registre des arbitrages
f2 = R + "REGISTRE_ARBITRAGES_CHANTIER56.md"; s2 = open(f2).read()
a3 = "**Fin ARB-57 (en attente).**\n"
n3 = ("### ARB-57.7 — Complément du 13/12/2026 : étude mathématique\n\n"
      "`[MESURÉ]` sur 2 534 courses à dividendes officiels (`docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`, §11 ; journaux `30_apprentissage.log` D5 et `50_seuils_arb57.log` D9).\n\n"
      "- La règle « 2 places de 4 à 7 inscrits, 3 à partir de 8 » donne le nombre de dividendes publiés dans 2 522 courses sur 2 522 hors ex æquo.\n"
      "- Règle actuelle (rang ≤ 3) : 30 favoris comptés bons à tort, aucun dans l'autre sens ; taux surestimé de 1,18 point tous champs confondus, de 14,0 points dans les champs de 4 à 7 inscrits.\n"
      "- Effectifs inconnus : au moins 8 partants analysés ⇒ trois places payées, sans ambiguïté (90,4 % des courses). En dessous, aucun verdict : jamais de repli sur « rang ≤ 3 ».\n"
      "- Pas de correction rétroactive des seuils ni des poids (donnée manquante, ajustements bornés donc non soustractibles, mémoire tronquée, second apprentissage interdit).\n"
      "- Ordre de grandeur : la boucle des seuils ne peut de toute façon pas atteindre ses cibles avec le score affiché comme variable (§10.3 du même document) ;\n"
      "  corriger le verdict rend la mesure exacte, pas la boucle fonctionnelle. Voir ARB-A11.\n\n"
      "Recommandation inchangée : option B (règle réglementaire, abstention si l'effectif est indéterminable), prospective, avec date de rupture. **Toujours en attente de décision.**\n\n"
      "**Fin ARB-57 (en attente).**\n\n---\n\n"
      "## Arbitrages ouverts par la recherche mathématique du 13/12/2026\n\n"
      "**Statut : `[EN ATTENTE DE DÉCISION]`. Rien n'est appliqué.** Détail, mesures et options : `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`, §16.\n\n"
      "| Réf. | Objet | Recommandation |\n|---|---|---|\n"
      "| ARB-A11 | Seuils comparés au score affiché, qui croît avec la taille du champ | décider sur la probabilité `softmax(β·C)` |\n"
      "| ARB-RM4 | Cibles des seuils (30 %, 50 %…) hors d'atteinte | à recaler après ARB-A11 |\n"
      "| ARB-A6 | Règle d'apprentissage des 19 poids | estimation par vraisemblance (V6) après confirmation sur une seconde période ; ne pas corriger les dénominateurs seuls |\n"
      "| ARB-A6 bis | Non-partants comptés perdants | les exclure, prospectif |\n"
      "| ARB-A7 | Musique : suffixes d'obstacle ignorés, jeton `0` ignoré | variante V-M3 |\n"
      "| ARB-A8 | ELO : point neutre à 1 600 pour une valeur initiale de 1 500 | centrer sur 1 500 |\n"
      "| ARB-A4 | Divergence présentée comme détecteur de valeur | retirer ce libellé ; aucune formule de remplacement démontrée |\n"
      "| ARB-A5 | Critère discipline = « a déjà couru cette distance » | indifférent pour le pronostic |\n"
      "| ARB-RM1 | `poidsRel` orienté à l'envers en galop | neutraliser |\n"
      "| ARB-RM2 | Mouvement de cote compté en plus de la cote | à instruire avec des relevés horodatés (PC-21) |\n"
      "| ARB-RM3 | Cinq champs externes à effet établi à score donné | λ = 0 maintenu ; seconde période d'abord |\n\n"
      "**Fin des arbitrages de la recherche mathématique (en attente).**\n")
edits.append((f2, s2, [(a3, n3)]))
for f, s, l in edits:
    for a, n in l:
        if s.count(a) != 1: print("AUCUNE ÉCRITURE : ancre", repr(a[:60]), "trouvée", s.count(a), "fois dans", f); sys.exit(1)
for f, s, l in edits:
    for a, n in l: s = s.replace(a, n)
    open(f, "w").write(s); print("écrit :", f)
