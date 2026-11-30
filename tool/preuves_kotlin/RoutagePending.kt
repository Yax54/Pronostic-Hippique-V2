// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE EXÉCUTABLE — Routage explicite des notifications en attente
//  et résolution des clés physiques SharedPreferences côté Kotlin.
//
//  Ce fichier N'EST PAS du code de production : c'est un harnais de mesure
//  compilé et exécuté par le compilateur Kotlin 2.0.21 présent dans le cache
//  Gradle du sandbox. Il reproduit la sémantique de clés de
//  shared_preferences 2.5.3 (préfixe "flutter." ajouté à l'écriture côté Dart)
//  et exécute la logique de routage proposée sur des cas réels.
//
//  Ce qu'il prouve : la logique de résolution de clé et de routage.
//  Ce qu'il ne prouve pas : le comportement d'exécution Android (notify(),
//  canal réellement bloqué). Voir §Limites du rapport.
// ═══════════════════════════════════════════════════════════════════════════

// ─── Modèle de SharedPreferences physiques ─────────────────────────────────
// Côté Dart, shared_preferences 2.5.3 écrit 'flutter.' + clé logique.
// Côté Kotlin, getString("flutter.X") lit la clé PHYSIQUE "flutter.X".
// Ce modèle rend les deux points de vue explicites.

class PrefsPysiques {
    val data = mutableMapOf<String, String>()

    /** Ce que shared_preferences écrit quand Dart fait setString(logique, v). */
    fun ecrireDepuisDart(logique: String, v: String) {
        data["flutter.$logique"] = v
    }

    /** Ce que Kotlin lit avec getString(physique). Pas de préfixe ajouté. */
    fun lireDepuisKotlin(physique: String): String? = data[physique]

    fun dump(): String = data.entries.joinToString("\n") { "    [${it.key}] = ${it.value.take(60)}" }
}

// ─── Catégories de notification (inventaire issu du code réel) ─────────────

enum class Categorie { DEPART, FAVORI, RAPPEL, RESULTATS, HEBDO, ELO, COTE_SUPPRIMEE, INCONNUE }

// Canaux : 1 catégorie = 1 canal, IMMUABLE. Aucune variante son/vibration.
val CANAL_DE: Map<Categorie, String> = mapOf(
    Categorie.DEPART     to "hippique_depart",
    Categorie.FAVORI     to "hippique_favori",
    Categorie.RAPPEL     to "hippique_rappel",
    Categorie.RESULTATS  to "hippique_resultats",
    Categorie.HEBDO      to "hippique_hebdo",
    Categorie.ELO        to "hippique_elo",
)

data class Entree(val id: Int, val cat: Categorie, val titre: String, val message: String, val ts: Long, val version: String)

sealed class Decision {
    object Purger : Decision()                                   // famille de cote retirée
    object ConserverEtTracer : Decision()                        // catégorie inconnue : non émise, non supprimée
    data class Emettre(val canal: String) : Decision()
}

// ─── Sanitisation à l'écriture (côté Dart, reproduite ici) ─────────────────
fun sanitize(s: String): String = s.replace("|", "/").replace("\n", " ")

fun encoderV2(id: Int, cat: Categorie, titre: String, message: String, ts: Long): String =
    listOf("v2", id.toString(), cat.name, sanitize(titre), sanitize(message), ts.toString()).joinToString("|")

// ─── Décodage ──────────────────────────────────────────────────────────────

/** Détection de la famille « cote » sur une entrée héritée (v1, 4 champs). */
fun estFamilleCoteLegacy(titre: String, message: String): Boolean {
    // Famille 1 (variation/chute) : titre "📉 Cote en baisse — X" ou "🔥 Signal fort — X"
    // Famille 2 (convergence IA+cote) : titre "🔥 Signal fort — N°n X" ET message
    //   contenant la signature produite par ajouterAlertConvergenceIACote().
    if (titre.startsWith("📉 Cote en baisse")) return true
    if (message.contains("Argent informé + IA alignés")) return true
    // Famille 3 (disponibilité) n'est jamais déposée en file par Dart : émise
    // uniquement par le Worker Kotlin. Rien à filtrer ici.
    return false
}

fun decoder(entree: String): Entree? {
    if (entree.startsWith("v2|")) {
        val p = entree.split("|")
        if (p.size < 6) return null
        val cat = runCatching { Categorie.valueOf(p[2]) }.getOrNull() ?: Categorie.INCONNUE
        return Entree(p[1].toIntOrNull() ?: return null, cat, p[3], p[4], p[5].toLongOrNull() ?: 0L, "v2")
    }
    // Héritage v1 : "id|titre|message|timestamp"
    val p = entree.split("|")
    if (p.size == 4) {
        val id = p[0].toIntOrNull() ?: return null
        val ts = p[3].toLongOrNull() ?: 0L
        return Entree(id, Categorie.INCONNUE, p[1], p[2], ts, "v1")
    }
    return null // illisible → traité par l'appelant (tracé, conservé)
}

