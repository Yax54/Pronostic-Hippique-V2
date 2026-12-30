package harnais

import com.racepredictor.predict.AlertConfigNative
import org.json.JSONObject
import java.io.File

// ══════════════════════════════════════════════════════════════════════════
//  HARNAIS A31 — PARITÉ DES 18 CHAMPS D'ALERTCONFIG (Dart ⇄ Kotlin)
//
//  OBJET : exécuter le COMPOSANT KOTLIN RÉEL `AlertConfigNative` (fichier
//  `android/app/src/main/kotlin/com/racepredictor/predict/AlertConfigNative.kt`,
//  compilé TEL QUEL, sans copie ni réécriture) sur le corpus produit par le
//  VRAI lecteur Dart (`AlertConfig.fromJson`) dans le test
//  `test/bloc3_lot4_a31_parite_alert_config_test.dart`.
//
//  CE QUE CE HARNAIS PROUVE :
//    • les 18 champs et leurs défauts sont les mêmes des deux côtés ;
//    • pour tout cas où Dart NE LÈVE PAS, les 18 valeurs Kotlin sont
//      IDENTIQUES à l'attendu Dart (10 cas du corpus) ;
//    • l'ancienne configuration par index (`scopeAlerte` 0/1/2) migre
//      pareil, `clip` compris ;
//    • sur les 8 cas où Dart LÈVE, la divergence est MESURÉE et bornée :
//      Dart perd TOUTE la configuration (repli global sur `defaut` dans
//      `AlertService._load`), Kotlin perd SEULEMENT le champ fautif → le cas
//      `mixteInadequeEtChoixValide` montre un choix EXPLICITE VALIDE conservé.
//      Cette divergence est une TOLÉRANCE ASSUMÉE, pas une égalité —
//      le harnais l'affiche nommément au lieu de la taire.
//    • `AlertConfigNative` n'ÉCRIT JAMAIS : aucun commit/apply compté.
//    • le lecteur ne dépend ni d'un Context ni du disque : `decoder` (texte
//      brut) et `depuisObjet` (JSONObject) suffisent — c'est dit par la
//      signature, pas par un commentaire.
//
//  CE QUE CE HARNAIS NE PROUVE PAS :
//    • le comportement sur un appareil Android réel (chemin SharedPreferences
//      réel) : voir §5 et les validations physiques restantes.
// ══════════════════════════════════════════════════════════════════════════

private var totalA31 = 0
private var echecsA31 = 0
private val lignesEchecA31 = ArrayList<String>()

private fun verifierA31(nom: String, condition: Boolean, detail: String = "") {
    totalA31++
    if (!condition) {
        echecsA31++
        val l = "  ✗ $nom" + if (detail.isEmpty()) "" else " — $detail"
        lignesEchecA31.add(l)
        println(l)
    } else {
        println("  ✓ $nom" + if (detail.isEmpty()) "" else " — $detail")
    }
}

private fun vEgalA31(nom: String, attendu: Any?, obtenu: Any?) =
    verifierA31(nom, attendu == obtenu, "attendu=$attendu obtenu=$obtenu")

private fun groupeA31(nom: String) {
    println()
    println("── $nom " + "─".repeat(maxOf(2, 66 - nom.length)))
}

/** Les 18 champs, dans l'ORDRE EXACT de `AlertConfig.toJson`. */
private fun etatA31(c: AlertConfigNative.Config): List<Any?> = listOf(
    c.courseImminente,
    c.courseCommence,
    c.courseEnCours,
    c.resultats,
    c.rappelMise,
    c.minutesAvant,
    c.vibrations,
    c.sons,
    c.scopeToutes,
    c.scopeFavoris,
    c.scopeSuivies,
    c.activerConseilIA,
    c.activerCoteChute,
    c.activerDerniereChance,
    c.activerRappelQuotidien,
    c.rappelHeure,
    c.rappelMinute,
    c.activerProgressionElo,
)

private fun jsonEnListe(a: org.json.JSONArray): List<Any?> =
    (0 until a.length()).map { i ->
        val v = a.opt(i)
        when {
            v == JSONObject.NULL -> null
            v is Number -> v.toInt()
            else -> v
        }
    }

