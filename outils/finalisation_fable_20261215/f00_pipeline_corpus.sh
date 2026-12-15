#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  f00 — CORPUS DE LA FINALISATION MATHÉMATIQUE (15/12/2026)
#
#  X1 = 01/10 → 14/12/2026 : MÊME corpus admissible que la recherche d'origine
#       (+ 12-14/12), rejoué dans le producteur et le moteur ACTUELS
#       ⇒ « critères corrigés » (musique V-M3, ELO V-E1, RM-02, RM-05) sur la
#       MÊME population que les « critères historiques » (extraits le 13/12).
#  X0 = 01/08 → 30/09/2026 : période JAMAIS utilisée, ni pour estimer ni pour
#       choisir un modèle ⇒ population INDÉPENDANTE. ELO repart de zéro au
#       01/08, exactement comme il repartait de zéro au 01/10 dans l'origine.
#
#  Les scripts d'origine ne sont pas modifiés (f_run.py change la racine).
#  Le corpus d'origine n'est pas modifié (liens symboliques en lecture).
# ═══════════════════════════════════════════════════════════════════════════
set -u
F=/home/user/flutter_app/outils/finalisation_fable_20261215
S=/home/user/flutter_app/outils/recherche_math
C=/home/user/recherche_math/corpus
X1=/home/user/recherche_math/corpus_x1
X0=/home/user/recherche_math/corpus_x0
L=/home/user/recherche_math/resultats
run(){ python3 $F/f_run.py "$@"; }
echo "DEBUT $(date -u +%H:%M:%S) disque: $(df -m /home/user | tail -1 | awk '{print $4}') Mo libres"

# ── X0 : collecte + admissibilité, EN PARALLÈLE (réseau seulement) ──────────
(
  mkdir -p $X0/brut $X0/admissible $X0/rapports $X0/extraits
  run $X0 $S/01_collecte_corpus.py 2026-08-01 2026-09-30 > $L/f00_x0_collecte.log 2>&1
  run $X0 $S/02_admissibilite_et_preparation.py        > $L/f00_x0_admissibilite.log 2>&1
  run $X0 $S/03_programmes_admissibles.py              >> $L/f00_x0_admissibilite.log 2>&1
  run $X0 $S/05_collecte_rapports.py                   > $L/f00_x0_rapports.log 2>&1
  echo "X0 PRET $(date -u +%H:%M:%S)"
) &

# ── X1 : préparation ────────────────────────────────────────────────────────
mkdir -p $X1/brut $X1/admissible $X1/rapports $X1/extraits
find $C/brut -maxdepth 1 -type f -exec ln -sf {} $X1/brut/ \;
find $C/rapports -maxdepth 1 -type f -exec ln -sf {} $X1/rapports/ \;
run $X1 $S/01_collecte_corpus.py 2026-12-14 2026-12-14 > $L/f00_x1_collecte.log 2>&1
run $X1 $S/02_admissibilite_et_preparation.py        > $L/f00_x1_admissibilite.log 2>&1
run $X1 $S/03_programmes_admissibles.py              >> $L/f00_x1_admissibilite.log 2>&1
python3 - <<PY
import os, filecmp
a='$C/admissible'; b='$X1/admissible'; n=d=0
for f in os.listdir(b):
    if f=='manifest.json': continue
    pa, pb = os.path.join(a,f), os.path.join(b,f)
    if os.path.isfile(pa):
        if filecmp.cmp(pa,pb,shallow=False): os.remove(pb); os.symlink(pa,pb); n+=1
        else: d+=1
print('X1 admissible : fichiers IDENTIQUES au corpus d\'origine (liés) :', n, '; DIFFÉRENTS :', d)
PY
run $X1 $S/05_collecte_rapports.py > $L/f00_x1_rapports.log 2>&1
echo "X1 PRET $(date -u +%H:%M:%S) disque: $(df -m /home/user | tail -1 | awk '{print $4}') Mo libres"

# ── X1 : extraction par le producteur et le moteur réels ────────────────────
cd /home/user/flutter_app
RECHERCHE_CORPUS=$X1 RECHERCHE_MAX_JOURS=1 flutter test test/recherche/extraction_corpus_recherche_test.dart > $L/f00_x1_fumee.log 2>&1
echo "X1 FUMEE EXIT=$? $(date -u +%H:%M:%S) lignes=$(wc -l < $X1/extraits/criteres.jsonl)"
RECHERCHE_CORPUS=$X1 flutter test test/recherche/extraction_corpus_recherche_test.dart > $L/f00_x1_extraction.log 2>&1
echo "X1 EXTRACTION EXIT=$? $(date -u +%H:%M:%S) lignes=$(wc -l < $X1/extraits/criteres.jsonl)"
run $X1 $S/06_jeu_analyse.py > $L/f00_x1_jeu.log 2>&1; echo "X1 JEU EXIT=$?"; cat $L/f00_x1_jeu.log

wait
# ── X0 : extraction ─────────────────────────────────────────────────────────
RECHERCHE_CORPUS=$X0 flutter test test/recherche/extraction_corpus_recherche_test.dart > $L/f00_x0_extraction.log 2>&1
echo "X0 EXTRACTION EXIT=$? $(date -u +%H:%M:%S) lignes=$(wc -l < $X0/extraits/criteres.jsonl)"
run $X0 $S/06_jeu_analyse.py > $L/f00_x0_jeu.log 2>&1; echo "X0 JEU EXIT=$?"; cat $L/f00_x0_jeu.log
echo "FIN $(date -u +%H:%M:%S) disque: $(df -m /home/user | tail -1 | awk '{print $4}') Mo libres"
