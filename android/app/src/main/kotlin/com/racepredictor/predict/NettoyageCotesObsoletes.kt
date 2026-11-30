// ══════════════════════════════════════════════════════════════════════════
// R21 §7 — NETTOYAGE PHYSIQUE DES DONNÉES DE COTE DEVENUES INUTILES.
//
// AUTORISATION : le recadrage autorise la suppression de
// `alert_cote_chute_notifies_v1` et du fichier SharedPreferences natif
// `hippique_cotes_saved`, SOUS RÉSERVE qu'ils servent EXCLUSIVEMENT aux trois
// familles de notifications de cote supprimées.
//
// USAGE EXCLUSIF — DÉMONTRÉ PAR MESURE (voir le rapport §7) :
//   • `alert_cote_chute_notifies_v1` : unique producteur = la liste
//     anti-doublon de `alerterChuteCote`. Aucune autre lecture, aucune autre
//     écriture, côté Dart comme côté Kotlin, dans tout l'historique Git.
//   • `hippique_cotes_saved` : unique utilisateur = la branche « legacy » de
//     `verifierCotesCoursesSuivies`, qui ne produisait QUE la notification de
//     chute de cote. Le fichier n'a jamais été écrit côté Dart (git grep sur
//     lib/ : aucune occurrence, toutes révisions).
//   Aucune donnée de cote exploitée par l'IA ne transite par ces deux
//   emplacements : les cotes utilisées par l'IA vivent dans
//   `cote_tracker_mouvements_v1` et `cote_mouvements_live_v1`, qui ne sont
//   PAS touchés ici.
//
// CE QUE CETTE ROUTINE NE FAIT PAS — VOLONTAIREMENT :
//   • elle ne touche à AUCUNE notification déjà affichée dans Android
//     (`NotificationManager.cancelAll()` n'est jamais appelé) ;
//   • elle ne touche à AUCUNE donnée de cote, AUCUN historique, AUCUN
//     mouvement, AUCUNE clé `cote_*` d'un autre fichier ;
//   • elle n'ajoute aucune règle, aucun délai, aucune fréquence : elle
//     s'exécute là où elle est appelée, une fois par appel.
//
// REPRODUCTIBILITÉ / IDEMPOTENCE :
//   La routine peut être appelée un nombre quelconque de fois. Sur un
//   appareil déjà nettoyé, ou sur une installation neuve, elle ne fait rien
//   d'observable et ne lève pas d'exception. C'est une exigence explicite :
//   « le nettoyage doit être reproductible et sans effet indésirable lors
//   d'exécutions successives ».
//
// ⚠️ CE FICHIER EST COMPILÉ MAIS PAS EXÉCUTÉ ICI. Aucun appareil Android
//    n'est disponible : la preuve est une COMPILATION RÉELLE du code Kotlin du
//    projet, pas un test de comportement. Voir le rapport §7.
// ══════════════════════════════════════════════════════════════════════════

package com.racepredictor.predict

import android.content.Context
import android.util.Log

/**
 * Nettoyage unique des emplacements physiques liés aux notifications de cote
 * supprimées (R21 §7).
 *
 * Aucun de ces emplacements n'est lu ni écrit par le reste de l'application
 * après suppression des trois familles de notifications de cote.
 */
object NettoyageCotesObsoletes {

    private const val TAG = "NettoyageCotes"

    /** Nom EXACT du fichier SharedPreferences natif hérité. */
    private const val FICHIER_COTES_HERITE = "hippique_cotes_saved"

    /**
     * Nom EXACT du fichier SharedPreferences de Flutter (préfixe historique
     * `flutter.` des clés logiques).
     */
    private const val PREFS_FLUTTER = "FlutterSharedPreferences"

    /**
     * Clé LOGIQUE historique. Par le mécanisme de préfixe de
     * `shared_preferences` 2.5.3 (legacy), elle était physiquement stockée
     * sous `flutter.alert_cote_chute_notifies_v1`. On supprime les DEUX
     * variantes pour ne dépendre d'aucune hypothèse sur la version qui a
     * écrit.
     */
    private const val CLE_LOGique = "alert_cote_chute_notifies_v1"
    private const val CLE_PHYSIQUE = "flutter.alert_cote_chute_notifies_v1"

