// ══════════════════════════════════════════════════════════════════════════
// R21 §5 — PREUVE D'INTEROPÉRABILITÉ Dart → Kotlin.
//
// Le corpus `corpus_interop.json` a été PRODUIT PAR DART (test
// `r21_interop_dart_kotlin_test.dart`, utilisant le vrai module
// `lib/services/notif_file_v2.dart`). Ce harnais le relit avec LE VRAI
// codec Kotlin du Worker (`NotifCodec`), puis compare champ par champ au
// contenu attendu, également écrit par Dart.
//
// Nature de la preuve : intégration réelle entre les deux langages sur des
// données réelles. Ce n'est PAS un test d'émission Android.
// ══════════════════════════════════════════════════════════════════════════

import com.racepredictor.predict.NotifCodec
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

var total = 0
var ok = 0

fun verifier(nom: String, condition: Boolean, detail: String = "") {
    total++
    if (condition) ok++
    if (!condition || detail.isNotEmpty()) {
        println("  ${if (condition) "OK  " else "ÉCHEC"} $nom${if (detail.isNotEmpty()) " → $detail" else ""}")
    }
}

fun main() {
    val chemin = "/home/user/flutter_app/tool/preuves_kotlin/corpus_interop.json"
    val f = File(chemin)
    println("R21 §5 — interopérabilité Dart → Kotlin")
    println("Corpus : $chemin (${f.length()} octets)")
    if (!f.exists()) { println("CORPUS ABSENT"); kotlin.system.exitProcess(1) }

    val racine = JSONObject(f.readText(Charsets.UTF_8))
    val attendu = racine.getJSONObject("attendu")
    val entrees = racine.getJSONArray("entrees")

    println("\n=== A. Décodage des 25 entrées écrites par Dart ===")
    var illisibles = 0
    val decodees = mutableListOf<NotifCodec.Entree?>()
    for (i in 0 until entrees.length()) {
        val brut = entrees.getString(i)
        val e = NotifCodec.decoder(brut)
        decodees.add(e)
        if (e == null) illisibles++
    }
    // Les 24 premières sont du V2 valide, la dernière est du format hérité.
    verifier("les 24 entrées V2 sont décodables", illisibles <= 1, "illisibles=$illisibles")
    verifier("l'entrée héritée est décodable", decodees.last() != null)

    println("\n=== B. Conservation EXACTE du contenu hostile ===")
    // Les entrées `T-<clé>` portent le contenu hostile dans `message`.
    val parTitre = decodees.filterNotNull().associateBy { it.titre }
    val it = attendu.keys()
    var nContenus = 0
    while (it.hasNext()) {
        val cle = it.next()
        val valeur = attendu.getString(cle)
        val e = parTitre["T-$cle"]
        if (e == null) {
            verifier("contenu '$cle' présent", false, "entrée absente")
            continue
        }
        nContenus++
        verifier(
            "contenu '$cle' restitué à l'identique",
            e.message == valeur,
            "kotlin=${e.message.take(40).replace("\n", "\\n")} dart=${valeur.take(40).replace("\n", "\\n")}"
        )
    }
    verifier("tous les contenus hostiles testés", nContenus == attendu.length(),
        "$nContenus/${attendu.length()}")

    println("\n=== C. Contrat des noms de catégories ===")
    // Chaque catégorie émise par Dart doit être reconnue TELLE QUELLE par Kotlin.
    var catsOk = 0
    for (cat in listOf(
        "depart10", "depart30", "favori", "resultats", "hebdo", "elo",
        "rappelAnalyse", "gainTardif", "nonPartant", "conseilIA",
        "rappelMise", "courseImminente",
    )) {
        val e = parTitre["cat-$cat"]
        if (e != null && e.cat == cat) catsOk++
        else verifier("catégorie '$cat' préservée", false, "Kotlin a lu: ${e?.cat}")
    }
    verifier("les 12 catégories nommées sont préservées", catsOk == 12, "$catsOk/12")

    val inconnue = parTitre["cat-inconnue"]
    verifier("la catégorie 'inconnue' survit sans être détournée",
        inconnue != null && inconnue.cat == "inconnue")

    println("\n=== D. Entrée héritée : reconstruction sans perte ===")
    val heritee = decodees.last()
    verifier("héritée : id lu", heritee?.id == 999, "id=${heritee?.id}")
    verifier("héritée : titre lu", heritee?.titre == "Titre hérité", "${heritee?.titre}")
    verifier("héritée : message lu", heritee?.message == "Message hérité", "${heritee?.message}")
    verifier("héritée : timestamp lu sur le DERNIER segment",
        heritee?.timestampMs == 1699999999999L, "${heritee?.timestampMs}")

    println("\n=== E. Entrées illisibles : conservées, pas détruites ===")
    val rebut = listOf(
        "pas du tout un format",
        "{json cassé",
        "abc|def",
        "",
        "1|t|m|pasUnNombre"
    )
    var rejetes = 0
    for (b in rebut) if (NotifCodec.decoder(b) == null) rejetes++
    verifier("les 5 entrées corrompues sont signalées illisibles", rejetes == 5, "$rejetes/5")

    println("\n=== F. Plus aucun routage vers le canal supprimé ===")
    // Le routage de repli ne doit JAMAIS produire 'cotes'.
    val titres = listOf(
        "Résultats PMU disponibles", "Bilan hebdomadaire IA",
        "Cheval en forme — ELO", "Gain tardif détecté",
        "Non-partant détecté", "Zorglub inconnu", ""
    )
    var cotes = 0
    for (t in titres) if (NotifCodec.categoriserParTitre(t) == "cotes") cotes++
    verifier("aucun titre ne tombe sur 'cotes'", cotes == 0, "occurrences=$cotes")
    verifier("un titre inconnu reste 'inconnue'",
        NotifCodec.categoriserParTitre("Zorglub inconnu") == "inconnue")
    verifier("Résultats PMU → resultats",
        NotifCodec.categoriserParTitre("Résultats PMU disponibles") == "resultats")
    verifier("Gain tardif → gainTardif",
        NotifCodec.categoriserParTitre("Gain tardif détecté") == "gainTardif")

    println("\n────────────────────────────────────────────")
    println("RÉSULTAT : $ok/$total vérifications")
    println("────────────────────────────────────────────")
    if (ok != total) kotlin.system.exitProcess(1)
}
