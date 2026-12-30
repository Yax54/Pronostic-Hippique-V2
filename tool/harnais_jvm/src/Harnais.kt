package harnais

import com.racepredictor.predict.FileNotifsNative
import com.racepredictor.predict.NotifCodec
import org.json.JSONArray
import org.json.JSONObject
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

    // ══════════════════════════════════════════════════════════════════════
    //  CHAQUE GROUPE DÉMARRE DANS UN PROCESSUS NEUF.
    //
    //  `FileNotifsNative.ecritureIncertaine` décrit l'état du PROCESSUS : une
    //  fois qu'une écriture a été refusée, les écritures restent suspendues
    //  jusqu'à réparation ou mort du processus. Le harnais exécute tous les
    //  groupes dans une seule JVM ; sans cette remise à zéro, un refus produit
    //  par un groupe suspendrait tous les suivants, ce qui ne correspondrait à
    //  aucun comportement réel.
    //
    //  ⚠️ Ce n'est pas un masquage : les groupes G2, G11 et G12 VÉRIFIENT
    //     explicitement l'incertitude au lieu de la supposer absente, et c'est
    //     cette remise à zéro qui rend leurs assertions significatives.
    // ══════════════════════════════════════════════════════════════════════
    fun processusNeuf() = FileNotifsNative.reinitialiserIncertitudePourTest()

    processusNeuf(); g0_fideliteDuDouble()
    processusNeuf(); g1_commitEtPersistance()
    processusNeuf(); g2_coherenceMemoireDisqueApresRefus()
    processusNeuf(); g3_repriseApresMortDuProcessus()
    processusNeuf(); g4_atomiciteLogiqueSousConcurrence()
    processusNeuf(); g5_interruptionPendantMigration()
    processusNeuf(); g6_dureeDeDetentionDuVerrou()
    processusNeuf(); g7_operationsMultiClesEtEffacement()
    processusNeuf(); g8_conservationDesContenusIllisibles()
    processusNeuf(); g9_nettoyageDesPerimees()
    processusNeuf(); g10_remplacerEtPlafond()
    processusNeuf(); g11_nePasConfondreMemoireEtPersiste()
    processusNeuf(); g12_devenirDeLEntreeFantome()
    processusNeuf(); g13_srcSurvieInterruptionEtDedup()
    processusNeuf(); g14_a32PrefixeMigrationEtRelance()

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
    FileNotifsNative.reinitialiserIncertitudePourTest()
    groupe("G2 — coherence memoire/disque apres un refus")

    // NOTE : ce groupe a été adapté après l'ajout de la garde d'incertitude.
    //       Il ne crée plus la divergence par un second `ajouter` (désormais
    //       refusé, c'est le but) mais par une écriture RÉELLEMENT TENTÉE dont
    //       le `commit()` est refusé, ce qui reproduit exactement la sémantique
    //       Android mesurée dans la source AOSP : `commitToMemory()` modifie
    //       `mMap`, `writeToFile` échoue et rend `false`.
    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

    p.refuserCommit = true
    val r = FileNotifsNative.reparerApresRefus(
        ctx, listOf(entree(1, "depart10", 1000), entree(2, "depart10", 2000))
    )
    p.refuserCommit = false
    verifierEgal("refus annonce honnetement", false, r.ok)
    verifier("le refus a ete trace par le composant",
        android.util.Log.JOURNAL.any { it.contains("REFUS") })

    val cle = FileNotifsNative.CLE_PHYSIQUE_FILE
    val memoire = p.memoireDirecte()[cle]
    val disque = p.disqueDirect()[cle]
    verifier("MEMOIRE et DISQUE divergent apres refus (semantique Android)",
        memoire != disque)
    verifier("la memoire contient l'entree non persistee (2 entrees)",
        JSONArray(memoire!!).length() == 2)
    verifier("le disque n'en contient qu'une",
        JSONArray(disque!!).length() == 1)

    // Conséquence mesurée : une LECTURE dans le même processus voit l'entrée
    // fantôme. C'est la limite qui justifie la garde.
    val relu = FileNotifsNative.lire(ctx)
    verifierEgal("une relecture voit l'entree fantome (limite Android)",
        2, relu.entrees.size)

    // Et l'état est désormais SIGNALÉ, plus silencieux.
    verifier("l'etat incertain est signale", FileNotifsNative.estEnEcritureIncertaine)

    // La réparation explicite avec l'état réellement persisté rétablit la
    // cohérence : c'est le seul chemin de sortie.
    FileNotifsNative.reparerApresRefus(ctx, listOf(entree(1, "depart10", 1000)))
    verifier("apres reparation, memoire et disque coincident de nouveau",
        p.memoireDirecte()[cle] == p.disqueDirect()[cle])
    verifierEgal("et le disque est coherent", 1,
        entreesDeLaCle(ctx, cle).size)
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

    // ★ R21 §6/§8 — DANS LE MÊME PROCESSUS, LES ÉCRITURES SONT SUSPENDUES.
    //   C'est le comportement voulu : accepter une écriture ici persisterait
    //   l'état fantôme laissé par le refus (mesuré, G12). On le CONSTATE.
    verifier("l'incertitude est enregistree dans ce processus",
        FileNotifsNative.estEnEcritureIncertaine)
    val rRetraitBloque = FileNotifsNative.retirer(
        ctx2, relu.entrees.first()
    )
    verifierEgal("retrait REFUSE sous incertitude (meme processus)",
        false, rRetraitBloque.ok)
    verifierEgal("motif explicite du refus",
        "ecriture suspendue:persistance anterieure incertaine", rRetraitBloque.motif)
    // TÉMOIN : `lire` lit la MÉMOIRE, pas le disque. Il voit donc encore le
    // fantôme (3 entrées). C'est la divergence mesurée, et c'est pourquoi
    // l'assertion porte sur le DISQUE, pas sur une relecture.
    verifierEgal("témoin : lire() (memoire) voit encore le fantome", 3,
        FileNotifsNative.lire(ctx2).entrees.size)
    verifierEgal("le DISQUE, lui, n'a pas ete modifie", 2,
        entreesDeLaCle(ctx2, FileNotifsNative.CLE_PHYSIQUE_FILE).size)

    val ctx3 = ctx2.apresRedemarrage()
    val relu3 = FileNotifsNative.lire(ctx3)
    verifierEgal("apres redemarrage, l'entree NON PERSISTEE est bien absente",
        2, relu3.entrees.size)
    verifier("l'entree non persistee n'est pas dans la file relue",
        relu3.entrees.none { NotifCodec.decoder(it)?.id == 12 })

    // Retrait persistant : il a lieu APRÈS un redémarrage, donc dans un
    // processus sain.
    val cible = relu3.entrees.first()
    val rRetrait2 = FileNotifsNative.retirer(ctx3, cible)
    verifierEgal("retrait accepte apres redemarrage", true, rRetrait2.ok)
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

    // ★ R21 §6/§8 — Dans le MÊME processus, une nouvelle migration est refusée
    //   tant que l'incertitude n'est pas levée : ce serait une écriture de plus
    //   dans un état mémoire divergent.
    val rMemeProc = FileNotifsNative.migrer(ctx2)
    verifierEgal("rejeu DANS LE MEME processus REFUSE sous incertitude",
        false, rMemeProc.ok)

    // Reprise après redémarrage : c'est le VRAI chemin de reprise, celui d'une
    // application tuée pendant la migration.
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
//  G11 — R21 §6/§8 : ne pas confondre MEMOIRE et PERSISTE.
//
//  ⚠️ CE GROUPE A ÉTÉ RÉÉCRIT APRÈS UNE FAUTE RÉELLE. Sa première version
//     testait une méthode `resynchroniserDepuisDisque()` fondée sur
//     `SharedPreferences.reload()`, MÉTHODE QUI N'EXISTE PAS. Le stub du
//     harnais l'avait inventée, donc le test était vert sur une API imaginaire.
//     Preuve : compilé contre le vrai `android.jar`, le source de production
//     rendait `error: unresolved reference 'reload'`.
//
//  Ce qui est testé ici n'utilise QUE l'API publique réellement existante.
// ══════════════════════════════════════════════════════════════════════════
fun g11_nePasConfondreMemoireEtPersiste() {
    FileNotifsNative.reinitialiserIncertitudePourTest()
    groupe("G11 — memoire vs persiste (API publique uniquement)")

    val ctx = FauxContext()
    val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
    verifier("etat initial : aucune incertitude",
        !FileNotifsNative.estEnEcritureIncertaine)

    val r1 = FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))
    verifierEgal("etat initial accepte", true, r1.ok)

    // ── Refus du stockage ──────────────────────────────────────────────────
    p.refuserCommit = true
    val r2 = FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
    p.refuserCommit = false
    verifierEgal("commit refuse annonce honnetement", false, r2.ok)

    // ── TÉMOIN NÉGATIF #1 : la relecture getString ne confirme RIEN ────────
    //    Elle lit la carte MÉMOIRE, déjà modifiée par commitToMemory().
    val memoirePolluee = p.getString(FileNotifsNative.CLE_PHYSIQUE_FILE, null)
    val disqueReel = p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE]
    verifier(
        "TEMOIN NEGATIF : getString voit 2 entrees alors que le disque en a 1 — " +
            "une relecture ne prouve donc aucune persistance",
        JSONArray(memoirePolluee!!).length() == 2 &&
            JSONArray(disqueReel!!).length() == 1
    )

    // ── L'incertitude est MÉMORISÉE, pas oubliée ───────────────────────────
    verifier("l'incertitude de persistance est enregistree",
        FileNotifsNative.estEnEcritureIncertaine)

    val etat = FileNotifsNative.etatPersistance(ctx)
    verifierEgal("etatPersistance ne confirme JAMAIS une persistance", false, etat.ok)
    verifier("etatPersistance signale l'incertitude",
        etat.motif.contains("INCERTAINE"))

    // ── TÉMOIN NÉGATIF #2 : sans la garde, l'ecriture suivante PERSISTE le
    //    fantome. C'est ce que G12 mesure, et c'est pourquoi la garde existe.
    val r3 = FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000))
    verifierEgal("ecriture suivante REFUSEE tant que l'incertitude dure", false, r3.ok)
    verifierEgal("motif de refus explicite",
        "ecriture suspendue:persistance anterieure incertaine", r3.motif)
    verifier("le disque n'a toujours qu'une entree (rien n'a ete ecrit)",
        entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size == 1)
    verifier("aucun commit n'a ete tente pendant la suspension",
        p.nbCommit.get() == 2) // 1 accepte + 1 refuse

    // ── Réparation EXPLICITE : elle n'est pas une « écriture suivante » ─────
    //    On réécrit l'état réellement présent sur le disque (l'entrée 1).
    val rep = FileNotifsNative.reparerApresRefus(
        ctx, listOf(entree(1, "depart10", 1000))
    )
    verifierEgal("la reparation est acceptee par le stockage", true, rep.ok)
    verifier("l'incertitude est LEVEE par une reparation acceptee",
        !FileNotifsNative.estEnEcritureIncertaine)
    verifierEgal("memoire et disque coincident apres reparation",
        p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FILE],
        p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE])
    verifier("l'entree fantome 2 a disparu",
        entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id } == listOf(1))

    // ── Une réparation REFUSÉE conserve l'incertitude ──────────────────────
    p.refuserCommit = true
    val rep2 = FileNotifsNative.reparerApresRefus(
        ctx, listOf(entree(1, "depart10", 1000))
    )
    verifierEgal("reparation refusee annoncee honnetement", false, rep2.ok)
    verifier("reparation refusee -> incertitude CONSERVEE",
        FileNotifsNative.estEnEcritureIncertaine)
    p.refuserCommit = false
    verifier("les ecritures restent suspendues",
        FileNotifsNative.ajouter(ctx, entree(4, "depart10", 4000)).ok == false)

    // ── Reprise : une réparation acceptée rétablit le service ──────────────
    verifierEgal("reparation finale acceptee", true,
        FileNotifsNative.reparerApresRefus(ctx, listOf(entree(1, "depart10", 1000))).ok)
    verifierEgal("service retabli : un ajout est de nouveau accepte", true,
        FileNotifsNative.ajouter(ctx, entree(5, "depart10", 5000)).ok)
    verifier("les deux entrees sont PERSISTEES sur le disque",
        entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id }.toSet() == setOf(1, 5))
}

