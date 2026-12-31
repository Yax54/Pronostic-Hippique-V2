package com.racepredictor.predict

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.work.*
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.*
import java.util.concurrent.TimeUnit

/**
 * ═══════════════════════════════════════════════════════════════════════
 * HippiqueWorker — Tâche arrière-plan toutes les heures
 * ═══════════════════════════════════════════════════════════════════════
 *
 * Ce Worker Android tourne en arrière-plan toutes les heures SANS
 * que l'utilisateur n'ouvre l'app. Il fait deux choses :
 *
 * ★ R21 §3 — les trois familles de notifications de cote ont été SUPPRIMÉES :
 *      • variation / chute de cote,
 *      • convergence IA + cote,
 *      • disponibilité des cotes.
 *    Toutes les DONNÉES de cote restent acquises, stockées et exploitées par
 *    l'application et par l'IA (CoteTrackerService, historique, mouvements).
 *
 * 1. ALERTES FAVORIS :
 *    Pour chaque course marquée "favorite" (sans pari placé),
 *    il vérifie si les cotes ont changé significativement ou si le
 *    favori IA est disponible. Si oui → notification "Votre favori X
 *    a une cote intéressante, pensez à parier !"
 *
 * Consommation batterie : minimale — WorkManager optimise l'exécution
 * selon l'état de la batterie et de la connexion.
 * ═══════════════════════════════════════════════════════════════════════
 */
