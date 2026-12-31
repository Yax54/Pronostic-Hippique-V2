package com.racepredictor.predict

import org.json.JSONObject

/**
 * ★ R21 §7/§5 — Codec de la file de notifications Dart → Kotlin.
 *
 * Extrait de `HippiqueWorker` pour être TESTABLE directement (le Worker, lui,
 * dépend de `WorkerParameters` et n'est pas instanciable hors Android).
 * `HippiqueWorker` délègue à cet objet : il n'y a donc pas de logique
 * dupliquée, et les harnais de test exercent le code réellement utilisé.
 *
 * Format V2 (produit par `lib/services/notif_file_v2.dart`) :
 *   {"v":2,"id":<int>,"cat":"<nom>","t":"<titre>","m":"<message>","ts":<ms>}
 *
 * Format hérité (lecture seule) : `<id>|<titre>|<message...>|<timestamp>`
 * Le timestamp est le DERNIER segment : l'ancien format laissait passer des
 * `|` dans le message, donc la position 3 n'est pas fiable.
 */
object NotifCodec {

    /** Une entrée décodée. */
    data class Entree(
        val id: Int,
        val cat: String,
        val titre: String,
        val message: String,
        val timestampMs: Long,
        val heureDepartMs: Long? = null,
        /**
         * ★ BLOC 3 / LOT 4 — A31 : PROVENANCE (événement d'origine), ou `null`
         *
         * Une CATÉGORIE (`cat`) est un CANAL de notification ; elle ne dit pas
         * quel ÉVÉNEMENT a déclenché l'alerte. Mesuré : `depart10` reçoit
         * `courseCommence` ET les deux producteurs `rappelMise` (confirmation
         * de suivi, rappel quotidien). La catégorie ne permet donc pas de
         * savoir quel réglage l'utilisateur a coupé.
         *
         * `src` porte cet événement. ABSENT ⇒ provenance INCONNUE (ancienne
         * entrée, entrée héritée, producteur sans provenance) : le lecteur
         * applique alors le comportement HISTORIQUE et ne devine rien.
         */
        val src: String? = null,
        val cible: String? = null
    )

    /** Décodage tolérant : `null` si l'entrée est illisible (elle est gardée). */
    fun decoder(brut: String): Entree? {
        return try {
            if (brut.startsWith("{")) decoderV2(brut) else decoderHerite(brut)
        } catch (e: Exception) {
            null
        }
    }

    private fun decoderV2(brut: String): Entree? {
        val o = JSONObject(brut)
        return Entree(
            id = o.optInt("id", 0),
            cat = o.optString("cat", CAT_INCONNUE),
            titre = o.optString("t", ""),
            message = o.optString("m", ""),
            timestampMs = o.optLong("ts", 0L),
            heureDepartMs = if (o.has("hd")) o.optLong("hd") else null,
            // ★ A31 — provenance tolérante : SEULE une chaîne NON VIDE est une
            //   provenance. `optString` CONVERTIT (123 → "123", `true` →
            //   "true") : ce n'est pas ce que Dart écrit, et cela inventerait
            //   une origine. On lit donc la valeur brute.
            src = (o.opt("src") as? String)?.takeIf { it.isNotEmpty() },
            cible = (o.opt("cible") as? String)?.takeIf {
                o.optString("cat") == "gainTardif" &&
                    it.startsWith("gainTardif_") && it.length > "gainTardif_".length
            }
        )
    }

    private fun decoderHerite(brut: String): Entree? {
        val parts = brut.split("|")
        if (parts.size < 4) return null
        val id = parts[0].toIntOrNull() ?: return null
        val ts = parts[parts.size - 1].toLongOrNull() ?: return null
        val titre = parts[1]
        return Entree(
            id = id,
            cat = categoriserParTitre(titre),
            titre = titre,
            message = parts.subList(2, parts.size - 1).joinToString("|"),
            timestampMs = ts
        )
    }

    const val CAT_INCONNUE = "inconnue"

    /**
     * Routage de repli par le TITRE, pour les entrées héritées dépourvues de
     * catégorie explicite.
     *
     * ⚠️ Remplace `else -> CHANNEL_COTES` : plus aucun titre ne tombe sur un
     *    canal supprimé. Un titre non reconnu reste `inconnue` et l'entrée est
     *    CONSERVÉE + TRACÉE, jamais détruite ni détournée.
     */
    fun categoriserParTitre(titre: String): String {
        val t = titre.lowercase()
        return when {
            t.contains("dans 30") -> "depart30"
            t.contains("départ") || t.contains("depart") -> "depart10"
            t.contains("favori") -> "favori"
            t.contains("bilan") || t.contains("hebdo") -> "hebdo"
            t.contains("elo") || t.contains("forme") || t.contains("progression") -> "elo"
            t.contains("résultat") || t.contains("resultat") -> "resultats"
            t.contains("gain") -> "gainTardif"
            t.contains("non-partant") || t.contains("non partant") -> "nonPartant"
            t.contains("conseil") -> "conseilIA"
            t.contains("analyse") -> "rappelAnalyse"
            else -> CAT_INCONNUE
        }
    }

    /**
     * Types dont la définition même est liée au DÉPART d'une course.
     * Ce sont les seuls rappels qui peuvent devenir obsolètes pendant le
     * sommeil. Correspondance avec `AlertType` documenté côté Flutter.
     */
    val TYPES_LIES_AU_DEPART: Set<String> = setOf(
        "depart10", "depart30", "rappelMise", "courseImminente"
    )

    /** Une catégorie peut-elle devenir obsolète avec le temps ? */
    fun estPerissable(cat: String): Boolean =
        cat in TYPES_LIES_AU_DEPART || cat == "conseilIA"
}