/** Classification d'une entrée héritée v1 (titre seul disponible).
 *  L'ANCIENNE logique ne classait que 4 cas et envoyait TOUT le reste sur
 *  hippique_cotes — canal qui disparaît. On classe donc explicitement tous
 *  les titres réellement produits par AlertService, et l'inconnu reste inconnu. */
fun categoriserV1(titre: String): Categorie = when {
    titre.contains("Départ dans") || titre.contains("Départ imminent") -> Categorie.DEPART
    titre.contains("Résultats PMU")  -> Categorie.RESULTATS
    titre.contains("Bilan hebdomadaire") -> Categorie.HEBDO
    titre.contains("Cheval en forme") -> Categorie.ELO
    titre.contains("Analyse IA en attente") ||
    titre.contains("Résumé du soir") -> Categorie.RAPPEL
    titre.contains("Favori IA à surveiller") -> Categorie.FAVORI
    // Tout ce qui n'est pas explicitement reconnu reste INCONNUE :
    // il est CONSERVÉ et TRACÉ, jamais rangé dans une catégorie arbitraire.
    else -> Categorie.INCONNUE
}

/** Routage. Aucune catégorie arbitraire : chaque cas est nommé. */
fun router(e: Entree): Decision {
    // 1. Familles de cote retirées : jamais émises, retirées de la file.
    if (e.cat == Categorie.COTE_SUPPRIMEE) return Decision.Purger
    if (e.version == "v1" && estFamilleCoteLegacy(e.titre, e.message)) return Decision.Purger

    // 2. Entrée héritée (v1) : le type n'était pas stocké → le déduire du titre
    //    AVANT de décider. C'est ici que ma première version se trompait.
    val cat = if (e.version == "v1" && e.cat == Categorie.INCONNUE) categoriserV1(e.titre) else e.cat

    // 3. Type non reconnu : conservé, tracé, JAMAIS supprimé ni rangé au hasard.
    if (cat == Categorie.INCONNUE) return Decision.ConserverEtTracer

    // 4. Acheminement explicite.
    val canal = CANAL_DE[cat] ?: return Decision.ConserverEtTracer
    return Decision.Emettre(canal)
}

// ─── Ancienne logique, reproduite pour comparaison ─────────────────────────

fun routerAncien(titre: String): String = when {
    titre.contains("départ", ignoreCase = true) || titre.contains("Départ", ignoreCase = true) -> "hippique_depart"
    titre.contains("favori", ignoreCase = true) -> "hippique_favori"
    titre.contains("analyse", ignoreCase = true) -> "hippique_rappel"
    else -> "hippique_cotes"     // ← défaut fautif : canal supprimé
}

// ─── Résolution de clé : défaut ELO ────────────────────────────────────────

fun ancienLecteurElo(p: PrefsPysiques): String? = p.lireDepuisKotlin("elo_ratings_v1")
fun nouveauLecteurElo(p: PrefsPysiques): String? =
    p.lireDepuisKotlin("flutter.elo_ratings_v2") ?: p.lireDepuisKotlin("elo_ratings_v2")

// ─── Exécution ─────────────────────────────────────────────────────────────

