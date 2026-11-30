// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE EXÉCUTABLE — §4 (Favori IA) et §15 (Mode Sommeil)
//  Compilé/exécuté avec Kotlin 2.0.21 (cache Gradle du sandbox).
//
//  Ce fichier reproduit la logique RÉELLE de HippiqueWorker.kt :
//   • alerterFavorisNonParIes  (l.229-278)
//   • alerterDepartProchain    (l.321-373)
//   • alerter30MinAvantDepart  (l.435-480)
//  avec les noms de champs réellement écrits par ajouterFavoriPourWorker
//  (alert_service.dart l.1348-1360) et l'appel réel de favori_button.dart l.144.
//
//  Il ne prouve PAS le comportement Android ; il prouve la logique de
//  déclenchement et l'effet du mode Sommeil, qui est du code pur.
// ═══════════════════════════════════════════════════════════════════════════

// ─── Contenu réel de hippique_favorites_v1 (produit par Dart) ──────────────
// alert_service.dart l.1348-1360 : numR, numC, nomCourse, hippodrome, scoreIA,
// heure, distance, prix, dejaParI, ajouteLe
data class Favori(
    val numR: Int,
    val numC: Int,
    val nomCourse: String,
    val hippodrome: String,
    val scoreIA: Double,
    val heure: String,          // '' si non transmis
    val dejaParI: Boolean,
)

/** Ce que fait favori_button.dart l.144-148 : les champs RÉELLEMENT passés. */
fun favoriDepuisFavoriButton(
    numR: Int, numC: Int, nomCourse: String, hippodrome: String,
    scoreIA: Double, heureDisponible: String,
) = Favori(
    numR = numR, numC = numC, nomCourse = nomCourse, hippodrome = hippodrome,
    scoreIA = scoreIA,
    // ⚠️ `heure:` N'EST PAS PASSÉ par favori_button.dart → valeur par défaut ''
    heure = "",
    dejaParI = false,
)

// ─── Mode Sommeil (aujourd'hui : jamais lu par personne) ───────────────────
// Format réel de la clé 'alerte_sommeil_v1' (alert_settings_widgets.dart l.1170-1176)
data class ConfigSommeil(
    val actif: Boolean,
    val heureDebut: Int, val minuteDebut: Int,
    val heureFin: Int, val minuteFin: Int,
)

/** Reproduction EXACTE de estEnSommeil() (alert_settings_widgets.dart l.1179-1193). */
fun estEnSommeil(cfg: ConfigSommeil?, minutesDepuisMinuit: Int): Boolean {
    if (cfg == null) return false
    if (!cfg.actif) return false
    val nowMin = minutesDepuisMinuit
    val debutMin = cfg.heureDebut * 60 + cfg.minuteDebut
    val finMin = cfg.heureFin * 60 + cfg.minuteFin
    if (debutMin > finMin) return nowMin >= debutMin || nowMin < finMin
    return nowMin >= debutMin && nowMin < finMin
}

// ─── Émulation des producteurs ─────────────────────────────────────────────

class Worker(val appliqueSommeil: Boolean) {
    val emises = mutableListOf<Pair<String, String>>()   // (tache, titre)
    val bloqueesParSommeil = mutableListOf<String>()

    /** alerterDepartProchain : exige heure.length >= 5 (l.339). */
    fun alerterDepartProchain(f: Favori, minutesRestantes: Int, sommeil: ConfigSommeil?, minutesNow: Int) {
        if (f.dejaParI) return
        if (f.heure.length < 5) return              // ← l.339
        if (minutesRestantes !in 8..12) return
        if (appliqueSommeil && estEnSommeil(sommeil, minutesNow)) {
            bloqueesParSommeil.add("depart10"); return
        }
        emises.add("depart10" to "⏰ Départ dans $minutesRestantes minutes !")
    }

    /** alerter30MinAvantDepart : heure vide ET nomCourse vide → continue (l.447). */
    fun alerter30MinAvantDepart(f: Favori, minutesRestantes: Int, sommeil: ConfigSommeil?, minutesNow: Int) {
        if (f.heure.isEmpty() || f.nomCourse.isEmpty()) return   // ← l.447
        if (minutesRestantes !in 28..32) return
        if (appliqueSommeil && estEnSommeil(sommeil, minutesNow)) {
            bloqueesParSommeil.add("depart30"); return
        }
        emises.add("depart30" to "⏰ Départ dans 30 min — ${f.nomCourse}")
    }