// ══════════════════════════════════════════════════════════════════════════
//  G12 — R21 §6/§8 : ce que devient une entrée fantôme, et pourquoi la garde
//        d'incertitude est nécessaire.
//
//  Les scénarios « sans garde » sont exécutés ici en contournant volontairement
//  la garde (réparation forcée) : ils démontrent le mécanisme, ils ne
//  décrivent donc PAS le comportement du composant corrigé — ils en justifient
//  la correction.
// ══════════════════════════════════════════════════════════════════════════
fun g12_devenirDeLEntreeFantome() {
    FileNotifsNative.reinitialiserIncertitudePourTest()
    groupe("G12 — devenir de l'entree fantome")

    // ── Sans GARDE (comportement d'avant correction) : l'ajout suivant
    //    persiste le fantôme. Reproduit ici avec `reparerApresRefus`, qui
    //    réécrit la mémoire entière, fantôme compris — exactement ce que fait
    //    un ajout non gardé.
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

        p.refuserCommit = true
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
        p.refuserCommit = false

        // La mémoire porte 2 entrées, le disque 1.
        val memoire = p.memoireDirecte()[FileNotifsNative.CLE_PHYSIQUE_FILE]!!
        verifier("le refus a laisse 2 entrees en memoire",
            JSONArray(memoire).length() == 2)

        // Réécriture de la mémoire ENTIÈRE, telle quelle : le fantôme passe
        // sur le disque. C'est le mécanisme mesuré, pas une politique.
        FileNotifsNative.reparerApresRefus(ctx, JSONArray(memoire).let { arr ->
            (0 until arr.length()).map { arr.optString(it, "") }
        })
        val ids = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
        verifier("MESURE : une reecriture globale NON FILTREE persiste le fantome 2",
            ids.contains(2))
    }

    // ── AVEC la garde du composant corrigé : le fantôme ne peut pas passer ──
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        FileNotifsNative.ajouter(ctx, entree(1, "depart10", 1000))

        p.refuserCommit = true
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2000))
        p.refuserCommit = false

        // Toute opération mutante est refusée : le fantôme ne peut pas être
        // réécrit par accident.
        val idsTentatives = listOf(
            FileNotifsNative.ajouter(ctx, entree(3, "depart10", 3000)).ok,
            FileNotifsNative.retirer(ctx, entree(2, "depart10", 2000)).ok,
            FileNotifsNative.nettoyerPerimees(ctx, 9_999_999_999L).ok
        )
        verifier("toutes les mutations sont refusees sous incertitude",
            idsTentatives.all { !it })
        verifier("le disque est reste a une seule entree",
            entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size == 1)

        // Réparation avec l'état RÉELLEMENT persisté : le fantôme est écarté.
        FileNotifsNative.reparerApresRefus(ctx, listOf(entree(1, "depart10", 1000)))
        val ids = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it)?.id }.toSet()
        verifier("apres reparation explicite, le fantome n'est PAS sur le disque",
            !ids.contains(2))
        verifierEgal("le disque contient {1}", setOf(1), ids)
    }

    // ── Un refus pendant une MIGRATION rend la migration inopérante et
    //    l'ancienne clé est CONSERVÉE (aucune perte) ────────────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        val ancienne = "[" + JSONObject.quote(entree(7, "favori", 7000)) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        // Simule un démarrage : la mémoire est chargée depuis le disque.
        p.rechargerMemoirePourTest()

        p.refuserCommit = true
        val m = FileNotifsNative.migrer(ctx)
        p.refuserCommit = false
        verifierEgal("migration refusee annoncee honnetement", false, m.ok)
        verifier("l'ancienne cle est CONSERVEE (aucune perte)",
            p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE] != null)
    }
}

