# INVENTAIRE DES DONNÉES PMU — PRÉPARATION DU CHANTIER 56

**Statut :** inventaire **technique**, établi au **chantier 63**. Il ne propose **aucune
formule** et ne modifie **aucune règle métier**.

**Objet :** recenser ce que l'application **lit réellement** dans les réponses PMU, ce
qu'elle en fait, et ce qu'elle ne fait pas — pour que les études mathématiques
indépendantes du **chantier 56** (ChatGPT et Genspark séparément, puis confrontation)
reposent sur des faits et non sur des suppositions.

**Méthode :** les champs ci-dessous sont **relevés dans le code** par recherche des accès
au JSON (`c['…']` pour la course, `pm['…']` / `p['…']` pour le participant). **Aucun champ
n'est cité s'il n'est pas lu quelque part dans `lib/`.** Les mentions « mesuré 0/98 » ou
« absent 0/98 » citées entre guillemets proviennent de commentaires **déjà présents dans
le code**, écrits lors de mesures antérieures ; elles sont rapportées **comme telles**,
sans être reconfirmées ici.

---

## 1. Données de la COURSE

| Champ source | Provenance | Signification | Type | Unité | Quand | Transformation | Exploité ? |
|---|---|---|---|---|---|---|---|
| `numOrdre` | `/programme/{date}` | numéro de la course dans la réunion | int | — | avant | → `ZtCourse.numCourse` ; → `anchor` = `R{nR}C{nC}` | **oui** (identité) |
| `libelle` | idem | nom de la course | string | — | avant | → `ZtCourse.nom` | oui (affichage) |
| `libelleCourt` | idem | nom abrégé | string | — | avant | fallback du libellé | oui (affichage) |
| `heureDepart` | idem | heure de départ | string | HH:mm | avant | → `ZtCourse.heure` → `heureDateTime` (avec `dateStr`) | oui |
| `distance` | idem | distance | int | mètres | avant | → `ZtCourse.distance` (`'${d}m'`) | oui |
| `montantPrix` | idem | dotation | num | euros | avant | → `ZtCourse.prix` ; → `dotationInt` | oui |
| `discipline` | idem | discipline PMU | string | — | avant | → `ZtCourse.type` | oui |
| `typePiste` | idem | état du terrain | string | — | avant | **normalisé** par `_normaliserTerrainPmu` → `ZtCourse.piste` | **oui** (critère terrain) |
| `categorieParticularite` | idem | catégorie de la course | string | — | avant | → `ZtCourse.categorie` ; sert à déduire `isQuarte` / `isClassiqueSansMultiple` | **oui** (décision PMU) |
| `paris` | idem | paris ouverts par le PMU | liste | — | avant | sert `isQuinte` / `isQuarte` | **oui** (décision PMU) |
| `statut` | idem | statut de la course | string | — | avant/après | lu, **jamais converti en booléen** (voir `_lireDrapeauDefinitif`) | oui (affichage) |
| `ordreArrivee` | idem | arrivée officielle | liste | — | **après** | → `_arriveeDepuisJson` ; alimente L0 (`ArriveeOfficielleService`) | **oui** (résultats) |
| `penetrometre` | idem | pénétromètre (terrain) | — | — | avant | lu ; usage indirect via terrain | partiel |

**Distinction importante — `arriveeDefinitive` :** le caractère définitif n'est **pas** lu
depuis `statut`. Il est lu par `_lireDrapeauDefinitif(c)` qui retourne **trois états**
(`true` / `false` / `null`). `null` signifie « l'API ne se prononce pas » et **n'est jamais
converti**. Le code documente **8 occurrences sur 316 courses** où l'API ne se prononce
pas. Ce champ est tri-état et le chantier 63 a rendu sa **transmission** fiable (il était
perdu par la sérialisation et par trois reconstructions de `ZtCourse`).

---

## 2. Données du PARTICIPANT

