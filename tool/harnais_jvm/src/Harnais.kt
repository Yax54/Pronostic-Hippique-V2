package harnais

import com.racepredictor.predict.FileNotifsNative
import com.racepredictor.predict.NotifCodec
import org.json.JSONArray
import java.util.concurrent.CyclicBarrier
import java.util.concurrent.atomic.AtomicInteger

// ══════════════════════════════════════════════════════════════════════════
//  HARNAIS JVM — R21 §5
//
//  OBJET : exécuter le COMPOSANT KOTLIN RÉEL `FileNotifsNative` (fichier
//  `android/app/src/main/kotlin/com/racepredictor/predict/FileNotifsNative.kt`,
//  compilé TEL QUEL, sans copie ni réécriture) sur une vraie JVM.
//
//  CE QUE CE HARNAIS PROUVE :
//    • le comportement réel du composant, pas un miroir Dart ;
//    • la propagation effective du booléen de `commit()` ;
//    • la cohérence mémoire/disque APRÈS un refus de stockage ;
//    • la reprise après mort du processus ;
//    • l'interruption au milieu d'une migration ;
//    • l'atomicité LOGIQUE de la séquence lecture→modification→écriture
//      sous concurrence réelle (fils d'exécution) ;
//    • la durée de détention du verrou (thread principal).
//
//  CE QUE CE HARNAIS NE PROUVE PAS :
//    • le comportement d'`android.app.SharedPreferencesImpl` lui-même : il
//      est ici reproduit par `FauxSharedPreferences` d'après sa sémantique
//      documentée (commit = synchrone + booléen ; apply = différé, sans
//      retour). La fidélité de ce double est ASSERTÉE, pas supposée :
//      voir le groupe G0.
//    • le comportement sur un vrai appareil Android : voir §5, ce harnais
//      s'y ajoute, il ne s'y substitue pas.
// ══════════════════════════════════════════════════════════════════════════

private var total = 0
private var echecs = 0
private val lignesEchec = ArrayList<String>()

fun verifier(nom: String, condition: Boolean, detail: String = "") {
    total++
    if (condition) {
        println("  OK   $nom")
    } else {
        echecs++
        val d = if (detail.isEmpty()) "" else " — $detail"
        println("  ECHEC $nom$d")
        lignesEchec.add(nom + d)
    }
}

fun verifierEgal(nom: String, attendu: Any?, obtenu: Any?) {
    verifier(nom, attendu == obtenu, "attendu=<$attendu> obtenu=<$obtenu>")
}

fun groupe(nom: String) = println("\n── $nom " + "─".repeat(maxOf(0, 62 - nom.length)))

// ── Fabrique d'entrées au format V2 réel ──────────────────────────────────
fun entree(id: Int, cat: String, ts: Long, titre: String = "Depart"): String =
    org.json.JSONObject()
        .put("v", 2).put("id", id).put("cat", cat)
        .put("t", titre).put("m", "message $id").put("ts", ts)
        .toString()

fun entreesDeLaCle(ctx: FauxContext, cle: String): List<String> {
    val brut = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        .disqueDirect()[cle] ?: return emptyList()
    return try {
        val arr = JSONArray(brut)
        (0 until arr.length()).map { arr.optString(it, "") }
    } catch (e: Exception) {
        listOf("<<ILLISIBLE>> $brut")
    }
}

// ══════════════════════════════════════════════════════════════════════════
fun main() {
    println("═".repeat(72))
    println("HARNAIS JVM — FileNotifsNative (source Kotlin de production, compile tel quel)")
    println("═".repeat(72))

    g0_fideliteDuDouble()
    g1_commitEtPersistance()
    g2_coherenceMemoireDisqueApresRefus()
    g3_repriseApresMortDuProcessus()
    g4_atomiciteLogiqueSousConcurrence()
    g5_interruptionPendantMigration()
    g6_dureeDeDetentionDuVerrou()
    g7_operationsMultiClesEtEffacement()
    g8_conservationDesContenusIllisibles()
    g9_nettoyageDesPerimees()
    g10_remplacerEtPlafond()
    g11_resynchronisationApresRefus()
    g12_devenirDeLEntreeFantome()

    println("\n" + "═".repeat(72))
    if (echecs == 0) {
        println("RESULTAT : $total assertions, 0 echec.")
    } else {
        println("RESULTAT : $total assertions, $echecs ECHEC(S) :")
        lignesEchec.forEach { println("   - $it") }
    }
    println("═".repeat(72))
    if (echecs != 0) kotlin.system.exitProcess(1)
}

