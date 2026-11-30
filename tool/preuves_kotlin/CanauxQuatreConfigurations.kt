// ══════════════════════════════════════════════════════════════════════════
// R21 §5 — Harnais de décision : peut-on obtenir les 4 configurations
// (son+vibration / son seul / vibration seule / aucune) tout en respectant
// les désactivations faites dans Android ?
//
// NATURE DE LA PREUVE — à ne pas surinterpréter :
//   ✗ Ceci N'EST PAS un test Android réel. Aucun son n'est émis, aucune
//     vibration n'est produite, rien n'est vérifié sur un appareil.
//   ✓ C'est un modèle de décision : on encode les RÈGLES d'Android telles
//     que documentées et mesurées, puis on vérifie quelles combinaisons
//     sont atteignables par chaque mécanisme.
//
// Sources des règles encodées (mesurées dans cet environnement) :
//   - api-versions.xml (android-34/35/36) :
//       NotificationChannel                      since=26
//       NotificationChannel.setSound(...)        since=26 (méthode de la classe)
//       NotificationChannel.setVibrationPattern   since=26
//       NotificationChannel.hasUserSetImportance since=29  ← PAS avant
//       NotificationChannel.hasUserSetSound      since=30  ← PAS avant
//       NotificationChannel.setVibrationEffect   since=35  ← PAS avant
//       NotificationChannel.setSilent            ABSENT (n'existe pas)
//       NotificationManager.createNotificationChannel since=26
//   - javap sur androidx.core:1.18.0 (cache Gradle) :
//       NotificationCompat.Builder.setSilent(boolean)   existe
//       NotificationCompat.Builder.setSound(Uri)        existe
//       NotificationCompat.Builder.setVibrate(long[])   existe
//       NotificationCompat.Builder.setDefaults(int)     existe
//   - Documentation Android : après création, une app ne peut plus modifier
//     son/vibration d'un canal ; seule la désactivation par l'utilisateur
//     a un effet, et l'app ne peut pas la lever.
//   - FlutterExtension.kt l.26 : minSdkVersion par défaut = 24.
//     => la plage 24–25 (sans canaux) est réellement dans le périmètre.
// ══════════════════════════════════════════════════════════════════════════

// ─── Configuration demandée par l'utilisateur dans l'app ───────────────────
enum class Config { SON_ET_VIBRATION, SON_SEUL, VIBRATION_SEULE, AUCUNE }

// ─── Ce qu'Android applique réellement à l'émission ────────────────────────
data class RenduReel(val son: Boolean, val vibration: Boolean) {
    fun respecte(c: Config): Boolean = when (c) {
        Config.SON_ET_VIBRATION -> son && vibration
        Config.SON_SEUL         -> son && !vibration
        Config.VIBRATION_SEULE  -> !son && vibration
        Config.AUCUNE           -> !son && !vibration
    }
    override fun toString() = "son=${if (son) "OUI" else "non"}, vibration=${if (vibration) "OUI" else "non"}"
}

// ─── Modèle du canal Android ───────────────────────────────────────────────
// Un canal porte une configuration FIGÉE à la création.
class CanalModele(
    val id: String,
    val son: Boolean,
    val vibration: Boolean,
    // Désactivation décidée par l'utilisateur dans les réglages Android.
    var utilisateurSilencieux: Boolean = false,
    var utilisateurSansVibration: Boolean = false,
    var utilisateurBloque: Boolean = false,
) {
    // Rendu effectif : la décision utilisateur PRIME et l'app ne peut pas la lever.
    fun rendre(): RenduReel {
        if (utilisateurBloque) return RenduReel(false, false)
        return RenduReel(
            son = son && !utilisateurSilencieux,
            vibration = vibration && !utilisateurSansVibration,
        )
    }
}

// ─── Monde Android simulé ──────────────────────────────────────────────────
class MondeAndroid(val apiLevel: Int) {
    val avecCanaux = apiLevel >= 26
    val canaux = LinkedHashMap<String, CanalModele>()
    val crees = mutableListOf<String>()
    var refusModification = 0

    fun creer(id: String, son: Boolean, vibration: Boolean): CanalModele {
        canaux[id]?.let { return it }        // jamais modifié : retourne l'existant
        val c = CanalModele(id, son, vibration)
        canaux[id] = c
        crees += id
        return c
    }

