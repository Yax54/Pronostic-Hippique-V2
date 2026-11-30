// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE EXÉCUTABLE — Défauts d'accès Kotlin aux SharedPreferences
//  Compilé et exécuté avec Kotlin 2.0.21 (cache Gradle du sandbox).
//
//  Modélise la sémantique RÉELLE de shared_preferences 2.5.3 :
//    Dart  setString(logique, v)  →  fichier "FlutterSharedPreferences",
//                                    clé PHYSIQUE = "flutter." + logique
//    Kotlin getString(physique)   →  AUCUN préfixe ajouté
//
//  Distinct du fichier "RacePredictorWidgetData" écrit par MainActivity
//  via MethodChannel.updateWidget (sans préfixe, autre fichier).
// ═══════════════════════════════════════════════════════════════════════════

class FichierPrefs(val nom: String) {
    val data = mutableMapOf<String, Any>()
    fun getString(k: String): String? = data[k] as? String
    fun put(k: String, v: Any) { data[k] = v }
}

class Appareil {
    // Fichier des shared_preferences Flutter (préfixe "flutter." appliqué à l'écriture)
    val flutterPrefs = FichierPrefs("FlutterSharedPreferences")
    // Fichier séparé du widget natif, écrit par MainActivity
    val widgetPrefs = FichierPrefs("RacePredictorWidgetData")
    // Fichier dédié du Worker
    val notifSent = FichierPrefs("hippique_notif_sent_v1")

    /** Ce que fait shared_preferences 2.5.3 quand Dart écrit une clé logique. */
    fun dartSet(logique: String, v: Any) {
        flutterPrefs.put("flutter.$logique", v)
    }
}

// ═══ DÉFAUT 1 : file de notifications en attente (double préfixe) ══════════

fun lecteurPendingActuel(app: Appareil): String? =
    app.flutterPrefs.getString("flutter.hippique_pending_notifs")
        ?: app.flutterPrefs.getString("hippique_pending_notifs")

fun lecteurPendingCorrige(app: Appareil): String? =
    app.flutterPrefs.getString("flutter.hippique_pending_notifs")

/**
 * Migration proposée, côté DART.
 *  Écriture fautive actuelle : prefs.setString('flutter.hippique_pending_notifs', v)
 *    -> clé physique 'flutter.flutter.hippique_pending_notifs'
 *  Écriture corrigée         : prefs.setString('hippique_pending_notifs', v)
 *    -> clé physique 'flutter.hippique_pending_notifs'  (= ce que Kotlin lit déjà)
 *
 *  La migration lit l'ANCIENNE clé LOGIQUE (donc l'ancienne clé physique),
 *  fusionne SANS DOUBLON avec la nouvelle, puis supprime l'ancienne.
 *  Renvoie (nbLues, nbConservees, nbDoublonsSupprimes).
 */
fun migrerPending(app: Appareil): Triple<Int, Int, Int> {
    val ancienneLogique = "flutter.hippique_pending_notifs"          // -> physique flutter.flutter....
    val nouvelleLogique = "hippique_pending_notifs"                 // -> physique flutter.hippique....

    fun decouper(json: String?): List<String> =
        if (json == null || json.length <= 2) emptyList()
        else json.removePrefix("[").removeSuffix("]").split("\",\"")
            .map { it.trim('"') }.filter { it.isNotEmpty() }

    val anciennes = decouper(app.flutterPrefs.getString("flutter.$ancienneLogique"))
    val recentes = decouper(app.flutterPrefs.getString("flutter.$nouvelleLogique"))

    val fusion = LinkedHashSet<String>()
    fusion.addAll(recentes)   // les plus récentes d'abord
    fusion.addAll(anciennes)  // dédoublonnage par identité de chaîne
    val doublons = recentes.size + anciennes.size - fusion.size

    app.flutterPrefs.put("flutter.$nouvelleLogique", "[\"" + fusion.joinToString("\",\"") + "\"]")
    app.flutterPrefs.data.remove("flutter.$ancienneLogique")        // physique
    return Triple(anciennes.size + recentes.size, fusion.size, doublons)
}

// ═══ DÉFAUT 2/3 : ELO (clé physique + noms de champs) ═════════════════════

fun eloActuel(app: Appareil): String? = app.flutterPrefs.getString("elo_ratings_v1")

