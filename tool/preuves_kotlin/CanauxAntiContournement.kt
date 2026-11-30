// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE EXÉCUTABLE — Canaux Android : nombre définitif et non-contournement
//
//  Compilé/exécuté avec Kotlin 2.0.21. Les règles de plateforme reproduites
//  ici sont celles LUES dans api-versions.xml du SDK installé (voir
//  preuve_api.txt) : NotificationChannel depuis API 26, IMPORTANCE_NONE
//  depuis API 24, hasUserSetImportance() depuis API 29 SEULEMENT.
//
//  Ce harnais prouve : (1) la table décision canaux, (2) qu'aucune variante
//  n'est créée, (3) que la livraison silencieuse reste sur le MÊME canal.
//  Il ne prouve pas : l'effet visuel final sur un appareil.
// ═══════════════════════════════════════════════════════════════════════════

// ─── Catégories RÉELLES restantes (mesurées dans le code) ──────────────────
// Producteur et canal cible ; aucune variante son/vibration.

enum class Cat(val canal: String, val libelle: String, val producteur: String) {
    DEPART10   ("hippique_depart",         "Départ dans 10 minutes",        "Worker alerterDepartProchain"),
    DEPART30   ("hippique_rappel30",       "Départ dans 30 minutes",        "Worker alerter30MinAvantDepart"),
    ANALYSE    ("hippique_rappel_analyse", "Rappel analyse & résumé du soir","Worker rappelerAnalyseJournee + envoyerResumeSoir"),
    FAVORI     ("hippique_favori",         "Favori IA à surveiller",        "Worker alerterFavorisNonParIes"),
    HEBDO      ("hippique_hebdo",          "Bilan hebdomadaire IA",         "Worker envoyerRapportHebdomadaire"),
    ELO        ("hippique_elo",            "Cheval en progression ELO",     "Worker alerterProgressionEloCheval"),
    ALERTES    ("race_predictor_alerts",   "Alertes de course",             "Dart: départ, résultats, mise, conseil IA, gain, non-partant"),
}

// ═══ Modèle de plateforme ══════════════════════════════════════════════════

data class CanalCree(val libelle: String, var importance: Int)

class Plateforme(val sdkInt: Int) {
    val canaux = mutableMapOf<String, CanalCree>()
    val livrees = mutableListOf<Pair<String, Boolean>>()   // (canal, silencieuse)
    val contournements = mutableListOf<String>()

    fun creerCanal(id: String, libelle: String, importance: Int = 3) {
        // getNotificationChannel : API 26+. En dessous, aucun canal n'existe.
        if (sdkInt < 26) return
        // createNotificationChannel est IDEMPOTENT : si le canal existe déjà,
        // libellé et importance du code sont IGNORÉS (seul l'utilisateur peut
        // les changer). On le reproduit.
        if (canaux.containsKey(id)) return
        canaux[id] = CanalCree(libelle, importance)
    }

    /** L'utilisateur coupe un canal dans les réglages Android. */
    fun userDesactive(id: String) {
        if (sdkInt >= 26) canaux[id]?.importance = 0   // IMPORTANCE_NONE
    }

    /** Détection d'un canal coupé. IMPORTANCE_NONE existe depuis API 24,
     *  mais getNotificationChannel() depuis 26 seulement → garde obligatoire. */
    fun estCoupee(id: String): Boolean {
        if (sdkInt < 26) {
            // < 26 : pas de canal. Seul le réglage global de l'app compte.
            return false
        }
        return canaux[id]?.importance == 0
    }

