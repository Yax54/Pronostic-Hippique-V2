#!/bin/bash
# g50 — inventaire et empreintes des corpus X0 / X1, puis archive privée (hors dépôt). Exécution b1c2bd0e1108.
set -u
cd /home/user/recherche_math
OUT=/home/user/flutter_app/outils/finalisation_fable_20261215/INVENTAIRE_CORPUS_X0_X1.txt
PRIV=/home/user/PRIVE_9ddf741
{
echo "INVENTAIRE DES CORPUS — mission de finalisation mathématique — $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "Les données elles-mêmes ne sont PAS dans le dépôt. Elles sont dans l'archive privée indiquée en fin de fichier."
echo "Empreinte d'un dossier = sha256 de la liste triée « sha256  chemin » de ses fichiers (liens suivis)."
for C in corpus_x0 corpus_x1; do
  echo; echo "== $C"
  for D in brut admissible rapports extraits; do
    n=$(find -L $C/$D -type f | wc -l); o=$(du -sLb $C/$D | cut -f1)
    h=$(cd $C/$D && find -L . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-64)
    echo "$D : $n fichiers ; $o octets ; empreinte $h"
  done
  echo "arrivees.json : $(sha256sum $C/arrivees.json | cut -c1-64)"
  echo "extraits/jeu.json : $(sha256sum $C/extraits/jeu.json | cut -c1-64)"
  echo "extraits/criteres.jsonl : $(sha256sum $C/extraits/criteres.jsonl | cut -c1-64) ; $(wc -l < $C/extraits/criteres.jsonl) lignes"
  python3 - "$C" <<'PY'
import json,sys,collections
J=json.load(open(sys.argv[1]+"/extraits/jeu.json")); d=sorted({c['date'][4:]+c['date'][2:4]+c['date'][:2] for c in J})
print("jeu.json : %d courses ; %d partants ; %d journées ; du %s au %s ; cote de référence admissible : %d courses ; cote de référence présente : %d partants ; cote finale présente : %d partants"%(len(J),sum(len(c['partants']) for c in J),len(d),d[0],d[-1],sum(c['refAdmissible'] for c in J),sum(1 for c in J for p in c['partants'] if p['coteRef']),sum(1 for c in J for p in c['partants'] if p['coteDir'])))
print("disciplines : "+" ; ".join("%s %d"%kv for kv in sorted(collections.Counter(c['discipline'] for c in J).items())))
print("dividendes officiels : Simple Gagnant présent pour %d courses ; Simple Placé pour %d courses"%(sum(bool(c['div']['SG']) for c in J),sum(bool(c['div']['SP']) for c in J)))
PY
done
} > $OUT 2>&1
# liste détaillée par fichier (dans l'archive privée seulement)
( for C in corpus_x0 corpus_x1; do for D in brut rapports extraits; do find -L $C/$D -type f -print0 | sort -z | xargs -0 sha256sum; done; sha256sum $C/arrivees.json; done ) > /home/user/recherche_math/EMPREINTES_PAR_FICHIER_X0_X1.txt
A=$PRIV/CORPUS_X0_X1_ET_RESULTATS_finalisation_20261215.tar.gz
tar -czhf $A -C /home/user/recherche_math corpus_x0/brut corpus_x0/rapports corpus_x0/arrivees.json corpus_x0/extraits corpus_x1/brut corpus_x1/rapports corpus_x1/arrivees.json corpus_x1/extraits resultats EMPREINTES_PAR_FICHIER_X0_X1.txt
{
echo; echo "== ARCHIVE PRIVÉE (hors dépôt, hors GitHub)"
echo "chemin : $A"
echo "taille : $(stat -c %s $A) octets ; sha256 : $(sha256sum $A | cut -c1-64)"
echo "contenu : corpus_x0/{brut,rapports,arrivees.json,extraits} ; corpus_x1/{brut,rapports,arrivees.json,extraits} (liens résolus) ; resultats/ (journaux, .npy) ; EMPREINTES_PAR_FICHIER_X0_X1.txt"
echo "non inclus (régénérable par les scripts 02 et 03 depuis brut) : corpus_x0/admissible, corpus_x1/admissible"
echo "archive scientifique antérieure, inchangée : RECUP_PRIVEE_hors_GitHub_9ddf741.tar.gz ; sha256 $(sha256sum $PRIV/RECUP_PRIVEE_hors_GitHub_9ddf741.tar.gz | cut -c1-64)"
echo "espace disque libre après archivage : $(df -h /home/user | tail -1 | awk '{print $4}')"
} >> $OUT
echo FIN >> /tmp/g50.log
