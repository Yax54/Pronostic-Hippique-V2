# ═══════════════════════════════════════════════════════════════════════════
#  ★ BLOC 3 / LOT 6 — A48 : RÈGLES PROGUARD/R8 DE L'APPLICATION
#
#  ── POURQUOI CE FICHIER EXISTE ────────────────────────────────────────────
#  Le plugin Flutter (FlutterPlugin.kt:268-278) ajoute DÉJÀ au buildType
#  `release`, quand `shouldShrinkResources` est vrai (défaut : vrai) :
#
#        isMinifyEnabled   = true
#        isShrinkResources = true (l'application est construite comme app)
#        proguardFiles(
#          getDefaultProguardFile("proguard-android-optimize.txt"),
#          <flutter>/packages/flutter_tools/gradle/flutter_proguard_rules.pro,
#          "proguard-rules.pro"          <-- CE FICHIER, jusqu'ici ABSENT
#        )
#
#  Le fichier était donc RÉFÉRENCÉ mais ABSENT. Il ne s'agit PAS d'activer R8
#  (déjà activé par Flutter) : il s'agit de fournir les quelques règles que
#  les composants NATIFS de CETTE application exigent, sans désactiver R8.
#
#  ⚠️ RÈGLE DE CONDUITE : AUCUNE règle globale de conservation. Pas de
#     `-keep class ** { *; }`, pas de `-dontobfuscate`, pas de `-keepnames`
#     général. Chaque règle ci-dessous est justifiée par un composant PRÉCIS
#     du projet, et garde la portée la plus étroite possible.
#
#  Les règles fournies par Flutter (`flutter_proguard_rules.pro`) restent
#  appliquées EN PREMIER : -dontwarn io.flutter.plugin.**, -dontwarn android.**,
#  et la conservation des implémentations de FlutterPlugin.
# ═══════════════════════════════════════════════════════════════════════════

# ─── 1. POINTS D'ENTRÉE D'ARRIÈRE-PLAN (composants déclarés au manifeste) ───
#
#  Ces classes sont instanciées par le SYSTÈME ANDROID (par leur nom, depuis
#  AndroidManifest.xml), jamais par du code qui les référence : R8 ne peut pas
#  voir cet appel et les supprimerait ou les renommerait.
#
#  Justification composant par composant (fichiers réellement présents) :
#    · HippiqueWorker            — Worker WorkManager (tâche horaire)
#    · BootReceiver              — BroadcastReceiver BOOT_COMPLETED
#    · RacePredictorWidget       — AppWidgetProvider (widget Android)
#    · GainsTardifsArrierePlan   — service/tâche de gains tardifs
#    · NettoyageCotesObsoletes   — tâche de nettoyage des cotes
#    · MainActivity              — activité de lancement (point d'entrée)
-keep class com.racepredictor.predict.HippiqueWorker { *; }
-keep class com.racepredictor.predict.BootReceiver { *; }
-keep class com.racepredictor.predict.RacePredictorWidget { *; }
-keep class com.racepredictor.predict.GainsTardifsArrierePlan { *; }
-keep class com.racepredictor.predict.NettoyageCotesObsoletes { *; }
-keep class com.racepredictor.predict.MainActivity { *; }

# ─── 2. EXTENSIONS DU MOTEUR FLUTTER (héritage, pas réflexion) ──────────────
#
#  `MoteurProtegeGains extends FlutterEngine` et
#  `JniStockageMoteur extends FlutterJNI` : ces classes sont chargées comme
#  superclasses par le moteur natif (JNI). R8 doit conserver leur hiérarchie
#  et leurs membres appelés depuis le natif.
#
#  `BarriereStockageMoteur`, `ProprietaireMoteurGains` : garde de propriété du
#  moteur (A36) — la protection doit rester intacte après minification.
-keep class com.racepredictor.predict.MoteurProtegeGains { *; }
-keep class com.racepredictor.predict.JniStockageMoteur { *; }
-keep class com.racepredictor.predict.BarriereStockageMoteur { *; }
-keep class com.racepredictor.predict.ProprietaireMoteurGains { *; }

# ─── 3. CANAUX DE MÉTHODES (noms de méthodes appelés depuis Dart) ───────────
#
#  Les handlers de MethodChannel sont repérés par leur nom de méthode côté
#  Dart (`invokeMethod('attendreMoteurGains')`, `'pret'`, etc.). Renommer la
#  méthode Java/Kotlin ne casse rien côté canal (le dispatch se fait par
#  chaîne), mais ces classes portent aussi les rappels d'état de l'activité :
#  on les conserve une fois pour toutes, sans élargir la portée.
#  (MainActivity est déjà couverte au point 1.)
-keep class com.racepredictor.predict.FileNotifsNative { *; }
-keep class com.racepredictor.predict.AlertConfigNative { *; }
-keep class com.racepredictor.predict.NotifCodec { *; }
-keep class com.racepredictor.predict.PrefsFlutter { *; }

# ─── 4. MOTEUR DART EN ARRIÈRE-PLAN ────────────────────────────────────────
#
#  `prototype/MoteurDartArrierePlan` : point d'entrée du moteur Dart exécuté
#  dans un isolate d'arrière-plan (nom de callback cherché dynamiquement).
-keep class com.racepredictor.predict.prototype.MoteurDartArrierePlan { *; }

# ─── 5. ENREGISTREMENT DES PLUGINS ─────────────────────────────────────────
#
#  `GeneratedPluginRegistrant` est généré et appelé par le moteur Flutter par
#  son nom de classe. Flutter le conserve normalement par ses propres règles,
#  mais la classe est dans le paquet de l'application : on la garde
#  explicitement (c'est le raccordement Flutter/Kotlin, exigé par A48).
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# ─── 6. WORKMANAGER (dépendance déclarée dans build.gradle.kts) ─────────────
#
#  `androidx.work:work-runtime-ktx:2.9.0` : WorkManager instancie le Worker
#  par réflexion à partir de son nom de classe. Sans cette règle, R8 peut le
#  supprimer. Portée : la seule classe de l'application qui est un Worker
#  (HippiqueWorker, déjà couverte au point 1) — on couvre en plus la base
#  Worker pour que la machinerie de WorkManager reste intacte.
-keep class androidx.work.Worker { *; }
-keep class androidx.work.ListenableWorker { *; }

# ─── 7. LIGNE DE STACK LISIBLE (diagnostic des erreurs natives) ─────────────
#
#  Conserve les attributs de source pour que les traces d'exception des
#  composants natifs restent lisibles dans les journaux de l'application.
#  N'EMPÊCHE ni la minification ni l'obfuscation.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