private fun trouverCorpus(): File {
    // Cherché depuis le répertoire courant ET depuis la racine du dépôt,
    // sans dépendre de la façon dont le script est lancé.
    val candidats = listOf(
        File("tool/preuves_kotlin/corpus_alert_config.json"),
        File("/home/user/flutter_app/tool/preuves_kotlin/corpus_alert_config.json"),
    )
    return candidats.firstOrNull { it.isFile }
        ?: error("corpus_alert_config.json introuvable — le test Dart A31-C1 doit être joué d'abord")
}

fun main() {
    val fichier = trouverCorpus()
    val racine = JSONObject(fichier.readText())
    val champs = (0 until racine.getJSONArray("champs").length())
        .map { racine.getJSONArray("champs").getString(it) }
    val defautsDart = jsonEnListe(racine.getJSONArray("defautsDart"))
    val cas = racine.getJSONObject("cas")
    val noms = cas.keys().asSequence().toList()

    println("══════════════════════════════════════════════════════════════════════")
    println("HARNAIS A31 — AlertConfigNative.kt (code de PRODUCTION, tel quel)")
    println("corpus : ${fichier.path}")
    println("══════════════════════════════════════════════════════════════════════")

    // ── G0 : le corpus lui-même ────────────────────────────────────────────
    groupeA31("A31-H0 — le corpus est complet et bien formé")
    vEgalA31("18 noms de champs", 18, champs.size)
    vEgalA31("18 défauts Dart", 18, defautsDart.size)
    verifierA31("le corpus porte des cas", noms.isNotEmpty(), "${noms.size} cas")
    verifierA31(
        "les 18 champs sont ceux de toJson",
        champs == listOf(
            "courseImminente", "courseCommence", "courseEnCours", "resultats",
            "rappelMise", "minutesAvant", "vibrations", "sons", "scopeToutes",
            "scopeFavoris", "scopeSuivies", "activerConseilIA", "activerCoteChute",
            "activerDerniereChance", "activerRappelQuotidien", "rappelHeure",
            "rappelMinute", "activerProgressionElo",
        ),
        champs.joinToString(","),
    )

    // ── G1 : les défauts Kotlin == les défauts Dart ─────────────────────────
    groupeA31("A31-H1 — `AlertConfigNative.defaut` == `AlertConfig.defaut`")
    val etatDefautKt = etatA31(AlertConfigNative.defaut)
    vEgalA31("18 défauts identiques", defautsDart, etatDefautKt)
    verifierA31(
        "`decoder(null)` (clé ABSENTE) rend le défaut",
        etatA31(AlertConfigNative.decoder(null)) == defautsDart,
    )

    // ── G2 : cas par cas ───────────────────────────────────────────────────
    var casConcordants = 0
    var casDartLeve = 0
    var casDivergents = 0
    val divergences = ArrayList<String>()

    for (nom in noms) {
        val c = cas.getJSONObject(nom)
        val brut: String? = if (c.isNull("brut")) null else c.getString("brut")
        val erreur: String? = if (c.isNull("erreur")) null else c.getString("erreur")
        val attendu: List<Any?>? =
            if (c.isNull("champs")) null else jsonEnListe(c.getJSONArray("champs"))

        val obtenu = etatA31(AlertConfigNative.decoder(brut))

        groupeA31("A31-H2/$nom" + if (attendu == null) "  (Dart : aucun objet → aucune config)" else "")

        if (attendu != null) {
            // Dart a produit 18 champs : l'ÉGALITÉ est EXIGÉE, champ par champ.
            // ★ A31 / LOT 4 — les 4 cas à TYPE INADÉQUAT sont désormais dans
            //   cette branche : Dart et Kotlin sont alignés, la parité est donc
            //   exigée sur 16 cas (et non plus 12).
            val identique = attendu == obtenu
            verifierA31(
                "$nom — les 18 champs Kotlin == attendu Dart",
                identique,
                if (identique) "" else "dart=$attendu kotlin=$obtenu",
            )
            if (identique) casConcordants++
        } else {
            // Le texte n'est pas un OBJET JSON : Dart ne produit aucun champ
            // (même résultat qu'avant la tolérance). Kotlin rend le défaut
            // complet — le résultat OBSERVABLE est identique, sans exception.
            casDartLeve++
            val defautsAtteints = obtenu == defautsDart
            verifierA31(
                "$nom — non-objet : Kotlin rend le défaut complet",
                defautsAtteints,
                "kotlin=$obtenu",
            )
            if (!defautsAtteints) divergences.add("$nom : non-objet mais Kotlin ≠ défaut")
        }
    }

    // ── G3 : le cas mixte, borne de la tolérance ───────────────────────────
    groupeA31("A31-H3 — cas MIXTE : un choix explicite valide n'est PAS écrasé")
    val mixte = AlertConfigNative.decoder("{\"rappelMise\":1,\"resultats\":false,\"rappelHeure\":7}")
    vEgalA31("resultats=false conservé", false, mixte.resultats)
    vEgalA31("rappelHeure=7 conservé", 7, mixte.rappelHeure)
    vEgalA31("rappelMise (type inadéquat) → défaut true", true, mixte.rappelMise)
    // Le champ fautif tombe au défaut, tous les AUTRES restent aux défauts
    // SAUF les deux choix explicites valides — c'est la borne exacte.
    val attenduMixte = defautsDart.toMutableList().also {
        it[3] = false   // resultats
        it[15] = 7      // rappelHeure
    }
    vEgalA31("le reste = défauts + les 2 choix conservés", attenduMixte, etatA31(mixte))

    // ── G4 : aucun type inadéquat ne fait lever, aucun n'écrase ────────────
    groupeA31("A31-H4 — types inadéquats : défaut par champ, jamais d'exception")
    val selles = listOf(
        "{\"courseImminente\":\"true\"}" to 0,
        "{\"minutesAvant\":3.7}" to 5,
        "{\"rappelMise\":1}" to 4,
        "{\"rappelHeure\":\"9\"}" to 15,
        "{\"vibrations\":{}}" to 6,
        "{\"sons\":[]}" to 7,
        "{\"scopeAlerte\":\"x\"}" to 8,
    )
    for ((brut, idx) in selles) {
        val cfg = AlertConfigNative.decoder(brut)
        vEgalA31("$brut → champ #$idx au défaut", defautsDart[idx], etatA31(cfg)[idx])
    }
    val toutInad = AlertConfigNative.decoder(
        "{\"courseImminente\":\"x\",\"minutesAvant\":3.7,\"rappelHeure\":null}"
    )
    vEgalA31("trois types inadéquats → défauts", defautsDart, etatA31(toutInad))

    // ── G5 : textes non JSON / non objets ──────────────────────────────────
    groupeA31("A31-H5 — texte non JSON, tableau, nombre, null → défauts, sans lever")
    for (brut in listOf("pas du json", "[]", "42", "null", "\"texte\"", "{", "")) {
        val cfg = AlertConfigNative.decoder(brut)
        verifierA31(
            "brut=${brut.take(12).ifEmpty { "<vide>" }} → défaut complet",
            etatA31(cfg) == defautsDart,
        )
    }

    // ── G6 : migration de l'ancien scopeAlerte ─────────────────────────────
    groupeA31("A31-H6 — ancienne configuration `scopeAlerte` 0/1/2 (+ bornes)")
    data class ScopeAttendu(val idx: Int, val t: Boolean, val f: Boolean, val s: Boolean)
    for (a in listOf(
        ScopeAttendu(0, true, false, false),
        ScopeAttendu(1, false, true, false),
        ScopeAttendu(2, false, false, true),
    )) {
        val idx = a.idx; val t = a.t; val f = a.f; val s = a.s
        val cfg = AlertConfigNative.decoder("{\"scopeAlerte\":$idx}")
        verifierA31(
            "scopeAlerte=$idx → ($t,$f,$s)",
            cfg.scopeToutes == t && cfg.scopeFavoris == f && cfg.scopeSuivies == s,
            "obtenu=(${cfg.scopeToutes},${cfg.scopeFavoris},${cfg.scopeSuivies})",
        )
    }
    val hors = AlertConfigNative.decoder("{\"scopeAlerte\":9}")
    verifierA31("scopeAlerte=9 → clamp 2 → suivies",
        !hors.scopeToutes && !hors.scopeFavoris && hors.scopeSuivies)
    // `containsKey('scopeToutes')` — et LUI SEUL — décide du branchement.
    // Un `scopeFavoris:true` sans `scopeToutes` ne suffit donc PAS à écarter
    // l'ancien index : mesuré ici, identique à Dart.
    val prime = AlertConfigNative.decoder("{\"scopeFavoris\":true,\"scopeAlerte\":0}")
    verifierA31("scopeFavoris seul ⇒ ancien index PRIME (Dart : containsKey)",
        prime.scopeToutes && !prime.scopeFavoris,
        "toutes=${prime.scopeToutes} favoris=${prime.scopeFavoris}")
    // Un `scopeToutes` PRÉSENT (même à false) fait lire les trois drapeaux,
    // quel que soit `scopeAlerte` — et `scopeToutes:false` avec favoris/suivies
    // absents ⇒ « aucun drapeau » ⇒ laisser passer tout.
    val presentFalse = AlertConfigNative.decoder("{\"scopeToutes\":false,\"scopeAlerte\":0}")
    verifierA31("scopeToutes présent à false ⇒ branche nouvelle, aucun drapeau",
        presentFalse.aucunDrapeau && presentFalse.laisserPasserTout,
        "toutes=${presentFalse.scopeToutes} favoris=${presentFalse.scopeFavoris}")
    // Trois drapeaux explicites à faux : « aucun drapeau » ⇒ laisser passer.
    val aucun = AlertConfigNative.decoder(
        "{\"scopeToutes\":false,\"scopeFavoris\":false,\"scopeSuivies\":false}"
    )
    verifierA31("trois drapeaux à faux ⇒ aucunDrapeau", aucun.aucunDrapeau)
    verifierA31("aucunDrapeau ⇒ laisserPasserTout", aucun.laisserPasserTout)

    // ── G7 : le lecteur n'ÉCRIT jamais ─────────────────────────────────────
    groupeA31("A31-H7 — le lecteur n'écrit rien : disque et compteurs intacts")
    val disque = mutableMapOf<String, String>(
        AlertConfigNative.CLE_PHYSIQUE to "{\"resultats\":false}"
    )
    val prefs = FauxSharedPreferences(disque, "FauxFlutterPrefs")
    val viaPrefs = AlertConfigNative.lire(prefs)
    vEgalA31("lire() lit la clé physique", false, viaPrefs.resultats)
    vEgalA31("aucun commit", 0, prefs.nbCommit.get())
    vEgalA31("aucun apply", 0, prefs.nbApply.get())
    vEgalA31("le disque est intact", "{\"resultats\":false}",
        disque[AlertConfigNative.CLE_PHYSIQUE])
    // clé absente ⇒ défaut, et toujours aucune écriture.
    val disqueVide = mutableMapOf<String, String>()
    val prefsVide = FauxSharedPreferences(disqueVide, "FauxFlutterPrefsVide")
    val viaVide = AlertConfigNative.lire(prefsVide)
    verifierA31("clé absente ⇒ défaut", etatA31(viaVide) == defautsDart)
    vEgalA31("toujours aucun commit", 0, prefsVide.nbCommit.get())
    vEgalA31("la clé n'a PAS été créée", false,
        disqueVide.containsKey(AlertConfigNative.CLE_PHYSIQUE))
    // Texte corrompu en disque : défauts, et la valeur corrompue n'est PAS effacée.
    val disqueCorrompu = mutableMapOf<String, String>(
        AlertConfigNative.CLE_PHYSIQUE to "pas du json"
    )
    val prefsCorrompu = FauxSharedPreferences(disqueCorrompu, "FauxFlutterPrefsCorrompu")
    verifierA31("disque corrompu ⇒ défaut",
        etatA31(AlertConfigNative.lire(prefsCorrompu)) == defautsDart)
    vEgalA31("la valeur corrompue reste sur le disque", "pas du json",
        disqueCorrompu[AlertConfigNative.CLE_PHYSIQUE])
    vEgalA31("aucun commit sur disque corrompu", 0, prefsCorrompu.nbCommit.get())

    // ── G8 : `lire` == `decoder` (même chemin pour le Worker) ──────────────    groupeA31("A31-H8 — lire(prefs) == decoder(texte) pour tout le corpus")
    var identiques = 0
    for (nom in noms) {
        val c = cas.getJSONObject(nom)
        val brut: String? = if (c.isNull("brut")) null else c.getString("brut")
        val dk = mutableMapOf<String, String>()
        if (brut != null) dk[AlertConfigNative.CLE_PHYSIQUE] = brut
        val cfgLire = AlertConfigNative.lire(FauxSharedPreferences(dk, "Faux"))
        if (etatA31(cfgLire) == etatA31(AlertConfigNative.decoder(brut))) identiques++
        else println("  ✗ $nom : lire != decoder")
    }
    vEgalA31("les ${noms.size} cas suivent le même chemin", noms.size, identiques)

    // ── G9 : PROVENANCE `src` et porte `autoriseProvenance` ────────────────
    groupeA31("A31-H9 — `src` (provenance) décodée et porte par provenance")
    // Décodage de `src` par le codec RÉEL.
    val avecSrc = com.racepredictor.predict.NotifCodec.decoder(
        "{\"v\":2,\"id\":7,\"cat\":\"depart10\",\"t\":\"t\",\"m\":\"m\",\"ts\":1," +
            "\"src\":\"confirmationSuivi\"}"
    )
    vEgalA31("src décodée", "confirmationSuivi", avecSrc?.src)
    vEgalA31("cat décodée inchangée", "depart10", avecSrc?.cat)
    val sansSrc = com.racepredictor.predict.NotifCodec.decoder(
        "{\"v\":2,\"id\":7,\"cat\":\"depart10\",\"t\":\"t\",\"m\":\"m\",\"ts\":1}"
    )
    vEgalA31("src ABSENTE → null (provenance inconnue)", null, sansSrc?.src)
    vEgalA31(
        "src vide → null (jamais devinée)",
        null,
        com.racepredictor.predict.NotifCodec.decoder(
            "{\"v\":2,\"id\":7,\"cat\":\"depart10\",\"t\":\"t\",\"m\":\"m\",\"ts\":1,\"src\":\"\"}"
        )?.src,
    )
    vEgalA31(
        "src non texte → null",
        null,
        com.racepredictor.predict.NotifCodec.decoder(
            "{\"v\":2,\"id\":7,\"cat\":\"depart10\",\"t\":\"t\",\"m\":\"m\",\"ts\":1,\"src\":123}"
        )?.src,
    )
    // Entrée héritée : aucune provenance, jamais inventée.
    vEgalA31("entrée héritée → src null", null,
        com.racepredictor.predict.NotifCodec.decoder("7|Titre|Message|1700000000000")?.src)

    // Porte par provenance, sur les 18 champs relus par AlertConfigNative.
    val tousActifs = AlertConfigNative.defaut
    vEgalA31("défaut : courseCommence autorisé", true,
        tousActifs.autoriseProvenance("courseCommence"))
    vEgalA31("défaut : confirmationSuivi autorisé (rappelMise=true)", true,
        tousActifs.autoriseProvenance("confirmationSuivi"))
    vEgalA31("défaut : rappelQuotidien refusé (activerRappelQuotidien=false)", false,
        tousActifs.autoriseProvenance("rappelQuotidien"))
    vEgalA31("défaut : courseEnCours refusé (false)", false,
        tousActifs.autoriseProvenance("courseEnCours"))
    vEgalA31("src inconnue/nulle → laisse passer (comportement historique)", true,
        tousActifs.autoriseProvenance(null))
    vEgalA31("src inconnue littérale → laisse passer", true,
        tousActifs.autoriseProvenance("valeur_inconnue_xyz"))

    // Chaque réglage coupé coupe SA provenance, et elle seule.
    val paires = listOf(
        Triple("courseCommence", "{\"courseCommence\":false}", "courseImminente"),
        Triple("courseImminente", "{\"courseImminente\":false}", "courseCommence"),
        Triple("courseEnCours", "{\"courseEnCours\":false}", "courseCommence"),
        Triple("derniereChance", "{\"activerDerniereChance\":false}", "conseilIA"),
        Triple("conseilIA", "{\"activerConseilIA\":false}", "derniereChance"),
        Triple("progressionElo", "{\"activerProgressionElo\":false}", "conseilIA"),
        Triple("resultats", "{\"resultats\":false}", "conseilIA"),
        Triple("gainTardif", "{\"resultats\":false}", "conseilIA"),
        Triple("resultatOfficiel", "{\"resultats\":false}", "conseilIA"),
        Triple("rappelQuotidien", "{\"activerRappelQuotidien\":false}", "conseilIA"),
        Triple("confirmationSuivi", "{\"rappelMise\":false}", "courseCommence"),
        Triple("rappelMise", "{\"rappelMise\":false}", "courseCommence"),
    )
    for ((src, brut, temoin) in paires) {
        val cfg = AlertConfigNative.decoder(brut)
        vEgalA31("$src coupé ⇒ refusé", false, cfg.autoriseProvenance(src))
        verifierA31(
            "$src coupé ne coupe pas $temoin",
            cfg.autoriseProvenance(temoin),
            "témoin=$temoin",
        )
    }

    // Les 4 producteurs confondus dans depart10 sont DISTINGUÉS.
    groupeA31("A31-H10 — depart10 : les 4 producteurs confondus sont séparés")
    val cfgSansRappelMise = AlertConfigNative.decoder(
        "{\"rappelMise\":false,\"activerRappelQuotidien\":true}"
    )
    vEgalA31("rappelMise=false → confirmationSuivi refusé", false,
        cfgSansRappelMise.autoriseProvenance("confirmationSuivi"))
    vEgalA31("rappelMise=false → rappelQuotidien PAS touché", true,
        cfgSansRappelMise.autoriseProvenance("rappelQuotidien"))
    vEgalA31("rappelMise=false → courseCommence PAS touché", true,
        cfgSansRappelMise.autoriseProvenance("courseCommence"))
    val cfgSansCommence = AlertConfigNative.decoder(
        "{\"courseCommence\":false,\"activerRappelQuotidien\":true}"
    )
    vEgalA31("courseCommence=false → confirmationSuivi PAS touché", true,
        cfgSansCommence.autoriseProvenance("confirmationSuivi"))
    vEgalA31("courseCommence=false → rappelQuotidien PAS touché", true,
        cfgSansCommence.autoriseProvenance("rappelQuotidien"))

    // ── G11 : PORTE `activerProgressionElo` DU PRODUCTEUR NATIF ────────────
    //
    //  Le lecteur `AlertConfigNative.lire` est la SEULE source de cette porte
    //  (HippiqueWorker.alerterProgressionEloCheval). Ce groupe vérifie donc,
    //  sur le composant Kotlin RÉEL, que la valeur lue suit exactement le
    //  réglage — y compris dans les cas hostiles où un lecteur naïf
    //  (`optBoolean`) se tromperait.
    groupeA31("A31-H11 — porte activerProgressionElo : lu == réglage")

    // Défaut (clé absente) : le réglage est `true` ⇒ la porte laisse passer.
    vEgalA31("défaut ⇒ activerProgressionElo=true (porte ouverte)",
        true, AlertConfigNative.defaut.activerProgressionElo)

    // Réglage explicitement coupé.
    val eloCoupe = AlertConfigNative.decoder("{\"activerProgressionElo\":false}")
    vEgalA31("coupé ⇒ false (porte fermée)", false, eloCoupe.activerProgressionElo)

    // Réglage explicitement actif.
    val eloActif = AlertConfigNative.decoder("{\"activerProgressionElo\":true}")
    vEgalA31("actif ⇒ true (porte ouverte)", true, eloActif.activerProgressionElo)

    // ★ CAS HOSTILE DÉCISIF — le lecteur naïf se trompait ici.
    //   `JSONObject.optBoolean("activerProgressionElo", true)` sur la CHAÎNE
    //   "false" rend... `false` par conversion, mais sur "true" rend `true`
    //   par conversion aussi : un type inadéquat était donc ACCEPTÉ. Le
    //   lecteur de référence, lui, rend le DÉFAUT sur un type inadéquat.
    //   Conséquence pour la porte : une valeur corrompue ne coupe PAS la
    //   notification par accident, elle retombe sur le réglage par défaut.
    val eloChaine = AlertConfigNative.decoder("{\"activerProgressionElo\":\"false\"}")
    vEgalA31("chaîne \"false\" (type inadéquat) ⇒ défaut true",
        true, eloChaine.activerProgressionElo)
    val eloNombre = AlertConfigNative.decoder("{\"activerProgressionElo\":0}")
    vEgalA31("nombre 0 (type inadéquat) ⇒ défaut true",
        true, eloNombre.activerProgressionElo)
    val eloNull = AlertConfigNative.decoder("{\"activerProgressionElo\":null}")
    vEgalA31("null (type inadéquat) ⇒ défaut true",
        true, eloNull.activerProgressionElo)

    // La porte ELO ne dépend QUE de son réglage : couper les autres réglages
    // ne la ferme pas, et couper le sien ne coupe rien d'autre.
    val autresCoupes = AlertConfigNative.decoder(
        "{\"courseImminente\":false,\"courseCommence\":false,\"resultats\":false," +
            "\"rappelMise\":false,\"activerConseilIA\":false," +
            "\"activerDerniereChance\":false,\"activerRappelQuotidien\":false}"
    )
    vEgalA31("tous les autres réglages coupés ⇒ ELO reste ouvert",
        true, autresCoupes.activerProgressionElo)

    val seulEloCoupe = AlertConfigNative.decoder("{\"activerProgressionElo\":false}")
    vEgalA31("ELO coupé ⇒ courseImminente reste ouvert",
        true, seulEloCoupe.courseImminente)
    vEgalA31("ELO coupé ⇒ resultats reste ouvert", true, seulEloCoupe.resultats)
    vEgalA31("ELO coupé ⇒ scopeToutes reste ouvert", true, seulEloCoupe.scopeToutes)
    vEgalA31("ELO coupé ⇒ la porte de provenance conseilIA reste ouverte",
        true, seulEloCoupe.autoriseProvenance("conseilIA"))

    // Lecture depuis le disque : même valeur qu'en décodage direct.
    val dkElo = mutableMapOf<String, String>(
        AlertConfigNative.CLE_PHYSIQUE to "{\"activerProgressionElo\":false}"
    )
    val prefsElo = FauxSharedPreferences(dkElo, "FauxElo")
    vEgalA31("lire(prefs) ⇒ false, comme decoder",
        false, AlertConfigNative.lire(prefsElo).activerProgressionElo)
    vEgalA31("lire(prefs) n'écrit rien (aucun commit)", 0, prefsElo.nbCommit.get())

    // Les deux bornes du corpus réel, relues par le composant Kotlin.
    val corpusActif = cas.getJSONObject("defautComplet").getString("brut")
    val corpusCoupe = cas.getJSONObject("fauxExplicites").getString("brut")
    vEgalA31("corpus defautComplet ⇒ ELO=true",
        true, AlertConfigNative.decoder(corpusActif).activerProgressionElo)
    vEgalA31("corpus fauxExplicites ⇒ ELO=false",
        false, AlertConfigNative.decoder(corpusCoupe).activerProgressionElo)

    // ── Bilan ──────────────────────────────────────────────────────────────
    println()
    println("── BILAN A31 ──────────────────────────────────────────────────────")
    println("  cas corpus total          : ${noms.size}")
    println("  cas Dart rendant 18 champs: $casConcordants  (égalité EXIGÉE, champ par champ)")
    println("  cas Dart non-objet        : $casDartLeve  (aucun champ ; Kotlin → défaut complet)")
    for (d in divergences) println("    · $d")
    println("  ⚠️ PARITÉ : les 16 objets JSON (défauts, anciennes configs, valeurs")
    println("     corrompues, cas mixte) donnent 18 champs IDENTIQUES des deux côtés.")
    println("     Les 4 textes non-objet ne sont pas des configurations : Dart n'en")
    println("     tire aucun champ, Kotlin rend le défaut complet — même résultat")
    println("     observable, sans exception propagée.")
    casDivergents = casConcordants + casDartLeve
    println("  total instrumenté         : $casDivergents")
    println("  assertions                : $totalA31, échecs : $echecsA31")

    if (echecsA31 > 0) {
        println()
        println("ÉCHECS :")
        for (l in lignesEchecA31) println(l)
    }
    println("RESULTAT A31 : $totalA31 assertions, $echecsA31 echec.")
    if (echecsA31 > 0) kotlin.system.exitProcess(1)
}
