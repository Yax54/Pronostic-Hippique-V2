// ══════════════════════════════════════════════════════════════════════════
// R21 §4 — PROTOTYPE ISOLÉ DE LA SOLUTION C.
//
// « Réutiliser le Worker Kotlin existant pour déclencher un moteur Dart en
//  arrière-plan, sans ajouter systématiquement un nouveau système de
//  planification. »
//
// ⚠️ CE FICHIER N'EST PAS INTÉGRÉ À LA PRODUCTION.
//    Il n'est référencé par aucun code de production, n'est appelé par aucun
//    Worker et ne modifie aucun comportement existant. Son unique objet est de
//    démontrer EXPERIMENTALEMENT deux propriétés que l'analyse documentaire
//    seule ne peut pas établir :
//
//      1. Un `FlutterEngine` peut être créé SANS activité visible, avec
//         `DartExecutor.DartEntrypoint` pointant sur un point d'entrée Dart
//         dédié — c'est-à-dire sans lancer l'interface de l'application.
//      2. Ce moteur peut exécuter le point d'entrée, enregistrer les plugins,
//         communiquer par `MethodChannel` dans les deux sens, puis être
//         détruit en libérant ses ressources.
//
// ⚠️ CE QUE CE PROTOTYPE NE PROUVE PAS, ET QU'IL NE PRÉTEND PAS PROUVER :
//      • le comportement réel d'Android en Doze, sous restrictions de batterie,
//        après « Forcer l'arrêt » ou dans un processus tué par le système ;
//      • la durée de vie effective du moteur dans ces conditions ;
//      • l'absence de conflit avec le moteur de l'application ouverte ;
//      • le bon fonctionnement de SQLite si deux moteurs l'ouvrent en même
//        temps (question A3 non résolue).
//    Une compilation réussie n'est PAS une preuve d'exécution Android. Ces
//    vérifications exigent un appareil physique et le protocole décrit dans
//    `tool/journaux/r21_protocole_solution_c.md`.
// ══════════════════════════════════════════════════════════════════════════

package com.racepredictor.predict.prototype

import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Démonstrateur de moteur Dart sans interface, piloté par un Worker.
 *
 * L'objet est volontairement SANS état persistant : chaque exécution crée son
 * moteur et le détruit. Il n'y a donc aucun moteur résident, aucune tâche de
 * fond permanente, et aucune ressource retenue entre deux cycles — ce qui
 * répond à la contrainte « ne crée pas de service permanent ».
 */
object MoteurDartArrierePlan {

    private const val TAG = "MoteurDartBG"

    /**
     * Nom du canal. Il est DISTINCT de tous les canaux existants
     * (`com.racepredictor.predict/permissions`, `/deep_link`, widget) pour
     * qu'aucun appel ne puisse être confondu avec un canal de production.
     */
    const val CANAL = "com.racepredictor.predict/arriere_plan_prototype"

    /**
     * Point d'entrée Dart. Il doit exister côté Dart dans un fichier déclaré
     * comme entrypoint (voir `lib/arriere_plan/entree_arriere_plan.dart` du
     * prototype). Le nom est TRANSMIS à `DartEntrypoint`, ce qui est le
     * mécanisme officiel pour exécuter un `main()` secondaire.
     */
    const val POINT_ENTREE = "entreeArrierePlan"

