#!/bin/bash
# Restauration de contrôle dans un environnement INDÉPENDANT du dépôt de production.
# Emplacement : /home/user/restauration_controle_20261213 (hors /home/user/flutter_app)
set -u
S=/home/user/sauvegarde_integrale_20261213
R=/home/user/restauration_controle_20261213
rm -rf "$R"; mkdir -p "$R"
exec 2>&1

echo "=== DEBUT RESTAURATION $(date -Is) ==="

echo "=== [1] Extraction depot (A1) ==="
cd "$R" && tar -xzf "$S/A1_depot_git_20f0797_20261213.tar.gz"
echo "A1 EXIT=$?"
du -sh "$R/flutter_app"

echo "=== [2] Extraction corpus (A2) ==="
tar -xzf "$S/A2_recherche_math_20261213.tar.gz" -C "$R"
echo "A2 EXIT=$?"
du -sh "$R/recherche_math"

echo "=== [3] Extraction documents (A3) ==="
tar -xzf "$S/A3_documents_expertise_20261213.tar.gz" -C "$R"
echo "A3 EXIT=$?"

echo "=== [4] Verification Git restauree ==="
cd "$R/flutter_app"
git rev-parse HEAD
git log --oneline -1
git status --porcelain=v1 | head -5
echo "--- fsck ---"
git fsck --no-progress 2>&1 | grep -iE 'error|corrupt|missing' | head -5
echo "FSCK_ERREURS=$?"
echo "--- branches du depot restaure ---"
git branch -avv
echo "--- worktrees ---"
git worktree list

echo "=== [5] Verification SHA-256 DEPOT ==="
cd "$R/flutter_app"
sha256sum -c "$S/INVENTAIRE_DEPOT.sha256" --quiet 2>&1 | head -20
echo "DEPOT_CHECK_EXIT=$?"

echo "=== [6] Verification SHA-256 RECHERCHE_MATH ==="
cd "$R"
sha256sum -c "$S/INVENTAIRE_RECHERCHE_MATH.sha256" --quiet 2>&1 | head -20
echo "RM_CHECK_EXIT=$?"

echo "=== [7] Verification SHA-256 EXPERTISE ==="
sha256sum -c "$S/INVENTAIRE_EXPERTISE.sha256" --quiet 2>&1 | head -10
echo "EXP_CHECK_EXIT=$?"

echo "=== [8] Verification du bundle par rapport au depot restaure ==="
cd "$R/flutter_app"
git bundle verify "$S/A0_bundle_20f0797_20261213.bundle" 2>&1 | tail -3

echo "=== [9] Espace ==="
df -h /
echo "=== FIN $(date -Is) ==="
