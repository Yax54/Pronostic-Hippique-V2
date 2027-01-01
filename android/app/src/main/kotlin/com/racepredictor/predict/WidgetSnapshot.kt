package com.racepredictor.predict

import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

/** Contrat de transport uniquement. Les rangs, auras et verrou viennent de Dart. */
@ConsistentCopyVisibility
internal data class WidgetSnapshot private constructor(
    val data: Map<String, String>, val ia: List<Case>, val pmu: List<Case>
) {
    data class Case(val numero: String, val rang: Int, val aura: String)
    val cle get() = data["widget_cle"]
    val etat get() = data.getValue("widget_etat")
    val date get() = data.getValue("widget_updated_at").toLong()
    val depart get() = data["widget_depart"]?.toLong()
    val verrou get() = data["widget_verrou"] == "1"
    fun expire(now: Long) = now < date || (depart?.let { now - it >= 300000L } ?: false)
    fun nonConfirme(now: Long) = !verrou && (depart?.let { now >= it - 600000L } ?: false)

    // Détection de corruption du fichier local. Ne fournit aucune authentification.
    private fun empreinte(): String {
        val md = MessageDigest.getInstance("SHA-256")
        for ((key, value) in data.toSortedMap()) {
            md.update(("${key.length}:$key${value.length}:$value").toByteArray(Charsets.UTF_8))
        }
        return md.digest().joinToString("") { "%02x".format(Locale.ROOT, it.toInt() and 255) }
    }
    fun stockage() = data + ("controle_v3" to empreinte())

    companion object {
        fun relire(raw: Map<*, *>): WidgetSnapshot {
            val charge = lire(raw.filterKeys { it != "controle_v3" })
            require(raw["controle_v3"] == charge.empreinte()) { "Contenu altéré" }
            return charge
        }
        fun lire(raw: Map<*, *>): WidgetSnapshot {
            require(raw.size in 3..64)
            val m = mutableMapOf<String,String>()
            for ((k,v) in raw) {
                require(k is String && k.matches(Regex("widget_[a-z0-9_]{1,48}")))
                require(v is String && v.length <= 1024 && v.none { it.code < 32 })
                m[k] = v
            }
            require(m["widget_schema"] == "3")
            val etat = m.getValue("widget_etat")
            require(etat in setOf("vide","identite","indisponible","hors_course","disponible"))
            val maj = m.getValue("widget_updated_at").toLong()
            require(maj in 1..253402300799999L)
            val id = setOf("widget_cle","widget_jour","widget_rc","widget_depart")
            val lignes = setOf("widget_ia","widget_pmu","widget_t0","widget_b","widget_verrou")
            if (etat != "disponible") require(lignes.none { it in m })
            if (etat == "vide" || etat == "identite") {
                require(id.none { it in m })
                require(m.keys.all { it in setOf("widget_schema","widget_etat","widget_updated_at","widget_nb_courses") })
                require(m["widget_nb_courses"] == "0")
                return WidgetSnapshot(m,emptyList(),emptyList())
            }
            require(m.getValue("widget_cle").matches(Regex("ci_[0-9a-f]{16}")))
            require(m.getValue("widget_rc").matches(Regex("R[1-9][0-9]*C[1-9][0-9]*")))
            val jour = m.getValue("widget_jour")
            val f = SimpleDateFormat("ddMMyyyy",Locale.ROOT).apply {
                isLenient = false
                timeZone = TimeZone.getTimeZone("UTC")
            }
            require(jour.matches(Regex("[0-9]{8}")) && f.format(f.parse(jour)!!) == jour)
            val depart = m.getValue("widget_depart").toLong()
            require(depart in 1..253402300799999L)
            require(m.getValue("widget_nb_courses").toInt() > 0)
            require(m.getValue("widget_course_name").isNotBlank())
            if (etat != "disponible") return WidgetSnapshot(m, emptyList(), emptyList())
            fun ligne(k: String): List<Case> {
                val parts = m.getValue(k).split(',')
                require(parts.size in 1..5)
                val vue = mutableSetOf<String>()
                return parts.mapIndexed { i, point ->
                    val champs = point.split('@')
                    require(champs.size == 3)
                    val (n,r,a) = champs
                    require(n.matches(Regex("[1-9][0-9]{0,2}")) && vue.add(n))
                    require(r == (i+1).toString() && a in setOf("aucune","jaune","rouge"))
                    Case(n,i+1,a)
                }
            }
            val ia = ligne("widget_ia")
            val pmu = ligne("widget_pmu")
            require(ia.all { it.aura == "aucune" })
            val t0 = m.getValue("widget_t0").toLong()
            val b = m.getValue("widget_b").toLong()
            require(t0 in 1..maj && t0 < depart)
            require(if (b == 0L) ia == pmu else b in t0..maj)
            require(m["widget_verrou"] in setOf("0","1"))
            return WidgetSnapshot(m,ia,pmu)
        }
    }
}