// ══════════════════════════════════════════════════════════════════════════
//  G0 — Le double de test se comporte-t-il comme Android le documente ?
//       Sans ce groupe, tout le reste ne prouverait rien : on mesurerait
//       les propriétés de mon propre double.
// ══════════════════════════════════════════════════════════════════════════
fun g0_fideliteDuDouble() {
    groupe("G0 — fidelite du double SharedPreferences")

    val ctx = FauxContext()
    val p = ctx.prefs("essai")

    // commit() rend true et écrit sur disque.
    val ok = p.edit().putString("a", "1").commit()
    verifier("commit() rend true quand le stockage accepte", ok)
    verifierEgal("la valeur est sur le disque", "1", p.disqueDirect()["a"])

    // apply() ne rend rien : on vérifie qu'il n'écrit PAS sur disque ici,
    // ce qui matérialise l'absence de garantie de persistance.
    p.edit().putString("b", "2").apply()
    verifierEgal("apply() met a jour la MEMOIRE", "2", p.getString("b", null))
    verifier("apply() n'a PAS ecrit sur le disque (aucune garantie)", p.disqueDirect()["b"] == null)

    // commit() refusé : rend false.
    p.refuserCommit = true
    val refuse = p.edit().putString("c", "3").commit()
    p.refuserCommit = false
    verifier("commit() rend false quand le stockage refuse", !refuse)
    verifierEgal("le disque n'a pas recu la valeur refusee", null, p.disqueDirect()["c"])

    verifierEgal("compteur commit", 2, p.nbCommit.get())
    verifierEgal("compteur apply", 1, p.nbApply.get())
}

// ══════════════════════════════════════════════════════════════════════════
//  G1 — commit() est-il réellement utilisé, et son verdict propagé ?
// ══════════════════════════════════════════════════════════════════════════
fun g1_commitEtPersistance() {
    groupe("G1 — commit() effectif et verdict propage")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)

    val r1 = FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))
    verifierEgal("ajout accepte -> ok=true", true, r1.ok)
    verifierEgal("ajout accepte -> 1 entree", 1, r1.entrees.size)
    verifierEgal("le disque contient l'entree", 1,
        entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)

    val r2 = FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
    verifierEgal("second ajout -> 2 entrees", 2, r2.entrees.size)

    // Aucun apply() n'a été employé par le composant.
    verifierEgal("le composant n'utilise JAMAIS apply()", 0, p.nbApply.get())
    verifier("le composant utilise commit()", p.nbCommit.get() >= 2)

    // Refus du stockage : le verdict doit être propagé, pas masqué.
    p.refuserCommit = true
    val r3 = FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
    p.refuserCommit = false
    verifierEgal("refus du stockage -> ok=false", false, r3.ok)
    verifierEgal("refus du stockage -> motif explicite", "refus stockage", r3.motif)
    verifier("un refus est TRACE par le composant",
        android.util.Log.JOURNAL.any { it.contains("écriture REFUSÉE") || it.contains("REFUSÉE") })

    // Le refus ne doit PAS avoir détruit les données déjà persistées.
    val surDisque = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
    verifierEgal("les donnees deja persistees survivent au refus", 2, surDisque.size)
}

// ══════════════════════════════════════════════════════════════════════════
//  G2 — Après un refus, mémoire et disque divergent : c'est le comportement
//       RÉEL d'Android (commitToMemory() précède l'écriture disque).
//       Mesurer cette divergence est indispensable : elle est une LIMITE
//       RÉSIDUELLE que le composant ne peut pas supprimer.
// ══════════════════════════════════════════════════════════════════════════
fun g2_coherenceMemoireDisqueApresRefus() {
    groupe("G2 — coherence memoire/disque apres un refus")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

    p.refuserCommit = true
    val r = FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
    p.refuserCommit = false
    verifierEgal("refus annonce honnetement", false, r.ok)

    val memoire = p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    val disque = p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    verifier("MEMOIRE et DISQUE divergent apres refus (comportement Android reel)",
        memoire != disque)
    verifier("la memoire contient l'entree non persistee (2 entrees)",
        JSONArray(memoire!!).length() == 2)
    verifier("le disque n'en contient qu'une",
        JSONArray(disque!!).length() == 1)

    // Conséquence à mesurer : une LECTURE dans le même processus voit
    // l'entrée fantôme. C'est une limite résiduelle, pas un défaut du
    // composant : elle vient d'Android.
    val relu = FileNotifsNative.lire(ctx)
    verifierEgal("une relecture voit l'entree fantome (limite Android)", 2, relu.entrees.size)

    // Mais l'écriture suivante RÉPARE le disque, car elle réécrit la carte
    // mémoire entière. La divergence est donc transitoire et auto-cicatrisante.
    val r2 = FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
    verifierEgal("ecriture suivante acceptee", true, r2.ok)
    verifierEgal("le disque est REPARE (3 entrees)", 3,
        entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)
}

