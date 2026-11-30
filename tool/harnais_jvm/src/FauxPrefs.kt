package harnais

import android.content.Context
import android.content.SharedPreferences
import java.util.concurrent.atomic.AtomicInteger

/**
 * ══════════════════════════════════════════════════════════════════════════
 * FauxSharedPreferences — implémentation de test FIDÈLE À LA SÉMANTIQUE
 * ══════════════════════════════════════════════════════════════════════════
 *
 * ⚠️ Ce n'est pas un miroir du composant testé : c'est un DOUBLE DE TEST de
 *    la dépendance Android. Le composant testé (`FileNotifsNative.kt`) est,
 *    lui, compilé et exécuté TEL QUEL depuis son fichier source de production.
 *
 * Sémantique reproduite (celle d'`android.app.SharedPreferencesImpl`) :
 *
 *   • `commit()`  : applique la modification à la carte MÉMOIRE, puis écrit
 *                   sur « disque », puis rend `true`/`false`.
 *                   CONSÉQUENCE IMPORTANTE ET FIDÈLE : en cas de refus du
 *                   disque, la carte mémoire est DÉJÀ modifiée. C'est
 *                   exactement le comportement d'Android (commitToMemory()
 *                   précède la sérialisation), et c'est ce qui permet de
 *                   mesurer la cohérence mémoire/disque après échec.
 *   • `apply()`   : applique à la carte mémoire immédiatement, et n'écrit sur
 *                   disque que plus tard, SANS retour vérifiable.
 *
 * Dispositifs d'injection :
 *   • `refuserCommit`      : force `commit()` à rendre `false` (refus disque).
 *   • `refuserToujours`    : refus permanent, pour les scénarios de rupture.
 *   • `compterCommit/apply`: compte les écritures réellement demandées.
 */
class FauxSharedPreferences(
    /** État « disque ». Partagé pour simuler la survie au décès du processus. */
    private val disque: MutableMap<String, String>,
    private val nomFichier: String
) : SharedPreferences {

    /** Carte mémoire, initialisée depuis le « disque » comme au démarrage. */
    private val memoire: MutableMap<String, String> = LinkedHashMap(disque)

    @Volatile var refuserCommit: Boolean = false
    @Volatile var refuserApply: Boolean = false

    val nbCommit = AtomicInteger(0)
    val nbApply = AtomicInteger(0)
    /** Nombre de commits RÉELLEMENT refusés (utile aux assertions). */
    val nbCommitRefuses = AtomicInteger(0)

    override fun getAll(): MutableMap<String, *> = LinkedHashMap(memoire)

    override fun getString(key: String, defValue: String?): String? = memoire[key] ?: defValue

    override fun getStringSet(key: String, defValues: MutableSet<String>?): MutableSet<String>? {
        val v = memoire[key] ?: return defValues
        return LinkedHashSet(v.split("\u0000"))
    }

    override fun getInt(key: String, defValue: Int): Int = memoire[key]?.toIntOrNull() ?: defValue

    override fun getLong(key: String, defValue: Long): Long = memoire[key]?.toLongOrNull() ?: defValue

    override fun getFloat(key: String, defValue: Float): Float = memoire[key]?.toFloatOrNull() ?: defValue

    override fun getBoolean(key: String, defValue: Boolean): Boolean =
        memoire[key]?.toBooleanStrictOrNull() ?: defValue

    override fun contains(key: String): Boolean = memoire.containsKey(key)

    override fun edit(): SharedPreferences.Editor = Editeur()

    override fun registerOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener?
    ) { /* non utilisé par le composant testé */ }

    override fun unregisterOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener?
    ) { /* non utilisé par le composant testé */ }

    // ── Observations pour le harnais ────────────────────────────────────────
    fun memoireDirecte(): Map<String, String> = LinkedHashMap(memoire)

    /**
     * ⚠️ OUTIL DE TEST, ET RIEN D'AUTRE. Recopie le « disque » dans la carte
     * mémoire, pour simuler un PROCESSUS QUI VIENT DE DÉMARRER et dont la
     * mémoire a été chargée depuis le fichier. Ce n'est PAS une API de
     * production : `android.content.SharedPreferences` n'expose aucune méthode
     * de rechargement, et le composant testé n'en appelle aucune.
     */
    fun rechargerMemoirePourTest() {
        memoire.clear()
        memoire.putAll(disque)
    }
    fun disqueDirect(): Map<String, String> = LinkedHashMap(disque)

    /**
     * Écrit directement sur le « disque », sans passer par la carte mémoire.
     * Sert à aménager un état initial (par exemple une ancienne clé à migrer)
     * puis à appeler `rechargerMemoirePourTest()` pour simuler un démarrage.
     */
    fun ecrireDisquePourTest(cle: String, valeur: String?) {
        if (valeur == null) disque.remove(cle) else disque[cle] = valeur
    }
    fun nom(): String = nomFichier

    private inner class Editeur : SharedPreferences.Editor {
        private val modifs = LinkedHashMap<String, String?>()
        private var toutEffacer = false

        override fun putString(key: String, value: String?): SharedPreferences.Editor {
            modifs[key] = value; return this
        }
        override fun putStringSet(key: String, values: MutableSet<String>?): SharedPreferences.Editor {
            modifs[key] = values?.joinToString("\u0000"); return this
        }
        override fun putInt(key: String, value: Int) = putString(key, value.toString())
        override fun putLong(key: String, value: Long) = putString(key, value.toString())
        override fun putFloat(key: String, value: Float) = putString(key, value.toString())
        override fun putBoolean(key: String, value: Boolean) = putString(key, value.toString())

        override fun remove(key: String): SharedPreferences.Editor {
            modifs[key] = null; return this
        }
        override fun clear(): SharedPreferences.Editor {
            toutEffacer = true; return this
        }

        /** Applique à la MÉMOIRE. Rend la photo de l'état mémoire résultant. */
        private fun appliquerEnMemoire() {
            if (toutEffacer) memoire.clear()
            for ((k, v) in modifs) {
                if (v == null) memoire.remove(k) else memoire[k] = v
            }
        }

        override fun commit(): Boolean {
            nbCommit.incrementAndGet()
            // FIDÈLE : la mémoire est modifiée AVANT la tentative disque.
            appliquerEnMemoire()
            if (refuserCommit) {
                nbCommitRefuses.incrementAndGet()
                return false // disque non écrit : mémoire et disque divergent
            }
            disque.clear()
            disque.putAll(memoire)
            return true
        }

        override fun apply() {
            nbApply.incrementAndGet()
            appliquerEnMemoire()
            // FIDÈLE : `apply()` ne rend rien ; l'écriture disque est différée.
            // On ne l'écrit donc PAS, ce qui reproduit l'absence de garantie.
        }
    }
}

