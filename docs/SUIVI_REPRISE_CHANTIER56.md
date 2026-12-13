# SUIVI DE REPRISE — intervention corrective É10 renforcée (chantier 56)

Fiche courte, tenue à jour à chaque lot. Elle sert à reprendre sans nouvelle
analyse générale. Elle ne remplace ni `SUIVI_E10_RENFORCEE_CHANTIER56.md`, ni le
registre des arbitrages, ni la feuille de route, **qui ne sont pas encore à jour
des lots ci-dessous**.

## Nature de l'état publié

**Jalon de sauvegarde intermédiaire.** Ce n'est ni une validation globale ni une
clôture. Aucune suite complète n'a rendu EXIT=0 sur cet état : la seule suite
complète jouée (copie figée de `b744175`, sans contexte Git) a rendu
`+6122 ~1 −7`. Les lots ci-dessous sont validés par tests ciblés uniquement.

## Lots commités (tests ciblés, analyse de `lib/` sans défaut)

| Lot | Commit | Preuve ciblée |
|---|---|---|
| PC-13 / E10-03 / NA-17, formule S (FS-01…07) | `1662c1c` | groupe ciblé EXIT=0 |
| FS-04 : ELO de T₀ conservé hors empreinte | `fca9374` | 11 tests |
| NA-08 : trace durable des contrôles | `2137262` | TC-01…12 |
| PC-09 / E10-06 / E10-07 | `cc25735` | W, P, C + AFF-01/02 |
| PC-21 : cotes consommées | `b744175` | CT-01…09 |
| GF1 : régression corrigée | `99bc7df` | détecteur contre-éprouvé |
| Résiduels : scellement `meta-v1`, entraîneur figé, ex æquo (NA-16) | `0f6cada` | 77 fichiers, `+1039`, EXIT=0 |
| NA-19 : probabilités du marché (renormalisation, Harville), outsiders, barème de mise | `65e721a` | 80 fichiers, `+1619 ~1`, EXIT=0 |

## Lots postérieurs au jalon publié `24bb118` (tests ciblés)

| Lot | Commit | Preuve ciblée |
|---|---|---|
| Mes Paris : places payées au Simple Placé selon les inscrits (2 de 4 à 7, 3 à partir de 8) ; même règle pour le Placé du Gagnant+Placé ; rang lu sur les groupes en cas de dead-heat | `0f7a288` | défaut reproduit sur l'écran réel (3 échecs sur 7), puis PL-01…07 et VP-01…05 |
| Alertes de résultat : Simple Placé décidé par le rapport `E_SIMPLE_PLACE` publié et chiffré au rapport du cheval joué | `111a3f4` | défaut reproduit par le point d'entrée public (3 échecs sur 4), puis AS-01…04 |
| PC-10 (BL2-A12, BL2-A19) : ROI et gain net chiffrés sur les Simple Gagnant seulement, présentés comme estimation ; « non chiffrable » ailleurs | `1a4e808` | A4-4-T9 corrigé, T9b, RW-01…03 |
| NA-19 : tests de widget de la vraie feuille de pari ; débordement de la rangée du badge (régression de NA-19) corrigé | voir `git log` | BS-01…05 |

### Ce que ces lots ne font pas

- **Aucun ticket déjà enregistré n'est recalculé.** Un Simple Placé déclaré
  perdu à tort avant `0f7a288`, ou chiffré au mauvais rapport avant `111a3f4`,
  reste tel qu'il a été écrit (`enregistrerResultatPari` n'écrase jamais un
  résultat existant). Aucune mesure n'a été faite du nombre de tickets réels
  concernés.
- `0f7a288` : les cas de remboursement (trop peu de chevaux ayant couru, cheval
  non partant) ne sont pas décidés par ce chemin ; ils relèvent du moteur
  officiel. Le nombre d'inscrits est lu sur la réponse `/participants`.
- `111a3f4` : sans rapport `E_SIMPLE_PLACE` publié, le comportement antérieur
  (trois premiers de l'arrivée) est conservé tel quel ; aucun gain n'est alors
  chiffré. La composante Placé du Gagnant+Placé de cette voie reste couverte
  par la garde P3 (aucune écriture financière).
- PC-10 : le branchement sur les rapports officiels
  (`finance_simulateur_officiel.dart`) n'est **pas** fait. Le ROI du Simple
  Gagnant reste une estimation sur la cote lue avant la course. Le ROI du
  Laboratoire (`simulation_service.dart`) n'a pas été touché.
- Feuille de pari : à 360 px avec la police de test, des débordements
  antérieurs à NA-19 subsistent ailleurs que sur les rangées de badge ; ils
  sont relevés par BS-05, pas corrigés.

### Arbitrage en attente (aucune modification faite)

- **Mise présélectionnée par le score** (`bet_bottom_sheet.dart`, `initState`) :
  20 € si score ≥ 80, 10 € si ≥ 65, 5 € si ≥ 50, sinon 2 €. Paliers différents
  de ceux de `miseSuggeree` (60 / 75 / 88, multiplicateurs de la mise
  habituelle). Aucun libellé ne l'annonce à l'écran. Le score n'est pas une
  probabilité de gain. Remplacer cette valeur par une autre serait inventer une
  règle de mise : décision de l'utilisateur.

## Limites déclarées des lots commités

- NA-19 : probabilités **implicites du marché**, pas des probabilités étalonnées
  de l'IA ; Harville est une approximation ; le biais favori/outsider n'est pas
  corrigé ; le recoupement Python valide l'implémentation, pas le modèle.
- NA-19 : fourchettes Tiercé/Quarté/Quinté et « facteur cote » de
  `gain_calculator.dart` : aucune source retrouvée ; conservées, requalifiées.
- Scellement des métadonnées de T₀ : empreinte sans clé secrète (détecte une
  altération accidentelle, pas une falsification délibérée).
- PC-21 : instants d'acquisition et de publication des cotes indisponibles
  (`null`, jamais inventés).
- NA-08 : projection et conservation non raccordées (contrat §2.5).

## Reste à faire (ordre de reprise)

1. PC-10, second temps : branchement du ROI sur le simulateur officiel ; ROI
   du Laboratoire.
2. Mise présélectionnée par score : arbitrage ci-dessus.
3. Fin de PC-08, moteur de résolution des gains, distinction gains théoriques /
   simulés / réels ; fourchettes Tiercé/Quarté/Quinté sans source.
4. Recensement des tickets réels touchés par les deux défauts du Simple Placé.
5. PC-11 (BL2-A05, A07, A20), PC-15, PC-19, trois modes, quatre références.
6. PC-04, 05, 06, 07, 14, 20 ; NA-20.
7. PC-16 ; fin d'É10 ; É11 ; É12 ; PC-12.
8. Documentation officielle (FS-04, NA-16, NA-08, PC-21, PC-09, E10-06/07, NA-19).
9. Validation finale : analyse globale + UNE suite complète dans le vrai dépôt.

## Protections (inchangées)

19 formules et critères, poids, gradient, seuils, TOP3 Learning, ELO historique,
calibration, VerdictGain, `reduce(MAX)`, β = 1, λ = 0, Σ = 1,26,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, `kPurgeE1CActivee = false`,
18 coefficients externes désactivés.