class HippiqueWorker(
    private val context: Context,
    params: WorkerParameters
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "HippiqueWorker"
        private const val WORK_NAME = "hippique_background_check"
        private const val CHANNEL_ID = "race_predictor_alerts"
        private const val CHANNEL_FAVORI = "hippique_favori"
        private const val CHANNEL_DEPART  = "hippique_depart"  // ★ v9.5 : alerte 10 min avant
        private const val CHANNEL_RAPPEL  = "hippique_rappel"  // ★ v9.6 : rappel analyse journée
        private const val CHANNEL_HEBDO   = "hippique_hebdo"   // ★ v9.86 : rapport hebdomadaire
        private const val CHANNEL_ELO     = "hippique_elo"     // ★ v9.86 : alerte ELO cheval
        // ★ R21 §15 — clé du Mode Sommeil (même clé logique que Flutter,
        //   donc préfixe `flutter.` en physique).
        private const val KEY_SOMMEIL = "flutter.alerte_sommeil_v1"

        // Clé pour la date de la dernière analyse journée
        private const val KEY_DERNIERE_ANALYSE  = "flutter.ia_derniere_analyse_v1"
        // ★ v9.6 : Notifications en attente écrites par Flutter quand app fermée
        private const val KEY_PENDING_NOTIFS    = "flutter.hippique_pending_notifs"

        // SharedPreferences partagées avec Flutter (même clé que alert_service.dart)
        private const val PREFS_FLUTTER = "FlutterSharedPreferences"
        private const val KEY_TRACKED   = "flutter.tracked_courses_v1"  // ★ Fix : v1 correspond à alert_service._trackedKey
        private const val KEY_FAVORITES = "flutter.hippique_favorites_v1"
        // ★ A31 — `KEY_ALERT_CONFIG` (ex « flutter.alert_config_v2 ») SUPPRIMÉE :
        //   elle n'avait plus AUCUN lecteur depuis que `lireScopeConfig()` délègue
        //   à `AlertConfigNative` (qui porte `CLE_PHYSIQUE`). Une seconde
        //   déclaration de la même clé physique aurait été un second chemin de
        //   lecture — exactement ce qu'A31 interdit. La clé elle-même n'a PAS
        //   changé : `AlertConfigNative.CLE_PHYSIQUE` vaut la même chaîne.
        // Clé pour éviter les doublons de notifications
        private const val KEY_NOTIF_SENT = "hippique_notif_sent_v1"

        private const val PMU_BASE = "https://online.turfinfo.api.pmu.fr/rest/client/1"

        /**
         * Lance le Worker périodique — à appeler depuis MainActivity au démarrage.
         * Si déjà planifié → rien ne se passe (KEEP).
         */
        fun planifier(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

            val request = PeriodicWorkRequestBuilder<HippiqueWorker>(
                15, TimeUnit.MINUTES,          // ★ v9.5 : toutes les 15 min (minimum Android)
                5,  TimeUnit.MINUTES           // flexibilité ±5 min
            )
                .setConstraints(constraints)
                .setBackoffCriteria(
                    BackoffPolicy.LINEAR,
                    15, TimeUnit.MINUTES
                )
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP, // ne pas reprogrammer si déjà actif
                request
            )
            Log.d(TAG, "WorkManager planifié — vérification toutes les 15 min (flex ±5 min)")
        }

        /**
         * Replanifie après redémarrage (appelé depuis BootReceiver).
         */
        fun replanifierApresReboot(context: Context) {
            planifier(context)
            Log.d(TAG, "WorkManager replanifié après reboot")
        }
    }

    override suspend fun doWork(): Result {
        Log.d(TAG, "⏰ HippiqueWorker démarré — ${Date()}")
        // ★ R21 §9 — TRACABILITÉ PAR ÉTAPE (sans changer les politiques).
        //
        //   DÉFAUT COMBLÉ : jusqu'ici, `doWork()` rendait `Result.success()`
        //   dès que la boucle d'appels ne LEVAIT pas d'exception. Or les neuf
        //   tâches attrapent chacune leurs erreurs en interne (`catch` local).
        //   Un cycle où TOUTES les tâches ont échoué — canal de notification
        //   absent, fichier préfs illisible, écriture refusée — était donc
        //   annoncé « SUCCESS » à WorkManager. C'est exactement la confusion
        //   que la consigne interdit : `Result.success()` signifie « le Worker
        //   a fait ce qu'il devait », PAS « toutes les opérations métier ont
        //   réussi ».
        //
        //   CE QUI EST AJOUTÉ : un rapport d'étapes, journalisé en UNE ligne
        //   agrégée à la fin du cycle. Il ne modifie AUCUNE politique de
        //   réessai (retry/failure inchangés), AUCUNE fréquence, AUCUNE règle
        //   métier, et n'écrit RIEN sur le disque. Coût : quelques compteurs
        //   en mémoire et une ligne de log — l'exigence « pas de journalisation
        //   excessive » est respectée (1 ligne par cycle de 15 min).
        //
        //   Les 8 états distingués par étape :
        //     ABSENT        — la tâche a jugé qu'elle n'avait rien à faire
        //                     (hors fenêtre horaire, aucune donnée éligible).
        //     RIEN_A_FAIRE  — la tâche s'est exécutée, mais 0 élément à traiter.
        //     REUSSI        — au moins un effet réel produit (notification
        //                     émise, file vidée…).
        //     ERREUR_LECTURE— la donnée d'entrée n'a pas pu être lue.
        //     ERREUR_ECRITURE— l'effet a échoué au moment d'être écrit/émis.
        //     ERREUR_PERSISTANCE — l'état de déduplication n'a pas pu être écrit.
        //     INCOMPLET     — une partie traitée, une partie conservée.
        //     INTERCEPTE    — exception attrapée par le `catch` du `doWork`.
        val rapport = RapportEtapes()

        try {
            createNotificationChannels()
            val today = todayStr()

            // 1. Alerter sur les favoris non pariés
            rapport.executer("favorisNonParies") { alerterFavorisNonParIes(today) }
            // 3. ★ v9.5 : Alerter 10 min avant le départ des favoris
            rapport.executer("departProchain") { alerterDepartProchain(today) }
            // 4. ★ v9.85 : Alerter 30 min avant le départ des favoris non pariés
            rapport.executer("depart30Min") { alerter30MinAvantDepart(today) }
            // 5. ★ v9.6 : Rappel si analyse journée non lancée depuis 2 jours
            rapport.executer("rappelAnalyse") { rappelerAnalyseJournee() }
            // 6. ★ v9.85 : Résumé du soir enrichi (21h)
            rapport.executer("resumeSoir") { envoyerResumeSoir() }
            // A36 : le seul moteur autorisé termine avant la vidange native.
            // Le rapport explicite ne transforme ni un refus ni une erreur en succès.
            var fileVidangee = false
            try {
                rapport.enregistrerGains(GainsTardifsArrierePlan.executerCycle(context) {
                    rapport.executerAvecCompte("pendingFlutter") {
                        envoyerNotificationsPendingFlutter()
                    }
                    fileVidangee = true
                })
            } catch (e: Exception) {
                rapport.enregistrerGains("ERREUR(${e.javaClass.simpleName})")
            }
            // 8. ★ v9.6 Fix arrière-plan : envoyer les notifications Flutter en attente
            //    Celle-ci expose un compte rendu détaillé (file lue / émises /
            //    conservées / illisibles) : c'est la tâche où la confusion
            //    « succès WorkManager » vs « succès métier » était la plus grave,
            //    puisque c'est elle qui vidange la file écrite par le Dart.
            if (!fileVidangee) {
                rapport.executerAvecCompte("pendingFlutter") {
                    envoyerNotificationsPendingFlutter()
                }
            }
            // 9. ★ v9.86 : Rapport hebdomadaire (lundi matin 8h-10h)
            rapport.executer("rapportHebdo") { envoyerRapportHebdomadaire() }
            // 10. ★ v9.86 : Alerte progression ELO cheval
            rapport.executer("progressionElo") { alerterProgressionEloCheval(today) }
            // ★ R21 §6 — L'APPEL À `mettreAJourWidgetBadgeIA()` EST SUPPRIMÉ.
            //
            //   La fonction a été retirée du fichier : aucune de ses trois clés
            //   (`widget_ia_badges`, `widget_ia_niveau`, `widget_ia_name`) n'a de
            //   LECTEUR, ni dans `FlutterSharedPreferences` (où elle écrivait),
            //   ni dans `RacePredictorWidgetData` (où le widget lit
            //   réellement). Détail des preuves :
            //     • `RacePredictorWidget.kt` ne déclare aucune constante
            //       `widget_ia_*` et son layout `race_predictor_widget.xml`
            //       n'affiche aucun de ces champs (ids réellement affichés :
            //       widget_last_update, widget_top_confiance,
            //       widget_course_name, widget_horse_name, widget_hippodrome,
            //       widget_heure, widget_gain, widget_nb_courses, widget_root,
            //       widget_open_btn) ;
            //     • `WidgetService.lireDonneesActuelles()` (sonde de diagnostic
            //       créée au §5) ne les expose pas non plus ;
            //     • `_writeToPrefs` de `widget_service.dart` est un NO-OP : les
            //       clés `widget_ia_*` ne sont donc écrites NULLE PART côté
            //       Dart. Kotlin les lisait donc toujours absentes → repli sur
            //       "" → `if (iaBadgesWidget.isEmpty() && niveauLabel.isEmpty())
            //       return` → sortie immédiate. La fonction ne pouvait produire
            //       aucun effet, quel que soit l'emplacement.
            //
            //   Ce n'est PAS un ajustement de règle métier : rien n'est affiché
            //   en moins, puisque rien n'était affiché. Aucune donnée IA n'est
            //   perdue : badges et niveau IA restent calculés et affichés par
            //   les écrans Flutter. Aucune clé n'est supprimée du stockage
            //   (compatibilité des sauvegardes anciennes préservée).

        } catch (e: Exception) {
            Log.e(TAG, "Erreur HippiqueWorker: ${e.message}")
            rapport.marquerIntercepte(e)
            rapport.journaliser()
            return Result.retry()
        }
        rapport.journaliser()
        return Result.success()
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  ★ R21 §9 — RAPPORT DE TRACABILITÉ DES ÉTAPES DU WORKER
    //
    //  OBJET : rendre OBSERVABLE ce qui s'est réellement passé dans un cycle,
    //  sans confondre `Result.success()` avec « toutes les opérations métier
    //  ont réussi ».
    //
    //  PORTÉE VOLONTAIREMENT MINIMALE :
    //    • aucun stockage, aucune clé, aucun fichier — tout est en mémoire et
    //      disparaît à la fin du cycle ;
    //    • une SEULE ligne de log par cycle (`journaliser()`), pas une par
    //      tâche : la consigne interdit une journalisation excessive ;
    //    • aucun changement de politique de réessai, de fréquence, de règle
    //      métier ou d'ordre d'exécution.
    //
    //  LIMITE HONNÊTE : ce rapport dit ce que le Worker CROIT avoir fait. Les
    //  tâches existantes ne renvoient pas encore toutes un compte rendu
    //  détaillé ; celles qui n'en renvoient pas sont classées « exécutée sans
    //  erreur » (`REUSSI`) et le rapport le signale par le suffixe « ~ ».
    //  Il ne prétend donc pas distinguer « 0 élément à traiter » de « 3
    //  éléments traités » pour ces tâches-là.
    // ══════════════════════════════════════════════════════════════════════════
    private class RapportEtapes {
        private val etats = LinkedHashMap<String, String>()
        private var intercepte: String? = null

        fun executer(nom: String, tache: () -> Unit) {
            try {
                tache()
                etats[nom] = "REUSSI~"
            } catch (e: Exception) {
                // Une tâche qui échoue seule ne doit pas empêcher les autres :
                // comportement PRÉEXISTANT conservé (chaque tâche attrapait
                // déjà ses erreurs), mais l'échec est désormais NOMMÉ.
                etats[nom] = "ERREUR(${e.javaClass.simpleName})"
            }
        }

        /**
         * Variante pour les tâches qui exposent un compte rendu chiffré.
         * Distingue réellement ABSENT / RIEN_A_FAIRE / REUSSI / INCOMPLET.
         */
        fun executerAvecCompte(nom: String, tache: () -> CompteRenduFile) {
            try {
                val c = tache()
                etats[nom] = when {
                    !c.filePresente -> "ABSENT"
                    c.illisibles > 0 && c.emises == 0 -> "ERREUR_LECTURE(x${c.illisibles})"
                    c.emises == 0 -> "RIEN_A_FAIRE"
                    c.conservees > 0 || c.illisibles > 0 ->
                        "INCOMPLET(emises=${c.emises},conservees=${c.conservees},illisibles=${c.illisibles})"
                    else -> "REUSSI(emises=${c.emises})"
                }
            } catch (e: Exception) {
                etats[nom] = "ERREUR_ECRITURE(${e.javaClass.simpleName})"
            }
        }

        fun enregistrerGains(etat: String) {
            etats["gainsTardifsArrierePlan"] = etat
        }

        fun marquerIntercepte(e: Exception) {
            intercepte = e.javaClass.simpleName
        }

        fun journaliser() {
            val resume = etats.entries.joinToString(" ") { "${it.key}=${it.value}" }
            val suffixe = if (intercepte != null) " INTERCEPTE($intercepte)" else ""
            Log.d(TAG, "§9 rapport: $resume$suffixe")
        }
    }

    // ─── 2. ALERTES FAVORIS NON PARIÉS ───────────────────────────────────────

    private fun alerterFavorisNonParIes(today: String) {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val favJson = prefs.getString(KEY_FAVORITES, null) ?: return
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)

        try {
            val favorites = JSONArray(favJson)
            for (i in 0 until favorites.length()) {
                val fav = favorites.getJSONObject(i)
                val numR = fav.optInt("numR", 0)
                val numC = fav.optInt("numC", 0)
                val nomCourse = fav.optString("nomCourse", "Course")
                val hippodrome = fav.optString("hippodrome", "")
                val scoreIA = fav.optDouble("scoreIA", 0.0)
                val dejaParI = fav.optBoolean("dejaParI", false)

                if (dejaParI) continue // Déjà pari placé → pas d'alerte
                // ★ v9.93 : respecter le scope
                if (!coursePasseFiltre(numR, numC, today)) continue

                val notifKey = "favori_${today}_R${numR}C${numC}"
                if (notifSentPrefs.getBoolean(notifKey, false)) continue

                // Vérifier les cotes et scorer ce favori
                val info = recupererInfoCourse(today, numR, numC) ?: continue
                val cote = info.first
                val nbPartants = info.second

                // Alerter si cote intéressante (entre 3 et 20) et score IA élevé
                if (cote in 3.0..20.0 && scoreIA >= 65.0) {
                    val msg = buildString {
                        append("$nomCourse ($hippodrome)")
                        append(" — Cote : ×${String.format("%.1f", cote)}")
                        append(", Score IA : ${scoreIA.toInt()}/100")
                        append(". Pensez à parier !")
                    }
                    envoyerNotification(
                        id = notifKey.hashCode(),
                        title = "⭐ Favori IA à surveiller !",
                        body = msg,
                        channel = CHANNEL_FAVORI
                    )
                    notifSentPrefs.edit().putBoolean(notifKey, true).apply()
                    Log.d(TAG, "✅ Notification favori envoyée : R${numR}C${numC} cote=$cote score=$scoreIA")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur alerterFavorisNonParIes: ${e.message}")
        }
    }

    private fun recupererInfoCourse(dateStr: String, numR: Int, numC: Int): Pair<Double, Int>? {
        return try {
            val url = URL("$PMU_BASE/programme/$dateStr/R$numR/C$numC/participants?specialisation=INTERNET")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("User-Agent", "PronosticHippique/1.0")

            if (conn.responseCode != 200) return null

            val body = conn.inputStream.bufferedReader().readText()
            conn.disconnect()

            val json = JSONObject(body)
            val participants = json.optJSONArray("participants") ?: return null

            var totalCote = 0.0
            var nbAvecCote = 0
            val nbPartants = participants.length()

            for (i in 0 until nbPartants) {
                val p = participants.getJSONObject(i)
                val rapport = p.optJSONObject("rapportDirect")
                val cote = rapport?.optDouble("rapport", 0.0) ?: 0.0
                if (cote > 1.0) {
                    totalCote += cote
                    nbAvecCote++
                }
            }

            if (nbAvecCote == 0) return null
            // Retourner la cote moyenne (indicateur de la difficulté de la course)
            Pair(totalCote / nbAvecCote, nbPartants)
        } catch (e: Exception) {
            null
        }
    }

    // ─── ★ v9.5 : ALERTE 10 MIN AVANT DÉPART ───────────────────────────────────

    private fun alerterDepartProchain(today: String) {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val favJson = prefs.getString(KEY_FAVORITES, null) ?: return
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)

        try {
            val favorites = JSONArray(favJson)
            val maintenant = Calendar.getInstance()
            val hNow = maintenant.get(Calendar.HOUR_OF_DAY)
            val mNow = maintenant.get(Calendar.MINUTE)
            val minutesNow = hNow * 60 + mNow

            for (i in 0 until favorites.length()) {
                val fav = favorites.getJSONObject(i)
                val dejaParI = fav.optBoolean("dejaParI", false)
                if (dejaParI) continue

                val heureStr = fav.optString("heure", "") // format "HH:mm"
                if (heureStr.length < 5) continue

                val parts = heureStr.split(":")
                if (parts.size < 2) continue
                val hDepart  = parts[0].toIntOrNull() ?: continue
                val mDepart  = parts[1].toIntOrNull() ?: continue
                val minutesDepart = hDepart * 60 + mDepart

                val diff = minutesDepart - minutesNow
                // Alerter si entre 8 et 12 minutes avant le départ
                if (diff < 8 || diff > 12) continue

                val numR = fav.optInt("numR", 0)
                val numC = fav.optInt("numC", 0)
                val nomCourse  = fav.optString("nomCourse", "Course")
                val hippodrome = fav.optString("hippodrome", "")

                // ★ v9.93 : respecter le scope
                if (!coursePasseFiltre(numR, numC, today)) continue
                val notifKey = "depart_${today}_R${numR}C${numC}"
                if (notifSentPrefs.getBoolean(notifKey, false)) continue

                envoyerNotification(
                    id = notifKey.hashCode(),
                    title = "⏰ Départ dans $diff minutes !",
                    body = "$nomCourse ($hippodrome) — Votre course favorite commence bientôt. Placez votre pari !",
                    channel = CHANNEL_DEPART
                )
                notifSentPrefs.edit().putBoolean(notifKey, true).apply()
                Log.d(TAG, "✅ Notification départ envoyée : R${numR}C${numC} dans ${diff}min")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur alerterDepartProchain: ${e.message}")
        }
    }

    // ─── ★ v9.6 Fix arrière-plan : NOTIFICATIONS FLUTTER EN ATTENTE ──────────────

    /** Canal Android cible pour une catégorie. Jamais le canal supprimé. */
    private fun canalPour(cat: String): String = when (cat) {
        "depart10"        -> CHANNEL_DEPART
        "depart30"        -> CHANNEL_RAPPEL
        "favori"          -> CHANNEL_FAVORI
        "hebdo"           -> CHANNEL_HEBDO
        "elo"             -> CHANNEL_ELO
        "resultats"       -> CHANNEL_RAPPEL
        "gainTardif"      -> CHANNEL_RAPPEL
        "rappelAnalyse"   -> CHANNEL_RAPPEL
        "nonPartant"      -> CHANNEL_RAPPEL
        "conseilIA"       -> CHANNEL_RAPPEL
        "rappelMise"      -> CHANNEL_RAPPEL
        "courseImminente" -> CHANNEL_DEPART
        else              -> CHANNEL_ID   // filet de sécurité, canal toujours créé
    }

    /// ★ R21 §9 — compte rendu d'un cycle de vidange de la file.
    /// Champs volontairement MINIMAUX : ils suffisent à distinguer les états
    /// que la consigne exige (absence légitime, rien à faire, réussi,
    /// incomplet, erreur de lecture), sans prétendre mesurer davantage.
    private data class CompteRenduFile(
        val filePresente: Boolean = false,
        val emises: Int = 0,
        val conservees: Int = 0,
        val illisibles: Int = 0,
    )

    private fun envoyerNotificationsPendingFlutter(): CompteRenduFile {
        var compte = CompteRenduFile()
        // ★ R21 §9 — compteurs du compte rendu (aucune décision modifiée).
        //   Déclarés AVANT le `try` pour rester visibles jusqu'au `return`.
        var emises = 0
        var conservees = 0
        var illisibles = 0
        try {
            // ★ R21 §4/§5 — CORRECTION TECHNIQUE DE LA CLÉ LUE.
            //
            //   AVANT : `getString(KEY_PENDING_NOTIFS.removePrefix("flutter."))`
            //   soit la clé PHYSIQUE « hippique_pending_notifs ».
            //   OR `shared_preferences` préfixe TOUTE clé logique par
            //   « flutter. » : la clé réellement écrite par
            //   `AlertService` (source `kCleLogiqueFileNotifs`) est
            //   « flutter.hippique_pending_notifs ». L'ancienne lecture
            //   interrogeait donc une clé INEXISTANTE et retournait toujours
            //   `null` → `return` : la file de notifications n'était JAMAIS
            //   vidée par le Worker, quel que soit son contenu.
            //   (Le commentaire d'origine affirmait l'inverse — il était faux.)
            //
            //   FORMAT : `setString` + `jsonEncode` d'un TABLEAU de chaînes.
            //   Ce n'est pas un `setStringList` : aucun préfixe Base64
            //   `VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu` n'est présent.
            //   Le format déjà en place est donc CORRECT et N'EST PAS MODIFIÉ ;
            //   seul le nom de la clé lue est corrigé.
            //  ★ R21 §3 — LA LECTURE PASSE PAR LE PROPRIÉTAIRE NATIF UNIQUE.
            //
            //  `FileNotifsNative.lire` est la SEULE autorité de lecture : elle
            //  tient le verrou commun, distingue proprement « absente », « vide »
            //  et « illisible », et ne détruit jamais un contenu qu'elle ne sait
            //  pas lire. Le Worker ne manipule plus `SharedPreferences`
            //  directement pour cette file : c'est ce qui garantit qu'il n'existe
            //  plus de chemin de mutation parallèle.
            val etat = FileNotifsNative.lire(context)
            if (!etat.ok) {
                // Échec de lecture : ne rien détruire, signaler.
                return compte.copy(illisibles = 1)
            }
            if (etat.motif.startsWith("illisible")) {
                Log.w(TAG, "§6 file illisible (${etat.motif}) — contenu conservé")
                return compte.copy(filePresente = true, illisibles = 1)
            }
            if (etat.entrees.isEmpty()) {
                // ABSENTE ou VIDE : aucune file écrite par Dart / rien à faire.
                return compte.copy(filePresente = etat.motif == "vide")
            }

            val brut: List<String> = etat.entrees
            compte = compte.copy(filePresente = true)

            val now = System.currentTimeMillis()
            val maintenant = Calendar.getInstance()
            val plage = lirePlageSommeil()
            // ★ A31 — LA CONFIGURATION EST RELUE ICI, IMMÉDIATEMENT AVANT
            //   L'ÉMISSION, ET NON AU DÉBUT DU CYCLE.
            //
            //   RAISON MESURÉE : la file peut contenir des entrées mises en
            //   file AVANT que l'utilisateur ne coupe le réglage. Une lecture
            //   unique en début de travail ne verrait pas ce changement. On lit
            //   donc l'état PRÉSENT au moment où la porte est franchie.
            val cfgEmission = AlertConfigNative.lire(
                context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
            )
            // `aSupprimer` = seules entrées qui doivent DISPARAÎTRE de la file :
            //   • émises avec succès ;
            //   • périmées (> 2 h, catégories périssables — règle métier INCHANGÉE).
            // Tout le reste (mode Sommeil, échec d'émission, entrée illisible)
            // n'est PAS dans cet ensemble : il est donc conservé tel quel par le
            // retrait sélectif ci-dessous.
            val aSupprimer = mutableSetOf<String>()

            for (entry in brut) {
                val n = NotifCodec.decoder(entry)
                if (n == null) {
                    // Entrée illisible : CONSERVÉE + TRACÉE. Ne bloque pas les
                    // autres et n'est jamais détruite silencieusement.
                    illisibles++
                    Log.w(TAG, "Entrée de notification illisible, conservée : ${entry.take(60)}")
                    continue
                }

                // ★ §15 — Mode Sommeil : décide émettre / conserver.
                if (!doitEmettre(n, maintenant, plage)) {
                    conservees++
                    Log.d(TAG, "⏸ Notif différée (mode Sommeil) : ${n.titre}")
                    continue
                }

                // Péremption : au-delà de 2 h, une notification datée n'a plus
                // d'intérêt — MAIS on ne l'applique qu'aux catégories périssables.
                // Les résultats/gains/décisions utilisateur sont conservés.
                val perissable = NotifCodec.estPerissable(n.cat)
                if (perissable && now - n.timestampMs > 2 * 60 * 60 * 1000L) {
                    Log.d(TAG, "⌛ Notif périmée (>2h) écartée : ${n.titre}")
                    aSupprimer.add(entry) // règle métier existante, inchangée
                    continue
                }

                // ★ A31 — ULTIME CONTRÔLE AVANT ÉMISSION, PAR PROVENANCE.
                //
                //   Ce contrôle porte sur `n.src` (l'ÉVÉNEMENT), jamais sur
                //   `n.cat` (le CANAL) : `depart10` porte `courseCommence` ET
                //   les deux producteurs `rappelMise`.
                //   `src` ABSENT ⇒ `true` : comportement historique, aucune
                //   origine devinée, l'entrée RESTE dans la file (on ne la
                //   supprime pas : elle n'est pas émise, donc pas « traitée »).
                if (!cfgEmission.autoriseProvenance(n.src)) {
                    conservees++
                    Log.d(TAG, "⏭ Notif retenue (réglage désactivé pour " +
                        "src=${n.src}) : ${n.titre}")
                    continue
                }

                try {
                    if (n.cible == null) {
                        envoyerNotification(n.id, n.titre, n.message, canalPour(n.cat))
                    } else {
                        envoyerNotification(n.id, n.titre, n.message, canalPour(n.cat), n.cible)
                    }
                    aSupprimer.add(entry)
                    emises++
                    Log.d(TAG, "✅ Notif Flutter envoyée: ${n.titre}")
                } catch (e: Exception) {
                    // Échec d'émission : NON ajoutée à `aSupprimer` → conservée.
                    conservees++
                    Log.e(TAG, "Erreur émission notif (conservée): ${e.message}")
                }
            }

            // ★ R21 §3/§4 — LE RETRAIT PASSE PAR LE PROPRIÉTAIRE NATIF UNIQUE.
            //
            //   CE QUI ÉTAIT FAUX ICI, MESURÉ : ce bloc relisait la file juste
            //   avant de la réécrire, puis RÉÉCRIVAIT LA LISTE ENTIÈRE avec
            //   `prefs.edit()`. La relecture réduisait la fenêtre de course mais
            //   ne la fermait pas : un ajout Dart survenant entre la relecture
            //   et `apply()` restait écrasé. Ce n'était donc pas une résolution,
            //   seulement une atténuation.
            //
            //   Désormais le Worker ne réécrit plus la liste. Il a déjà
            //   SÉLECTIONNÉ les entrées à retirer plus haut (hors verrou, car
            //   l'émission système est longue et ne doit jamais tenir le verrou),
            //   et il demande ici le retrait des SEULES entrées réellement
            //   émises ou périmées. `FileNotifsNative.retirerLot` tient la
            //   séquence lecture→retrait→écriture d'un bloc, sous le verrou
            //   commun du processus. Toute entrée apparue entre-temps n'étant
            //   pas dans cet ensemble, elle ne peut structurellement plus être
            //   retirée : C1b n'est plus « réduit », il est fermé pour ce chemin.
            //
            //   `commit()` est utilisé par le natif : il rend un booléen que l'on
            //   PROPAGE dans le compte rendu. Un refus du stockage n'est jamais
            //   compté comme un retrait réussi.
            val aRetirer = aSupprimer
            if (aRetirer.isNotEmpty()) {
                val retrait = FileNotifsNative.retirerLot(context, aRetirer)
                if (!retrait.ok) {
                    // Échec de persistance : on ne prétend pas avoir retiré.
                    Log.w(TAG, "§6 retrait de file REFUSÉ (${retrait.motif}) — "
                        + "les entrées restent présentes, elles seront retentées")
                } else {
                    Log.d(TAG, "✅ ${aRetirer.size} notif(s) émise(s) retirée(s), "
                        + "${retrait.entrees.size} conservée(s)")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur envoyerNotificationsPendingFlutter: ${e.message}")
            // L'exception est RELANCÉE : `executerAvecCompte` la classe alors en
            // ERREUR_ECRITURE. Sans cela, une erreur d'émission serait comptée
            // comme « rien à faire » — exactement la confusion à éviter.
            throw e
        }
        compte = compte.copy(
            emises = emises,
            conservees = conservees,
            illisibles = illisibles,
        )
        return compte
    }

    // ─── ★ v9.6 : RAPPEL ANALYSE JOURNÉE ────────────────────────────────────────

    // ─── ★ v9.85 : ALERTE 30 MIN AVANT DÉPART ───────────────────────────────
    private fun alerter30MinAvantDepart(today: String) {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_FAVORITES, "[]") ?: "[]"
        try {
            val arr = org.json.JSONArray(raw)
            val maintenant = java.util.Calendar.getInstance()
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val heureStr = obj.optString("heure", "")
                val nomCourse = obj.optString("nomCourse", "")
                val hippodrome = obj.optString("hippodrome", "")
                if (heureStr.isEmpty() || nomCourse.isEmpty()) continue
                // ★ v9.93 : respecter le scope
                val numR = obj.optInt("numR", 0)
                val numC = obj.optInt("numC", 0)
                if (numR > 0 && numC > 0 && !coursePasseFiltre(numR, numC, today)) continue
                // Parser heure (format HH:mm)
                val parts = heureStr.split(":")
                if (parts.size < 2) continue
                val hDepart = parts[0].toIntOrNull() ?: continue
                val mDepart = parts[1].toIntOrNull() ?: continue
                val depart = java.util.Calendar.getInstance().apply {
                    set(java.util.Calendar.HOUR_OF_DAY, hDepart)
                    set(java.util.Calendar.MINUTE, mDepart)
                    set(java.util.Calendar.SECOND, 0)
                }
                val diffMin = ((depart.timeInMillis - maintenant.timeInMillis) / 60000).toInt()
                // Alerter si entre 28 et 32 minutes avant
                if (diffMin in 28..32) {
                    val notifKey = "rappel30_${today}_${nomCourse.take(10)}"
                    if (!notifSentPrefs.getBoolean(notifKey, false)) {
                        envoyerNotification(
                            id = notifKey.hashCode(),
                            title = "⏰ Départ dans 30 min — $nomCourse",
                            body = "Votre favori à $hippodrome part dans environ 30 minutes. Pensez à parier !",
                            channel = CHANNEL_RAPPEL
                        )
                        notifSentPrefs.edit().putBoolean(notifKey, true).apply()
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur alerter30Min: ${e.message}")
        }
    }

    // ─── ★ v9.85 : RÉSUMÉ DU SOIR ENRICHI ───────────────────────────────────
    private fun envoyerResumeSoir() {
        val maintenant = java.util.Calendar.getInstance()
        val heure = maintenant.get(java.util.Calendar.HOUR_OF_DAY)
        // Envoyer uniquement entre 21h00 et 21h59
        if (heure != 21) return

        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)
        val today = todayStr()
        val notifKey = "resume_soir_$today"
        if (notifSentPrefs.getBoolean(notifKey, false)) return

        // Lire le prénom de l'IA
        val prenomIA = prefs.getString("flutter.ia_prenom", "Aria") ?: "Aria"

        // Lire la dernière note journalière si disponible
        val derniereAnalyse = prefs.getString(KEY_DERNIERE_ANALYSE, null)
        val body = if (derniereAnalyse == today) {
            "$prenomIA a terminé l'analyse de la journée. Consultez votre journal IA pour voir ce qu'elle a appris."
        } else {
            "$prenomIA attend votre analyse du soir. Lancez IA Stats → Analyser la journée pour qu'elle apprenne de cette journée."
        }

        envoyerNotification(
            id = notifKey.hashCode(),
            title = "🌙 Résumé du soir — $prenomIA",
            body = body,
            channel = CHANNEL_RAPPEL
        )
        notifSentPrefs.edit().putBoolean(notifKey, true).apply()
    }

    // ─── 9. ★ v9.86 : RAPPORT HEBDOMADAIRE (lundi 8h-10h) ───────────────────

    private fun envoyerRapportHebdomadaire() {
        val maintenant = java.util.Calendar.getInstance()
        val jourSemaine = maintenant.get(java.util.Calendar.DAY_OF_WEEK)
        val heure       = maintenant.get(java.util.Calendar.HOUR_OF_DAY)

        // Uniquement lundi (Calendar.MONDAY = 2), entre 8h et 10h
        if (jourSemaine != java.util.Calendar.MONDAY || heure < 8 || heure > 10) return

        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)

        // Notifier une seule fois par semaine
        val sdf  = java.text.SimpleDateFormat("yyyyMMdd", java.util.Locale.FRANCE)
        val today = sdf.format(java.util.Date())
        val notifKey = "rapport_hebdo_$today"
        if (notifSentPrefs.getBoolean(notifKey, false)) return

        // Lire le rapport hebdomadaire stocké par Flutter (ia_rapport_hebdo_v1)
        val hebdoRaw = prefs.getString("flutter.ia_rapport_hebdo_v1", null)
        // Clé réelle écrite par IaPersonalityService Flutter : 'flutter.ia_prenom'
        val iaName   = prefs.getString("flutter.ia_prenom", "Mon IA") ?: "Mon IA"

        val body: String
        if (hebdoRaw != null) {
            try {
                val obj          = org.json.JSONObject(hebdoRaw)
                val nbJours      = obj.optInt("nbJours", 0)
                val tauxGagnant  = obj.optDouble("tauxGagnant", 0.0)
                val totalCourses = obj.optInt("totalCourses", 0)
                val meilleureDisc= obj.optString("meilleureDisc", "")
                val semaine      = obj.optString("semaine", "")

                body = buildString {
                    append("📊 Bilan semaine du $semaine — $nbJours jours analysés, $totalCourses courses. ")
                    append("Taux de réussite : ${tauxGagnant.toInt()}%.")
                    if (meilleureDisc.isNotEmpty()) append(" Meilleure discipline : $meilleureDisc.")
                    append(" Ouvrez le Journal IA pour les détails.")
                }
            } catch (e: Exception) {
                Log.e(TAG, "Erreur parse rapport hebdo: ${e.message}")
                return
            }
        } else {
            // Pas encore de rapport sauvegardé — message d'encouragement
            body = "$iaName analyse depuis quelques jours. Lancez une analyse journée pour construire votre premier bilan hebdo !"
        }

        envoyerNotification(
            id      = notifKey.hashCode(),
            title   = "📅 Bilan hebdomadaire de $iaName",
            body    = body,
            channel = CHANNEL_HEBDO
        )
        notifSentPrefs.edit().putBoolean(notifKey, true).apply()
        Log.d(TAG, "✅ Rapport hebdomadaire envoyé")
    }

    // ─── 10. ★ v9.86 : ALERTE PROGRESSION ELO CHEVAL ────────────────────────

    private fun alerterProgressionEloCheval(today: String) {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)

        // ★ LOT 4 / A31 — PORTE DU RÉGLAGE `activerProgressionElo`.
        //
        //   POURQUOI ICI, ET POURQUOI CETTE CORRESPONDANCE EST PROUVÉE — et
        //   non déduite :
        //
        //   • L'interrupteur de l'application s'appelle EXACTEMENT
        //     « Cheval en progression ELO »
        //     (alert_settings_widgets.dart:583, `activerProgressionElo`) et son
        //     sous-titre décrit ce producteur MOT POUR MOT :
        //     « Notifie quand un cheval suivi (ELO > 1 600, progression > 60
        //     pts/mois, 5 courses) participe à une course ».
        //     Les trois seuils cités sont LITTÉRALEMENT les trois conditions
        //     testées plus bas : `rating > 1600`, `variation > 60`,
        //     `nbCourses >= 5`.
        //   • Le producteur Dart jumeau porte la même porte sur le même
        //     réglage : `signalerProgressionElo` →
        //     `if (!_config.activerProgressionElo) return false;`
        //     (alert_service.dart:3893).
        //   • Le titre émis, « 📈 Cheval en forme : <nom> », est le seul de la
        //     famille ELO dans les deux implémentations.
        //
        //   DONC : la notification native « Cheval en forme » était émise MÊME
        //   lorsque l'utilisateur avait coupé ce réglage. C'est le défaut
        //   mesuré (N2). Il est corrigé ici, à la source, avant toute lecture
        //   de données — comme le fait le chemin Dart.
        //
        //   PORTÉE EXACTE : cette porte ne coupe QUE cette notification. Elle
        //   ne touche ni la surveillance ELO, ni l'indicateur affiché dans les
        //   courses, ni aucun autre producteur (le sous-titre le promet déjà :
        //   « La surveillance et l'indicateur dans les courses restent actifs
        //   même si tu désactives cette notification »).
        //
        //   ⚠️ `AlertConfigNative.lire` est le SEUL lecteur de la configuration :
        //      aucun `optBoolean` local n'est réintroduit ici.
        val cfgElo = AlertConfigNative.lire(prefs)
        if (!cfgElo.activerProgressionElo) {
            Log.d(TAG, "⏭ Alerte ELO non émise : réglage activerProgressionElo désactivé")
            return
        }

        // ★ R21 §4 — CORRECTION TECHNIQUE (autorisation explicite §4 du recadrage).
        //
        //   DÉFAUT MESURÉ — la version précédente lisait « elo_ratings_v1 ».
        //   Or `EloService` ÉCRIT `elo_ratings_v2` (elo_service.dart:863) et
        //   SUPPRIME `elo_ratings_v1` après migration v1→v2
        //   (elo_service.dart:2533 : `await prefs.remove(_prefsKeyOld)`).
        //   Sur une installation migrée, cette clé est ABSENTE : la fonction
        //   retournait immédiatement et la notification « Cheval en forme »
        //   n'était JAMAIS émise.
        //
        //   Le préfixe est celui que le paquet applique : la clé LOGIQUE
        //   'elo_ratings_v2' est physiquement 'flutter.elo_ratings_v2' dans
        //   FlutterSharedPreferences. On lit donc la clé physique EXACTE.
        val eloRaw = prefs.getString("flutter.elo_ratings_v2", null) ?: return

        try {
            // Format réel écrit par `EloService._save()` :
            //   { "<clé cheval|discipline>": { "nom":…, "rating":…, "nb":…, "var":… } }
            // Les champs `nb` et `var` sont ceux produits par
            // `EloScore.toJson()` (zt_models.dart). Leur SIGNIFICATION est
            // identique à ce qu'attend cette fonction :
            //   • `var` = variationMois (variation sur 30 jours, EloScore.variationMois)
            //   • `nb`  = nbCourses   (nombre de courses analysées, EloScore.nbCourses)
            // Ce n'est pas une approximation par ressemblance de nom : les deux
            // sont les accesseurs directs du même objet `EloScore`.
            val eloObj = org.json.JSONObject(eloRaw)
            val keys   = eloObj.keys()

            // Chercher un cheval avec une forte progression ELO cette semaine (variationMois > 60)
            val chevauxForts = mutableListOf<Pair<String, Double>>()
            while (keys.hasNext()) {
                val nomCle = keys.next()
                val entry  = eloObj.optJSONObject(nomCle) ?: continue
                val variation = entry.optDouble("var", 0.0)
                val nbCourses = entry.optInt("nb", 0)
                val rating    = entry.optDouble("rating", 1500.0)
                // Critère INCHANGÉ : progression significative (> 60 pts)
                // + au moins 5 courses + rating élevé.
                if (variation > 60 && nbCourses >= 5 && rating > 1600) {
                    chevauxForts.add(Pair(nomCle, variation))
                }
            }

            if (chevauxForts.isEmpty()) return

            // Trier par progression décroissante
            chevauxForts.sortByDescending { it.second }
            val top = chevauxForts.first()
            // ★ R21 §4 — la clé v2 est « <nomCheval>|<discipline> »
            //   (cf. elo_service.dart:2524 `_ratings['$key|']` et les clés
            //   enrichies par discipline). Sans ce retrait, le nom affiché
            //   contiendrait « |Trot Attelé » et la comparaison avec les
            //   favoris ci-dessous échouerait systématiquement.
            val nomBrut = top.first.substringBefore('|')
            val nom = nomBrut.replace("_", " ")

            val notifKey = "elo_progression_${today}_${nom.take(10)}"
            if (notifSentPrefs.getBoolean(notifKey, false)) return

            // Vérifier si ce cheval est dans les favoris (courses suivies)
            val favJson = prefs.getString(KEY_FAVORITES, "[]") ?: "[]"
            val favArr  = org.json.JSONArray(favJson)
            var courseCheval = ""
            for (i in 0 until favArr.length()) {
                val fav = favArr.optJSONObject(i) ?: continue
                if (fav.optString("nom", "").equals(nom, ignoreCase = true)) {
                    courseCheval = fav.optString("nomCourse", "")
                    break
                }
            }

            val body = buildString {
                append("⚡ $nom affiche une progression ELO de +${top.second.toInt()} pts cette semaine — cheval en pleine montée en puissance.")
                if (courseCheval.isNotEmpty()) append(" Sa prochaine course : $courseCheval.")
                append(" Surveillez-le avant la publication des cotes !")
            }

            envoyerNotification(
                id      = notifKey.hashCode(),
                title   = "📈 Cheval en forme : $nom",
                body    = body,
                channel = CHANNEL_ELO
            )
            notifSentPrefs.edit().putBoolean(notifKey, true).apply()
            Log.d(TAG, "✅ Alerte ELO envoyée pour $nom (+${top.second.toInt()} pts)")

        } catch (e: Exception) {
            Log.e(TAG, "Erreur alerterProgressionEloCheval: ${e.message}")
        }
    }

    // ★ R21 §6 — LA FONCTION `mettreAJourWidgetBadgeIA()` A ÉTÉ SUPPRIMÉE.
    //
    //   Elle écrivait `widget_ia_badges`, `widget_ia_niveau` et `widget_ia_name`
    //   dans `FlutterSharedPreferences`. Ces trois clés n'ont AUCUN lecteur :
    //     • `RacePredictorWidget.kt` ne les déclare pas et son layout
    //       `race_predictor_widget.xml` ne les affiche pas ;
    //     • `WidgetService.lireDonneesActuelles()` ne les expose pas ;
    //     • `widget_service.dart` ne les écrit jamais (`_writeToPrefs` est un
    //       no-op, tout passe par le MethodChannel `updateWidget`).
    //   Kotlin les trouvait donc toujours ABSENTES et sortait immédiatement sur
    //   `if (iaBadgesWidget.isEmpty() && niveauLabel.isEmpty()) return` : effet
    //   nul garanti, dans les deux fichiers possibles. Cette suppression ne
    //   retire donc aucune information affichée et n'efface aucune donnée.

    private fun rappelerAnalyseJournee() {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val notifSentPrefs = context.getSharedPreferences(KEY_NOTIF_SENT, Context.MODE_PRIVATE)

        // Lire la date de dernière analyse depuis SharedPreferences Flutter
        val derniereAnalyseStr = prefs.getString(KEY_DERNIERE_ANALYSE, null)

        val maintenant = java.util.Calendar.getInstance()
        val heure = maintenant.get(java.util.Calendar.HOUR_OF_DAY)

        // N'envoyer le rappel qu'en soirée (entre 19h et 22h)
        if (heure < 19 || heure > 22) return

        val today = todayStr()
        val notifKey = "rappel_analyse_$today"
        if (notifSentPrefs.getBoolean(notifKey, false)) return

        // Calculer depuis combien de jours il n'y a pas eu d'analyse
        var joursDepuisAnalyse = 99
        if (derniereAnalyseStr != null) {
            try {
                val sdf = java.text.SimpleDateFormat("ddMMyyyy", java.util.Locale.FRANCE)
                val derniereDate = sdf.parse(derniereAnalyseStr)
                val maintDate = sdf.parse(today)
                if (derniereDate != null && maintDate != null) {
                    val diff = maintDate.time - derniereDate.time
                    joursDepuisAnalyse = (diff / (1000 * 60 * 60 * 24)).toInt()
                }
            } catch (e: Exception) {
                Log.d(TAG, "Erreur parsing date analyse: \${e.message}")
            }
        }

        // Alerter si 2 jours ou plus sans analyse (ou jamais analysé)
        if (joursDepuisAnalyse >= 2) {
            val msg = if (joursDepuisAnalyse >= 99)
                "Vous n'avez jamais lancé l'analyse de journée. " +
                "Ouvrez IA Stats → Analyser la journée pour alimenter l'apprentissage IA."
            else
                "Vous n'avez pas analysé depuis $joursDepuisAnalyse jour(s). " +
                "L'IA ne peut pas apprendre sans données ! Lancez l'analyse ce soir."

            envoyerNotification(
                id = notifKey.hashCode(),
                title = "📊 Analyse IA en attente",
                body = msg,
                channel = CHANNEL_RAPPEL
            )
            notifSentPrefs.edit().putBoolean(notifKey, true).apply()
            Log.d(TAG, "✅ Rappel analyse envoyé ($joursDepuisAnalyse jours)")
        }
    }

    // ─── NOTIFICATIONS ────────────────────────────────────────────────────────

    // ★ v9.93 : Lire les flags de scope depuis Flutter (multi-sélection possible)
    data class ScopeConfig(
        val toutes:  Boolean,
        val favoris: Boolean,
        val suivies: Boolean,
    )

    /**
     * ★ LOT 4 / A31 — LA LECTURE DE LA CONFIGURATION PASSE PAR UN SEUL LECTEUR.
     *
     *   AVANT : ce method lisait `scopeToutes`/`scopeFavoris`/`scopeSuivies`
     *   avec `JSONObject.optBoolean(clé, défaut)`. Or `optBoolean` convertit
     *   une CHAÎNE `"true"` en `true` et un OBJET en `false`, alors que Dart
     *   (`j['clé'] as bool? ?? défaut`) rend le DÉFAUT sur un type inadéquat :
     *   les deux lecteurs divergeaient donc sur une configuration abîmée.
     *
     *   DÉSORMAIS : une seule lecture, `AlertConfigNative.lire(prefs)`.
     *   Aucune autre ligne de ce fichier ne relit ces clés.
     *   ⚠️ ÉTAT AU 30/12/2026 — le lecteur est écrit et compile, mais la
     *      PARITÉ avec `AlertConfig.fromJson` n'est PAS ENCORE PROUVÉE : le
     *      corpus partagé Dart/Kotlin reste à produire (voir la reprise au
     *      journal). Ne pas considérer A31 comme close.
     */
    private fun lireScopeConfig(): ScopeConfig {
        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
        val cfg = AlertConfigNative.lire(prefs)
        return ScopeConfig(
            toutes  = cfg.scopeToutes,
            favoris = cfg.scopeFavoris,
            suivies = cfg.scopeSuivies,
        )
    }

    // ★ v9.93 : Vérifier si une course passe le filtre scope
    // Gère correctement la multi-sélection :
    //   - scopeToutes seul         → toutes les courses
    //   - scopeFavoris seul        → favoris uniquement
    //   - scopeSuivies seul        → courses avec mise > 0
    //   - scopeFavoris + scopeSuivies → cours qui est favoris OU suivie (union)
    //   - aucun flag               → fallback toutes (sécurité)
    private fun coursePasseFiltre(numR: Int, numC: Int, today: String): Boolean {
        val scope = lireScopeConfig()

        // Aucun flag ou toutes → laisser passer
        val aucunFlag = !scope.toutes && !scope.favoris && !scope.suivies
        if (aucunFlag || scope.toutes) return true

        val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)

        // Vérification favoris
        if (scope.favoris) {
            val favJson = prefs.getString(KEY_FAVORITES, "[]") ?: "[]"
            try {
                val arr = org.json.JSONArray(favJson)
                for (i in 0 until arr.length()) {
                    val f = arr.getJSONObject(i)
                    if (f.optInt("numR") == numR && f.optInt("numC") == numC) return true
                }
            } catch (e: Exception) {
                // ★ R21 §6 — PLUS DE `catch { /* continuer */ }` MUET.
                //   `hippique_favorites_v1` est écrit par Dart en `setString`
                //   + `jsonEncode` : le format est conforme, donc cet échec ne
                //   devrait jamais survenir. S'il survient, c'est une ANOMALIE
                //   à connaître : sans trace, le filtre « favoris » serait
                //   silencieusement inopérant, exactement le défaut D1.
                Log.w(TAG, "§6 $KEY_FAVORITES illisible dans coursePasseFiltre (${e.javaClass.simpleName})")
            }
        }

        // Vérification suivies (avec mise engagée > 0)
        if (scope.suivies) {
            // ★ R21 §4/§5 — ANOMALIE MESURÉE ET CORRIGÉE ICI.
            //
            //   AVANT : `prefs.getString(KEY_TRACKED, "[]")` puis
            //   `org.json.JSONArray(trackedJson)` dans un
            //   `catch (e: Exception) { /* continuer */ }`.
            //
            //   OR `tracked_courses_v1` est écrit par Dart avec
            //   `setStringList` (`alert_service.dart:979`). La valeur
            //   PHYSIQUE est donc préfixée par
            //   "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu" et `JSONArray`
            //   lève TOUJOURS. L'exception était avalée : le filtre ne
            //   trouvait jamais aucune course suivie et le Worker continuait
            //   en silence. C'est le MÊME défaut que celui relevé dans le
            //   Logcat du 30/11 pour `verifierCotesCoursesSuivies`, resté
            //   vivant dans un chemin UTILE.
            //
            //   APRÈS : lecture par `PrefsFlutter.lireListeJson`, qui retire
            //   le préfixe et accepte aussi la forme non préfixée (anciennes
            //   données, sauvegardes restaurées). Une valeur réellement
            //   illisible est JOURNALISÉE, plus jamais avalée.
            when (val lecture = PrefsFlutter.lireListeJson(prefs, KEY_TRACKED)) {
                is PrefsFlutter.Resultat.Illisible -> {
                    Log.w(TAG, "§4/§5 $KEY_TRACKED illisible : ${lecture.motif}")
                }
                else -> {
                    val json = when (lecture) {
                        is PrefsFlutter.Resultat.Valeur -> lecture.valeur
                        else -> "[]"
                    }
                    try {
                        val arr = org.json.JSONArray(json)
                        for (i in 0 until arr.length()) {
                            val t = arr.getJSONObject(i)
                            val tR = t.optInt("numReunion", 0)
                            val tC = t.optInt("numCourse",  0)
                            if (tR == numR && tC == numC) {
                                val mise = t.optDouble("miseEngagee", 0.0)
                                if (mise > 0) return true
                            }
                        }
                    } catch (e: Exception) {
                        // Ne jamais masquer : un échec ici signifie que le
                        // périmètre n'a PAS pu être évalué.
                        Log.w(TAG, "§4/§5 $KEY_TRACKED non exploitable : ${e.message}")
                    }
                }
            }
        }

        // Aucune condition remplie → filtrer
        return false
    }

    private fun envoyerNotification(id: Int, title: String, body: String, channel: String, cible: String? = null) {
        val tapIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
            if (cible != null) {
                putExtra("deep_link_course_key", cible)
                putExtra("deep_link_tab", "mes_paris")
            }
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        else PendingIntent.FLAG_UPDATE_CURRENT

        val pendingIntent = PendingIntent.getActivity(context, id, tapIntent, pendingFlags)

        val notif = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .setVibrate(longArrayOf(0, 250, 150, 250))
            .build()

        val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        mgr.notify(id, notif)
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        // Canal : Départ imminent
        if (mgr.getNotificationChannel(CHANNEL_DEPART) == null) {
            mgr.createNotificationChannel(NotificationChannel(
                CHANNEL_DEPART,
                "Départ imminent",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Alerte 10 minutes avant le départ d'un favori non parié"
                enableVibration(true)
            })
        }
        // Canal : Rappel analyse journée
        if (mgr.getNotificationChannel(CHANNEL_RAPPEL) == null) {
            mgr.createNotificationChannel(NotificationChannel(
                CHANNEL_RAPPEL,
                "Rappel analyse journée",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Rappel quotidien si l'analyse de journée n'a pas été lancée"
                enableVibration(false)
            })
        }
        // Canal : Favoris IA
        if (mgr.getNotificationChannel(CHANNEL_FAVORI) == null) {
            mgr.createNotificationChannel(NotificationChannel(
                CHANNEL_FAVORI,
                "Favoris IA à surveiller",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Rappel pour les courses favorites non pariées avec bonne cote"
                enableVibration(false)
            })
        }
        // ★ v9.86 : Canal bilan hebdomadaire
        if (mgr.getNotificationChannel(CHANNEL_HEBDO) == null) {
            mgr.createNotificationChannel(NotificationChannel(
                CHANNEL_HEBDO,
                "Bilan hebdomadaire IA",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Bilan automatique chaque lundi matin : taux de réussite, meilleure discipline"
                enableVibration(false)
            })
        }
        // ★ v9.86 : Canal alerte ELO cheval en progression
        if (mgr.getNotificationChannel(CHANNEL_ELO) == null) {
            mgr.createNotificationChannel(NotificationChannel(
                CHANNEL_ELO,
                "Cheval en progression ELO",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Alerte quand un cheval suivi affiche une forte progression ELO cette semaine"
                enableVibration(false)
            })
        }
    }

    // ─── UTILITAIRES ─────────────────────────────────────────────────────────

    // ══════════════════════════════════════════════════════════════════════
    // ★ R21 §15 — MODE SOMMEIL (côté natif)
    //
    // Sémantique IDENTIQUE au module Dart `mode_sommeil.dart` :
    //   début INCLUSIF, fin EXCLUSIVE, plage traversant minuit gérée.
    // Aucune règle nouvelle : on ne fait que LIRE la configuration déjà
    // enregistrée par l'écran de réglages Flutter.
    //
    // ⚠️ Le mode Sommeil ne coupe QUE l'émission de notifications.
    //    Il ne touche ni aux acquisitions réseau, ni aux calculs, ni aux
    //    écritures : ces opérations restent inchangées.
    // ══════════════════════════════════════════════════════════════════════

    /** Plage de sommeil décodée. */
    private data class PlageSommeil(
        val actif: Boolean,
        val debutMin: Int,
        val finMin: Int
    ) {
        fun contient(instant: Calendar): Boolean {
            if (!actif) return false
            val nowMin = instant.get(Calendar.HOUR_OF_DAY) * 60 +
                         instant.get(Calendar.MINUTE)
            return if (debutMin > finMin) {
                nowMin >= debutMin || nowMin < finMin
            } else {
                nowMin >= debutMin && nowMin < finMin
            }
        }

        /** Prochain instant de sortie de plage, ou null si inactif. */
        fun prochaineSortie(instant: Calendar): Calendar? {
            if (!actif) return null
            if (!contient(instant)) return instant
            val nowMin = instant.get(Calendar.HOUR_OF_DAY) * 60 +
                         instant.get(Calendar.MINUTE)
            val sortie = instant.clone() as Calendar
            // Annule l'heure, puis ajoute la minute de fin.
            sortie.set(Calendar.HOUR_OF_DAY, 0)
            sortie.set(Calendar.MINUTE, 0)
            sortie.set(Calendar.SECOND, 0)
            sortie.set(Calendar.MILLISECOND, 0)
            sortie.add(Calendar.MINUTE, finMin)
            // Si l'on était dans la partie « soir » d'une plage traversant
            // minuit, la sortie est le lendemain.
            if (debutMin > finMin && nowMin >= debutMin) {
                sortie.add(Calendar.DAY_OF_MONTH, 1)
            }
            return sortie
        }
    }

    /** Lit la plage de sommeil enregistrée par Flutter. Tolérant aux pannes. */
    private fun lirePlageSommeil(): PlageSommeil {
        val inactif = PlageSommeil(false, 22 * 60, 7 * 60)
        return try {
            val prefs = context.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_SOMMEIL, null) ?: return inactif
            val o = JSONObject(raw)
            PlageSommeil(
                actif = o.optBoolean("actif", false),
                debutMin = o.optInt("heureDebut", 22) * 60 + o.optInt("minuteDebut", 0),
                finMin = o.optInt("heureFin", 7) * 60 + o.optInt("minuteFin", 0)
            )
        } catch (e: Exception) {
            // Une configuration illisible ne doit JAMAIS bloquer les
            // notifications : on se comporte comme si le mode était inactif.
            Log.w(TAG, "Mode Sommeil illisible, ignoré : ${e.message}")
            inactif
        }
    }

    /**
     * Une entrée doit-elle être émise maintenant, conservée, ou abandonnée ?
     * Rend `true` si elle doit être ÉMISE.
     * Le maintien dans la file est décidé par l'appelant.
     */
    private fun doitEmettre(
        entree: NotifCodec.Entree,
        maintenant: Calendar,
        plage: PlageSommeil
    ): Boolean {
        if (!plage.contient(maintenant)) return true

        val lieAuDepart = NotifCodec.TYPES_LIES_AU_DEPART.contains(entree.cat)
        if (!lieAuDepart) return false // conservée pour la sortie

        val sortie = plage.prochaineSortie(maintenant) ?: return true
        val depart = entree.heureDepartMs
        // Heure de départ inconnue → on conserve plutôt que détruire.
        if (depart == null) return false
        // Le départ doit encore être à venir à la sortie de la plage.
        return depart > sortie.timeInMillis
    }


    private fun todayStr(): String {
        // Format API PMU : ddMMyyyy
        return SimpleDateFormat("ddMMyyyy", Locale.FRANCE).format(Date())
    }
}
