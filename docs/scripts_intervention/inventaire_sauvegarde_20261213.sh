#!/bin/bash
# Inventaire exhaustif + empreintes SHA-256 avant sauvegarde intégrale.
# AUCUNE ÉCRITURE dans le dépôt. Lecture seule sur les sources.
set -u
SORTIE=/home/user/sauvegarde_integrale_20261213
mkdir -p "$SORTIE"

echo "=== INVENTAIRE DEPOT (fichiers suivis) ==="
cd /home/user/flutter_app || exit 1
git rev-parse HEAD > "$SORTIE/GIT_ETAT.txt"
git log --oneline -30 >> "$SORTIE/GIT_ETAT.txt"
echo "--- branches ---" >> "$SORTIE/GIT_ETAT.txt"
git branch -vv >> "$SORTIE/GIT_ETAT.txt"
echo "--- remotes ---" >> "$SORTIE/GIT_ETAT.txt"
git remote -v >> "$SORTIE/GIT_ETAT.txt"
echo "--- ahead/behind ---" >> "$SORTIE/GIT_ETAT.txt"
git rev-list --left-right --count origin/main...HEAD >> "$SORTIE/GIT_ETAT.txt"
echo "--- status ---" >> "$SORTIE/GIT_ETAT.txt"
git status --porcelain=v1 >> "$SORTIE/GIT_ETAT.txt"
echo "--- fsck ---" >> "$SORTIE/GIT_ETAT.txt"
git fsck --no-progress 2>&1 | tail -5 >> "$SORTIE/GIT_ETAT.txt"

git ls-files -z | xargs -0 sha256sum > "$SORTIE/INVENTAIRE_DEPOT.sha256" 2>/dev/null
wc -l < "$SORTIE/INVENTAIRE_DEPOT.sha256" > "$SORTIE/INVENTAIRE_DEPOT.nombre.txt"

echo "=== INVENTAIRE RECHERCHE_MATH ==="
cd /home/user || exit 1
find /home/user/recherche_math -type f -print0 | sort -z | xargs -0 sha256sum > "$SORTIE/INVENTAIRE_RECHERCHE_MATH.sha256" 2>/dev/null
wc -l < "$SORTIE/INVENTAIRE_RECHERCHE_MATH.sha256" > "$SORTIE/INVENTAIRE_RECHERCHE_MATH.nombre.txt"
find /home/user/recherche_math -type f | sed 's#/home/user/recherche_math/##' | sort > "$SORTIE/ARBORESCENCE_RECHERCHE_MATH.txt"

echo "=== INVENTAIRE EXPERTISE ==="
find /home/user/expertise_globale_20261212 -type f -print0 | sort -z | xargs -0 sha256sum > "$SORTIE/INVENTAIRE_EXPERTISE.sha256" 2>/dev/null
wc -l < "$SORTIE/INVENTAIRE_EXPERTISE.sha256" > "$SORTIE/INVENTAIRE_EXPERTISE.nombre.txt"

echo "=== INVENTAIRE SCRIPTS INTERVENTION + VERROU ==="
find /home/user/scripts_intervention -type f -print0 | sort -z | xargs -0 sha256sum > "$SORTIE/INVENTAIRE_SCRIPTS_INTERVENTION.sha256" 2>/dev/null
find /home/user/.verrou_intervention_corrective_20261212 -type f -print0 2>/dev/null | sort -z | xargs -0 -r sha256sum > "$SORTIE/INVENTAIRE_VERROU.sha256" 2>/dev/null

echo "=== INVENTAIRE POINTS_RESTAURATION (bundles) ==="
find /home/user/points_restauration -type f -print0 | sort -z | xargs -0 sha256sum > "$SORTIE/INVENTAIRE_BUNDLES.sha256" 2>/dev/null

echo "=== ESPACE DISQUE ==="
df -h / > "$SORTIE/ESPACE_DISQUE_AVANT.txt"
du -sh /home/user/recherche_math /home/user/flutter_app /home/user/expertise_globale_20261212 > "$SORTIE/TAILLES_AVANT.txt" 2>/dev/null

echo "TERMINE INVENTAIRE"