// ══════════════════════════════════════════════════════════════════════════
//  G3 — Reprise après mort du processus : le second lancement relit le
//       DISQUE, jamais la mémoire du premier.
// ══════════════════════════════════════════════════════════════════════════
fun g3_repriseApresMortDuProcessus() {
    groupe("G3 — reprise apres mort du processus")

    val ctx1 = FauxContext()
    FileNotifsNative.ajouter(ctx1, entree(10, "depart10", 5000))
    FileNotifsNative.ajouter(ctx1, entree(11, "favori", 6000))

    val ctx2 = ctx1.apresRedemarrage()
    val relu = FileNotifsNative.lire(ctx2)
    verifierEgal("apres redemarrage, les 2 entrees sont relues", 2, relu.entrees.size)
    verifierEgal("motif de lecture", "ok", relu.motif)

    // Une entrée dont la persistance a ÉCHOUÉ ne doit pas réapparaître.
    ctx2.prefs(FileNotifsNative.PREFS_FLUTTER).refuserCommit = true
    val r = FileNotifsNative.ajouter(ctx2, entree(12, "depart10", 7000))
    ctx2.prefs(FileNotifsNative.PREFS_FLUTTER).refuserCommit = false
    verifierEgal("l'ajout non persiste est signale en echec", false, r.ok)

    val ctx3 = ctx2.apresRedemarrage()
    val relu3 = FileNotifsNative.lire(ctx3)
    verifierEgal("apres redemarrage, l'entree NON PERSISTEE est bien absente",
        2, relu3.entrees.size)
    verifier("l'entree non persistee n'est pas dans la file relue",
        relu3.entrees.none { NotifCodec.decoder(it)?.id == 12 })

    // Retrait persistant.
    val cible = relu3.entrees.first()
    FileNotifsNative.retirer(ctx3, cible)
    val ctx4 = ctx3.apresRedemarrage()
    verifierEgal("le retrait survit au redemarrage", 1,
        FileNotifsNative.lire(ctx4).entrees.size)
}