// ══════════════════════════════════════════════════════════════════════════
//  G13 — `src` (PROVENANCE) : survie à l'interruption/reprise et déduplication
//
//  POINT 3 DE LA CONSIGNE : « Conservation de src après interruption et
//  reprise native » + « Déduplication réelle, sans modifier l'identité
//  historique des notifications ».
//
//  CE QUI EST MESURÉ ICI (composant Kotlin RÉEL, compilé tel quel)
//    • `src` survit à une mort de processus (reprise depuis le disque) ;
//    • `src` survit à un refus d'écriture suivi d'une reprise : l'entrée
//      non persistée disparaît, celle qui porte `src` reste entière ;
//    • l'IDENTITÉ de déduplication reste `id@timestampMs` — donc la MÊME
//      clé qu'avant l'ajout de `src` : la provenance n'entre PAS dans la clé ;
//    • deux entrées de même identité et de provenance DIFFÉRENTE sont
//      dédupliquées comme avant (une seule survit) : `src` n'a pas créé une
//      seconde identité ;
//    • deux entrées de même provenance et d'identité DIFFÉRENTE survivent
//      toutes les deux : `src` n'a pas non plus fusionné des voisines ;
//    • `src` est conservée lors de la migration de l'ancienne clé.
// ══════════════════════════════════════════════════════════════════════════
fun entreeSrc(id: Int, cat: String, ts: Long, src: String): String =
    org.json.JSONObject()
        .put("v", 2).put("id", id).put("cat", cat)
        .put("t", "Titre $id").put("m", "message $id").put("ts", ts)
        .put("src", src)
        .toString()