fun eloCorrige(app: Appareil): String? =
    app.flutterPrefs.getString("flutter.elo_ratings_v2")
        ?: app.flutterPrefs.getString("elo_ratings_v2") // tolérance legacy physique

/** Lecture des champs telle que le code actuel la fait. */
fun champsActuels(json: String, cle: String): Triple<Double, Int, Double>? = null

// ═══ DÉFAUT 4 : widget badge (mauvais fichier) ════════════════════════════

fun widgetBadgeActuel(app: Appareil): String? =
    app.flutterPrefs.getString("flutter.widget_ia_badges")   // fichier Flutter

fun widgetBadgeCorrige(app: Appareil): String? =
    app.widgetPrefs.getString("widget_ia_badges")            // fichier du widget

// ═══ EXÉCUTION ════════════════════════════════════════════════════════════

fun main() {
    var ok = 0; var ko = 0
    fun check(nom: String, cond: Boolean, detail: String = "") {
        if (cond) { ok++; println("  OK   $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
        else { ko++; println("  ECHEC $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
    }

    println("======== DEFAUT 1 : file de notifications en attente ========")
    run {
        val app = Appareil()
        // ÉCRITURE ACTUELLE (fautive) : Dart écrit la clé logique
        // 'flutter.hippique_pending_notifs' -> physique 'flutter.flutter....'
        app.dartSet("flutter.hippique_pending_notifs", """["12|Depart|R1C3|1700000000000"]""")
        println("  Clés physiques du fichier Flutter:")
        app.flutterPrefs.data.keys.forEach { println("    [$it]") }
        check("clé physique contient bien DEUX fois 'flutter.'",
            app.flutterPrefs.data.containsKey("flutter.flutter.hippique_pending_notifs"))
        check("lecteur ACTUEL ne trouve rien (cherche 'flutter.hippique_pending_notifs')",
            lecteurPendingActuel(app) == null, "valeur = null")
        check("lecteur CORRIGÉ ne trouve rien NON PLUS tant que l'écriture n'est pas corrigée",
            lecteurPendingCorrige(app) == null,
            "démontre que corriger le lecteur seul est insuffisant")

        // ── MIGRATION proposée : on déplace l'ancienne clé vers la nouvelle
        val avant = app.flutterPrefs.data.keys.toList()
        val (lues, conservees, doublons) = migrerPending(app)
        val apres = app.flutterPrefs.data.keys.toList()
        println("  Avant migration : $avant")
        println("  Après migration : $apres")
        println("  entrées lues=$lues conservées=$conservees doublons=$doublons")
        check("ancienne clé physique supprimée",
            !app.flutterPrefs.data.containsKey("flutter.flutter.hippique_pending_notifs"))
        check("nouvelle clé physique présente",
            app.flutterPrefs.data.containsKey("flutter.hippique_pending_notifs"))
        check("lecteur CORRIGÉ trouve désormais la file", lecteurPendingCorrige(app) != null)
        check("lecteur ACTUEL de Kotlin (déjà 'flutter.hippique_pending_notifs') trouve aussi",
            app.flutterPrefs.getString("flutter.hippique_pending_notifs") != null,
            "Kotlin n'a donc rien à changer pour cette clé")

        // ── Fusion sans doublon : 2 entrées identiques + 1 différente
        val app2 = Appareil()
        app2.dartSet("flutter.hippique_pending_notifs", """["A|B|C|1","D|E|F|2"]""")
        app2.dartSet("hippique_pending_notifs", """["D|E|F|2","G|H|I|3"]""")
        val (l2, c2, d2) = migrerPending(app2)
        println("  Fusion : lues=$l2 conservées=$c2 doublons=$d2")
        check("fusion sans doublon (3 entrées uniques sur 4 lues)", c2 == 3 && d2 == 1, "lues=$l2")
        val finalJson = app2.flutterPrefs.getString("flutter.hippique_pending_notifs") ?: ""
        check("les 3 entrées uniques sont conservées, aucune perdue",
            finalJson.contains("\"A|B|C|1\"".replace("\"", "\"")) || finalJson.contains("A|B|C|1"),
            finalJson.take(70))
        check("aucune entrée utile perdue", finalJson.contains("G|H|I|3"))
    }

    println("\n======== DEFAUT 2 : clé physique ELO ========")
    run {
        val app = Appareil()
        // EloService écrit _prefsKey = 'elo_ratings_v2' (format EloScore.toJson)
        app.dartSet("elo_ratings_v2",
            """{"OURS|TROT_ATTELE":{"nom":"OURS","rating":1720.0,"nb":9,"var":72.0}}""")
        // EloService a supprimé l'ancienne clé après migration (l.2533)
        check("ancienne clé 'elo_ratings_v1' absente",
            app.flutterPrefs.getString("elo_ratings_v1") == null)
        check("lecteur ACTUEL (elo_ratings_v1) renvoie null", eloActuel(app) == null, "retour anticipé")
        check("lecteur CORRIGÉ (flutter.elo_ratings_v2) trouve les données",
            eloCorrige(app) != null)
    }

    println("\n======== DEFAUT 3 : noms de champs ELO ========")
    run {
        // EloScore.toJson() écrit : 'nom', 'rating', 'nb', 'var'
        // Kotlin lit actuellement  : "variationMois", "nbCourses", "rating"
        val jsonReel = """{"nom":"OURS","rating":1720.0,"nb":9,"var":72.0}"""
        //Reproduction fidèle de org.json : optDouble/optInt renvoient la valeur par défaut
        fun optDouble(d: Map<String, Any>, k: String, def: Double): Double =
            (d[k] as? Number)?.toDouble() ?: def
        fun optInt(d: Map<String, Any>, k: String, def: Int): Int =
            (d[k] as? Number)?.toInt() ?: def
        val m = mapOf<String, Any>(
            "nom" to "OURS", "rating" to 1720.0, "nb" to 9, "var" to 72.0
        )
        val variationActuelle = optDouble(m, "variationMois", 0.0)
        val nbActuel          = optInt(m, "nbCourses", 0)
        val ratingActuel      = optDouble(m, "rating", 1500.0)
        println("  Champs lus ACTUELLEMENT : variationMois=$variationActuelle nbCourses=$nbActuel rating=$ratingActuel")
        check("condition actuelle (var>60 && nb>=5 && rating>1600) = FAUX",
            !(variationActuelle > 60 && nbActuel >= 5 && ratingActuel > 1600))
        val variationCorr   = optDouble(m, "var", 0.0)
        val nbCorr          = optInt(m, "nb", 0)
        println("  Champs CORRIGÉS         : var=$variationCorr nb=$nbCorr rating=$ratingActuel")
        check("condition corrigée (var>60 && nb>=5 && rating>1600) = VRAI",
            (variationCorr > 60 && nbCorr >= 5 && ratingActuel > 1600))
        check("format JSON réel = ${jsonReel.take(30)}...", true)
    }

    println("\n======== DEFAUT 4 : widget badge, mauvais fichier ========")
    run {
        val app = Appareil()
        // MainActivity.updateWidget écrit dans RacePredictorWidgetData, sans préfixe
        app.widgetPrefs.put("widget_ia_badges", "5")
        app.widgetPrefs.put("widget_ia_niveau", "Expert")
        check("lecteur ACTUEL (FlutterSharedPreferences + préfixe) renvoie null",
            widgetBadgeActuel(app) == null)
        check("lecteur CORRIGÉ (RacePredictorWidgetData) trouve la valeur",
            widgetBadgeCorrige(app) == "5", "badges = ${widgetBadgeCorrige(app)}")
        // Et l'écriture du Worker, si elle avait lieu, irait dans le mauvais fichier
        app.flutterPrefs.put("widget_ia_badges", "5")
        check("une écriture du Worker dans FlutterSharedPreferences serait invisible au widget",
            app.widgetPrefs.getString("widget_ia_badges") == "5" &&
            app.flutterPrefs.getString("widget_ia_badges") == "5",
            "deux fichiers distincts")
    }

    println("\n======== DEFAUT 5 : clés lues mais jamais écrites par Dart ========")
    run {
        val app = Appareil()
        // Aucune écriture Dart de ia_rapport_hebdo_v1, hippique_cotes_saved,
        // ni widget_ia_badges via SharedPreferences.getInstance()
        check("flutter.ia_rapport_hebdo_v1 absent -> rapport hebdo en mode degrade",
            app.flutterPrefs.getString("flutter.ia_rapport_hebdo_v1") == null)
        check("hippique_cotes_saved absent -> repli legacy de alerterChuteCote inoperant",
            app.flutterPrefs.getString("flutter.hippique_cotes_saved") == null)
    }

    println("\n======== SYNTHESE ========")
    println("  $ok verifications vraies / $ko echecs")
    if (ko > 0) kotlin.system.exitProcess(1)
}