// ══════════════════════════════════════════════════════════════════════════
//  G4 — Atomicité LOGIQUE : la séquence lecture→modification→écriture est
//       tenue d'un bloc. Témoin négatif : un écrivain sans verrou perd des
//       entrées. Le témoin est indispensable, sinon on ne prouve rien.
// ══════════════════════════════════════════════════════════════════════════
fun g4_atomiciteLogiqueSousConcurrence() {
    groupe("G4 — atomicite logique sous concurrence reelle")

    val nb = 8 // < PLAFOND(10) : aucune éviction ne doit brouiller la mesure
    val ctx = FauxContext()

    val barriere = CyclicBarrier(nb)
    val fils = (0 until nb).map { i ->
        Thread {
            barriere.await()
            FileNotifsNative.ajouter(ctx, entree(100 + i, "depart10", 10000L + i))
        }
    }
    fils.forEach { it.start() }
    fils.forEach { it.join() }

    val finales = FileNotifsNative.lire(ctx).entrees
    verifierEgal("AUCUNE entree perdue sous concurrence (verrou reel)", nb, finales.size)
    val ids = finales.mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
    verifierEgal("les $nb identifiants sont tous presents", nb, ids.size)

    // ── TÉMOIN NÉGATIF ────────────────────────────────────────────────────
    // Même opération, SANS verrou, avec la fenêtre lecture→écriture élargie
    // VOLONTAIREMENT par une barrière. Sans élargissement, la perte est
    // probabiliste ; avec, elle est déterministe. La fenêtre réelle n'est
    // pas nulle pour autant : c'est précisément le défaut C1b d'origine.
    val ctxNaif = FauxContext()
    val pNaif = ctxNaif.prefs(FileNotifsNative.PREFS_FLUTTER)
    val barriereL = CyclicBarrier(nb)
    val barriereE = CyclicBarrier(nb)
    val filsNaifs = (0 until nb).map { i ->
        Thread {
            val courant = try {
                val brut = pNaif.getString(FileNotifsNative.CLE_PHYSIQUE_FILE, null)
                if (brut == null) ArrayList() else {
                    val arr = JSONArray(brut)
                    (0 until arr.length()).map { arr.optString(it, "") }.toMutableList()
                }
            } catch (e: Exception) { ArrayList<String>() }
            courant.add(entree(200 + i, "depart10", 20000L + i))
            barriereL.await()                     // tous ont lu…
            // …puis tous écrivent la liste qu'ils avaient lue.
            val arr = JSONArray(); courant.forEach { arr.put(it) }
            pNaif.edit().putString(FileNotifsNative.CLE_PHYSIQUE_FILE, arr.toString()).commit()
            barriereE.await()
        }
    }
    filsNaifs.forEach { it.start() }
    filsNaifs.forEach { it.join() }

    val naives = FileNotifsNative.lire(ctxNaif).entrees
    verifier("TEMOIN : sans verrou, des entrees SONT perdues", naives.size < nb,
        "obtenu=${naives.size} sur $nb")
    verifier("TEMOIN : la perte est mesuree, pas supposee", naives.size in 1 until nb)
}

// ══════════════════════════════════════════════════════════════════════════
//  G5 — Interruption au milieu d'une migration : l'ancienne clé doit
//       SURVIVRE, et la migration doit être rejouable.
// ══════════════════════════════════════════════════════════════════════════
fun g5_interruptionPendantMigration() {
    groupe("G5 — interruption pendant une migration")

    // Cas nominal d'abord.
    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    val ancienne = JSONArray()
        .put(entree(1, "depart10", 1000))
        .put(entree(2, "depart10", 2000)).toString()
    val courante = JSONArray()
        .put(entree(2, "depart10", 2000)) // doublon volontaire : id@ts identique
        .put(entree(3, "favori", 3000)).toString()
    p.edit()
        .putString(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        .putString(FileNotifsNative.CLE_PHYSIQUE_FILE, courante)
        .commit()

    val r = FileNotifsNative.migrer(ctx)
    verifierEgal("migration nominale -> ok", true, r.ok)
    verifierEgal("dedup par id@ts : 3 entrees distinctes", 3, r.entrees.size)
    verifierEgal("l'ancienne cle est supprimee", null,
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE])

    // Rejeu : idempotent.
    val r2 = FileNotifsNative.migrer(ctx)
    verifierEgal("rejeu -> rien a migrer", "rien a migrer", r2.motif)
    verifierEgal("rejeu -> file inchangee", 3,
        FileNotifsNative.lire(ctx).entrees.size)

    // ── INTERRUPTION : refus du stockage PENDANT la migration ────────────
    val ctx2 = FauxContext()
    val p2 = ctx2.prefs(FileNotifsNative.PREFS_FLUTTER)
    p2.edit()
        .putString(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        .putString(FileNotifsNative.CLE_PHYSIQUE_FILE, courante)
        .commit()

    p2.refuserCommit = true
    val rInt = FileNotifsNative.migrer(ctx2)
    p2.refuserCommit = false
    verifierEgal("interruption -> migration NON annoncee comme reussie", false, rInt.ok)
    verifier("interruption -> l'ancienne cle SURVIT sur le disque",
        p2.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE] != null)

    // Reprise après redémarrage : la migration doit pouvoir se rejouer.
    val ctx3 = ctx2.apresRedemarrage()
    val rReprise = FileNotifsNative.migrer(ctx3)
    verifierEgal("reprise apres redemarrage -> migration reussie", true, rReprise.ok)
    verifierEgal("reprise -> 3 entrees", 3, rReprise.entrees.size)
    verifierEgal("reprise -> ancienne cle enfin supprimee", null,
        ctx3.prefs(FileNotifsNative.PREFS_FLUTTER).disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE])
}