fun g13_srcSurvieInterruptionEtDedup() {
    FileNotifsNative.reinitialiserIncertitudePourTest()
    groupe("G13 — src : interruption/reprise et deduplication")

    // ── 1. `src` survit à une mort de processus ───────────────────────────
    run {
        val ctx1 = FauxContext()
        val avecSrc = entreeSrc(101, "depart10", 90001, "progressionElo")
        FileNotifsNative.ajouter(ctx1, avecSrc)
        FileNotifsNative.ajouter(ctx1, entree(102, "depart10", 90002))

        val ctx2 = ctx1.apresRedemarrage()
        val relu = FileNotifsNative.lire(ctx2)
        verifierEgal("reprise : les 2 entrees sont relues", 2, relu.entrees.size)
        val decodees = relu.entrees.mapNotNull { NotifCodec.decoder(it) }
        val avec = decodees.firstOrNull { it.id == 101 }
        val sans = decodees.firstOrNull { it.id == 102 }
        verifierEgal("reprise : src conservee", "progressionElo", avec?.src)
        verifierEgal("reprise : l'entree sans src reste sans src", null, sans?.src)
        // Le texte encodé est IDENTIQUE (aucune réécriture du champ).
        verifier("reprise : l'entree est identique au caractere pres",
            relu.entrees.contains(avecSrc))
    }

    // ── 2. Interruption (refus d'écriture) puis reprise ───────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        val bonne = entreeSrc(201, "depart10", 91001, "confirmationSuivi")
        FileNotifsNative.ajouter(ctx, bonne)

        // Refus : l'entrée suivante n'est PAS persistée.
        p.refuserCommit = true
        val refus = FileNotifsNative.ajouter(
            ctx, entreeSrc(202, "depart10", 91002, "rappelMise"))
        p.refuserCommit = false
        verifierEgal("interruption : l'ajout refuse est annonce", false, refus.ok)

        // Reprise : nouveau processus, reprise depuis le disque.
        val ctx2 = ctx.apresRedemarrage()
        val relu2 = FileNotifsNative.lire(ctx2)
        verifierEgal("reprise apres interruption : 1 seule entree", 1, relu2.entrees.size)
        val seule = relu2.entrees.mapNotNull { NotifCodec.decoder(it) }.single()
        verifierEgal("reprise : id de l'entree conservee", 201, seule.id)
        verifierEgal("reprise : src de l'entree conservee",
            "confirmationSuivi", seule.src)
        verifier("reprise : l'entree non persistee (202) est absente",
            relu2.entrees.none { NotifCodec.decoder(it)?.id == 202 })
    }

    // ── 3. L'IDENTITÉ de déduplication n'a PAS changé ─────────────────────
    //   `FileNotifsNative.migrer` déduplique sur `"${n.id}@${n.timestampMs}"`.
    //   Si `src` avait été ajoutée à la clé, deux entrées identiques mais de
    //   provenance différente auraient cessé d'être dédupliquées : ce serait
    //   un changement de comportement. On mesure qu'il n'en est rien.
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        // File courante : une entrée id=301, ts=92001, src=A.
        FileNotifsNative.ajouter(ctx, entreeSrc(301, "depart10", 92001, "courseCommence"))
        // Ancienne clé : MÊME id, MÊME ts, provenance DIFFÉRENTE.
        val ancienne = "[" + JSONObject.quote(
            entreeSrc(301, "depart10", 92001, "confirmationSuivi")) +
            "," + JSONObject.quote(entreeSrc(302, "depart10", 92002, "rappelQuotidien")) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()

        val m = FileNotifsNative.migrer(ctx)
        verifierEgal("migration : ok", true, m.ok)
        val apres = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it) }
        verifierEgal("dedup : 2 entrees au total (301 dedoublonnee, 302 ajoutee)",
            2, apres.size)
        val gardee301 = apres.firstOrNull { it.id == 301 }
        verifierEgal(
            "dedup : la provenance de l'entree DOUBLEE est celle DEJA EN FILE",
            "courseCommence", gardee301?.src)
        verifier("dedup : la provenance differente n'a PAS cree une 2e identite",
            apres.count { it.id == 301 } == 1)
        verifierEgal("dedup : l'entree 302 apporte sa propre provenance",
            "rappelQuotidien", apres.firstOrNull { it.id == 302 }?.src)
    }

    // ── 4. Deux entrées de MÊME provenance, identités différentes ─────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        val ancienne = "[" + JSONObject.quote(
            entreeSrc(401, "depart10", 93101, "progressionElo")) +
            "," + JSONObject.quote(entreeSrc(402, "depart10", 93102, "progressionElo")) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()

        val m = FileNotifsNative.migrer(ctx)
        verifierEgal("migration : ok", true, m.ok)
        val apres = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it) }
        verifierEgal("meme provenance, identites differentes : les 2 survivent",
            2, apres.size)
        verifier("les deux gardent leur src",
            apres.all { it.src == "progressionElo" })
    }

    // ── 5. `src` survit au retrait d'une VOISINE et au plafond ────────────
    run {
        val ctx = FauxContext()
        val a = entreeSrc(501, "depart10", 94001, "derniereChance")
        val b = entreeSrc(502, "depart10", 94002, "conseilIA")
        FileNotifsNative.ajouter(ctx, a)
        FileNotifsNative.ajouter(ctx, b)
        FileNotifsNative.retirer(ctx, b)
        val relu = FileNotifsNative.lire(ctx).entrees
            .mapNotNull { NotifCodec.decoder(it) }
        verifierEgal("apres retrait de la voisine : 1 entree", 1, relu.size)
        verifierEgal("sa provenance est intacte", "derniereChance", relu.single().src)
        verifier("son texte n'a pas ete reecrit",
            FileNotifsNative.lire(ctx).entrees.contains(a))
    }

    // ── 6. Le plafond de 10 ne perd ni n'invente de provenance ────────────
    run {
        val ctx = FauxContext()
        val srcs = listOf(
            "courseCommence", "confirmationSuivi", "rappelQuotidien", "rappelMise",
            "conseilIA", "progressionElo", "derniereChance", "resultats",
            "gainTardif", "resultatOfficiel", "nonPartant", "reussite",
        )
        for ((i, s) in srcs.withIndex()) {
            FileNotifsNative.ajouter(
                ctx, entreeSrc(600 + i, "depart10", 95000L + i, s))
        }
        val relu = FileNotifsNative.lire(ctx).entrees
        verifier("plafond : au plus 10 entrees", relu.size <= 10)
        val decodees = relu.mapNotNull { NotifCodec.decoder(it) }
        verifier("chaque entree conserve une provenance non nulle",
            decodees.all { it.src != null })
        verifier("aucune provenance inventee (toutes dans la table)",
            decodees.all { it.src in srcs })
    }
}

