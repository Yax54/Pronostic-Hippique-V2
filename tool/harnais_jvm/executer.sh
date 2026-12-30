#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════
# HARNAIS JVM — R21 §5
#
# Compile et EXÉCUTE le source Kotlin de PRODUCTION
#   android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt
#   android/app/src/main/kotlin/com/racepredictor/predict/NotifCodec.kt
# TEL QUEL (aucune copie, aucune réécriture, aucun miroir) sur une JVM.
#
# Aucun réseau requis : tous les jars proviennent du cache Gradle local.
# Aucun Gradle, aucun AGP : `kotlinc` est invoqué directement via le
# compilateur embarqué de Gradle 8.12 (kotlin-compiler-embeddable-2.0.21.jar).
#
# Sortie : code 0 si toutes les assertions passent, 1 sinon.
# ══════════════════════════════════════════════════════════════════════════
set -uo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HARNAIS="$RACINE/tool/harnais_jvm"
SORTIE="$HARNAIS/out"

PROD="$RACINE/android/app/src/main/kotlin/com/racepredictor/predict"

# ── Localisation des outils (cache local uniquement) ─────────────────────
GRADLE_LIB="$(find /home/user/.gradle/wrapper/dists -maxdepth 5 -type d -name lib 2>/dev/null | head -1)"
if [ -z "$GRADLE_LIB" ]; then
  # Repli : on localise directement les jars par leur nom.
  GRADLE_LIB="$(dirname "$(find /home/user/.gradle -name 'kotlin-compiler-embeddable-*.jar' 2>/dev/null | head -1)")"
fi

KC_EMBEDDABLE="$GRADLE_LIB/kotlin-compiler-embeddable-2.0.21.jar"
KC_STDLIB="$GRADLE_LIB/kotlin-stdlib-2.0.21.jar"
KC_REFLECT="$GRADLE_LIB/kotlin-reflect-2.0.21.jar"
KC_SCRIPT_RT="$GRADLE_LIB/kotlin-script-runtime-2.0.21.jar"
KC_DAEMON="$GRADLE_LIB/kotlin-daemon-embeddable-2.0.21.jar"
TROVE="$(find "$GRADLE_LIB" -name 'trove4j*.jar' 2>/dev/null | head -1)"
ANNOTATIONS="$(find "$GRADLE_LIB" -name 'annotations-*.jar' 2>/dev/null | head -1)"
COROUTINES="$(find "$GRADLE_LIB" -name 'kotlinx-coroutines-core-jvm-*.jar' 2>/dev/null | head -1)"

JSON_JAR="$(find /home/user/.gradle/caches/modules-2 -path '*org.json/json/20180813*' -name 'json-20180813.jar' 2>/dev/null | head -1)"

manquant=0
for f in "$KC_EMBEDDABLE" "$KC_STDLIB" "$JSON_JAR"; do
  if [ -z "$f" ] || [ ! -f "$f" ]; then
    echo "MANQUANT : ${f:-<non localise>}" >&2
    manquant=1
  fi
done
if [ "$manquant" -ne 0 ]; then
  echo "ERREUR : dépendances introuvables dans le cache local." >&2
  exit 2
fi

CP_COMPILATEUR="$KC_EMBEDDABLE"
for j in "$KC_STDLIB" "$KC_REFLECT" "$KC_SCRIPT_RT" "$KC_DAEMON" "$TROVE" "$ANNOTATIONS" "$COROUTINES"; do
  [ -n "$j" ] && [ -f "$j" ] && CP_COMPILATEUR="$CP_COMPILATEUR:$j"
done

echo "══════════════════════════════════════════════════════════════════════"
echo "1. Compilation des STUBS Android (javac)"
echo "══════════════════════════════════════════════════════════════════════"
rm -rf "$SORTIE"
mkdir -p "$SORTIE/stubs" "$SORTIE/principal" "$SORTIE/harnais"

javac -d "$SORTIE/stubs" $(find "$HARNAIS/stubs" -name '*.java') || {
  echo "ECHEC de la compilation des stubs" >&2; exit 3; }
echo "   stubs compilés : $(find "$SORTIE/stubs" -name '*.class' | wc -l) classe(s)"

