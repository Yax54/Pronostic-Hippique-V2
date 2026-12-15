#!/bin/bash
# Sauvegarde intégrale vérifiée — 13/12/2026 — READ ONLY sur les sources.
set -u
S=/home/user/sauvegarde_integrale_20261213
mkdir -p "$S"
exec 2>&1

echo "=== DEBUT $(date -Is) ==="

# ---------- ARCHIVE 1 : DÉPÔT COMPLET (historique Git + arbre suivi) ----------
echo "=== [1/3] ARCHIVE DEPOT ==="
cd /home/user
tar -czf "$S/A1_depot_git_20f0797_20261213.tar.gz" \
  --exclude='flutter_app/build' \
  --exclude='flutter_app/.dart_tool' \
  --exclude='flutter_app/android/.gradle' \
  --exclude='flutter_app/android/build' \
  --exclude='flutter_app/android/app/build' \
  flutter_app
echo "A1 EXIT=$?"
ls -l "$S/A1_depot_git_20f0797_20261213.tar.gz"

# ---------- ARCHIVE 2 : CORPUS SCIENTIFIQUE + RÉSULTATS ----------
echo "=== [2/3] ARCHIVE RECHERCHE_MATH ==="
tar -czf "$S/A2_recherche_math_20261213.tar.gz" --exclude='*/.DS_Store' recherche_math
echo "A2 EXIT=$?"
ls -l "$S/A2_recherche_math_20261213.tar.gz"

# ---------- ARCHIVE 3 : EXPERTISE + INTERVENTIONS + INVENTAIRES ----------
echo "=== [3/3] ARCHIVE DOCUMENTS ==="
tar -czf "$S/A3_documents_expertise_20261213.tar.gz" \
  expertise_globale_20261212 \
  scripts_intervention \
  .verrou_intervention_corrective_20261212 \
  sauvegarde_integrale_20261213/INVENTAIRE_DEPOT.sha256 \
  sauvegarde_integrale_20261213/INVENTAIRE_RECHERCHE_MATH.sha256 \
  sauvegarde_integrale_20261213/INVENTAIRE_EXPERTISE.sha256 \
  sauvegarde_integrale_20261213/INVENTAIRE_SCRIPTS_INTERVENTION.sha256 \
  sauvegarde_integrale_20261213/INVENTAIRE_VERROU.sha256 \
  sauvegarde_integrale_20261213/INVENTAIRE_BUNDLES.sha256 \
  sauvegarde_integrale_20261213/ARBORESCENCE_RECHERCHE_MATH.txt \
  sauvegarde_integrale_20261213/GIT_ETAT.txt
echo "A3 EXIT=$?"
ls -l "$S/A3_documents_expertise_20261213.tar.gz"

# ---------- BUNDLE À JOUR (ceinture + bretelles) ----------
echo "=== BUNDLE ==="
cd /home/user/flutter_app
git bundle create "$S/A0_bundle_20f0797_20261213.bundle" --all
echo "A0 EXIT=$?"
git bundle verify "$S/A0_bundle_20f0797_20261213.bundle" 2>&1 | tail -3

# ---------- EMPREINTES DES ARCHIVES ----------
echo "=== SHA256 ARCHIVES ==="
cd "$S"
sha256sum A0_bundle_20f0797_20261213.bundle A1_depot_git_20f0797_20261213.tar.gz \
          A2_recherche_math_20261213.tar.gz A3_documents_expertise_20261213.tar.gz \
          > EMPREINTES_ARCHIVES.sha256
cat EMPREINTES_ARCHIVES.sha256

echo "=== ESPACE APRES ==="
df -h /
echo "=== FIN $(date -Is) ==="
