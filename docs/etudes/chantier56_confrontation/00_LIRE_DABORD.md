# Chantier 56 — scripts de confrontation Genspark / ChatGPT

Tous les scripts de mesure sont ici. **Aucun script n'est laissé dans `/tmp`.**

## Prérequis
Python 3 avec `numpy` et `scipy`. Dans cet environnement, `scipy` livré avec
`python3` est cassé (import `scipy.stats` -> `ValueError: All ufuncs must have
type numpy.ufunc`) ; utiliser un venv avec des wheels binaires :

    python3 -m venv venv
    ./venv/bin/pip install --only-binary=:all: "numpy==2.1.3" "scipy==1.14.1"

## Corpus attendu
Les deux scripts de ChatGPT prennent un **ZIP** en argument et lisent
`<racine>/test/fixtures_corpus/`. Les ZIP fournis par l'utilisateur
(`Pronostic-Hippique-V2-main(1).zip`, `(3).zip`) **ne contiennent pas**
`test/fixtures_corpus/` : ils ont été vérifiés (`unzip -l | grep fixtures_corpus`
= 0). Il faut donc fabriquer un ZIP depuis l'arbre de travail :

    mkdir -p /tmp/z/Pronostic-Hippique-V2-main/test
    cp -r <repo>/test/fixtures_corpus /tmp/z/Pronostic-Hippique-V2-main/test/
    cd /tmp/z && zip -qr corpus.zip Pronostic-Hippique-V2-main

`corpus.zip` fait 526 210 octets et contient 90 entrées.

## Ordre d'exécution

| # | Script | Rôle |
|---|---|---|
| 01 | `01_chatgpt_calculs_ORIGINAL.py` | Script 1 de ChatGPT, **non modifié** (md5 `570ab859328712a65c3749ca3899c71c`) |
| 02 | `02_chatgpt_suite_ORIGINAL.py` | Script 2 de ChatGPT, **non modifié** (md5 `70e4d11b6bf84cd330495b6d6714e6ac`) |
| 03 | `03_controle_purpython_script1.py` | Réimplémentation du script 1 **sans numpy**, contrôle indépendant |
| 04 | `04_diagnostic_variables.py` | Taux de NaN / valeurs distinctes des 7 variables **avant imputation** |
| 05 | `05_comparaison_ensembles_communs.py` | Comparaison des deux méthodes sur S42 / S40 / mon ensemble |
| 06 | `06_test_critere_D.py` | Vérifie l'exemple chiffré de ChatGPT (Partie 8) |
| 07–10 | `07`…`10` | Mesures Genspark d'origine (inventaire, corrélations, biais R, apport marginal) |

Les scripts 07–10 se lancent **depuis la racine du dépôt** (ils lisent
`test/fixtures_corpus/` en chemin relatif) ; les scripts 01–06 prennent le ZIP.

## Résultats reproduits

Les sorties complètes sont dans `SORTIES_*.txt`. Points saillants :

- script 1 : `usable 42 excluded Counter({'missing/invalid odds': 1, 'winner not unique': 1}) runners 428`
  — **identique au caractère près** à ce qu'annonce ChatGPT.
- script 2 : les 7 coefficients et les 3 modèles combinés sont reproduits à
  l'identique (`mouvement_log full [0.757]`, `corde full [-0.251]`, etc.).
- Les 4 validations par journée tenues à l'écart donnent **1.00** les quatre fois,
  comme annoncé.

## Ce que la reproduction ne prouve pas

Reproduire un calcul prouve que la **chaîne d'exécution** est reproductible,
pas que les **entrées** sont valides. Trois entrées sont dégénérées (voir
`04_diagnostic_variables.py`) : `corde` (71,0 % de NaN, 30/42 courses sans
aucune valeur), `hippodrome_historique` (79,4 % de NaN, 20/42 courses sans
aucune correspondance) et `forme_historique` (convention « non placé = 0 »).