fun main() {
    var ok = 0; var ko = 0
    fun check(nom: String, cond: Boolean, detail: String = "") {
        if (cond) { ok++; println("  ✅ $nom ${if (detail.isEmpty()) "" else "→ $detail"}") }
        else { ko++; println("  ❌ $nom ${if (detail.isEmpty()) "" else "→ $detail"}") }
    }

    println("═══ A. DÉFAUT ELO — résolution de clé ═══")
    val prefs = PrefsPysiques()
    // Dart écrit elo_ratings_v2 avec shared_preferences → clé physique flutter.elo_ratings_v2
    prefs.ecrireDepuisDart("elo_ratings_v2", """{"CHEVAL|TROT_ATTELE":{"rating":1700.0,"nbCourses":8,"variationMois":75.0}}""")
    // Dart a supprimé elo_ratings_v1 après migration (elo_service.dart l.2533)
    println("  Clés physiques présentes :\n${prefs.dump()}")
    check("ancien lecteur Kotlin 'elo_ratings_v1' renvoie null", ancienLecteurElo(prefs) == null,
        "valeur = ${ancienLecteurElo(prefs)}")
    check("nouveau lecteur 'flutter.elo_ratings_v2' trouve les données", nouveauLecteurElo(prefs) != null,
        "${nouveauLecteurElo(prefs)?.take(40)}…")

    println("\n═══ B. ROUTAGE — entrées de la file en attente ═══")
    val cas = listOf(
        // (entrée brute, décision attendue lisible, description)
        encoderV2(101, Categorie.DEPART,    "⏰ Départ dans 10 minutes !", "R1C3 — placez votre pari", 1000L),
        encoderV2(102, Categorie.FAVORI,    "⭐ Favori IA à surveiller !", "Cote ×4.2, score 78/100", 1000L),
        encoderV2(103, Categorie.RAPPEL,    "📊 Analyse IA en attente",     "Pas d'analyse depuis 2 jours", 1000L),
        encoderV2(104, Categorie.RESULTATS, "🏁 Résultats PMU du jour",     "3 résultats disponibles", 1000L),
        encoderV2(105, Categorie.HEBDO,     "📅 Bilan hebdomadaire",        "12 courses, 34%", 1000L),
        encoderV2(106, Categorie.ELO,       "📈 Cheval en forme : X",       "+75 pts", 1000L),
        encoderV2(107, Categorie.COTE_SUPPRIMEE, "🔥 Signal fort — N°5 X",  "supprimée", 1000L),
        // héritage v1 : convergence IA+cote → doit être purgée
        "108|🔥 Signal fort — N°7 GALOP|Cote 6.0 → 4.0 (-33% en < 15 min)\nIA : 82/100 — Argent informé + IA alignés\nR2C4|5000",
        // héritage v1 : variation de cote
        "109|📉 Cote en baisse — Y|Cote : 5.0 → 3.5|6000",
        // héritage v1 : notification utile (départ) → ne doit PAS être perdue
        "110|⏰ Départ dans 12 minutes !|R3C2 — votre course favorite|7000",
        // héritage v1 : notification utile (analyse)
        "111|📊 Analyse IA en attente|Analysez la journée|8000",
        // catégorie inconnue (futur type non reconnu) → conservée et tracée
        encoderV2(112, Categorie.INCONNUE,  "Titre inédit", "corps", 1000L),
        // entrée corrompue
        "v2|pas-un-id|DEPART|t|m|1",
    )
    for (raw in cas) {
        val e = decoder(raw)
        if (e == null) { println("  ⚠️  illisible → conservée+tracée : ${raw.take(45)}"); continue }
        val d = router(e)
        val libelle = when (d) {
            is Decision.Emettre -> "ÉMETTRE → ${d.canal}"
            Decision.Purger -> "PURGER"
            Decision.ConserverEtTracer -> "CONSERVER+TRACER"
        }
        println("  ${e.version} cat=${e.cat.name.padEnd(14)} ${libelle.padEnd(28)} « ${e.titre.take(38)} »")
    }

    println("\n═══ C. ASSERTIONS DU ROUTAGE ═══")
    fun routageDe(raw: String) = decoder(raw)?.let { router(it) }

    check("convergence héritée → purgée",
        routageDe("108|🔥 Signal fort — N°7 GALOP|Cote 6.0 → 4.0\nIA : 82/100 — Argent informé + IA alignés|5000") == Decision.Purger)
    check("variation héritée → purgée",
        routageDe("109|📉 Cote en baisse — Y|Cote : 5.0 → 3.5|6000") == Decision.Purger)
    check("départ hérité → ÉMETTRE sur hippique_depart",
        routageDe("110|⏰ Départ dans 12 minutes !|R3C2|7000") == Decision.Emettre("hippique_depart"))
    check("analyse héritée → ÉMETTRE sur hippique_rappel",
        routageDe("111|📊 Analyse IA en attente|Analysez|8000") == Decision.Emettre("hippique_rappel"))
    check("catégorie inconnue → conservée, pas purgée",
        routageDe(encoderV2(112, Categorie.INCONNUE, "T", "m", 1L)) == Decision.ConserverEtTracer)
    val toutesLesDecisions = cas.mapNotNull { raw2 -> decoder(raw2)?.let { router(it) } }
    check("jamais de routage vers hippique_cotes",
        toutesLesDecisions.none { it is Decision.Emettre && it.canal == "hippique_cotes" },
        "${toutesLesDecisions.size} décisions examinées")

    println("\n═══ D. COMPARAISON AVEC L'ANCIENNE LOGIQUE (title.contains) ═══")
    // Aucune notification utile ne tombait dans le else, mais l'ancienne logique
    // ne reconnaissait ni 'résultat', ni 'bilan', ni 'cheval en forme', ni 'gain'.
    val titresUtiles = listOf(
        "🏁 Résultats PMU du jour disponibles",
        "📅 Bilan hebdomadaire de Aria",
        "📈 Cheval en forme : X",
        "💰 Gain tardif détecté",
        "⚠️ Non-partant(s) — R1C3",
    )
    for (t in titresUtiles) {
        val ancien = routerAncien(t)
        println("  « ${t.take(40)} » → ancien='$ancien'  ${if (ancien == "hippique_cotes") "❌ CANAL SUPPRIMÉ" else "ok"}")
    }

    println("\n═══ RÉSULTAT : $ok réussites / $ko échecs ═══")
    if (ko > 0) kotlin.system.exitProcess(1)
}