/**
 * FauxContext — un `Context` minimal qui possède un « disque » par nom de
 * fichier. Deux `FauxContext` partageant le même `disquePartage` simulent
 * deux lancements successifs du processus : le second relit le disque, pas
 * la mémoire du premier.
 */
class FauxContext(
    private val disquePartage: MutableMap<String, MutableMap<String, String>> = LinkedHashMap()
) : Context() {

    private val instances = LinkedHashMap<String, FauxSharedPreferences>()

    override fun getApplicationContext(): Context = this

    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences {
        return instances.getOrPut(name) {
            val disque = disquePartage.getOrPut(name) { LinkedHashMap() }
            FauxSharedPreferences(disque, name)
        }
    }

    fun prefs(nom: String): FauxSharedPreferences =
        getSharedPreferences(nom, Context.MODE_PRIVATE) as FauxSharedPreferences

    /** Simule la DESTRUCTION puis la RECRÉATION du processus. */
    /**
     * Simule la DESTRUCTION puis la RECRÉATION du processus.
     *
     * ⚠️ POINT AJOUTÉ APRÈS UN DÉFAUT DE MODÉLISATION MESURÉ :
     *    `FileNotifsNative.ecritureIncertaine` est un état du PROCESSUS (champ
     *    d'un `object` Kotlin, donc unique par JVM). Quand un processus meurt,
     *    cet état disparaît AVEC lui et le disque redevient la seule référence.
     *    Recréer un `FauxContext` dans la MÊME JVM ne le simulait pas :
     *    l'incertitude du « processus » précédent suspendait à tort les
     *    écritures du suivant. Deux scénarios mesurés en étaient faussés :
     *    « le retrait survit au redemarrage » et « reprise apres redemarrage
     *    -> migration reussie ».
     */
    fun apresRedemarrage(): FauxContext {
        com.racepredictor.predict.FileNotifsNative.reinitialiserIncertitudePourTest()
        return FauxContext(disquePartage)
    }

    fun disquePartage(): MutableMap<String, MutableMap<String, String>> = disquePartage
}