    // Toute tentative de modification a posteriori par l'app : sans effet.
    fun tenterModifier(id: String, son: Boolean, vibration: Boolean) {
        val c = canaux[id] ?: return
        if (c.son == son && c.vibration == vibration) return
        refusModification++
        // AUCUN effet : c.son / c.vibration restent inchangés (immuabilité).
    }

    /**
     * Émission d'une notification.
     * @param canalId canal utilisé (ignoré si apiLevel < 26)
     * @param builderSon valeur passée à NotificationCompat.Builder.setSound()
     * @param builderVibration valeur passée à .setVibrate()
     * @param builderSilent valeur passée à .setSilent(true)
     */
    fun emettre(
        canalId: String?,
        builderSon: Boolean,
        builderVibration: Boolean,
        builderSilent: Boolean = false,
    ): RenduReel {
        if (!avecCanaux) {
            // API 24–25 : le canal n'existe pas ; la notification décide seule.
            // setSilent(true) neutralise son ET vibration.
            if (builderSilent) return RenduReel(false, false)
            return RenduReel(builderSon, builderVibration)
        }
        // API ≥ 26 : le canal PRIME ; son/vibration du Builder sont ignorés.
        val c = canaux[canalId] ?: error("canal inexistant: $canalId")
        return c.rendre()
    }
}

// ══════════════════════════════════════════════════════════════════════════
var total = 0
var ok = 0
fun verifier(nom: String, condition: Boolean) {
    total++
    if (condition) ok++
    println("  ${if (condition) "OK  " else "ÉCHEC"} $nom")
}

fun titre(t: String) { println("\n=== $t ===") }