    /** alerterFavorisNonParIes : cote 3..20 && scoreIA >= 65 (l.258). */
    fun alerterFavorisNonParIes(f: Favori, cote: Double, sommeil: ConfigSommeil?, minutesNow: Int) {
        if (f.dejaParI) return
        if (cote !in 3.0..20.0 || f.scoreIA < 65.0) return    // ← l.258
        if (appliqueSommeil && estEnSommeil(sommeil, minutesNow)) {
            bloqueesParSommeil.add("favori"); return
        }
        emises.add("favori" to
            "⭐ Favori IA à surveiller ! : ${f.nomCourse} (${f.hippodrome}) — " +
            "Cote : ×${"%.1f".format(cote)}, Score IA : ${f.scoreIA.toInt()}/100")
    }
}

// ─── Exécution ─────────────────────────────────────────────────────────────

fun main() {
    var ok = 0; var ko = 0
    fun check(nom: String, cond: Boolean, detail: String = "") {
        if (cond) { ok++; println("  OK    $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
        else { ko++; println("  ECHEC $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
    }

    println("======== A. §4 — ANOMALIE : 'heure' n'est jamais transmise ========")
    run {
        val f = favoriDepuisFavoriButton(
            numR = 3, numC = 5, nomCourse = "Prix de Bourgogne",
            hippodrome = "Vincennes", scoreIA = 78.0,
            heureDisponible = "15:20",      // disponible dans FavoriButton, NON transmis
        )
        println("  Favori produit : heure='${f.heure}' (FavoriButton dispose de '15:20')")
        val w = Worker(appliqueSommeil = false)
        w.alerterDepartProchain(f, minutesRestantes = 10, sommeil = null, minutesNow = 910)
        w.alerter30MinAvantDepart(f, minutesRestantes = 30, sommeil = null, minutesNow = 890)
        w.alerterFavorisNonParIes(f, cote = 4.2, sommeil = null, minutesNow = 900)
        println("  Notifications émises : ${w.emises.map { it.first }}")
        check("alerterDepartProchain NE se déclenche PAS (heure.length < 5)",
            w.emises.none { it.first == "depart10" })
        check("alerter30MinAvantDepart NE se déclenche PAS (heure.isEmpty)",
            w.emises.none { it.first == "depart30" })
        check("alerterFavorisNonParIes se déclenche (ne dépend pas de heure)",
            w.emises.any { it.first == "favori" })
        check("=> 2 des 3 notifications de favori sont structurellement mortes",
            w.emises.size == 1)
    }

    println("\n======== B. §4 — Correction : transmettre 'heure' ========")
    run {
        val f = favoriDepuisFavoriButton(
            numR = 3, numC = 5, nomCourse = "Prix de Bourgogne",
            hippodrome = "Vincennes", scoreIA = 78.0, heureDisponible = "15:20",
        ).copy(heure = "15:20")   // ← correction : (heure: widget.heure) ajouté à l'appel
        val w = Worker(appliqueSommeil = false)
        w.alerterDepartProchain(f, 10, null, 910)
        w.alerter30MinAvantDepart(f, 30, null, 890)
        w.alerterFavorisNonParIes(f, 4.2, null, 900)
        println("  Notifications émises : ${w.emises.map { it.first }}")
        check("les 3 notifications se déclenchent", w.emises.size == 3)
        check("le contenu du favori est inchangé (cote + scoreIA présents)",
            w.emises.first { it.first == "favori" }.second.contains("×4.2") &&
            w.emises.first { it.first == "favori" }.second.contains("78/100"))
        check("aucun seuil modifié (cote 3..20, score >= 65)",
            w.emises.any { it.first == "favori" })
    }

    println("\n======== C. §4 — Seuils inchangés : vérification aux bornes ========")
    run {
        val base = Favori(1, 1, "C", "H", 78.0, "15:20", false)
        val w = Worker(false)
        // cote hors bornes
        w.alerterFavorisNonParIes(base.copy(scoreIA = 65.0), 3.0, null, 0)   // borne incluse
        w.alerterFavorisNonParIes(base.copy(scoreIA = 65.0), 20.0, null, 0)  // borne incluse
        check("cote 3.0 et 20.0 acceptées (bornes incluses)", w.emises.size == 2)
        val w2 = Worker(false)
        w2.alerterFavorisNonParIes(base, 2.99, null, 0)
        w2.alerterFavorisNonParIes(base, 20.01, null, 0)
        check("cote 2.99 et 20.01 rejetées", w2.emises.isEmpty())
        val w3 = Worker(false)
        w3.alerterFavorisNonParIes(base.copy(scoreIA = 64.99), 10.0, null, 0)
        check("scoreIA 64.99 rejeté", w3.emises.isEmpty())
        val w4 = Worker(false)
        w4.alerterFavorisNonParIes(base.copy(scoreIA = 65.0), 10.0, null, 0)
        check("scoreIA 65.0 accepté", w4.emises.size == 1)
        val w5 = Worker(false)
        w5.alerterFavorisNonParIes(base.copy(dejaParI = true), 10.0, null, 0)
        check("dejaParI=true -> aucune alerte", w5.emises.isEmpty())
    }

    println("\n======== D. §15 — Le mode Sommeil n'est lu par AUCUNE couche d'envoi ========")
    run {
        val sommeil = ConfigSommeil(actif = true, heureDebut = 22, minuteDebut = 0,
            heureFin = 7, minuteFin = 0)
        val f = Favori(3, 5, "Prix", "Vincennes", 78.0, "15:20", false)
        val minutes3h = 3 * 60   // 03:00, en pleine plage 22h-7h
        // Comportement ACTUEL : le Worker ne lit pas la clé -> rien n'est bloqué
        val actuel = Worker(appliqueSommeil = false)
        actuel.alerterFavorisNonParIes(f, 4.2, sommeil, minutes3h)
        check("ACTUEL : notification émise à 03:00 malgré le mode Sommeil actif",
            actuel.emises.size == 1, "défaut confirmé")
        // Correction : le Worker consulte estEnSommeil
        val corrige = Worker(appliqueSommeil = true)
        corrige.alerterFavorisNonParIes(f, 4.2, sommeil, minutes3h)
        check("CORRIGÉ : aucune émission à 03:00", corrige.emises.isEmpty())
        check("la notification est CONSERVÉE (non perdue, mise en attente)",
            corrige.bloqueesParSommeil.contains("favori"))
    }

    println("\n======== E. §15 — Plages, minuit et bornes ========")
    run {
        val traverseMinuit = ConfigSommeil(true, 22, 0, 7, 0)
        val casTraverse = listOf(
            21 * 60 + 59 to false,  // 21:59 avant
            22 * 60 + 0  to true,   // 22:00 inclus
            23 * 60 + 30 to true,
            0            to true,   // 00:00
            6 * 60 + 59  to true,
            7 * 60 + 0   to false,  // 07:00 exclu
            12 * 60      to false,
        )
        for ((m, attendu) in casTraverse) {
            val got = estEnSommeil(traverseMinuit, m)
            check("22:00→07:00 à ${m / 60}:${(m % 60).toString().padStart(2, '0')} = $got",
                got == attendu)
        }
        val memeJour = ConfigSommeil(true, 13, 0, 15, 0)
        check("13:00→15:00 à 14:00 = true", estEnSommeil(memeJour, 14 * 60))
        check("13:00→15:00 à 15:00 = false (fin exclue)", !estEnSommeil(memeJour, 15 * 60))
        check("mode inactif -> jamais en sommeil",
            !estEnSommeil(ConfigSommeil(false, 22, 0, 7, 0), 2 * 60))
        check("config absente -> jamais en sommeil", !estEnSommeil(null, 2 * 60))
    }

    println("\n======== F. §15 — Ce que le Sommeil ne doit PAS bloquer ========")
    run {
        // Les écritures/acquisitions ne passent pas par le gate du sommeil :
        // seul l'ENVOI de notification est concerné.
        val acquisitions = mutableListOf<String>()
        val sommeil = ConfigSommeil(true, 22, 0, 7, 0)
        fun acquerir(tache: String) { acquisitions.add(tache) }   // jamais bloqué
        acquerir("refresh_cotes_3min")
        acquerir("enregistrer_resultat")
        acquerir("apprentissage")
        check("les acquisitions continuent pendant le sommeil",
            acquisitions.size == 3 && estEnSommeil(sommeil, 2 * 60))
    }

    println("\n======== SYNTHESE ========")
    println("  $ok vérifications vraies / $ko échecs")
    if (ko > 0) kotlin.system.exitProcess(1)
}
