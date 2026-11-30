package com.racepredictor.predict

import android.content.SharedPreferences
import android.util.Log

/**
 * ══════════════════════════════════════════════════════════════════════════
 * PrefsFlutter — lecture CORRECTE des valeurs écrites par `shared_preferences`
 * ══════════════════════════════════════════════════════════════════════════
 *
 * DÉFAUT CORRIGÉ ICI (R21 §4/§5)
 *   Un lecteur Kotlin qui fait `getString(cle)` puis `JSONArray(valeur)` sur une
 *   clé écrite par Dart avec `setStringList` ÉCHOUE TOUJOURS. L'anomalie
 *   Logcat mesurée le 30/11 le prouve :
 *
 *     Value VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!
 *       of type java.lang.String cannot be converted to JSONArray
 *
 *   La valeur stockée n'est pas un tableau JSON : elle est PRÉFIXÉE.
 *
 * CE QUE CONTIENT RÉELLEMENT LE FICHIER — MESURÉ, PAS SUPPOSÉ
 *   Source : `shared_preferences_android-2.4.23`, le plugin réellement
 *   enregistré dans `GeneratedPluginRegistrant.java:49`.
 *     • `lib/src/strings.dart` définit
 *         listPrefix     = 'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu'
 *         jsonListPrefix = listPrefix + '!'
 *     • `lib/src/shared_preferences_android.dart:54-57` écrit une StringList
 *       avec `jsonListPrefix + jsonEncode(value)`.
 *   Donc la valeur d'une liste écrite par CETTE version du plugin est :
 *         'VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!' + '[ ... JSON ... ]'
 *   Le `!` final fait partie du préfixe : c'est précisément le caractère qui
 *   distingue le format JSON du format historique encodé par la plateforme
 *   (sérialisation Java + Base64), non lisible comme du texte.
 *
 * CE QUE CE FICHIER NE FAIT PAS
 *   • aucune nouvelle couche de stockage ;
 *   • aucun changement de format ni d'écriture : le code natif ne fait que LIRE ;
 *   • aucun `catch` silencieux : tout échec est tracé et l'appelant décide.
 */
object PrefsFlutter {

    private const val TAG = "PrefsFlutter"

    /** Préfixe des listes encodées par la PLATEFORME (sérialisation Java). */
    const val PREFIXE_LISTE_PLATEFORME = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu"

    /**
     * Préfixe des listes encodées en JSON par Dart : le préfixe plateforme suivi
     * de `!`. Le `!` ne peut pas apparaître dans un encodage Base64, il sépare
     * donc sans ambiguïté les deux formats.
     */
    const val PREFIXE_LISTE_JSON = PREFIXE_LISTE_PLATEFORME + "!"

    private const val PREFIXE_FLUTTER = "flutter."

    sealed class Resultat<out T> {
        /** La clé n'existe pas : absence légitime, à distinguer d'une erreur. */
        object Absent : Resultat<Nothing>()

        /** Lecture réussie : [valeur] est exploitable telle quelle. */
        data class Valeur<T>(val valeur: T) : Resultat<T>()

        /** La valeur existe mais n'est pas exploitable : [brut] est CONSERVÉ. */
        data class Illisible(val motif: String, val brut: String) : Resultat<Nothing>()
    }

    /**
     * Lit une clé censée contenir une LISTE JSON.
     *
     * Tolère les deux préfixes connus et l'absence de préfixe (données écrites
     * par une version antérieure). Ne détruit jamais rien : en cas d'échec,
     * [Resultat.Illisible] porte la valeur brute pour diagnostic.
     */
    fun lireListeJson(prefs: SharedPreferences, cle: String): Resultat<String> {
        val brut = lireBrut(prefs, cle) ?: return Resultat.Absent
        if (brut.isEmpty()) return Resultat.Valeur("[]")

        // Le `!` d'abord : PREFIXE_LISTE_JSON commence par PREFIXE_LISTE_PLATEFORME,
        // donc tester le plus long en premier est obligatoire.
        val charge: String = when {
            brut.startsWith(PREFIXE_LISTE_JSON) ->
                brut.substring(PREFIXE_LISTE_JSON.length)
            brut.startsWith(PREFIXE_LISTE_PLATEFORME) ->
                // Liste historique sérialisée par la plateforme : ce n'est pas du
                // JSON. On refuse explicitement au lieu de laisser `JSONArray`
                // échouer sur un message incompréhensible.
                return Resultat.Illisible(
                    motif = "liste encodee par la plateforme (ancien format, non JSON)",
                    brut = brut
                )
            else -> brut
        }

        return try {
            org.json.JSONArray(charge)
            Resultat.Valeur(charge)
        } catch (e: Exception) {
            Resultat.Illisible(
                motif = "pas un tableau JSON (${e.javaClass.simpleName})",
                brut = brut
            )
        }
    }

    /**
     * Lit une clé censée contenir un OBJET JSON (`setString` classique).
     *
     * Détecte le cas anormal où la clé porte un préfixe de liste : cela signifie
     * que le producteur Dart écrit une `setStringList` alors qu'un objet est
     * attendu — c'est exactement la signature du défaut d'origine.
     */
    fun lireObjetJson(prefs: SharedPreferences, cle: String): Resultat<String> {
        val brut = lireBrut(prefs, cle) ?: return Resultat.Absent
        if (brut.isEmpty()) return Resultat.Valeur("{}")

        if (brut.startsWith(PREFIXE_LISTE_JSON) || brut.startsWith(PREFIXE_LISTE_PLATEFORME)) {
            return Resultat.Illisible(
                motif = "la clé porte le préfixe d'une LISTE alors qu'un objet " +
                    "était attendu (le producteur Dart écrit setStringList)",
                brut = brut
            )
        }

        return try {
            org.json.JSONObject(brut)
            Resultat.Valeur(brut)
        } catch (e: Exception) {
            Resultat.Illisible(
                motif = "pas un objet JSON (${e.javaClass.simpleName})",
                brut = brut
            )
        }
    }

    /** Vrai si la clé porte l'un des deux préfixes de liste. */
    fun estListePrefixee(prefs: SharedPreferences, cle: String): Boolean {
        val brut = lireBrut(prefs, cle) ?: return false
        return brut.startsWith(PREFIXE_LISTE_JSON) ||
            brut.startsWith(PREFIXE_LISTE_PLATEFORME)
    }

    /**
     * Lit la valeur brute en essayant la clé telle que fournie PUIS, si elle est
     * absente, la même clé SANS le préfixe `flutter.`.
     *
     * Cette tolérance couvre les appelants qui passent la clé logique alors que
     * les constantes du Worker portent déjà la clé physique. Elle n'écrit rien.
     */
    private fun lireBrut(prefs: SharedPreferences, cle: String): String? {
        prefs.getString(cle, null)?.let { return it }
        if (cle.startsWith(PREFIXE_FLUTTER)) {
            prefs.getString(cle.removePrefix(PREFIXE_FLUTTER), null)?.let {
                Log.d(TAG, "clé '$cle' absente, lue sans préfixe 'flutter.'")
                return it
            }
        }
        return null
    }
}