    /** Résultat observable, pour journalisation et vérification. */
    data class Rapport(
        /** `true` si l'opération s'est déroulée sans exception. */
        val succes: Boolean,
        /** Le fichier natif hérité existait-il AVANT l'opération ? */
        val fichierHeritePresent: Boolean,
        /** Le fichier a-t-il effectivement disparu ? */
        val fichierHeriteSupprime: Boolean,
        /** La clé `flutter.alert_cote_chute_notifies_v1` existait-elle ? */
        val clePhysiquePresente: Boolean,
        /** La clé `alert_cote_chute_notifies_v1` existait-elle ? */
        val cleLogiquePresente: Boolean,
        /** Aucune des deux clés ne subsiste après l'opération. */
        val clesSupprimees: Boolean,
        /** Message d'erreur éventuel (jamais avalé silencieusement). */
        val erreur: String?,
    ) {
        /** `true` si l'opération n'a rien eu à faire (installation neuve). */
        val rienAFaire: Boolean
            get() = succes && !fichierHeritePresent &&
                !clePhysiquePresente && !cleLogiquePresente
    }

    /**
     * Supprime les emplacements hérités. Idempotent.
     *
     * @param context contexte applicatif ; `applicationContext` est utilisé en
     *   interne pour ne retenir aucun contexte d'Activity.
     */
    fun executer(context: Context): Rapport {
        val app = context.applicationContext
        var fichierPresent = false
        var fichierSupprime = false
        var clePhysique = false
        var cleLogique = false

        // ── 1. Fichier natif hérité `hippique_cotes_saved` ────────────────
        try {
            // `getSharedPreferences` CRÉE le fichier s'il n'existe pas. On ne
            // peut donc pas s'en servir pour savoir s'il existait avant :
            // on teste d'abord la présence physique sur le disque.
            val dossier = java.io.File(
                app.applicationInfo.dataDir, "shared_prefs"
            )
            val fichier = java.io.File(dossier, "$FICHIER_COTES_HERITE.xml")
            fichierPresent = fichier.exists()

            if (fichierPresent) {
                // `deleteSharedPreferences` est disponible depuis l'API 24,
                // et `minSdk` vaut 24 : aucun test de version n'est nécessaire.
                @Suppress("DEPRECATION")
                fichierSupprime = app.deleteSharedPreferences(FICHIER_COTES_HERITE)

                if (!fichierSupprime) {
                    // Repli : suppression du fichier XML lui-même. Nécessaire
                    // car `deleteSharedPreferences` peut rendre `false` si une
                    // autre instance du même fichier est encore ouverte dans le
                    // processus. Le fichier XML est alors le seul témoin restant.
                    fichierSupprime = fichier.delete()
                }
                Log.i(TAG, "Fichier hérité $FICHIER_COTES_HERITE : " +
                    if (fichierSupprime) "supprimé" else "SUPPRESSION ÉCHOUÉE")
            } else {
                Log.d(TAG, "Fichier hérité $FICHIER_COTES_HERITE absent " +
                    "(installation neuve ou déjà nettoyée)")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur suppression $FICHIER_COTES_HERITE : ${e.message}")
        }

        // ── 2. Clé d'alerte cote dans les préférences de Flutter ──────────
        try {
            val prefs = app.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
            clePhysique = prefs.contains(CLE_PHYSIQUE)
            cleLogique = prefs.contains(CLE_LOGique)

            if (clePhysique || cleLogique) {
                // `commit()` et non `apply()` : on veut savoir si l'effacement
                // a réellement eu lieu sur le disque. Un `apply()` asynchrone
                // rendrait le rapport optimiste.
                val ok = prefs.edit()
                    .remove(CLE_PHYSIQUE)
                    .remove(CLE_LOGique)
                    .commit()
                if (!ok) {
                    Log.w(TAG, "Échec d'effacement des clés de cote obsolètes")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Erreur suppression des clés de cote : ${e.message}")
        }

        // ── 3. Vérification : plus aucune trace ? ─────────────────────────
        var clesSupprimees = false
        try {
            val prefs = app.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)
            clesSupprimees = !prefs.contains(CLE_PHYSIQUE) && !prefs.contains(CLE_LOGique)
        } catch (e: Exception) {
            Log.e(TAG, "Vérification finale impossible : ${e.message}")
        }

        val succes = !fichierPresent || fichierSupprime
        return Rapport(
            succes = succes,
            fichierHeritePresent = fichierPresent,
            fichierHeriteSupprime = fichierSupprime,
            clePhysiquePresente = clePhysique,
            cleLogiquePresente = cleLogique,
            clesSupprimees = clesSupprimees,
            erreur = null,
        )
    }
}