// ══════════════════════════════════════════════════════════════════════════
//  G6 — Durée de détention du verrou : le thread principal ne doit jamais
//       être bloqué durablement.
// ══════════════════════════════════════════════════════════════════════════
fun g6_dureeDeDetentionDuVerrou() {
    groupe("G6 — duree de detention du verrou (thread principal)")

    val ctx = FauxContext()
    // On pré-remplit pour travailler sur une file réaliste (taille max).
    for (i in 0 until 10) FileNotifsNative.ajouter(ctx, entree(i, "depart10", 1000L + i))

    val durees = ArrayList<Long>()
    repeat(200) { i ->
        val t0 = System.nanoTime()
        FileNotifsNative.ajouter(ctx, entree(500 + i, "depart30", 50000L + i))
        durees.add(System.nanoTime() - t0)
    }
    durees.sort()
    val medianeUs = durees[durees.size / 2] / 1000.0
    val p99Us = durees[(durees.size * 99) / 100] / 1000.0
    val maxUs = durees.last() / 1000.0
    println("       operation ajouter sur file pleine : mediane=%.1f us  p99=%.1f us  max=%.1f us"
        .format(medianeUs, p99Us, maxUs))

    // Seuil de garde : une opération ne doit pas dépasser 50 ms sur cette JVM.
    // Ce seuil est un ORDRE DE GRANDEUR mesuré, pas une garantie Android.
    verifier("aucune operation ne depasse 50 ms (mesure JVM)", maxUs < 50_000.0,
        "max=%.1f us".format(maxUs))

    // La file reste bornée à 10 : le plafond est bien appliqué sous charge.
    verifierEgal("le plafond de 10 est maintenu sous charge", 10,
        FileNotifsNative.lire(ctx).entrees.size)
}

// ══════════════════════════════════════════════════════════════════════════
//  G7 — Opérations multi-clés : `effacer` doit supprimer les DEUX clés en
//       UN SEUL commit (atomicité de l'opération de stockage).
// ══════════════════════════════════════════════════════════════════════════
fun g7_operationsMultiClesEtEffacement() {
    groupe("G7 — operations multi-cles et effacement")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    p.edit()
        .putString(FileNotifsNative.CLE_PHYSIQUE_FILE, JSONArray().put(entree(1, "depart10", 1000)).toString())
        .putString(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, JSONArray().put(entree(2, "depart10", 2000)).toString())
        .commit()

    val avant = p.nbCommit.get()
    val r = FileNotifsNative.effacer(ctx)
    val apres = p.nbCommit.get()
    verifierEgal("effacer -> ok", true, r.ok)
    verifierEgal("effacer utilise UN SEUL commit (operation multi-cles atomique)",
        1, apres - avant)
    verifierEgal("cle courante effacee", null,
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE])
    verifierEgal("cle fautive effacee aussi (aucune resurrection par migration)", null,
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE])

    // Refus pendant l'effacement : rien ne doit être annoncé comme réussi.
    p.edit()
        .putString(FileNotifsNative.CLE_PHYSIQUE_FILE, JSONArray().put(entree(3, "depart10", 3000)).toString())
        .commit()
    p.refuserCommit = true
    val rRefus = FileNotifsNative.effacer(ctx)
    p.refuserCommit = false
    verifierEgal("refus d'effacement annonce honnetement", false, rRefus.ok)
    verifier("la file survit sur le disque apres refus d'effacement",
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE] != null)
}

// ══════════════════════════════════════════════════════════════════════════
//  G8 — Un contenu illisible est CONSERVÉ : aucune écriture destructive.
// ══════════════════════════════════════════════════════════════════════════
fun g8_conservationDesContenusIllisibles() {
    groupe("G8 — conservation des contenus illisibles")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    p.edit().putString(FileNotifsNative.CLE_PHYSIQUE_FILE, "ceci n'est pas du JSON").commit()

    val l = FileNotifsNative.lire(ctx)
    verifierEgal("lire signale l'illisibilite", "illisible:JSONException", l.motif)

    val a = FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))
    verifierEgal("ajout REFUSE sur file illisible", false, a.ok)
    verifierEgal("le contenu illisible est INTACT sur le disque",
        "ceci n'est pas du JSON", p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE])

    val r = FileNotifsNative.retirer(ctx, "peu importe")
    verifierEgal("retrait REFUSE sur file illisible", false, r.ok)
    verifierEgal("le contenu illisible est toujours INTACT",
        "ceci n'est pas du JSON", p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE])
}

