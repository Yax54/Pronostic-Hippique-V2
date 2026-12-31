#!/usr/bin/env bash
# Exécute les vraies classes Java de production. Pas d'Android simulé.
set -euo pipefail
R="$(cd "$(dirname "$0")/../.." && pwd)"
P="$R/android/app/src/main/java/com/racepredictor/predict"
D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
javac -source 11 -target 11 -d "$D" "$P/ProprietaireMoteurGains.java" \
  "$P/BarriereStockageMoteur.java" \
  "$R/tool/harnais_a36/HarnaisVidange.java" \
  "$R/tool/harnais_a36/HarnaisBarriere.java"
java -cp "$D" com.racepredictor.predict.HarnaisVidange
java -cp "$D" com.racepredictor.predict.HarnaisBarriere
# Deuxième montage : les VRAIS adaptateurs JNI/moteur, avec doubles du SDK.
# Compilé contre les classes réelles du SDK séparément, et à vérifier sur Android.
mkdir "$D/raccordement"
javac -source 11 -target 11 -d "$D/raccordement" \
  $(find "$R/tool/harnais_a36/doubles" -name '*.java' -print) \
  "$P/ProprietaireMoteurGains.java" "$P/BarriereStockageMoteur.java" \
  "$P/JniStockageMoteur.java" "$P/MoteurProtegeGains.java" \
  "$R/tool/harnais_a36/HarnaisRaccordement.java"
java -cp "$D/raccordement" com.racepredictor.predict.HarnaisRaccordement