    /**
     * Exécute le point d'entrée Dart et attend son rapport.
     *
     * @param context contexte applicatif
     * @param surResultat appelé sur le thread principal avec la map rendue par
     *   Dart ; jamais appelé deux fois ; appelé avec une map d'erreur si Dart
     *   ne répond pas dans le délai.
     * @return le `FlutterEngine` créé, afin que l'appelant puisse le détruire.
     *   Rend `null` si la création a échoué — l'échec est journalisé, jamais
     *   avalé silencieusement.
     */
    fun executer(
        context: Context,
        arguments: Map<String, Any?>,
        delaiMs: Long = 20_000,
        surResultat: (Map<String, Any?>) -> Unit,
    ): FlutterEngine? {
        val app = context.applicationContext
        val engine: FlutterEngine
        try {
            // ── 1. Chargement explicite de la bibliothèque native. ────────
            // Nécessaire lorsque le moteur est créé hors du cycle de vie d'une
            // Activity : c'est précisément le cas d'un Worker.
            FlutterInjector.instance().flutterLoader().startInitialization(app)
            FlutterInjector.instance().flutterLoader().ensureInitializationComplete(
                app, null
            )

            // ── 2. Création du moteur SANS activité visible. ──────────────
            // `FlutterEngine` accepte un `Context` applicatif : aucun
            // `FlutterActivity` n'est requis, donc AUCUNE interface n'est
            // affichée. C'est le point technique central de la solution C.
            engine = FlutterEngine(app)

            // ★ R21 §5 — CORRECTION D'UNE AFFIRMATION FAUSSE.
            //
            //   ❌ CE QUE J'AVAIS ÉCRIT, ET QUI EST DÉMENTI PAR LE BYTECODE :
            //      « `FlutterEngine(context)` ne déclenche AUCUN enregistrement
            //        automatique des plugins. »
            //
            //   ✅ CE QUE FAIT RÉELLEMENT FLUTTER 3.35.4 (mesuré sur
            //      `flutter.jar` de ce SDK, constructeur à 7 arguments) :
            //
            //        Iload 6  (paramètre `automaticallyRegisterPlugins`)
            //          ifeq  601                     → si FAUX, on saute
            //          FlutterLoader.automaticallyRegisterPlugins()Z
            //          ifeq  601                     → si FAUX, on saute
            //          GeneratedPluginRegister.registerGeneratedPlugins(engine)
            //
            //      Et la chaîne des constructeurs force ce paramètre à VRAI :
            //        FlutterEngine(Context)          → iconst_1 (VRAI)
            //        FlutterEngine(Context, String[]) → iconst_1 (VRAI)
            //        FlutterEngine(…, 6 args)        → iconst_0 (FAUX)
            //
            //      Donc `FlutterEngine(Context)` ENREGISTRE BIEN les plugins
            //      automatiquement. Mon affirmation était fausse par
            //      généralisation abusive de l'observation « rien ne se passe
            //      avant `executeDartEntrypoint` ».
            //
            //   ⚠️ CONSÉQUENCE PRATIQUE : l'appel explicite que j'avais ajouté
            //      était REDONDANT. `FlutterEngineConnectionRegistry.add`
            //      détecte le doublon et journalise
            //        « …) but it was already registered with this FlutterEngine »
            //      (mesuré : `Log.w`, PAS une exception). Le moteur aurait donc
            //      démarré avec un avertissement et deux instances de chaque
            //      plugin enregistrées — un risque réel d'état incohérent,
            //      notamment pour `SharedPreferencesPlugin`.
            //
            //   ✅ CE QUI EST FAIT ICI : on s'appuie sur l'enregistrement
            //      AUTOMATIQUE, et on ne rappelle pas le registrant. Si un jour
            //      l'application devait désactiver l'auto-enregistrement
            //      (`FlutterLoader.setAutomaticallyRegisterPlugins(false)`),
            //      il faudrait alors utiliser le constructeur à 6 arguments
            //      (drapeau FAUX) ET enregistrer explicitement — jamais les deux.
            //
        } catch (e: Throwable) {
            // `Throwable` et non `Exception` : une erreur de chargement natif
            // (`UnsatisfiedLinkError`) est un `Error`, pas une `Exception`.
            Log.e(TAG, "Création du moteur IMPOSSIBLE : ${e.message}", e)
            surResultat(mapOf("ok" to false, "erreur" to "creation: ${e.message}"))
            return null
        }

        var repondu = false
        val verrou = Any()
        fun repondre(valeur: Map<String, Any?>) {
            synchronized(verrou) {
                if (repondu) return
                repondu = true
            }
            surResultat(valeur)
        }

        try {
            // ── 3. Canal AVANT l'exécution du point d'entrée. ─────────────
            // Si Dart démarrait avant la pose du canal, son premier appel
            // serait perdu. L'ordre est donc imposé.
            val canal = MethodChannel(engine.dartExecutor.binaryMessenger, CANAL)
            canal.setMethodCallHandler { appel, resultat ->
                when (appel.method) {
                    "rapport" -> {
                        val brut = appel.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                        val propre = brut.entries
                            .filter { it.key is String }
                            .associate { it.key as String to it.value }
                        Log.i(TAG, "Rapport reçu depuis Dart : $propre")
                        repondre(propre + mapOf("ok" to true))
                        resultat.success(null)
                    }
                    else -> {
                        Log.w(TAG, "Méthode inconnue : ${appel.method}")
                        resultat.notImplemented()
                    }
                }
            }

            // ── 4. Exécution du point d'entrée DÉDIÉ. ─────────────────────
            // `DartEntrypoint.createDefault` lancerait `main()` de
            // l'application, donc TOUTE l'interface. On utilise donc le
            // constructeur nominatif, qui exécute uniquement la fonction
            // indiquée — c'est ce qui distingue la solution C d'un simple
            // « démarrage de l'application en arrière-plan ».
            val entree = DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                POINT_ENTREE,
            )
            engine.dartExecutor.executeDartEntrypoint(entree)

            // ── 5. Transmission des arguments. ────────────────────────────
            // Dart ne peut pas lire les arguments avant son démarrage : on les
            // pousse donc par le canal dès que possible. Un échec ici est
            // normal si Dart n'a pas encore posé son handler ; le prototype
            // ne l'utilise que comme information, pas comme contrat.
            canal.invokeMethod(
                "demarrer",
                arguments,
                object : MethodChannel.Result {
                    override fun success(r: Any?) {
                        Log.d(TAG, "Arguments transmis à Dart")
                    }
                    override fun error(c: String, m: String?, d: Any?) {
                        Log.w(TAG, "Arguments non transmis ($c) : $m")
                    }
                    override fun notImplemented() {
                        Log.w(TAG, "Dart n'écoute pas encore — arguments ignorés")
                    }
                },
            )

            // ── 6. Délai de garde. ────────────────────────────────────────
            // Un moteur qui ne répond pas ne doit pas retenir indéfiniment la
            // tâche : WorkManager impose une limite de temps et un dépassement
            // doit être RAPPORTÉ, pas ignoré.
            Thread {
                try {
                    Thread.sleep(delaiMs)
                } catch (_: InterruptedException) {
                    return@Thread
                }
                repondre(mapOf("ok" to false, "erreur" to "delai depasse"))
            }.start()

            return engine
        } catch (e: Throwable) {
            Log.e(TAG, "Échec de l'exécution du point d'entrée : ${e.message}", e)
            repondre(mapOf("ok" to false, "erreur" to "execution: ${e.message}"))
            return engine
        }
    }

    /**
     * Détruit le moteur et libère ses ressources.
     *
     * ⚠️ Appel OBLIGATOIRE dans un `finally` : un moteur non détruit retient un
     * isolate Dart, sa mémoire et la bibliothèque native. C'est le risque
     * principal de la solution C, et il est ici rendu explicite plutôt que
     * laissé à la discipline de l'appelant.
     */
    fun liberer(engine: FlutterEngine?) {
        if (engine == null) return
        try {
            engine.destroy()
            Log.i(TAG, "Moteur détruit")
        } catch (e: Throwable) {
            Log.e(TAG, "Destruction du moteur en échec : ${e.message}", e)
        }
    }
}
