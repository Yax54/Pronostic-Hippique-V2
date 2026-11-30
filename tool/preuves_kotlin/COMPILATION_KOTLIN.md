# Compilation Kotlin réelle du projet — méthode reproductible

Vérifiée dans cet environnement le 30/11/2026 après les corrections R21.

## Ce que cela prouve
Le code Kotlin de `android/app/src/main/kotlin/com/racepredictor/predict/`
**compile réellement** avec le compilateur Kotlin 2.0.21 et le SDK Android 36.
Une erreur de compilation serait donc détectée ici.

## Ce que cela NE prouve PAS
- Aucune exécution sur appareil ou émulateur : pas de test de comportement réel.
- Aucun test de `NotificationManager`, de son, de vibration.
- Le `R` utilisé est un **stub** (les vraies ressources générées par AAPT ne
  sont pas produites ici) : la compilation valide le TYPAGE et les RÉFÉRENCES,
  pas l'existence physique des ressources au runtime.

## Commande
```bash
ZCHECK=/tmp/kcheck
STD=$(find ~/.gradle -name "kotlin-stdlib-2.0.21.jar" | head -1)
KCP=$(cat /home/user/audit_kt/kcp2.txt)          # classpath du compilateur
CP=$(cat $ZCHECK/cp_full.txt)                    # android.jar + androidx + flutter.jar
java -cp "$KCP:$STD" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler \
  /home/user/flutter_app/android/app/src/main/kotlin/com/racepredictor/predict/*.kt \
  $ZCHECK/Rstub.kt \
  -classpath "$CP" -no-stdlib -no-reflect -d $ZCHECK/out
```

## Résultat mesuré (30/11/2026)
```
=== classes: 14 ===
out/com/racepredictor/predict/HippiqueWorker$PlageSommeil.class
out/com/racepredictor/predict/HippiqueWorker$ScopeConfig.class
out/com/racepredictor/predict/HippiqueWorker$EntreeNotif.class
...
```
0 erreur. Les seuls substituts sont `R` (ressources) et le jar Flutter
(`android-arm-profile/flutter.jar`, utilisé pour `FlutterActivity`).
