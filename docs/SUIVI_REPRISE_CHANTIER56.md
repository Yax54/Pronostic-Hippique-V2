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

1. `mes_paris_screen.dart` l. 1574 : nombre de places payées au Simple Placé
   (à reproduire avant toute conclusion ; fichier protégé).
2. PC-10 : ROI (étiquetage, puis branchement sur le simulateur officiel).
3. Mise présélectionnée par score dans `bet_bottom_sheet.dart` (l. 209-222).
4. Tests de widget de `BetBottomSheet` (libellés de probabilité).
5. BL2-A19, fin de PC-08, moteur de résolution des gains, distinction gains
   théoriques / simulés / réels.
6. PC-11 (BL2-A05, A07, A20), PC-15, PC-19, trois modes, quatre références.
7. PC-04, 05, 06, 07, 14, 20 ; NA-20.
8. PC-16 ; fin d'É10 ; É11 ; É12 ; PC-12.
9. Documentation officielle (FS-04, NA-16, NA-08, PC-21, PC-09, E10-06/07, NA-19).
10. Validation finale : analyse globale + UNE suite complète dans le vrai dépôt.

## Protections (inchangées)

19 formules et critères, poids, gradient, seuils, TOP3 Learning, ELO historique,
calibration, VerdictGain, `reduce(MAX)`, β = 1, λ = 0, Σ = 1,26,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, `kPurgeE1CActivee = false`,
18 coefficients externes désactivés.