// ══════════════════════════════════════════════════════════════════════════
//  G9 — Nettoyage des périmées : règle des 2 h, uniquement sur les
//       catégories périssables.
// ══════════════════════════════════════════════════════════════════════════
fun g9_nettoyageDesPerimees() {
    groupe("G9 — nettoyage des entrees perimees")

    val maintenant = 10_000_000L
    val vieux = maintenant - (3 * 60 * 60 * 1000L) // 3 h
    val recent = maintenant - (10 * 60 * 1000L)    // 10 min

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    p.edit().putString(FileNotifsNative.CLE_PHYSIQUE_FILE, JSONArray()
        .put(entree(1, "depart10", vieux))   // périssable + vieux  -> retiré
        .put(entree(2, "favori", vieux))     // non périssable      -> conservé
        .put(entree(3, "depart30", recent))  // périssable + récent -> conservé
        .toString()).commit()

    val r = FileNotifsNative.nettoyerPerimees(ctx, maintenant)
    verifierEgal("nettoyage -> ok", true, r.ok)
    verifierEgal("une seule entree retiree", 2, r.entrees.size)
    val ids = r.entrees.mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
    verifier("l'entree perimee (id=1) est retiree", !ids.contains(1))
    verifier("la non-perissable (id=2) est conservee", ids.contains(2))
    verifier("la perissable recente (id=3) est conservee", ids.contains(3))

    // Aucune périmée : aucune écriture inutile.
    val avant = p.nbCommit.get()
    val r2 = FileNotifsNative.nettoyerPerimees(ctx, maintenant + 60_000)
    verifierEgal("aucune perimee -> motif explicite", "aucune perimee", r2.motif)
    verifier("aucune ecriture inutile quand rien n'est perime",
        p.nbCommit.get() == avant)
}

// ══════════════════════════════════════════════════════════════════════════
//  G10 — `remplacer` et plafond. `remplacer` n'a AUCUN appelant en
//        production (mesuré) : il est exercé ici pour caractériser son
//        comportement, pas pour justifier son usage.
// ══════════════════════════════════════════════════════════════════════════
fun g10_remplacerEtPlafond() {
    groupe("G10 — remplacer et plafond")

    val ctx = FauxContext()
    val lot = (0 until 15).map { entree(it, "depart10", 1000L + it) }
    val r = FileNotifsNative.remplacer(ctx, lot)
    verifierEgal("remplacer -> ok", true, r.ok)
    verifierEgal("remplacer applique le plafond de 10", 10, r.entrees.size)
    verifier("le plafond conserve les 10 DERNIERES entrees",
        NotifCodec.decoder(r.entrees.first())?.id == 5)

    // `retirerLot` ne retire QUE les entrées désignées : une entrée apparue
    // entre la sélection et le retrait est structurellement préservée (C1b).
    val selection = setOf(entree(9, "depart10", 1009))
    FileNotifsNative.ajouter(ctx, entree(99, "depart30", 9999)) // apparue entre-temps
    val rl = FileNotifsNative.retirerLot(ctx, selection)
    verifierEgal("retirerLot -> ok", true, rl.ok)
    val idsApres = rl.entrees.mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
    verifier("l'entree apparue entre-temps est PRESERVEE", idsApres.contains(99))
    verifier("l'entree selectionnee est retiree", !idsApres.contains(9))

    // Lot vide : aucune écriture.
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    val avant = p.nbCommit.get()
    val rv = FileNotifsNative.retirerLot(ctx, emptySet())
    verifierEgal("lot vide -> motif explicite", "rien a retirer", rv.motif)
    verifier("lot vide -> aucune ecriture", p.nbCommit.get() == avant)
}