// ══════════════════════════════════════════════════════════════════════════
//  G14 — A32 : PRÉFIXE DE STOCKAGE (ancienne clé, nouvelle, coexistence, relance)
//
//  LE DÉFAUT HISTORIQUE (BL3-A32) : `shared_preferences` préfixe toute clé
//  logique par `flutter.`, donc une clé logique déjà préfixée produit la clé
//  physique `flutter.flutter.<nom>`. Trois fonctionnalités étaient muettes.
//
//  CE QUI EST MESURÉ ICI, composant Kotlin RÉEL :
//    • la migration lit l'ANCIENNE clé physique et écrit la NOUVELLE ;
//    • la coexistence (les deux clés peuplées) est fusionnée sans doublon ;
//    • la relance (nouveau processus) voit l'état migré, ancienne clé disparue ;
//    • aucune clé `flutter.flutter.` n'est CRÉÉE par le code courant ;
//    • la migration est IDEMPOTENTE (rejouée, elle ne change rien) ;
//    • une ancienne valeur ILLISIBLE n'est jamais détruite.
// ══════════════════════════════════════════════════════════════════════════
fun g14_a32PrefixeMigrationEtRelance() {
    FileNotifsNative.reinitialiserIncertitudePourTest()
    groupe("G14 — A32 : prefixe, migration, coexistence, relance")

    // ── 1. Ancienne clé seule ────────────────────────────────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        val ancienne = "[" + JSONObject.quote(entree(1, "depart10", 1001)) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()

        val m = FileNotifsNative.migrer(ctx)
        verifierEgal("ancienne clé seule : migration ok", true, m.ok)
        verifierEgal("ancienne clé seule : 1 entrée sous la NOUVELLE clé",
            1, entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)
        verifier("ancienne clé seule : l'ancienne clé est supprimée",
            p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE] == null)
    }

    // ── 2. Nouvelle clé seule : rien à migrer, et rien n'est créé ────────
    run {
        val ctx = FauxContext()
        FileNotifsNative.ajouter(ctx, entree(2, "depart10", 2002))
        val avant = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size
        val m = FileNotifsNative.migrer(ctx)
        verifier("nouvelle clé seule : rien à migrer (motif)",
            m.motif == "rien a migrer", "motif=${m.motif}")
        verifierEgal("nouvelle clé seule : file intacte", avant,
            entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE).size)
    }

    // ── 3. Coexistence : fusion sans doublon ─────────────────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        // Même identité `id@ts` des deux côtés + une entrée propre à chacun.
        FileNotifsNative.ajouter(ctx, entree(10, "depart10", 3001))
        FileNotifsNative.ajouter(ctx, entree(11, "depart10", 3002))
        val ancienne = "[" + JSONObject.quote(entree(10, "depart10", 3001)) +
            "," + JSONObject.quote(entree(12, "favori", 3003)) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()

        val m = FileNotifsNative.migrer(ctx)
        verifierEgal("coexistence : migration ok", true, m.ok)
        val apres = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
        verifierEgal("coexistence : 3 entrées (10 dédoublonnée, 11 et 12 gardées)",
            3, apres.size)
        val ids = apres.mapNotNull { NotifCodec.decoder(it)?.id }.sorted()
        verifierEgal("coexistence : identifiants {10,11,12}", listOf(10, 11, 12), ids)
    }

    // ── 4. Relance : l'état migré survit, l'ancienne clé reste absente ───
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        val ancienne = "[" + JSONObject.quote(entree(20, "depart10", 4001)) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()
        FileNotifsNative.migrer(ctx)

        val ctx2 = ctx.apresRedemarrage()
        val relu = FileNotifsNative.lire(ctx2)
        verifierEgal("relance : 1 entrée relue", 1, relu.entrees.size)
        verifier("relance : l'ancienne clé n'a PAS réapparu",
            ctx2.prefs(FileNotifsNative.PREFS_FLUTTER)
                .disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE] == null)
        verifierEgal("relance : identifiant conservé", 20,
            NotifCodec.decoder(relu.entrees.single())?.id)
        // Rejouer la migration après relance : idempotent.
        val m2 = FileNotifsNative.migrer(ctx2)
        verifier("relance : migration rejouée sans effet",
            m2.motif == "rien a migrer", "motif=${m2.motif}")
        verifierEgal("relance : file toujours à 1", 1,
            entreesDeLaCle(ctx2, FileNotifsNative.CLE_PHYSIQUE_FILE).size)
    }

    // ── 5. Aucune clé `flutter.flutter.` n'est créée par le code courant ──
    run {
        val ctx = FauxContext()
        FileNotifsNative.ajouter(ctx, entree(30, "depart10", 5001))
        val disque = ctx.prefs(FileNotifsNative.PREFS_FLUTTER).disqueDirect()
        val doublees = disque.keys.filter { it.startsWith("flutter.flutter.") }
        verifier("aucune clé flutter.flutter. créée par un ajout courant",
            doublees.isEmpty(), "clés=${doublees.joinToString(",")}")
        // TÉMOIN : la clé courante, elle, porte bien un seul préfixe.
        verifier("la clé courante porte EXACTEMENT un préfixe flutter.",
            FileNotifsNative.CLE_PHYSIQUE_FILE.startsWith("flutter.") &&
                !FileNotifsNative.CLE_PHYSIQUE_FILE.startsWith("flutter.flutter."))
        // Et l'ancienne clé est bien la double, distincte.
        verifier("l'ancienne clé est la forme doublée",
            FileNotifsNative.CLE_PHYSIQUE_FAUTIVE ==
                "flutter." + FileNotifsNative.CLE_PHYSIQUE_FILE,
            "fautive=${FileNotifsNative.CLE_PHYSIQUE_FAUTIVE}")
    }

    // ── 6. Ancienne valeur ILLISIBLE : jamais détruite ───────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, "pas du json")
        p.rechargerMemoirePourTest()
        val m = FileNotifsNative.migrer(ctx)
        verifierEgal("ancienne illisible : migration reportée", false, m.ok)
        verifier("ancienne illisible : la valeur reste sur le disque",
            p.disqueDirect()[FileNotifsNative.CLE_PHYSIQUE_FAUTIVE] == "pas du json")
    }

    // ── 7. Une valeur plus récente n'est jamais écrasée ──────────────────
    run {
        val ctx = FauxContext()
        val p = ctx.prefs(FileNotifsNative.PREFS_FLUTTER)
        // La clé courante porte une entrée plus RÉCENTE que l'ancienne.
        FileNotifsNative.ajouter(ctx, entree(40, "depart10", 6002))
        val ancienne = "[" + JSONObject.quote(entree(41, "depart10", 6001)) + "]"
        p.ecrireDisquePourTest(FileNotifsNative.CLE_PHYSIQUE_FAUTIVE, ancienne)
        p.rechargerMemoirePourTest()

        FileNotifsNative.migrer(ctx)
        val apres = entreesDeLaCle(ctx, FileNotifsNative.CLE_PHYSIQUE_FILE)
            .mapNotNull { NotifCodec.decoder(it) }
        verifier("coexistence : la plus RÉCENTE (40, ts=6002) est présente",
            apres.any { it.id == 40 && it.timestampMs == 6002L })
        verifier("coexistence : l'ancienne (41) est AJOUTÉE, pas substituée",
            apres.any { it.id == 41 })
        verifierEgal("coexistence : 2 entrées", 2, apres.size)
    }
}
