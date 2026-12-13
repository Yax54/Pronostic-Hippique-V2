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
| NA-19 : tests de widget de la vraie feuille de pari ; débordement de la rangée du badge (régression de NA-19) corrigé | `1820b49` | BS-01…05 |
| Feuille de pari : mise présélectionnée par le score IA supprimée (arbitrage rendu) ; mise de départ = valeur initiale du champ, identique pour tous les chevaux | `a75181a` | défaut reproduit (score 92 → 20 €, score 35 → 2 €), BS-06 |
| PC-10, second temps : ROI aux rapports officiels pour tous les types ; effectifs corrigés (ROI/Value et Laboratoire) ; libellés rectifiés | `4fdf3ec` | défaut d'effectif reproduit (3 échecs sur 3), EF-01…04, RO-01…09 ; 23 fichiers, `+406`, EXIT=0 |
| Mémoire IA, places payées : écart mesuré par `analyseJourneeComplete` ; règle protégée non modifiée ; variante réglementaire isolée, non branchée | `9006b74` | MP-01…07 ; RO-06b |
| Tickets Placé déjà enregistrés : recensement en lecture seule ; onglet « Audit IA → 🎫 Paris Placé » ; arbitrage ARB-57 ouvert | `8877d54` | RT-01…09 ; groupe de 9 fichiers, `+50`, EXIT=0 |
| Recherche mathématique (PC-14, PC-04, PC-05, PC-06, PC-07, PC-20, NA-20, sections A à F) : corpus admissible de 2 534 courses rejoué dans le producteur et le moteur réels ; variantes mesurées hors production ; **aucun mécanisme protégé modifié, rien d'activé** ; document `docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md` | `484735c`, `b3b1d3c`, `2c5ff07`, `51164e3` | journaux `outils/recherche_math/resultats/` ; fidélité au moteur 1,8·10⁻¹³ ; VM-01…18 (`+18`) |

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
- PC-10 (`4fdf3ec`) — limites :
  - le ROI officiel ne lit que les résultats officiels **conservés**. Le dépôt
    n'est alimenté que par la chaîne financière (simulations du backtesting,
    gains tardifs) et, désormais, par le bouton « Récupérer » de l'écran ROI
    (une tentative par course, 40 courses par demande). Sans cela un pari est
    **indéterminé**, hors mises et hors ROI ;
  - la sélection chiffrée est la combinaison **unitaire** des premiers du
    classement IA, dans l'ordre de l'IA, à 1 € (1 € + 1 € en Gagnant+Placé).
    Ce n'est pas un ticket réellement joué, ni un champ réduit ;
  - Quinté+ trouvé dans l'ordre quand le rapport publie « Ordre » et « Ordre +
    Tirelire » : le moteur refuse de choisir, le pari est indéterminé (RO-04) ;
  - « payé par le PMU » et « bon conseil » de l'IA ne coïncident pas pour les
    paris à plusieurs chevaux ni pour le Placé en petit champ (RO-06) : le taux
    de réussite et le ROI officiel ne portent pas sur le même critère ; c'est
    dit dans la note de l'écran ;
  - dans les tests, `/participants` est reconstitué à partir de l'arrivée
    authentique (aucune capture de ce point d'accès pour ces courses) ; rapports
    et programme sont des captures authentiques servies telles quelles ;
  - aucune mesure sur les données réelles de l'utilisateur : la part de paris
    réellement chiffrables sur son appareil n'est pas connue.
- **Rectification d'une affirmation du lot `1a4e808`.** Ce lot présentait le
  chiffre du Simple Gagnant comme une « estimation sur la cote lue avant la
  course ». C'était faux : `cotesPmuParNumero` est rempli après la course depuis
  le rapport `E_SIMPLE_GAGNANT`, c'est le dividende définitif du gagnant
  (349 blocs sur 349 des captures n'ont qu'une ligne). Conséquence non vue
  alors : un favori battu n'avait aucune « cote » et sortait du décompte.
  Libellés et attendus de libellé (RW-01…03) corrigés dans `4fdf3ec`.
- Feuille de pari : à 360 px avec la police de test, des débordements
  antérieurs à NA-19 subsistent ailleurs que sur les rangées de badge ; ils
  sont relevés par BS-05, pas corrigés.

### Arbitrages rendus et exécutés

- Mise présélectionnée par le score : supprimée (`a75181a`), sans nouveau barème.
- A4-4-T9 : attendu corrigé (`1a4e808`), preuves du défaut initial conservées.

### Sécurité (hors dépôt, rien n'est commité)

- Clé de signature Android : `android/release-key.jks` + `android/key.properties`
  (non suivis, ignorés, absents de l'historique, droits 600). Copies en clair et
  huit archives locales qui la contiennent : recensées dans
  `/home/user/journaux/SECURITE_inventaire_cle_signature_dans_archives_20261213.log`.
  Rien n'a été supprimé.
- Sauvegarde chiffrée : script `/home/user/scripts_intervention/sauvegarde_cle_signature.sh`
  éprouvé avec des clés jetables. **Aucune archive définitive n'existe** : il
  faut une clé publique de l'utilisateur (OpenPGP ou RSA PEM).
- Port 5060 : serveur arrêté. Jeton : l'expiration de l'ancien n'est pas
  constatée ; à vérifier avant toute publication.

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

1. **ARB-57 (en attente de décision)** : règle de « bon conseil » Placé de la
   mémoire IA (options A, B, C) ; procédure de régularisation des tickets ;
   cascade qui peut conseiller un Couplé non offert en petit champ. Mesures,
   variante et recensement sont faits ; rien n'est appliqué.
2. Consommateurs de la règle « placé » non centralisés : repli sans rapport de
   `alert_service.dart` (trois premiers de l'arrivée, aucun gain chiffré),
   étoile du calendrier (`_estPremiumExactGagnantStrict`, fichier protégé),
   stats par label (top 3 par définition, hors sujet). Couplé Placé : « deux
   des trois premières places » quel que soit le champ, conforme au règlement.
3. Fin de PC-08 : fourchettes Tiercé/Quarté/Quinté et « facteur cote » sans
   source ; outils d'audit des gains.
4. Clé de signature : archive chiffrée dès réception d'une clé publique.
5. PC-11 (BL2-A05, A07, A20), PC-15, PC-19, trois modes, quatre références.
6. PC-04, 05, 06, 07, 14, 20 ; NA-20 : **étude faite** (`docs/RECHERCHE_MATHEMATIQUE_CHANTIER56.md`). Restent les arbitrages du §16 de ce document
   (ARB-A11 seuils en probabilité, ARB-RM4 cibles, ARB-A6 apprentissage et non-partants, ARB-57, ARB-A7 musique, ARB-A8 ELO, ARB-A4, ARB-A5, ARB-RM1, RM2, RM3)
   puis leur intégration. Variantes Dart isolées prêtes : `lib/services/recherche/variantes_mathematiques.dart`. Travaux non terminés : §18 du même document.
   Constat annexe RM-02 à corriger : `CAEN` et `CROISE LAROCHE` écartés à tort par `_estHippodromeFrancais` (80 courses sur 2 614 jamais chargées).
7. PC-16 ; fin d'É10 ; É11 ; É12 ; PC-12.
8. Documentation officielle (FS-04, NA-16, NA-08, PC-21, PC-09, E10-06/07, NA-19).
9. Validation finale : analyse globale + UNE suite complète dans le vrai dépôt.

## Protections (inchangées)

19 formules et critères, poids, gradient, seuils, TOP3 Learning, ELO historique,
calibration, VerdictGain, `reduce(MAX)`, β = 1, λ = 0, Σ = 1,26,
`_maxPronostics = 600`, `_maxPronosticsAge = 90`, `kPurgeE1CActivee = false`,
18 coefficients externes désactivés.