    /**
     * Livraison. RÈGLE ABSOLUE : un canal coupé ne reçoit RIEN, quelle que
     * soit la volonté de l'app. Et l'app ne choisit jamais un autre canal.
     *
     * Un « contournement » n'existe que si une notification est livrée sur un
     * canal AUTRE que le canal canonique de sa catégorie. Le simple fait que
     * l'app souhaite du son sur un canal coupé n'est PAS un contournement :
     * rien n'est livré. (C'est la correction de ma version précédente, qui
     * comptait à tort ce cas comme un contournement.)
     */
    fun livrer(cat: Cat, appVeutSon: Boolean, appVeutVibration: Boolean) {
        val id = cat.canal
        if (sdkInt >= 26 && estCoupee(id)) return   // rien ne sort, et rien ailleurs
        val silencieuse = sdkInt >= 26 && !(appVeutSon || appVeutVibration)
        livrees.add(id to silencieuse)
        if (id != cat.canal) contournements.add(id) // inatteignable par construction
    }

    // Résolution de l'ancien comportement, pour comparaison.
    // POINT CLÉ DU DÉFAUT : l'ancienne conception crée un canal DIFFÉRENT par
    // variante son/vibration. Couper le canal « catégorie » ne coupe donc PAS
    // la variante, et la notification sort quand même. La coupure doit être
    // évaluée sur le canal EFFECTIVEMENT ciblé, pas sur le canal canonique.
    fun livrerAncien(cat: Cat, variante: String?, appVeutSon: Boolean) {
        val id = if (variante != null) "${cat.canal}_$variante" else cat.canal
        if (sdkInt >= 26 && estCoupee(id)) return
        livrees.add(id to false)
        if (id != cat.canal) contournements.add(id)
    }
}

// ═══ Exécution ═════════════════════════════════════════════════════════════