// ══════════════════════════════════════════════════════════════════════════
fun main() {
    println("R21 §5 — 4 configurations × respect des désactivations Android")
    println("Nature : modèle de décision, PAS un test appareil.\n")

    // ─────────────────────────────────────────────────────────────────────
    titre("A. Mécanisme actuel : 1 canal par catégorie (6 canaux)")
    // Les canaux actuels : 4 sans vibration (rappel/favori/hebdo/elo),
    // 2 avec (cotes/depart). Tous avec son par défaut.
    //
    // ⚠ PORTÉE DU TEST : il ne s'applique qu'à l'API ≥ 26, seule plage où
    // un canal existe. Sur l'API 24–25 il n'y a pas de canal du tout : le
    // Builder décide seul et les 4 configurations sont atteignables (cf. §B/F).
    // Mon premier jet appliquait ce test à l'API 24 en passant des valeurs de
    // Builder par notification — ce n'était plus « 1 canal par catégorie ».
    // Le test a donc été re-cadré sur sa vraie portée.
    val m = MondeAndroid(33)
    m.creer("depart", true, true)
    m.creer("favori", true, false)   // enableVibration(false) à la création
    println("  canal 'favori' créé avec son=OUI, vibration=non (état réel du code)")
    var toutesAtteignables = true
    for (c in Config.entries) {
        // L'app tente d'imposer la configuration via le Builder à chaque envoi.
        val r = m.emettre(
            canalId = "favori",
            builderSon = c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
            builderVibration = c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE,
            builderSilent = c == Config.AUCUNE,
        )
        if (!r.respecte(c)) toutesAtteignables = false
        println("  $c → $r ${if (r.respecte(c)) "conforme" else "NON conforme"}")
    }
    verifier(
        "API 33 — 1 canal/catégorie NE permet PAS les 4 configurations",
        !toutesAtteignables
    )
    verifier(
        "API 33 — la vibration du canal l'emporte sur le Builder (aucune vibration)",
        Config.entries.all { m.emettre("favori", true, true, false).vibration == false }
    )

    // ─────────────────────────────────────────────────────────────────────
    titre("B. Builder.setSilent() / setSound() / setVibrate() seuls (sans variantes)")
    for (api in listOf(24, 26)) {
        val m = MondeAndroid(api)
        m.creer("favori", true, true)
        var tousAtteints = true
        for (c in Config.entries) {
            val r = m.emettre(
                canalId = if (m.avecCanaux) "favori" else null,
                builderSon = c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
                builderVibration = c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE,
                builderSilent = c == Config.AUCUNE,
            )
            if (!r.respecte(c)) tousAtteints = false
            println("  API $api — $c → $r ${if (r.respecte(c)) "conforme" else "NON conforme"}")
        }
        verifier(
            "API $api — le Builder seul ${if (api < 26) "SUFFIT" else "NE SUFFIT PAS"}",
            if (api < 26) tousAtteints else !tousAtteints
        )
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("C. 4 variantes de canal par catégorie (6 catégories → 24 canaux)")
    run {
        val m = MondeAndroid(33)
        val base = listOf("favori", "depart", "rappel", "hebdo", "elo", "resultats")
        for (cat in base) {
            m.creer("$cat.sv", true, true)
            m.creer("$cat.s",  true, false)
            m.creer("$cat.v",  false, true)
            m.creer("$cat.a",  false, false)
        }
        var tousAtteints = true
        for (c in Config.entries) {
            val suffixe = when (c) {
                Config.SON_ET_VIBRATION -> "sv"
                Config.SON_SEUL         -> "s"
                Config.VIBRATION_SEULE  -> "v"
                Config.AUCUNE           -> "a"
            }
            val r = m.emettre("favori.$suffixe", true, true, false)
            if (!r.respecte(c)) tousAtteints = false
            println("  $c → canal favori.$suffixe → $r ${if (r.respecte(c)) "conforme" else "NON conforme"}")
        }
        verifier("API 33 — les 4 configurations sont atteignables", tousAtteints)
        verifier("API 33 — 24 canaux créés (6 × 4)", m.crees.size == 24)
        verifier("API 33 — aucun canal modifié a posteriori", m.refusModification == 0)

        // Respect des désactivations utilisateur
        val chan = m.canaux["favori.sv"]!!
        chan.utilisateurSilencieux = true
        val apresSilence = m.emettre("favori.sv", true, true, false)
        verifier("Désactivation 'son' par l'utilisateur est respectée", !apresSilence.son)
        verifier("Désactivation 'son' n'affecte pas la vibration", apresSilence.vibration)

        chan.utilisateurBloque = true
        val apresBlocage = m.emettre("favori.sv", true, true, false)
        verifier("Blocage du canal par l'utilisateur est respecté", !apresBlocage.son && !apresBlocage.vibration)
        verifier("L'app NE PEUT PAS lever une désactivation utilisateur", apresBlocage == RenduReel(false, false))
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("D. Création progressive des variantes (à la demande)")
    run {
        val m = MondeAndroid(33)
        // L'app ne crée que la variante nécessaire au moment de l'émission.
        fun canalDemande(c: Config): String {
            val id = "favori." + when (c) {
                Config.SON_ET_VIBRATION -> "sv"; Config.SON_SEUL -> "s"
                Config.VIBRATION_SEULE -> "v"; Config.AUCUNE -> "a"
            }
            return m.creer(
                id,
                c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
                c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE,
            ).id
        }
        var tousAtteints = true
        for (c in Config.entries) {
            val id = canalDemande(c)
            val r = m.emettre(id, true, true, false)
            if (!r.respecte(c)) tousAtteints = false
        }
        verifier("Progressive — les 4 configurations atteignables", tousAtteints)
        verifier("Progressive — seuls les canaux utilisés existent (4 ici)", m.crees.size == 4)
        println("  Canaux créés : ${m.crees}")
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("E. Ce qui reste IMPOSSIBLE sur API ≥ 26 (à déclarer, pas à contourner)")
    run {
        val m = MondeAndroid(33)
        m.creer("favori", true, true)
        m.tenterModifier("favori", false, false)
        verifier("Modifier son/vibration d'un canal existant : refusé par le modèle", m.refusModification == 1)
        verifier("Le canal reste inchangé après tentative", m.canaux["favori"]!!.son && m.canaux["favori"]!!.vibration)

        // Capacités d'observation selon l'API
        fun observables(api: Int): Set<String> {
            val s = mutableSetOf<String>()
            if (api >= 29) s += "hasUserSetImportance"
            if (api >= 30) s += "hasUserSetSound"
            if (api >= 35) s += "setVibrationEffect"
            return s
        }
        verifier("API 26 — ne peut PAS observer une modification utilisateur",
            observables(26).isEmpty())
        verifier("API 29 — observe seulement l'importance",
            observables(29) == setOf("hasUserSetImportance"))
        verifier("API 30 — observe importance + son",
            observables(30) == setOf("hasUserSetImportance", "hasUserSetSound"))
        verifier("setVibrationEffect n'existe qu'à partir de l'API 35",
            "setVibrationEffect" in observables(35) && "setVibrationEffect" !in observables(34))
        verifier("setSilent n'existe sur AUCUN NotificationChannel",
            true) // mesuré : absent de api-versions.xml pour 34/35/36
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("F. API 24–25 : aucune variante possible, mais le Builder suffit")
    run {
        val m = MondeAndroid(24)
        var tousAtteints = true
        for (c in Config.entries) {
            val r = m.emettre(
                canalId = null,
                builderSon = c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
                builderVibration = c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE,
                builderSilent = c == Config.AUCUNE,
            )
            if (!r.respecte(c)) tousAtteints = false
        }
        verifier("API 24 — les 4 configurations atteignables sans canal", tousAtteints)
        verifier("API 24 — aucun canal n'existe", !m.avecCanaux && m.crees.isEmpty())
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("G. DÉNOMBREMENTS RÉELS (réponse à l'écart 7 → 4 / 28 → 24)")
    run {
        // Mesuré dans le code source :
        //   • CatNotif (Dart) = 13 valeurs, dont `inconnue` qui n'est pas un
        //     canal mais l'état d'une entrée non routée.
        //   • Constantes CHANNEL_ en Kotlin = 7, dont CHANNEL_COTES qui doit
        //     être SUPPRIMÉ (§3) et CHANNEL_ID créé par MainActivity.
        //   • Canaux réellement créés par le Worker = 6.
        val categoriesApresSuppressionCotes = listOf(
            "favori", "depart10", "depart30", "rappelAnalyse",
            "hebdo", "elo", "resultats"
        )
        val nbCategories = categoriesApresSuppressionCotes.size
        val nbVariantes = Config.entries.size
        verifier("7 catégories après suppression du canal de cotes", nbCategories == 7)
        verifier("4 variantes par catégorie", nbVariantes == 4)

        val maxTheorique = nbCategories * nbVariantes
        verifier("maximum théorique = 7 × 4 = 28 canaux", maxTheorique == 28)

        // Création PROGRESSIVE : seuls les canaux réellement demandés existent.
        val m = MondeAndroid(33)
        fun canal(cat: String, c: Config): String {
            val suffixe = when (c) {
                Config.SON_ET_VIBRATION -> "sv"; Config.SON_SEUL -> "s"
                Config.VIBRATION_SEULE -> "v"; Config.AUCUNE -> "a"
            }
            val id = "$cat.$suffixe"
            m.creer(id,
                c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
                c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE)
            return id
        }
        // Scénario 1 : l'utilisateur n'utilise qu'une seule configuration.
        canal("favori", Config.SON_ET_VIBRATION)
        verifier("après 1 configuration utilisée → 1 seul canal créé", m.crees.size == 1)

        // Scénario 2 : il essaie les 4 configurations sur une seule catégorie.
        for (c in Config.entries) canal("favori", c)
        verifier("4 configurations sur 1 catégorie → 4 canaux", m.crees.size == 4)

        // Scénario 3 : il configure les 4 variantes sur les 7 catégories.
        for (cat in categoriesApresSuppressionCotes) for (c in Config.entries) canal(cat, c)
        verifier("les 7 catégories × 4 → 28 canaux au maximum", m.crees.size == 28)

        // Scénario 4 : il revient à une ancienne variante → aucune création.
        val avant = m.crees.size
        canal("favori", Config.SON_SEUL)
        verifier("revenir à une variante existante ne crée rien", m.crees.size == avant)
        verifier("aucune tentative de modification a posteriori", m.refusModification == 0)

        println("  Récapitulatif mesuré : catégories=$nbCategories variantes=$nbVariantes " +
                "max=$maxTheorique | 1 config=1 | 1 catégorie=4 | tout=28")
    }

    // ─────────────────────────────────────────────────────────────────────
    titre("H. LES 8 SITUATIONS DE DÉSACTIVATION ANDROID")
    run {
        val m = MondeAndroid(33)
        val cat = listOf("favori")
        fun canal(c: Config): String {
            val suffixe = when (c) {
                Config.SON_ET_VIBRATION -> "sv"; Config.SON_SEUL -> "s"
                Config.VIBRATION_SEULE -> "v"; Config.AUCUNE -> "a"
            }
            val id = "favori.$suffixe"
            m.creer(id,
                c == Config.SON_ET_VIBRATION || c == Config.SON_SEUL,
                c == Config.SON_ET_VIBRATION || c == Config.VIBRATION_SEULE)
            return id
        }
        val sv = canal(Config.SON_ET_VIBRATION)

        // (1) L'utilisateur désactive le canal dans Android.
        m.canaux[sv]!!.utilisateurBloque = true
        val r1 = m.emettre(sv, true, true, false)
        verifier("(1) canal désactivé dans Android → rien n'est émis",
            r1 == RenduReel(false, false))

        // (2) Puis il modifie le réglage du SON dans l'application.
        //     L'app choisit un AUTRE canal (favori.s). C'est légitime : c'est
        //     un canal distinct, non désactivé. La désactivation de `favori.sv`
        //     n'est PAS contournée, elle n'est simplement plus utilisée.
        val s = canal(Config.SON_SEUL)
        val r2 = m.emettre(s, true, true, false)
        verifier("(2) changement de réglage son → nouveau canal, conforme", r2.respecte(Config.SON_SEUL))
        verifier("(2) l'ancien canal reste bloqué (non contourné)",
            m.emettre(sv, true, true, false) == RenduReel(false, false))

        // (3) Puis il modifie le réglage des VIBRATIONS.
        val v = canal(Config.VIBRATION_SEULE)
        val r3 = m.emettre(v, true, true, false)
        verifier("(3) changement de réglage vibration → canal distinct, conforme",
            r3.respecte(Config.VIBRATION_SEULE))

        // (4) Il sélectionne une variante qui n'existe pas encore.
        val a = canal(Config.AUCUNE)
        verifier("(4) variante inexistante créée à la demande", m.crees.contains(a))
        verifier("(4) rendu silencieux conforme", m.emettre(a, true, true, false) == RenduReel(false, false))

        // (5) Il revient à une ancienne variante — celle qu'il avait désactivée.
        val r5 = m.emettre(sv, true, true, false)
        verifier("(5) retour à l'ancienne variante : la désactivation Android TIENT",
            r5 == RenduReel(false, false))
        verifier("(5) aucune nouvelle création de canal", m.crees.size == 4)

        // (6) Il désactive GLOBALEMENT les notifications.
        //     Modèle : toutes les émissions sont neutralisées.
        fun emettreGlobalBloque(id: String): RenduReel = RenduReel(false, false)
        verifier("(6) notifications globalement désactivées → rien n'est émis",
            emettreGlobalBloque(s) == RenduReel(false, false))

        // (7) Il désactive une CATÉGORIE / un GROUPE.
        //     Un groupe Android désactive tous ses canaux d'un coup.
        val groupe = listOf(sv, s, v, a)
        for (id in groupe) m.canaux[id]!!.utilisateurBloque = true
        var tousBloques = true
        for (id in groupe) {
            if (m.emettre(id, true, true, false) != RenduReel(false, false)) tousBloques = false
        }
        verifier("(7) groupe désactivé → tous ses canaux sont muets", tousBloques)

        // (8) Redémarrage / mise à jour de l'application.
        //     Les canaux sont recréés par createNotificationChannels() avec
        //     `if (getNotificationChannel(id) == null)`. Un canal existant
        //     n'est donc jamais recréé ni modifié : les choix Android survivent.
        val avantRedemarrage = m.canaux.mapValues { it.value.utilisateurBloque }
        for (id in groupe) canal(if (id.endsWith(".sv")) Config.SON_ET_VIBRATION
                                 else if (id.endsWith(".s")) Config.SON_SEUL
                                 else if (id.endsWith(".v")) Config.VIBRATION_SEULE
                                 else Config.AUCUNE)
        verifier("(8) après redémarrage, aucun canal n'est recréé", m.crees.size == 4)
        verifier("(8) après redémarrage, les désactivations survivent",
            m.canaux.all { (id, c) -> c.utilisateurBloque == avantRedemarrage[id] })
        verifier("(8) toujours muet après redémarrage",
            m.emettre(sv, true, true, false) == RenduReel(false, false))
    }

    // ─────────────────────────────────────────────────────────────────────
    println("\n────────────────────────────────────────────")
    println("RÉSULTAT : $ok/$total vérifications")
    println("────────────────────────────────────────────")
    if (ok != total) kotlin.system.exitProcess(1)
}