| Champ source | Signification | Type | Quand | Transformation | Critère IA alimenté | Exploité ? |
|---|---|---|---|---|---|---|
| `numPmu` / `numero` | numéro de départ | int | avant | → `ZtPartant.numero` | identité | **oui** |
| `nom` | nom du cheval | string | avant | → `ZtPartant.nom` | identité | **oui** |
| `idCheval` | `'<nom>-<mère>-<père>'` | string | avant | → `ZtPartant.idFournisseur` | identité (D-11) | **oui** |
| `driver` / `jockey` |driver ou jockey | string | avant | → `ZtPartant.driver` | stats jockey | **oui** |
| `entraineur` | entraîneur | string | avant | → `ZtPartant.entraineur` ; `statsEntraineurCsv` | oui | **oui** |
| `proprietaire` | propriétaire | string | avant | → `ZtPartant.proprietaire` | non | récupéré, **affichage** |
| `sexe`, `age` | sexe et âge | string/int | avant | → `ageSexe` (`'6H'`) | oui (âge) | **oui** |
| `handicapPoids` | poids porté | num | avant | → `ZtPartant.poids` | **critère poids** | **oui** |
| `placeCorde` | place à la corde | int | avant | → `placeDepartInt` | oui | **oui** |
| `nbJoursAbsence` | jours sans courir | int | avant | → `joursRepos` | **critère fraîcheur** | **oui** |
| `musique` | 5 dernières performances | string | avant | parsée par `_parserMusique` | **critère forme** | **oui** |
| `recordAbsolu` | record du cheval | string | avant | → `ZtPartant.record` → `recordEnSecondes` | oui | **oui** |
| `gainsParticipant` | gains carrière | num | avant | → `ZtPartant.gains` | oui (gains) | **oui** |
| `gainsSaison` / `gainsAnnee` | gains saison / année | num | avant | → `gainsDernierAn` + `gainsDernierAnDisponible` + `gainsDernierAnSource` | **critère progression** | **oui** |
| `historiquePerformances` | performances détaillées | liste | avant | agrégé (terrain, hippodrome) | oui | **oui** |
| `performancesParTerrain` | perfs par terrain | liste | avant | → `statsTerrainCsv` | **critère terrain** | **oui** |
| `performancesParEtatTerrain` | perfs par état de terrain | liste | avant | → `statsTerrainCsv` | **critère terrain** | **oui** |
| `performancesParHippodrome` | perfs par hippodrome | liste | avant | → `statsHippodromeCsv` | **critère hippodrome** | **oui** |
| `indices` | indices PMU | map | avant | `indices.jockey` → `statsJockeyCsv` **en secours** | jockey | **partiel** |
| `statut` | statut du partant | string | avant | → `ZtPartant.statutPmu` → `estHorsCourse` | **exclusion non-partants** | **oui** |
| `dernierRapportDirect` | dernier rapport direct | num | avant | → cote | **critère cote** | **oui** |
| `dernierRapportReference` | rapport de référence | num | avant | → cote / mouvement | **critère R (mouvement)** | **oui** |
| `dateDernierePerformance` | date de la dernière perf | string | avant | lu | oui | partiel |
| `performances` | performances (variante) | liste | avant | lu | oui | partiel |

**Mesures déjà consignées dans le code, rapportées sans reconfirmation :**
`indices` est **absent 0/98** sur `/participants` ; `indices.terrain` est **absent**.
Le canal `indices.jockey` est conservé comme secours mais n'est pas la source principale.

---

## 3. COTES ET MOUVEMENTS DE COTES

| Donnée | Source | Fréquence | Stockage | Exploitation |
|---|---|---|---|---|
| Cote courante | `dernierRapportDirect` | au chargement du programme | `ZtPartant.cote` (`coteDecimale`) | critère cote ; `coteTop` de la cascade |
| Cote de référence | `dernierRapportReference` | idem | comparée à la cote courante | **critère R** (`mouvCote`, 6 % du score) |
| Suivi des cotes | service dédié, **toutes les 3 minutes** | 3 min | historique en mémoire | mouvement ; **jamais** recalculé rétroactivement |

**Le suivi des cotes toutes les 3 minutes, ses historiques et ses mouvements sont
PRÉSERVÉS** : le chantier 63 n'a touché ni à la cadence, ni au stockage, ni à la formule
du critère R, ni à sa fenêtre de **30 minutes**.