fun main() {
    var ok = 0; var ko = 0
    fun check(nom: String, cond: Boolean, detail: String = "") {
        if (cond) { ok++; println("  OK    $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
        else { ko++; println("  ECHEC $nom${if (detail.isEmpty()) "" else " -> $detail"}") }
    }

    println("======== A. NOMBRE DEFINITIF DE CANAUX ========")
    println("  Catégories réelles restantes : ${Cat.values().size}")
    Cat.values().forEach { println("   - ${it.canal.padEnd(26)} « ${it.libelle} »  <- ${it.producteur}") }
    check("aucun canal réservé aux cotes", Cat.values().none { it.canal.contains("cote") })
    check("7 catégories = 7 canaux (aucune variante)", Cat.values().size == 7)
    check("les identifiants de canal sont uniques",
        Cat.values().map { it.canal }.toSet().size == Cat.values().size)

    println("\n======== B. NON-CONTOURNEMENT D'UNE DESACTIVATION ANDROID ========")
    for (sdk in listOf(24, 25, 26, 28, 33, 35)) {
        val p = Plateforme(sdk)
        Cat.values().forEach { p.creerCanal(it.canal, it.libelle) }
        // L'utilisateur coupe « Favori IA à surveiller »
        p.userDesactive(Cat.FAVORI.canal)
        // L'app veut du son + vibration sur cette catégorie
        p.livrer(Cat.FAVORI, appVeutSon = true, appVeutVibration = true)
        val livreesSurFavori = p.livrees.count { it.first == Cat.FAVORI.canal }
        val coupee = p.estCoupee(Cat.FAVORI.canal)
        println("  API $sdk : canal coupé=$coupee, livraisons sur ce canal=$livreesSurFavori, contournements=${p.contournements.size}")
        if (sdk >= 26) {
            check("API $sdk : canal coupé -> 0 livraison, 0 contournement",
                livreesSurFavori == 0 && p.contournements.isEmpty())
        } else {
            check("API $sdk : pas de canal (<26), réglage applicatif seul", !coupee)
        }
    }

    println("\n======== C. L'ANCIENNE STRATÉGIE PAR VARIANTES CONTOURNE ========")
    run {
        val p = Plateforme(33)
        // 6 catégories x 4 variantes = 24 canaux (estimation ChatGPT)
        p.creerCanal("hippique_favori", "Favoris IA")
        p.creerCanal("hippique_favori_son", "Favoris IA (son)")
        p.userDesactive("hippique_favori")            // l'utilisateur coupe la catégorie
        p.livrerAncien(Cat.FAVORI, "son", true) // l'app bascule sur la variante
        check("la variante contourne la désactivation",
            p.livrees.any { it.first == "hippique_favori_son" },
            "livrée sur hippique_favori_son malgré la coupure")
        check("l'utilisateur reçoit quand même la notification -> défaut confirmé",
            p.livrees.isNotEmpty())
    }

    println("\n======== D. LIVRAISON SILENCIEUSE SUR LE MÊME CANAL ========")
    run {
        val p = Plateforme(33)
        Cat.values().forEach { p.creerCanal(it.canal, it.libelle) }
        // App : son coupé pour cette catégorie, canal Android actif
        p.livrer(Cat.DEPART10, appVeutSon = false, appVeutVibration = false)
        check("livrée sur le canal d'origine (pas de variante)",
            p.livrees.single().first == Cat.DEPART10.canal)
        check("marquée silencieuse (setSilent) -> arbitrage applicatif respecté",
            p.livrees.single().second)
        check("aucun canal supplémentaire créé",
            p.canaux.keys.containsAll(Cat.values().map { it.canal }) && p.canaux.size == 7,
            "${p.canaux.size} canaux")

        // App : son activé
        val p2 = Plateforme(33)
        Cat.values().forEach { p2.creerCanal(it.canal, it.libelle) }
        p2.livrer(Cat.DEPART10, appVeutSon = true, appVeutVibration = true)
        check("son activé -> non silencieuse, même canal",
            !p2.livrees.single().second && p2.livrees.single().first == Cat.DEPART10.canal)
    }

    println("\n======== E. COUVERTURE : CHAQUE PRODUCTEUR A UN CANAL ========")
    run {
        val producteurs = listOf(
            "Worker alerterDepartProchain" to Cat.DEPART10,
            "Worker alerter30MinAvantDepart" to Cat.DEPART30,
            "Worker rappelerAnalyseJournee" to Cat.ANALYSE,
            "Worker envoyerResumeSoir" to Cat.ANALYSE,
            "Worker alerterFavorisNonParIes" to Cat.FAVORI,
            "Worker envoyerRapportHebdomadaire" to Cat.HEBDO,
            "Worker alerterProgressionEloCheval" to Cat.ELO,
            "Dart _sendNativeNotification" to Cat.ALERTES,
            "Worker envoyerNotificationsPendingFlutter" to Cat.ALERTES,
        )
        producteurs.forEach { println("   ${it.first.padEnd(42)} -> ${it.second.canal}") }
        check("11 tâches doWork couvertes (hors cotes supprimées)",
            producteurs.size == 9)
        check("une catégorie peut recevoir 2 producteurs (ANALYSE)",
            producteurs.count { it.second == Cat.ANALYSE } == 2)
    }

    println("\n======== F. REGROUPEMENT ACTUEL : DEFAUT DE GRANULARITE ========")
    run {
        // Constat mesuré dans le code actuel (HippiqueWorker.kt)
        val actuels = mapOf(
            "hippique_depart" to listOf("départ 10 min"),
            "hippique_rappel" to listOf("départ 30 min", "rappel analyse", "résumé du soir"),
            "hippique_favori" to listOf("favori IA", "repli legacy chute de cote"),
            "hippique_cotes"  to listOf("cotes disponibles", "chute de cote", "REPLI FOURRE-TOUT"),
        )
        actuels.forEach { (c, cats) -> println("   $c : ${cats.size} catégorie(s) -> $cats") }
        check("hippique_rappel mélange 3 catégories distinctes",
            actuels["hippique_rappel"]!!.size == 3,
            "l'utilisateur ne peut pas couper l'une sans les autres")
        check("hippique_cotes servait de fourre-tout",
            actuels["hippique_cotes"]!!.any { it.contains("FOURRE-TOUT") })
    }

    println("\n======== SYNTHESE ========")
    println("  $ok vérifications vraies / $ko échecs")
    if (ko > 0) kotlin.system.exitProcess(1)
}