// ══════════════════════════════════════════════════════════════════════════
//  G11 — R21 §6 : ne pas confondre MEMOIRE et PERSISTE.
//
//  Ce groupe contient un TÉMOIN NÉGATIF décisif : il exécute la VÉRIFICATION
//  QUE J'AVAIS ÉCRITE EN PREMIER (`getString` comparé à l'attendu) et montre
//  qu'elle rend `true` sur une entrée qui n'est PAS sur le disque. Sans ce
//  témoin, on ne prouverait pas que le remplacement était nécessaire.
// ══════════════════════════════════════════════════════════════════════════
fun g11_resynchronisationApresRefus() {
    groupe("G11 — resynchronisation apres un commit refuse")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)

    val r1 = FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))
    verifierEgal("etat initial accepte", true, r1.ok)
    val disqueInitial = p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    verifier("le disque contient bien l'etat initial", disqueInitial != null)

    // ── Refus du stockage ──────────────────────────────────────────────────
    p.refuserCommit = true
    val r2 = FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
    p.refuserCommit = false
    verifierEgal("commit refuse annonce honnetement", false, r2.ok)

    // ── TÉMOIN NÉGATIF : la fausse vérification que j'avais écrite ─────────
    //    Elle relisait `getString` (carte MÉMOIRE) et comparait à l'attendu.
    val memoirePolluee = p.getString(FileNotifsNative.CLE_PHYSIQUE_FILE, null)
    val disqueReel = p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    val temoinFaux = (memoirePolluee == memoirePolluee) // comparaison à soi-même
    verifier(
        "TEMOIN NEGATIF : relire getString et comparer a lui-meme rendrait TRUE " +
            "alors que le disque n'a PAS change",
        temoinFaux && memoirePolluee != disqueReel
    )
    verifierEgal(
        "la memoire porte 2 entrees, le disque 1 — la divergence est reelle",
        2, JSONArray(memoirePolluee!!).length()
    )
    verifierEgal("et le disque n'en porte qu'une", 1, JSONArray(disqueReel!!).length())

    // ── La resynchronisation SUPPRIME l'entree fantome ─────────────────────
    val res = FileNotifsNative.resynchroniserDepuisDisque(ctx)
    verifierEgal(
        "resynchroniser ne pretend JAMAIS confirmer une persistance (ok toujours false)",
        false, res.ok
    )
    verifierEgal("resynchroniser signale l'ecart annule",
        "ecart annule:etat memoire fantome supprime", res.motif)
    verifierEgal("le reload a bien ete demande une fois", 1, p.nbReload.get())

    val apres = p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    verifierEgal("apres resynchronisation la memoire EGALE le disque", disqueReel, apres)
    verifier("l'entree fantome a disparu de la memoire",
        JSONArray(apres!!).length() == 1)

    // Une lecture postérieure ne voit plus l'entrée non persistée : c'est le
    // but recherché, et c'est vérifiable.
    val relu = FileNotifsNative.lire(ctx)
    verifierEgal("une lecture posterieure ne voit plus l'entree fantome",
        1, relu.entrees.size)
    verifierEgal("et c'est bien l'entree reellement persistee",
        1, NotifCodec.decoder(relu.entrees[0])?.id)

    // ── Sans écart : la resynchronisation ne signale rien à réparer ────────
    val res2 = FileNotifsNative.resynchroniserDepuisDisque(ctx)
    verifierEgal("aucun ecart -> motif explicite",
        "aucun ecart:rien a resynchroniser", res2.motif)

    // ── reload() refusé : la mémoire n'est PAS annoncée resynchronisée ─────
    p.refuserCommit = true
    FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
    p.refuserCommit = false
    p.refuserReload = true
    val res3 = FileNotifsNative.resynchroniserDepuisDisque(ctx)
    p.refuserReload = false
    verifierEgal("reload refuse -> motif explicite",
        "reload refuse — memoire non garantie", res3.motif)
    verifierEgal("reload refuse -> ok reste false", false, res3.ok)

    // ── etatPersiste : ce qu'il rend, et ce qu'il NE PROUVE PAS ────────────
    //
    //  À ce stade, `reload()` vient d'être REFUSÉ : la mémoire porte encore
    //  l'entrée fantôme (id=3) alors que le disque n'en a qu'une. C'est l'état
    //  idéal pour mesurer la limite du contrat, et l'assertion naïve
    //  « etatPersiste == disque » a d'ailleurs ÉTÉ PRISE EN DÉFAUT ici — elle
    //  est fausse, et c'est cette fausseté qui est instructive.
    val etat = FileNotifsNative.etatPersisteSousVerrou(ctx)
    val disqueMaintenant = p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    val memoireMaintenant = p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    verifierEgal("etatPersiste rend l'etat de la MEMOIRE, pas du disque",
        memoireMaintenant, etat)
    verifier(
        "LIMITE MESUREE : apres un reload refuse, etatPersiste DIVERGE du disque — " +
            "il n'est donc pas une preuve de persistance",
        etat != disqueMaintenant
    )
    verifierEgal("le disque, lui, n'a jamais recu l'entree refusee (1 entree)",
        1, JSONArray(disqueMaintenant!!).length())

    // Après une resynchronisation ACCEPTÉE, les deux coïncident de nouveau.
    FileNotifsNative.resynchroniserDepuisDisque(ctx)
    verifierEgal(
        "apres resynchronisation acceptee, etatPersiste EGALE le disque",
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE],
        FileNotifsNative.etatPersisteSousVerrou(ctx)
    )

    val ctxVide = FauxContext()
    verifierEgal(
        "file vide -> etatPersiste rend null (la cle est absente, pas '[]')",
        null, FileNotifsNative.etatPersisteSousVerrou(ctxVide)
    )
}