---

## 4. ARRIVÉES, RANGS ET EX ÆQUO

| Donnée | Source | Quand | Traitement |
|---|---|---|---|
| Arrivée officielle | `ordreArrivee` (objet course) | après la course | `_arriveeDepuisJson` ; capture L0 (`ArriveeOfficielleService`) |
| Caractère définitif | `_lireDrapeauDefinitif` | après | **tri-état** : `true` / `false` / `null` |
| Disqualifiés | arrivée étendue | après | `disqualifies` / `retraits` |
| Ex æquo | groupes de l'arrivée | après | conservés par L0 ; les parseurs d'affichage les aplatissent (couvert par A6) |

**Aucune reconstruction depuis `rapports-definitifs`** pour l'arrivée : la source est
l'objet course, et nulle part ailleurs (commentaire explicite dans `zone_turf_service`).

---

## 5. RAPPORTS PMU ET GAINS

| Donnée | Source | Exploitation |
|---|---|---|
| Rapports officiels | `RapportPmu`, via `adaptateur_rapport_officiel.dart` | calcul des gains (`resoudreTotalDepuisRapports`) |
| Codes de pari | `codePariOfficiel` | filtrage par type de pari |
| Tirelire | `etatTirelire` | gain structurel |
| Rapports attribués | `rapportsAttribues` (persisté) | donnée **historique**, jamais recalculée |

**Les règles PMU et les calculs de gains sont INCHANGÉS par le chantier 63.**

---

## 6. SYNTHÈSE PAR CATÉGORIE (demandée par la consigne §7)

| Catégorie | Contenu |
|---|---|
| **1. Récupérées ET exploitées** | identité course (`numOrdre`, `anchor`), heure, distance, dotation, discipline, piste normalisée, catégorie, `paris` (→ Quinté/Quarté), statut partant, numéro, nom, `idCheval`, jockey/driver, entraîneur, âge/sexe, poids, corde, jours d'absence, musique, record, gains carrière, gains saison/année, perfs par terrain / état / hippodrome, cotes directes et de référence, arrivée |
| **2. Récupérées mais NON exploitées** | `proprietaire` (affichage seulement) |
| **3. Partiellement exploitées** | `penetrometre`, `dateDernierePerformance`, `performances` (variante), `indices` (jockey en secours seulement), `statut` de course (affichage, **jamais** converti en booléen) |
| **4. Disponibles, interprétation incertaine** | `categorieParticularite` : sert à **déduire** `isQuarte` / `isClassiqueSansMultiple` ; la règle de déduction est une **règle métier existante**, non modifiée ici, mais sa robustesse n'est pas démontrée dans ce document |
| **5. Dérivées par l'application** | `anchor` (`R{nR}C{nC}`), `statsTerrainCsv`, `statsHippodromeCsv`, `statsJockeyCsv`, `statsEntraineurCsv`, `ageSexe`, `coteDecimale`, `recordEnSecondes`, `gainsDernierAnDisponible`, `niveauIdentite`, `scoreIA`, `rang`, `labelIA` |
| **6. Absentes ou indisponibles** | `indices` sur `/participants` (**0/98** selon le code) ; `indices.terrain` ; `anneeNaissance` (le PMU ne la publie pas — le code refuse explicitement de la déduire de l'âge, qui n'en donne qu'une approximation à ±1 an) |

---

## 7. CE QUE CE DOCUMENT NE FAIT PAS

- Il **ne propose aucune formule**, aucun poids, aucun seuil.
- Il **ne juge pas** la pertinence des critères existants.
- Il **ne reconfirme pas** les mesures historiques citées par les commentaires du code
  (0/98, 8/316, 471/471) : elles sont **rapportées telles quelles**, avec leur origine.
- Il **ne complète pas** les champs dont la signification exacte n'est pas établie.

**Usage prévu :** support factuel des études **indépendantes** du chantier 56
(ChatGPT et Genspark séparément), puis confrontation avant toute décision utilisateur.
Le chantier 63 **n'anticipe pas** ces études.
