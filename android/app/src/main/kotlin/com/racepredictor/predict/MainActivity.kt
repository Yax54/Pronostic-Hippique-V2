package com.racepredictor.predict

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import androidx.work.WorkManager

class MainActivity : FlutterActivity() {

    private val WIDGET_CHANNEL = "com.racepredictor.predict/widget"
    private val PERMISSIONS_CHANNEL = "com.racepredictor.predict/permissions"

    /** Canal du propriétaire natif de la file de notifications (R21 §3). */
    private val PREFS_NAME = "RacePredictorWidgetData"
    private val NOTIFICATION_PERMISSION_REQUEST_CODE = 1001
    private val NOTIFICATION_CHANNEL_ID = "race_predictor_alerts"

    // Callback pour résultat de permission
    private var permissionResult: MethodChannel.Result? = null

    // ★ v9.98 : stocke le deep link reçu avant que Flutter soit prêt
    private var pendingCourseKey: String? = null
    private var pendingTab: String? = null
    private var deepLinkGainPret = false
    private var widgetEnAttente: String? = null

    private fun recevoirWidget(i: Intent): Boolean {
        if (i.getStringExtra("deep_link_tab") != "widget_course") return false
        val cle = i.getStringExtra("deep_link_course_key")
        i.removeExtra("deep_link_tab")
        i.removeExtra("deep_link_course_key")
        if (cle == "programme" || cle?.matches(Regex("ci_[0-9a-f]{16}")) == true) {
            widgetEnAttente = cle
            livrerWidget()
        }
        return true
    }

    private fun livrerWidget() {
        if (!deepLinkGainPret) return
        val cle = widgetEnAttente ?: return
        val messenger = flutterEngine?.dartExecutor?.binaryMessenger ?: return
        widgetEnAttente = null
        MethodChannel(messenger,"com.racepredictor.predict/deep_link")
            .invokeMethod("openCourse",mapOf("courseKey" to cle, "tab" to "widget_course"))
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        HippiqueWorker.planifier(applicationContext)

        // ★ R21 §7 — NETTOYAGE DES DONNÉES DE COTE DEVENUES INUTILES.
        //
        //   Les trois familles de notifications de cote ont été supprimées :
        //   `alert_cote_chute_notifies_v1` et le fichier natif
        //   `hippique_cotes_saved` n'ont plus AUCUN producteur ni consommateur
        //   (vérifié par grep exhaustif sur lib/, android/, test/ et sur
        //   l'historique Git). Ils sont donc nettoyés physiquement ici.
        //
        //   POURQUOI ICI, ET PAS AILLEURS :
        //     • `onCreate` de `MainActivity` s'exécute une fois par lancement de
        //       l'application, sur le thread principal. C'est le point le plus
        //       simple et le plus précoce où un contexte applicatif est
        //       disponible ;
        //     • la routine est IDEMPOTENTE : sur une installation neuve ou déjà
        //       nettoyée, elle constate l'absence et n'agit pas ;
        //     • aucune donnée de cote exploitée par l'IA n'est concernée : les
        //       cotes utilisées par l'IA vivent dans `cote_tracker_mouvements_v1`
        //       et `cote_mouvements_live_v1`, qui ne sont PAS touchés ;
        //     • aucune notification déjà affichée n'est annulée : la routine
        //       n'appelle jamais `NotificationManager.cancelAll()`.
        //
        //   Aucune règle métier n'est ajoutée : c'est un effacement de données
        //   orphelines, explicitement autorisé.
        try {
            val rapport = NettoyageCotesObsoletes.executer(applicationContext)
            android.util.Log.i(
                "MainActivity",
                "R21 §7 nettoyage cotes : succès=${rapport.succes} " +
                    "fichierHérité=${rapport.fichierHeritePresent}" +
                    "→${rapport.fichierHeriteSupprime} " +
                    "clés=${rapport.clePhysiquePresente}/${rapport.cleLogiquePresente}" +
                    "→supprimées=${rapport.clesSupprimees}"
            )
        } catch (e: Exception) {
            // Un nettoyage qui échoue ne doit JAMAIS empêcher l'application de
            // démarrer. L'échec est journalisé, pas avalé silencieusement.
            android.util.Log.e(
                "MainActivity", "R21 §7 nettoyage cotes échoué : ${e.message}"
            )
        }

        // ★ v9.98 : app lancée depuis zéro via tap notification → stocker pour envoi après Flutter init
        if (intent?.let { recevoirWidget(it) } == true) return
        val courseKey = intent?.getStringExtra("deep_link_course_key")
        if (!courseKey.isNullOrEmpty()) {
            pendingCourseKey = courseKey
            pendingTab = intent?.getStringExtra("deep_link_tab") ?: "mes_paris"
        }
    }

