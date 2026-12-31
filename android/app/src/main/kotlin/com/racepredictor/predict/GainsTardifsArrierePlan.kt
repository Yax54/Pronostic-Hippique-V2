package com.racepredictor.predict

import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** A36 : l'engine et ses MethodChannels sont exclusivement sur Main.
 * Le Worker attend en suspension, jamais Object.wait() sur un thread Flutter.
 * Tant qu'un moteur normal existe, son planificateur reste le seul producteur.
 */
object GainsTardifsArrierePlan {
    private const val TAG = "GainsTardifsBG"
    const val CANAL = "com.racepredictor.predict/gains_tardifs_arriere_plan"
    const val POINT_ENTREE = "entreeArrierePlan"

    suspend fun executerCycle(context: Context, viderFile: () -> Unit): String =
        withContext(Dispatchers.Main.immediate + NonCancellable) {
            val app = context.applicationContext
            val identite = Any()
            if (!ProprietaireMoteurGains.essayer(app.filesDir, identite, false)) {
                return@withContext "ABSENT(moteur_autorise_deja_present)"
            }
            var moteur: FlutterEngine? = null
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(app)
                loader.ensureInitializationComplete(app, null)
                val engine = MoteurProtegeGains(app, null, false, identite)
                moteur = engine
                MainActivity.installerCanalFile(app, engine)
                val canal = MethodChannel(engine.dartExecutor.binaryMessenger, CANAL)
                val pret = CompletableDeferred<Unit>()
                val reponse = CompletableDeferred<Map<*, *>>()
                canal.setMethodCallHandler { appel, resultat ->
                    if (appel.method == "pret") {
                        pret.complete(Unit)
                        resultat.success(null)
                    } else resultat.notImplemented()
                }
                engine.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), POINT_ENTREE))
                if (withTimeoutOrNull(30_000L) { pret.await() } == null) {
                    return@withContext "ERREUR_LECTURE(moteur_non_pret)"
                }
                canal.invokeMethod("executerCycle", null, object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        if (result is Map<*, *>) reponse.complete(result)
                        else reponse.completeExceptionally(IllegalStateException("rapport absent"))
                    }
                    override fun error(code: String, message: String?, details: Any?) {
                        reponse.completeExceptionally(IllegalStateException("$code: $message"))
                    }
                    override fun notImplemented() {
                        reponse.completeExceptionally(IllegalStateException("entree non raccordee"))
                    }
                })
                // Pas de vol de propriété sur un délai une fois le cycle lancé :
                // le retour Dart atteste le drainage des écritures, pas seulement
                // le départ de l'appel. Une mort de processus libère le verrou OS.
                val rapport = reponse.await()
                Log.i(TAG, "rapport Dart : $rapport")
                // Les entrées nouvelles sont traitées pendant que le moteur
                // normal attend encore. Le reset UI ne peut pas passer ici.
                withContext(Dispatchers.IO) { viderFile() }
                when (rapport["etape"]) {
                    "termine" -> if ((rapport["tickets"] as? Number)?.toInt() == 0)
                        "RIEN_A_FAIRE" else "REUSSI(tickets=${rapport["tickets"]})"
                    "bloque" -> "ABSENT(restauration_non_validee)"
                    else -> "ERREUR(${rapport["erreur"]})"
                }
            } catch (e: Exception) {
                Log.e(TAG, "cycle en échec", e)
                "ERREUR(${e.javaClass.simpleName})"
            } finally {
                // Si destroy lève, garder le propriétaire : pas de deuxième
                // moteur sur une destruction non prouvée.
                // MoteurProtegeGains atteste lui-même destruction + vidange.
                // Si la construction a échoué avant tout point d'entrée,
                // aucune opération Dart n'a pu être lancée.
                if (moteur == null) ProprietaireMoteurGains.terminer(identite)
                else moteur.destroy()
            }
        }
}