echo
echo "══════════════════════════════════════════════════════════════════════"
echo "1 bis. CONTRÔLE D'EXISTENCE DES API — compilation contre le VRAI android.jar"
echo "══════════════════════════════════════════════════════════════════════"
# ⚠️ RAISON D'ÊTRE DE CETTE ÉTAPE, AJOUTÉE APRÈS UNE FAUTE RÉELLE :
#    Le harnais compilait le code de production contre des STUBS ÉCRITS À LA
#    MAIN. Un stub peut déclarer une méthode qui n'existe pas dans Android :
#    le code de production se compile alors, le harnais passe au vert, et la
#    preuve est FABRIQUÉE. C'est exactement ce qui est arrivé avec
#    `SharedPreferences.reload()`, méthode inventée dans le stub et
#    inexistante dans l'API publique.
#    Cette étape compile le MÊME source contre le jar officiel du SDK : toute
#    référence à une API inexistante échoue ici, avant toute exécution.
ANDROID_JAR="$(find /home/user/android-sdk/platforms -name 'android.jar' 2>/dev/null | sort -V | tail -1)"
if [ -z "$ANDROID_JAR" ] || [ ! -f "$ANDROID_JAR" ]; then
  echo "ECHEC : android.jar introuvable — le contrôle d'API ne peut pas être fait," >&2
  echo "        et un harnais sans ce contrôle ne prouve pas l'existence des API." >&2
  exit 6
fi
echo "   jar de référence : $ANDROID_JAR"

mkdir -p "$SORTIE/api"
java -cp "$CP_COMPILATEUR" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  -no-stdlib -nowarn \
  -classpath "$KC_STDLIB:$JSON_JAR:$ANDROID_JAR" \
  -d "$SORTIE/api" \
  "$PROD/FileNotifsNative.kt" \
  "$PROD/NotifCodec.kt" \
  "$PROD/AlertConfigNative.kt" > "$SORTIE/api.log" 2>&1
CODE_API=$?
if [ "$CODE_API" -ne 0 ]; then
  echo "ECHEC : le code de production référence une API ABSENTE d'Android." >&2
  grep -E "error:" "$SORTIE/api.log" | head -20 >&2
  echo "" >&2
  echo "   → une preuve de harnais obtenue sur des stubs ne vaut rien si le" >&2
  echo "     source ne compile pas contre le SDK réel. Corrigé AVANT de tester." >&2
  exit 7
fi
echo "   OK : le code de production compile contre le SDK Android réel."
echo "   classes produites : $(find "$SORTIE/api" -name '*.class' | wc -l)"

echo
echo "══════════════════════════════════════════════════════════════════════"
echo "2. Compilation du CODE DE PRODUCTION Kotlin, TEL QUEL"
echo "   $PROD"
echo "══════════════════════════════════════════════════════════════════════"
java -cp "$CP_COMPILATEUR" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  -no-stdlib -nowarn \
  -classpath "$KC_STDLIB:$JSON_JAR:$SORTIE/stubs" \
  -d "$SORTIE/principal" \
  "$PROD/FileNotifsNative.kt" \
  "$PROD/NotifCodec.kt" \
  "$PROD/AlertConfigNative.kt" \
  2>&1 | grep -v "^warning:" || true

if [ ! -d "$SORTIE/principal/com/racepredictor/predict" ]; then
  echo "ECHEC : le code de production n'a pas été compilé" >&2
  exit 4
fi
echo "   code de production compilé : $(find "$SORTIE/principal" -name '*.class' | wc -l) classe(s)"

echo
echo "══════════════════════════════════════════════════════════════════════"
echo "3. Compilation du HARNAIS de test"
echo "══════════════════════════════════════════════════════════════════════"
java -cp "$CP_COMPILATEUR" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  -no-stdlib -nowarn \
  -classpath "$KC_STDLIB:$JSON_JAR:$SORTIE/stubs:$SORTIE/principal" \
  -d "$SORTIE/harnais" \
  "$HARNAIS/src/FauxPrefs.kt" \
  "$HARNAIS/src/Harnais.kt" \
  "$HARNAIS/src/HarnaisA31.kt" \
  2>&1 | grep -v "^warning:" || true

if [ ! -d "$SORTIE/harnais/harnais" ]; then
  echo "ECHEC : le harnais n'a pas été compilé" >&2
  exit 5
fi
echo "   harnais compilé."

echo
echo "══════════════════════════════════════════════════════════════════════"
echo "4. EXÉCUTION — assertions sur le composant Kotlin réel"
echo "══════════════════════════════════════════════════════════════════════"
java -cp "$SORTIE/stubs:$SORTIE/principal:$SORTIE/harnais:$KC_STDLIB:$JSON_JAR" harnais.HarnaisKt
CODE=$?
echo
echo "══════════════════════════════════════════════════════════════════════"
echo "5. EXÉCUTION — HARNAIS A31 (AlertConfigNative.kt, code de production)"
echo "══════════════════════════════════════════════════════════════════════"
java -cp "$SORTIE/stubs:$SORTIE/principal:$SORTIE/harnais:$KC_STDLIB:$JSON_JAR" harnais.HarnaisA31Kt
CODE_A31=$?
echo
echo "code de sortie du harnais      : $CODE"
echo "code de sortie du harnais A31  : $CODE_A31"
if [ "$CODE" -ne 0 ]; then exit "$CODE"; fi
exit "$CODE_A31"