    // ★ v9.84 : Deep link — lire l'intent quand l'app est déjà ouverte (foreground/background)
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        _handleDeepLinkIntent(intent)
    }

    private fun _handleDeepLinkIntent(intent: Intent) {
        if (recevoirWidget(intent)) return
        val courseKey = intent.getStringExtra("deep_link_course_key") ?: return
        val tab       = intent.getStringExtra("deep_link_tab") ?: "mes_paris"
        // A36 : pendant l'attente de propriété le handler Dart n'existe pas.
        if (courseKey.startsWith("gainTardif_") && !deepLinkGainPret) {
            pendingCourseKey = courseKey
            pendingTab = tab
            return
        }
        // Envoyer au Flutter via le canal deep link
        flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
            MethodChannel(messenger, "com.racepredictor.predict/deep_link")
                .invokeMethod("openCourse", mapOf("courseKey" to courseKey, "tab" to tab))
        }
    }

    // ★ v9.98 : appelé par Flutter quand il est prêt — envoie le deep link en attente
    private fun _flushPendingDeepLink() {
        val courseKey = pendingCourseKey ?: return
        if (courseKey.startsWith("gainTardif_") && !deepLinkGainPret) return
        val tab       = pendingTab ?: "mes_paris"
        pendingCourseKey = null
        pendingTab = null
        flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
            MethodChannel(messenger, "com.racepredictor.predict/deep_link")
                .invokeMethod("openCourse", mapOf("courseKey" to courseKey, "tab" to tab))
        }
    }

    // Le moteur fourni conserve les arguments de lancement et la restauration
    // de FlutterActivity. Il est détruit avec l'Activity comme auparavant.
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        MoteurProtegeGains(context, getFlutterShellArgs().toArray(),
            shouldRestoreAndSaveState(), null)

    override fun shouldDestroyEngineWithHost(): Boolean = true

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val moteurProtege = flutterEngine as? MoteurProtegeGains
            ?: error("Moteur de stockage non protégé")
        ProprietaireMoteurGains.inscrire(moteurProtege)

        // ── Canal Widget ────────────────────────────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidget" -> {
                        try {
                            val prefs: SharedPreferences =
                                applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            val brut = call.arguments as? Map<*, *> ?: error("Objet widget attendu")
                            val charge = WidgetSnapshot.lire(brut)
                            val cible = charge.stockage()
                            val avant = prefs.all
                            val editor = prefs.edit().clear()
                            cible.forEach { (k, v) -> editor.putString(k, v) }
                            if (!editor.commit() || prefs.all != cible) {
                                // Un commit refusé peut avoir changé la copie en RAM.
                                val retour = prefs.edit().clear()
                                avant.forEach { (k,v) -> if (v is String) retour.putString(k,v) }
                                check(retour.commit()) { "Restauration du widget impossible" }
                                error("Écriture du widget refusée")
                            }
                            check(WidgetSnapshot.relire(prefs.all).data == charge.data)
                            val manager = AppWidgetManager.getInstance(applicationContext)
                            val ids = manager.getAppWidgetIds(
                                ComponentName(applicationContext, RacePredictorWidget::class.java)
                            )
                            if (ids.isNotEmpty()) {
                                check(RacePredictorWidget.onUpdate(applicationContext, manager, ids)) {
                                    "Données enregistrées, actualisation partielle"
                                }
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("WIDGET_ERROR", e.message, null)
                        }
                    }
                    // ★ R21 §5 — LECTURE du fichier réellement écrit par le
                    //   widget. `lireDonneesActuelles()` (widget_service.dart)
                    //   lisait auparavant FlutterSharedPreferences, alors que
                    //   `updateWidget` ci-dessus écrit dans
                    //   RacePredictorWidgetData : deux fichiers distincts, donc
                    //   aucune donnée relue. Ce handler expose la MÊME source
                    //   de vérité au Dart, sans créer de troisième espace.
                    "lireWidgetData" -> {
                        try {
                            val prefs: SharedPreferences =
                                applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            val donnees = prefs.all
                            if (donnees.isEmpty()) result.success(emptyMap<String, String>())
                            else result.success(WidgetSnapshot.relire(donnees).data)
                        } catch (e: Exception) {
                            result.error("WIDGET_READ_ERROR", e.message, null)
                        }
                    }
                    // ★ R21 tour 4 — EFFACEMENT DU STOCKAGE NATIF DU WIDGET.
                    //
                    //   NÉCESSITÉ MESURÉE : `RacePredictorWidgetData` est un
                    //   fichier SharedPreferences SÉPARÉ de celui de
                    //   `shared_preferences` (`FlutterSharedPreferences`). Il
                    //   n'était donc touché par AUCUN effacement piloté depuis
                    //   Dart : après une réinitialisation complète, le widget
                    //   continuait d'afficher la course, le cheval, la
                    //   confiance et le gain de l'état aboli.
                    //
                    //   PÉRIMÈTRE : ce handler n'efface QUE ce fichier. Il ne
                    //   touche ni `FlutterSharedPreferences`, ni SQLite, ni le
                    //   fichier de déduplication du Worker
                    //   (`hippique_notif_sent_v1`). Les réinitialisations
                    //   PARTIELLES ne l'appellent pas : leur périmètre est
                    //   inchangé.
                    //
                    //   REDESSIN : on réveille ensuite chaque instance du
                    //   widget par l'action standard APPWIDGET_UPDATE, avec les
                    //   mêmes identifiants que le receiver, pour que l'écran
                    //   cesse immédiatement d'afficher les anciennes valeurs.
                    //   Aucune acquisition réseau, aucun calcul IA : le widget
                    //   réaffichera soit un état vide, soit ce que la nouvelle
                    //   génération écrira ensuite.
                    "effacerWidgetData" -> {
                        try {
                            val prefs = applicationContext
                                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            val editor = prefs.edit()
                            editor.clear()
                            check(editor.commit() && prefs.all.isEmpty()) { "Effacement refusé" }
                            val manager = AppWidgetManager.getInstance(applicationContext)
                            val ids = manager.getAppWidgetIds(
                                ComponentName(applicationContext, RacePredictorWidget::class.java)
                            )
                            if (ids.isNotEmpty()) {
                                val intent = android.content.Intent(
                                    applicationContext, RacePredictorWidget::class.java
                                ).apply {
                                    action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                                    putExtra(
                                        AppWidgetManager.EXTRA_APPWIDGET_IDS, ids
                                    )
                                }
                                applicationContext.sendBroadcast(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            // Échec REMONTÉ, jamais masqué : l'appelant Dart
                            // doit pouvoir distinguer « effacé » de « échec ».
                            result.error("WIDGET_CLEAR_ERROR", e.message, null)
                        }
                    }
                    "getWidgetCount" -> {
                        val manager = AppWidgetManager.getInstance(applicationContext)
                        val ids = manager.getAppWidgetIds(
                            ComponentName(applicationContext, RacePredictorWidget::class.java)
                        )
                        result.success(ids.size)
                    }
                    else -> result.notImplemented()
                }
            }

        // ── Canal FILE DE NOTIFICATIONS — propriétaire natif unique ────────
        //
        //  ★ R21 §2/§3 — Toutes les mutations de `hippique_pending_notifs`
        //  passent désormais par `FileNotifsNative`, sous son verrou commun.
        //  Ce canal ne fait que TRANSMETTRE des opérations ÉLÉMENTAIRES : il ne
        //  reçoit jamais une liste complète calculée par Dart, car cette liste
        //  proviendrait d'un cache Dart potentiellement obsolète — exactement
        //  le geste qui écrase un ajout natif.
        //
        //  Aucune règle métier n'est décidée ici : `FileNotifsNative` reproduit
        //  à l'identique les règles existantes et rend toujours l'état ACTUEL
        //  de la file, que Dart réinjecte dans son cache (voir `FileNotifsDart`).
        installerCanalFile(applicationContext, flutterEngine)

        // ── Canal Permissions Notifications ────────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSIONS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deepLinkGainPret" -> {
                        deepLinkGainPret = true
                        // Une alerte en attente reste prioritaire.
                        val alertePresente = pendingCourseKey != null
                        _flushPendingDeepLink()
                        if (alertePresente) widgetEnAttente = null else livrerWidget()
                        result.success(true)
                    }
                    "attendreMoteurGains" -> {
                        val h = android.os.Handler(android.os.Looper.getMainLooper())
                        val attente = object : Runnable {
                            override fun run() {
                                if (!ProprietaireMoteurGains.inscrit(flutterEngine) ||
                                    moteurProtege.estEnFermeture()) return
                                try {
                                    if (ProprietaireMoteurGains.essayer(
                                            applicationContext.filesDir, flutterEngine, true)) {
                                        result.success(true)
                                    } else {
                                        h.postDelayed(this, 100L)
                                    }
                                } catch (e: Exception) {
                                    result.error("PROPRIETAIRE_GAINS", e.message, null)
                                }
                            }
                        }
                        attente.run()
                    }
                    "checkNotificationPermission" -> {
                        result.success(isNotificationPermissionGranted())
                    }
                    "requestNotificationPermission" -> {
                        if (isNotificationPermissionGranted()) {
                            // Permission déjà accordée
                            createNotificationChannel()
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            // Android 13+ : demander la permission
                            permissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIFICATION_PERMISSION_REQUEST_CODE
                            )
                            // result sera appelé dans onRequestPermissionsResult
                        } else {
                            // Android < 13 : notifications accordées par défaut
                            createNotificationChannel()
                            result.success(true)
                        }
                    }
                    "openNotificationSettings" -> {
                        try {
                            val intent = Intent().apply {
                                action = Settings.ACTION_APP_NOTIFICATION_SETTINGS
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            try {
                                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.fromParts("package", packageName, null)
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (e2: Exception) {
                                result.error("SETTINGS_ERROR", e2.message, null)
                            }
                        }
                    }
                    // ★ NOUVELLE MÉTHODE : envoyer une vraie notification Android
                    "showNotification" -> {
                        try {
                            val args = call.arguments as? Map<*, *> ?: emptyMap<String, String>()
                            val title    = args["title"]     as? String ?: "Pronostic Hippique"
                            val body     = args["body"]      as? String ?: ""
                            val notifId  = (args["id"] as? Int) ?: System.currentTimeMillis().toInt()
                            val courseKey = args["courseKey"] as? String ?: "" // ★ v9.84 deep link

                            // Intent pour rouvrir l'app au tap — avec courseKey pour deep link
                            val tapIntent = Intent(applicationContext, MainActivity::class.java).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
                                if (courseKey.isNotEmpty()) {
                                    putExtra("deep_link_course_key", courseKey)
                                    putExtra("deep_link_tab", "mes_paris")
                                }
                            }
                            val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
                                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                            else PendingIntent.FLAG_UPDATE_CURRENT
                            val pendingIntent = PendingIntent.getActivity(
                                applicationContext, notifId, tapIntent, pendingFlags
                            )

                            createNotificationChannel()
                            val notif = NotificationCompat.Builder(applicationContext, NOTIFICATION_CHANNEL_ID)
                                .setSmallIcon(R.drawable.ic_notification)
                                .setContentTitle(title)
                                .setContentText(body)
                                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                                .setPriority(NotificationCompat.PRIORITY_HIGH)
                                .setAutoCancel(true)
                                .setContentIntent(pendingIntent)
                                .setVibrate(longArrayOf(0, 300, 200, 300))
                                .build()

                            val notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            notifManager.notify(notifId, notif)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("NOTIF_ERROR", e.message, null)
                        }
                    }
                    // ★ BLOC 3 / LOT 3 — A10 : VERSION RÉELLEMENT INSTALLÉE.
                    //
                    //   POURQUOI ICI, ET PAS UNE CONSTANTE DART :
                    //     la fiche « À propos » doit montrer la version que
                    //     l'utilisateur a EFFECTIVEMENT sur son appareil. Une
                    //     constante Dart (`_versionApplication` du service de
                    //     restauration) décrit les instantanés et ne garantit
                    //     rien sur l'APK installé ; une valeur codée en dur
                    //     dans le `pubspec` demanderait un asset et ne
                    //     prouverait rien de plus.
                    //   SOURCE DE VÉRITÉ : `PackageManager`, c'est-à-dire
                    //     l'archive réellement installée par le système.
                    //
                    //   ⚠️ LIMITE ASSUMÉE : cette branche n'a été vérifiée ni
                    //   par un test instrumenté ni sur un appareil — sa
                    //   compilation Android relève de la validation physique
                    //   restant à effectuer. Le côté Dart, lui, est couvert
                    //   par des témoins (valeur rendue, indisponibilité,
                    //   fermeture).
                    "versionApplication" -> {
                        try {
                            val info = packageManager.getPackageInfo(packageName, 0)
                            val versionName: String = info.versionName ?: ""
                            val versionCode: Long =
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    info.longVersionCode
                                } else {
                                    @Suppress("DEPRECATION")
                                    info.versionCode.toLong()
                                }
                            result.success(mapOf<String, Any>(
                                "versionName" to versionName,
                                "versionCode" to versionCode
                            ))
                        } catch (e: Exception) {
                            result.error("VERSION_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // Créer le canal de notification au démarrage
        createNotificationChannel()

        // ★ v9.98 : envoyer le deep link en attente (app lancée depuis zéro via notification)
        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
            _flushPendingDeepLink()
        }, 800)
    }

    /**
     * ★ R21 §3 — Traduit le résultat du propriétaire natif en structure
     * transportable par le canal.
     *
     * `ok` est PROPAGÉ tel quel : un refus du stockage ne doit jamais être
     * présenté comme un succès à Dart. `entrees` porte l'état ACTUEL de la
     * file, que Dart réinjecte dans son cache : c'est cette valeur-là qui est
     * la source de référence, jamais l'ancien instantané Dart.
     */
    companion object {
        private const val FILE_NOTIFS_CHANNEL = "com.racepredictor.predict/file_notifs"

        // Même adaptateur, même propriétaire natif, que le moteur ait une Activity ou non.
        fun installerCanalFile(applicationContext: Context, flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_NOTIFS_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "lire" -> {
                            val r = FileNotifsNative.lire(applicationContext)
                            result.success(versMap(r))
                        }
                        "ajouter" -> {
                            val entree = call.argument<String>("entree")
                            if (entree == null) {
                                result.error("ARG", "entree manquante", null)
                            } else {
                                result.success(versMap(FileNotifsNative.ajouter(applicationContext, entree)))
                            }
                        }
                        "retirer" -> {
                            val entree = call.argument<String>("entree")
                            if (entree == null) {
                                result.error("ARG", "entree manquante", null)
                            } else {
                                result.success(versMap(FileNotifsNative.retirer(applicationContext, entree)))
                            }
                        }
                        "retirerLot" -> {
                            val lot = call.argument<List<String>>("entrees")
                            result.success(
                                versMap(FileNotifsNative.retirerLot(applicationContext, lot?.toSet() ?: emptySet()))
                            )
                        }
                        "migrer" -> {
                            result.success(versMap(FileNotifsNative.migrer(applicationContext)))
                        }
                        "remplacer" -> {
                            val lot = call.argument<List<String>>("entrees")
                            result.success(
                                versMap(FileNotifsNative.remplacer(applicationContext, lot ?: emptyList()))
                            )
                        }
                        "effacer" -> {
                            result.success(versMap(FileNotifsNative.effacer(applicationContext)))
                        }
                        "nettoyerPerimees" -> {
                            result.success(
                                versMap(FileNotifsNative.nettoyerPerimees(applicationContext, System.currentTimeMillis()))
                            )
                        }
                        // ★ R21 §6/§8 — état de persistance INCERTAIN.
                        //
                        //   `resynchroniserDepuisDisque` a été SUPPRIMÉE : elle
                        //   s'appuyait sur `SharedPreferences.reload()`, méthode
                        //   qui n'existe pas dans l'API Android. Compilée contre
                        //   le vrai android.jar, elle rendait
                        //   `error: unresolved reference 'reload'`.
                        //
                        //   Ces deux opérations n'utilisent que l'API publique
                        //   réellement disponible.
                        "etatPersistance" -> {
                            result.success(
                                versMap(FileNotifsNative.etatPersistance(applicationContext))
                            )
                        }
                        "reparerApresRefus" -> {
                            val lot = call.argument<List<String>>("entrees")
                            result.success(
                                versMap(
                                    FileNotifsNative.reparerApresRefus(
                                        applicationContext, lot ?: emptyList()
                                    )
                                )
                            )
                        }
                        // ★ R21 §6/§8 — BRANCHE `etatPersiste` SUPPRIMÉE (G.63).
                        //
                        //   Elle appelait `FileNotifsNative.etatPersisteSousVerrou`,
                        //   que `dbadada` avait retirée en la remplaçant par
                        //   `reparerApresRefus` — sans retirer cet appel, ce qui
                        //   laissait `Unresolved reference 'etatPersisteSousVerrou'`
                        //   à la compilation. La méthode n'a JAMAIS été rétablie :
                        //   elle rendait un encodage issu de `mMap` (carte mémoire),
                        //   qui n'est pas une preuve de persistance et contredit
                        //   l'arbitrage §6/§8. Aucun consommateur Dart ne
                        //   l'appelait plus. La donnée est supprimée des deux côtés ;
                        //   la lecture de l'état réel reste `etatPersistance`
                        //   (`ok` toujours `false`) et la réparation `reparerApresRefus`.
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ERREUR_NATIF", e.message, e.javaClass.simpleName)
                }
            }

        }

        private fun versMap(r: FileNotifsNative.Resultat): Map<String, Any> = mapOf(
        "ok" to r.ok,
        "entrees" to r.entrees,
        "motif" to r.motif
    )

    }

    private fun isNotificationPermissionGranted(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            // Sur Android < 13, on vérifie si les notifications sont activées globalement
            val notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notifManager.areNotificationsEnabled()
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                "Alertes Pronostic Hippique",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alertes de courses : départ imminent, résultats, paris"
                enableVibration(true)
                enableLights(true)
            }
            val notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notifManager.createNotificationChannel(channel)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (granted) {
                createNotificationChannel()
            }
            permissionResult?.success(granted)
            permissionResult = null
        }
    }
}