// ══════════════════════════════════════════════════════════════════════════
//  G12 — R21 §6 : ce que devient une entrée fantôme lors d'un ajout ou d'un
//        retrait ULTERIEUR. Ce groupe existe pour MESURER, et pour REFUSER de
//        présenter l'écriture suivante comme une réparation garantie.
// ══════════════════════════════════════════════════════════════════════════
fun g12_devenirDeLEntreeFantome() {
    groupe("G12 — devenir de l'entree fantome (ajout/retrait/dedup)")

    // ── Cas A : un AJOUT ulterieur réécrit la mémoire ENTIÈRE ──────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

        p.refuserCommit = true
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000)) // refusée
        p.refuserCommit = false
        verifierEgal("le disque n'a jamais recu l'entree 2",
            1, entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)

        // Sans resynchronisation, l'ajout suivant réécrit TOUTE la mémoire,
        // donc il PERSISTE AUSSI l'entrée fantôme. Mesuré, pas supposé.
        val r3 = FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
        verifierEgal("ajout ulterieur accepte", true, r3.ok)
        val idsDisque = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
        verifier(
            "MESURE : l'ajout ulterieur persiste AUSSI l'entree fantome (2) — " +
                "c'est une cicatrisation FORTUITE, pas une garantie",
            idsDisque.contains(2)
        )
        verifierEgal("l'etat disque contient alors 3 entrees", 3, idsDisque.size)
    }

    // ── Cas B : avec resynchronisation PREALABLE, l'entree fantome est perdue
    //            proprement, sans etre presentee comme persistee ───────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

        p.refuserCommit = true
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000)) // refusée
        p.refuserCommit = false

        val res = FileNotifsNative.resynchroniserDepuisDisque(ctx)
        verifierEgal("resynchronisation -> ok toujours false", false, res.ok)
        verifierEgal("apres resynchronisation la file relue ne contient que l'entree 1",
            setOf(1), FileNotifsNative.lire(ctx).entrees
                .mapNotNull { NotifCodec.decoder(it)?.id }.toSet())

        // Le producteur SAIT que rien n'a été persisté : il peut décider.
        // Aucune politique de réessai n'est inventée ici.
        val r3 = FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
        val idsDisque = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
        verifier("l'entree fantome 2 n'a PAS ete persistee par accident",
            !idsDisque.contains(2))
        verifierEgal("le disque contient {1,3}", setOf(1, 3), idsDisque)
        verifierEgal("ajout ulterieur accepte", true, r3.ok)
    }

    // ── Cas C : un RETRAIT ulterieur ne peut pas retirer une entrée qui n'a
    //            jamais été persistée (elle n'existe que dans la mémoire) ──
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))
        p.refuserCommit = true
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
        p.refuserCommit = false

        val fantome = entree(2, "depart10", 2000)
        val r = FileNotifsNative.retirer(ctx, fantome)
        // Le retrait a lieu en MEMOIRE ; il "reussit" mais confirme l'illusion
        // que l'entree avait ete persistee. On le mesure tel quel.
        verifierEgal("le retrait du fantome est accepte en memoire", true, r.ok)
        verifierEgal("le disque, lui, contenait deja une seule entree",
            1, entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)
        verifierEgal("apres retrait, memoire et disque coincident de nouveau",
            p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE],
            p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE])
    }
}
