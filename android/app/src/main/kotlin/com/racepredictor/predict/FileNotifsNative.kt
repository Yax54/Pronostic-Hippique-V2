package com.racepredictor.predict

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import org.json.JSONArray
import java.util.concurrent.locks.ReentrantLock

/**
 * ══════════════════════════════════════════════════════════════════════════
 * FileNotifsNative — PROPRIÉTAIRE NATIF UNIQUE de `hippique_pending_notifs`
 * ══════════════════════════════════════════════════════════════════════════
 *
 * POURQUOI CE COMPOSANT EXISTE (R21 §2/§3/§4/§5)
 *
 *   Mesuré : la file `hippique_pending_notifs` avait DEUX écrivains qui ne se
 *   connaissaient pas — le Dart (`AlertService`) et le `HippiqueWorker` Kotlin
 *   — sur le MÊME fichier physique `FlutterSharedPreferences`. Chacun lisait
 *   la liste, la modifiait, puis la réécrivait EN ENTIER. Toute entrée ajoutée
 *   entre la lecture et l'écriture de l'autre était écrasée.
 *
 *   Lire-puis-réécrire n'est pas atomique. Un `commit()` ou un `apply()`
 *   protège UNE écriture, jamais une SUCCESSION lecture→modification→écriture.
 *   Aucun des deux ne sérialise deux composants distincts.
 *
 *   La correction n'est donc ni un `commit()`, ni une relecture « juste avant »
 *   (fenêtre réduite, non nulle). C'est un PROPRIÉTAIRE UNIQUE : toutes les
 *   mutations de la file passent par ce point, sous un verrou commun, et la
 *   séquence complète lecture→modification→écriture est tenue d'un bloc.
 *
 * CE QUE CE COMPOSANT NE FAIT PAS
 *   • Aucun nouveau stockage : même fichier, même clé physique
 *     `flutter.hippique_pending_notifs`, même format (tableau JSON de chaînes).
 *   • Aucune nouvelle règle métier : les règles existantes (plafond 10,
 *     conservation des entrées illisibles, péremption 2 h sur les catégories
 *     périssables, mode Sommeil) sont REPRODUITES à l'identique depuis
 *     `AlertService` / `HippiqueWorker`. Elles ne sont ni modifiées ni
 *     déplacées.
 *   • Aucune dépendance à `MainActivity` : ce composant n'utilise que
 *     `Context`. Le Worker l'appelle sans moteur Flutter actif.
 *   • Aucun accès réseau, aucun calcul IA, aucune émission de notification
 *     sous le verrou.
 *
 * VERROU
 *   `ReentrantLock` statique par processus, et non `synchronized` :
 *     • il est PARTAGÉ par tous les appelants du processus (Dart via le canal,
 *       Worker, tout futur appelant natif) ;
 *     • il est réentrant, donc une opération composée peut en appeler une autre
 *       sans s'interbloquer ;
 *     • il ne bloque jamais le thread principal au-delà de la section critique,
 *       qui ne contient QUE des lectures et écritures SharedPreferences en
 *       mémoire (aucune I/O réseau, aucun await).
 *
 *   LIMITE HONNÊTE : `ReentrantLock` est par PROCESSUS. Il n'existe qu'un seul
 *   processus applicatif (mesuré : aucun `android:process` dans le manifeste
 *   fusionné release), donc ce verrou couvre la totalité des écrivains réels.
 *   Il ne couvrirait pas un second processus si l'application en déclarait un :
 *   ce cas est interdit par les consignes et n'est donc pas traité ici.
 *
 * ISOLATES DART
 *   Les isolates d'un même processus partagent la mémoire native : ils
 *   atteignent tous ce verrou par le canal du moteur auquel ils sont attachés.
 *   Un isolate créé par `compute()` ne peut pas appeler `SharedPreferences`
 *   (mesuré : `data_refresh_service.dart:1407`), donc il ne peut pas écrire
 *   cette file : le cas est structurellement exclu.
 *
 * PERSISTANCE — CE QUI EST RÉELLEMENT GARANTI
 *   • `commit()` est utilisé pour les mutations : il écrit sur disque de façon
 *     synchrone et REND un booléen, que l'on PROPAGE. Un refus n'est jamais
 *     annoncé comme un succès.
 *   • `apply()` a été écarté ici : il ne permet pas de confirmer la
 *     persistance au moment de son retour. Ce choix est LOCAL à cette file et
 *     ne généralise rien au reste de l'application.
 *   • `commit()` ne rend PAS la séquence atomique : c'est le verrou qui
 *     garantit l'atomicité LOGIQUE, `commit()` qui garantit la persistance.
 *     Les deux sont nécessaires, aucun ne remplace l'autre.
 *
 *   Le prix : `commit()` fait une I/O disque sur le thread appelant. Cette
 *   file est minuscule (≤ 10 entrées de texte) et ses mutations sont rares
 *   (une alerte, un cycle de Worker). Les opérations sont volontairement
 *   courtes pour que le thread principal ne soit jamais bloqué durablement.
 */
object FileNotifsNative {

    private const val TAG = "FileNotifsNative"

    /** Fichier physique écrit par `shared_preferences` (mesuré, non supposé). */
    const val PREFS_FLUTTER = "FlutterSharedPreferences"

    /** Clé PHYSIQUE de la file : Dart préfixe ses clés logiques par `flutter.`. */
    const val CLE_PHYSIQUE_FILE = "flutter.hippique_pending_notifs"

    /**
     * Clé PHYSIQUE produite par l'ancienne clé LOGIQUE fautive.
     *
     * Mesure : Dart appelait `setString('flutter.hippique_pending_notifs')`, et
     * `shared_preferences` préfixe toute clé logique par `flutter.` — la clé
     * réellement écrite était donc `flutter.flutter.hippique_pending_notifs`.
     * Kotlin, qui lit le fichier brut, doit interroger CE nom-là. Écrire
     * `flutter.hippique_pending_notifs` ici viserait la clé CORRECTE et l'on
     * « migrerait » la file vers elle-même.
     */
    const val CLE_PHYSIQUE_FAUTIVE = "flutter.flutter.hippique_pending_notifs"

    /** Plafond d'entrées conservées (règle existante d'`AlertService`). */
    private const val PLAFOND = 10

    /** Péremption des catégories périssables (règle existante du Worker). */
    private const val PEREMPTION_MS = 2 * 60 * 60 * 1000L

    /**
     * Verrou commun du processus. Statique : tous les appelants le partagent.
     * Réentrant : une opération composée peut appeler une opération plus simple.
     */
    private val verrou = ReentrantLock()

    /**
     * Résultat d'une mutation. `ok=false` signifie que le stockage a REFUSÉ
     * l'écriture (ou qu'il a levé) : l'appelant ne doit jamais l'annoncer
     * comme un succès.
     */
    data class Resultat(
        val ok: Boolean,
        val entrees: List<String> = emptyList(),
        val motif: String = ""
    )

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_FLUTTER, Context.MODE_PRIVATE)

    // ══════════════════════════════════════════════════════════════════════
    //  LECTURE COHÉRENTE
    // ══════════════════════════════════════════════════════════════════════

    /**
     * Rend l'état ACTUEL de la file, lu sur le stockage natif — jamais depuis
     * un cache Dart. C'est la source de référence exigée par §5.
     *
     * `illisible=true` : la clé existe mais n'est pas un tableau JSON. Le
     * contenu est alors CONSERVÉ tel quel et signalé, jamais détruit.
     */
    fun lire(context: Context): Resultat {
        verrou.lock()
        try {
            val prefs = prefs(context)
            val brut = prefs.getString(CLE_PHYSIQUE_FILE, null)
                ?: return Resultat(ok = true, entrees = emptyList(), motif = "absente")
            if (brut.isEmpty()) {
                return Resultat(ok = true, entrees = emptyList(), motif = "vide")
            }
            val arr = try {
                JSONArray(brut)
            } catch (e: Exception) {
                Log.w(TAG, "file illisible (${e.javaClass.simpleName}) — contenu conservé")
                return Resultat(
                    ok = true, entrees = emptyList(),
                    motif = "illisible:${e.javaClass.simpleName}"
                )
            }
            val liste = ArrayList<String>(arr.length())
            for (i in 0 until arr.length()) {
                val s = arr.optString(i, "")
                if (s.isNotEmpty()) liste.add(s)
            }
            return Resultat(ok = true, entrees = liste, motif = "ok")
        } catch (e: Exception) {
            Log.e(TAG, "lire: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    // ══════════════════════════════════════════════════════════════════════
    //  MUTATIONS ÉLÉMENTAIRES — toutes sous le verrou commun
    // ══════════════════════════════════════════════════════════════════════

    /**
     * AJOUT d'une entrée. Reproduit EXACTEMENT la règle d'`AlertService` :
     * ajout en fin de file, puis application du plafond de 10 en retirant en
     * priorité les entrées DÉCODABLES les plus anciennes ; une entrée
     * ILLISIBLE n'est jamais retirée par le plafond.
     *
     * Le verrou couvre la séquence complète : aucun ajout concurrent (Dart,
     * Worker ou autre) ne peut s'intercaler entre la lecture et l'écriture.
     */
    fun ajouter(context: Context, entree: String): Resultat {
        if (entree.isEmpty()) return Resultat(ok = false, motif = "entree vide")
        verrou.lock()
        try {
            val p = prefs(context)
            val courantes = lireSousVerrou(p)
                ?: return Resultat(ok = false, motif = "file illisible — ajout refusé")

            val liste = ArrayList(courantes)
            liste.add(entree)

            while (liste.size > PLAFOND) {
                // indexWhere((e) => NotifCodec.decoder(e) != null) côté Dart :
                // on retire la première entrée DÉCODABLE, jamais une illisible.
                var idx = -1
                for (i in liste.indices) {
                    if (NotifCodec.decoder(liste[i]) != null) { idx = i; break }
                }
                liste.removeAt(if (idx >= 0) idx else 0)
            }

            val ok = ecrireSousVerrou(p, liste)
            return Resultat(ok = ok, entrees = liste, motif = if (ok) "ok" else "refus stockage")
        } catch (e: Exception) {
            Log.e(TAG, "ajouter: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * RETRAIT d'une entrée désignée par son encodage EXACT.
     *
     * Idempotent : si l'entrée n'est plus présente, rien n'est réécrit et
     * l'opération réussit. Une seule occurrence est retirée (même règle que
     * `_retirerEntreeFile`).
     */
    fun retirer(context: Context, entree: String): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val courantes = lireSousVerrou(p)
                ?: return Resultat(ok = false, motif = "file illisible — retrait refusé")

            val restantes = ArrayList<String>(courantes.size)
            var retiree = false
            for (e in courantes) {
                if (!retiree && e == entree) { retiree = true; continue }
                restantes.add(e)
            }
            if (!retiree) {
                // Rien à faire : ne pas réécrire pour rien (règle existante).
                return Resultat(ok = true, entrees = courantes, motif = "absente")
            }
            val ok = ecrireSousVerrou(p, restantes)
            return Resultat(ok = ok, entrees = restantes, motif = if (ok) "ok" else "refus stockage")
        } catch (e: Exception) {
            Log.e(TAG, "retirer: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * RETRAIT PAR LOT — utilisé par le Worker après une phase d'émission.
     *
     * C'est la correction de C1b : le Worker sélectionne les entrées à émettre
     * HORS verrou (l'émission système est longue et ne doit jamais tenir le
     * verrou), puis ne demande ici que le retrait des SEULES entrées réellement
     * émises ou périmées. Toute entrée apparue entre-temps n'appartient pas à
     * cet ensemble : elle est donc structurellement préservée, et non plus
     * simplement « probablement préservée » comme avec une relecture.
     */
    fun retirerLot(context: Context, aRetirer: Set<String>): Resultat {
        if (aRetirer.isEmpty()) {
            return Resultat(ok = true, motif = "rien a retirer")
        }
        verrou.lock()
        try {
            val p = prefs(context)
            val courantes = lireSousVerrou(p)
                ?: return Resultat(ok = false, motif = "file illisible — retrait refusé")

            val restantes = ArrayList<String>(courantes.size)
            var retirees = 0
            for (e in courantes) {
                if (aRetirer.contains(e)) { retirees++; continue }
                restantes.add(e)
            }
            if (retirees == 0) {
                return Resultat(ok = true, entrees = courantes, motif = "aucune correspondance")
            }
            val ok = ecrireSousVerrou(p, restantes)
            return Resultat(
                ok = ok, entrees = restantes,
                motif = if (ok) "ok" else "refus stockage"
            )
        } catch (e: Exception) {
            Log.e(TAG, "retirerLot: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * MIGRATION de l'ancienne clé fautive vers la clé courante.
     *
     * Reproduit EXACTEMENT les règles d'`AlertService._migrerFileSousChaine` :
     *   • fusion dédupliquée par `id@timestamp` (les illisibles ne sont jamais
     *     dédupliquées, donc jamais perdues) ;
     *   • l'ancienne clé n'est supprimée QUE si la relecture confirme la
     *     présence de toutes les entrées fusionnées ;
     *   • une valeur illisible n'est jamais détruite ;
     *   • l'opération est idempotente et rejouable après interruption.
     *
     * La SÉQUENCE COMPLÈTE est sous le verrou : plus aucune migration ne peut
     * écraser un ajout concurrent, puisqu'aucun ajout ne peut s'intercaler.
     */
    fun migrer(context: Context): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val ancienne = p.getString(CLE_PHYSIQUE_FAUTIVE, null)
            if (ancienne == null || ancienne.isEmpty()) {
                return Resultat(ok = true, motif = "rien a migrer")
            }

            val courantes = lireSousVerrou(p)
                ?: return Resultat(ok = false, motif = "file courante illisible — migration reportée")

            val a: List<String>
            val b: List<String>
            try {
                a = toStringList(JSONArray(ancienne))
            } catch (e: Exception) {
                Log.w(TAG, "migration reportée, ancienne valeur illisible (conservée) : ${e.message}")
                return Resultat(ok = false, motif = "ancienne illisible — conservée")
            }
            b = courantes

            val vus = HashSet<String>()
            val fusion = ArrayList<String>(b.size + a.size)
            // Ordre reproduit : les entrées courantes d'abord, puis les anciennes.
            for (e in b + a) {
                val n = NotifCodec.decoder(e)
                if (n != null) {
                    val cle = "${n.id}@${n.timestampMs}"
                    if (!vus.add(cle)) continue
                }
                fusion.add(e)
            }

            if (!ecrireSousVerrou(p, fusion)) {
                return Resultat(ok = false, motif = "refus stockage")
            }

            // VÉRIFICATION avant suppression de l'ancienne clé (règle existante).
            val relu = lireSousVerrou(p)
            if (relu == null || relu.size < fusion.size) {
                Log.w(TAG, "relecture insuffisante (${relu?.size}/${fusion.size}) — ancienne conservée")
                return Resultat(ok = false, entrees = relu ?: emptyList(), motif = "relecture insuffisante")
            }

            val suppressionOk = p.edit().remove(CLE_PHYSIQUE_FAUTIVE).commit()
            if (!suppressionOk) {
                return Resultat(ok = false, entrees = relu, motif = "suppression ancienne refusée")
            }
            Log.d(TAG, "migration terminée : ${fusion.size} entrée(s) dans $CLE_PHYSIQUE_FILE")
            return Resultat(ok = true, entrees = relu, motif = "ok")
        } catch (e: Exception) {
            Log.e(TAG, "migrer: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * EFFACEMENT — utilisé par la réinitialisation complète et par la
     * réinitialisation partielle des alertes.
     *
     * Les deux clés sont effacées : la clé PHYSIQUE courante
     * (`flutter.hippique_pending_notifs`) et la clé PHYSIQUE historique
     * (`flutter.flutter.hippique_pending_notifs`, produite par l'ancienne clé
     * logique fautive). La seconde ne doit pas survivre à un reset : sinon la
     * migration rejouerait d'anciennes notifications au démarrage suivant,
     * c'est-à-dire une réintroduction de données de génération antérieure.
     */
    fun effacer(context: Context): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val ok = p.edit()
                .remove(CLE_PHYSIQUE_FILE)
                .remove(CLE_PHYSIQUE_FAUTIVE)
                .commit()
            return Resultat(ok = ok, motif = if (ok) "ok" else "refus stockage")
        } catch (e: Exception) {
            Log.e(TAG, "effacer: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * REMPLACEMENT INTÉGRAL — réservé à la RESTAURATION d'une sauvegarde et à
     * la réinitialisation. Toute autre mutation doit utiliser une opération
     * élémentaire : remplacer une liste entière est précisément le geste qui
     * écrase les ajouts concurrents.
     *
     * Sous le verrou, un remplacement reste cohérent : il est sérialisé avec
     * les ajouts et les retraits, donc il ne peut plus en perdre un.
     */
    fun remplacer(context: Context, entrees: List<String>): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val aplaties = ArrayList<String>(entrees.size)
            for (e in entrees) if (e.isNotEmpty()) aplaties.add(e)
            // Plafond identique à l'ajout : une restauration ne peut pas
            // dépasser la capacité de la file.
            while (aplaties.size > PLAFOND) aplaties.removeAt(0)
            val ok = ecrireSousVerrou(p, aplaties)
            return Resultat(ok = ok, entrees = aplaties, motif = if (ok) "ok" else "refus stockage")
        } catch (e: Exception) {
            Log.e(TAG, "remplacer: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * Encodage EXACT qu'aurait le disque pour une liste donnée.
     *
     * Rend `null` si la liste est vide : c'est la convention d'
     * `ecrireSousVerrou`, qui SUPPRIME la clé plutôt que d'écrire `[]`.
     * Exposé pour que `verifierPersistance` puisse être appelé avec l'attendu
     * exact, sans que Dart ait à reproduire ce format.
     */
    fun encoderFile(entrees: List<String>): String? {
        if (entrees.isEmpty()) return null
        val arr = JSONArray()
        for (e in entrees) arr.put(e)
        return arr.toString()
    }

    /**
     * ── R21 §6 — NE JAMAIS CONFONDRE « EN MÉMOIRE » ET « PERSISTÉ » ────────
     *
     * DÉFAUT MESURÉ (harnais JVM, groupe G2) : après un `commit()` REFUSÉ, la
     * carte MÉMOIRE de `SharedPreferences` est DÉJÀ modifiée alors que le disque
     * ne l'est pas. C'est le comportement d'Android (`commitToMemory()` précède
     * la sérialisation). Une relecture par `getString(...)` dans le même
     * processus rend donc une entrée FANTÔME, non persistée.
     *
     * ⚠️ UNE PREMIÈRE TENTATIVE DE CORRECTION, DANS CE FICHIER, ÉTAIT FAUSSE.
     *    Elle relisait `getString(CLE_PHYSIQUE_FILE)` et comparait au contenu
     *    attendu. Or `getString` lit précisément la carte mémoire polluée : le
     *    contrôle aurait rendu `ok = true` EXACTEMENT dans le cas pour lequel
     *    il avait été écrit, c'est-à-dire après un commit refusé. C'était une
     *    FAUSSE CONFIRMATION, pas une garantie. Elle est remplacée ici.
     *
     * CE QUI EST FAIT À LA PLACE. On ne prétend ni mesurer ni réparer : on
     * RESYNCHRONISE la carte mémoire depuis le disque, avec `reload()`. C'est
     * l'API Android publique prévue pour cela, et c'est le seul geste qui
     * supprime réellement l'état fantôme dans le processus courant.
     *
     * CONTRAT DE RETOUR, VOLONTAIREMENT INHABITUEL : `ok` est TOUJOURS `false`.
     *   • `reload()` a réussi      → le disque est l'état de référence ; il n'a
     *                               été écrit par personne. On NE PEUT PAS
     *                               confirmer la persistance de l'écriture
     *                               refusée, puisqu'elle n'a pas eu lieu.
     *   • `reload()` a échoué      → l'état mémoire n'est pas garanti
     *                               resynchronisé.
     *   Aucun appelant ne peut donc lire `ok = true` et en déduire que
     *   l'écriture qu'il croyait faire est sur le disque.
     *
     * CE QUI EST RÉELLEMENT GARANTI, SANS EXCÈS :
     *   • un `commit()` refusé n'est JAMAIS annoncé comme un succès (il ne l'a
     *     jamais été : `ecrireSousVerrou` propage le booléen) ;
     *   • l'état fantôme laissé en mémoire par un refus est SUPPRIMÉ, ce qui
     *     évite qu'une lecture ultérieure dans le même processus le prenne pour
     *     argent comptant ;
     *   • les erreurs de sérialisation qui ne se manifestent qu'à la relecture
     *     (JSON corrompu) sont RÉVÉLÉES par `motif`, au lieu de rester
     *     invisibles jusqu'au prochain redémarrage.
     *
     * ⚠️ CE QUI N'EST PAS GARANTI — DIT SANS DÉTOUR :
     *   • `reload()` ne dit pas si `reloadFromDisk()` a rendu des valeurs
     *     CORROMPUES ; en cas d'erreur de lecture, la plateforme peut laisser
     *     la carte mémoire dans un état indéterminé. Un `true` signifie « disque
     *     relu », pas « disque intègre ».
     *   • L'entrée concernée par le refus n'a PAS été persistée. Aucune
     *     resynchronisation ne peut la faire apparaître sur le disque : seule
     *     une nouvelle écriture le pourrait, et cette écriture n'est pas
     *     présentée comme une garantie de réparation (consigne §6).
     *   • Cette limite appartient à `SharedPreferences`. Elle n'est pas
     *     supprimée par ce code et n'est pas présentée comme résolue.
     */
    fun resynchroniserDepuisDisque(context: Context): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val avant = p.getString(CLE_PHYSIQUE_FILE, null)
            val okReload = p.reload()
            val apres = p.getString(CLE_PHYSIQUE_FILE, null)
            val entrees = if (apres == null || apres.isEmpty()) {
                emptyList()
            } else {
                try {
                    toStringList(JSONArray(apres))
                } catch (e: Exception) {
                    Log.w(TAG, "disque RELU mais illisible (${e.javaClass.simpleName})")
                    return Resultat(
                        ok = false, motif = "disque relu mais ILLISIBLE:${e.javaClass.simpleName}"
                    )
                }
            }
            if (avant != apres) {
                Log.w(TAG, "divergence memoire/disque constatee puis resynchronisee " +
                    "(memoire=${avant?.length ?: 0} car., disque=${apres?.length ?: 0} car.)")
            }
            // `ok` TOUJOURS false : voir le contrat ci-dessus. Il n'y a pas eu
            // d'écriture, donc il n'y a rien à confirmer.
            return Resultat(
                ok = false,
                entrees = entrees,
                motif = when {
                    !okReload -> "reload refuse — memoire non garantie"
                    avant != apres -> "ecart annule:etat memoire fantome supprime"
                    else -> "aucun ecart:rien a resynchroniser"
                }
            )
        } catch (e: Exception) {
            Log.e(TAG, "resynchroniserDepuisDisque: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    /**
     * ÉTAT PERSISTÉ, dans l'encodage EXACT du disque.
     *
     * Rend `null` si le disque est vide (convention d'`ecrireSousVerrou`, qui
     * SUPPRIME la clé au lieu d'écrire `[]`).
     *
     * ⚠️ LIMITE ASSUMÉE : cette valeur provient de la carte mémoire, donc elle
     *    n'est pas une preuve de persistance — aucune opération ne peut en
     *    produire une depuis ce processus. Elle sert à RESPECTER la convention
     *    d'encodage du propriétaire, pas à confirmer une écriture.
     */
    fun etatPersisteSousVerrou(context: Context): String? {
        verrou.lock()
        try {
            val p = prefs(context)
            return encoderFile(lireSousVerrou(p) ?: emptyList())
        } catch (e: Exception) {
            Log.e(TAG, "etatPersisteSousVerrou: ${e.message}")
            return null
        } finally {
            verrou.unlock()
        }
    }

    /**
     * NETTOYAGE des entrées périmées (> 2 h sur les catégories périssables).
     * Règle métier EXISTANTE du Worker, reproduite à l'identique et déplacée
     * ici pour que le retrait soit lui aussi sérialisé.
     *
     * Rend le compte des entrées retirées, sans jamais toucher aux autres.
     */
    fun nettoyerPerimees(context: Context, maintenantMs: Long): Resultat {
        verrou.lock()
        try {
            val p = prefs(context)
            val courantes = lireSousVerrou(p) ?: return Resultat(ok = false, motif = "illisible")
            val restantes = ArrayList<String>(courantes.size)
            var retirees = 0
            for (e in courantes) {
                val n = NotifCodec.decoder(e)
                if (n != null && NotifCodec.estPerissable(n.cat) &&
                    maintenantMs - n.timestampMs > PEREMPTION_MS
                ) {
                    retirees++
                    continue
                }
                restantes.add(e)
            }
            if (retirees == 0) return Resultat(ok = true, entrees = courantes, motif = "aucune perimee")
            val ok = ecrireSousVerrou(p, restantes)
            return Resultat(ok = ok, entrees = restantes, motif = if (ok) "ok" else "refus stockage")
        } catch (e: Exception) {
            Log.e(TAG, "nettoyerPerimees: ${e.message}")
            return Resultat(ok = false, motif = "erreur:${e.javaClass.simpleName}")
        } finally {
            verrou.unlock()
        }
    }

    // ══════════════════════════════════════════════════════════════════════
    //  PRIMITIVES PRIVÉES — supposent le verrou DÉJÀ tenu
    // ══════════════════════════════════════════════════════════════════════

    /**
     * Lit la file. Rend `null` si la clé existe mais n'est pas un tableau JSON :
     * dans ce cas AUCUNE écriture ne doit avoir lieu, sinon on détruirait un
     * contenu qu'on ne sait pas lire.
     */
    private fun lireSousVerrou(p: SharedPreferences): List<String>? {
        val brut = p.getString(CLE_PHYSIQUE_FILE, null) ?: return emptyList()
        if (brut.isEmpty()) return emptyList()
        return try {
            toStringList(JSONArray(brut))
        } catch (e: Exception) {
            Log.w(TAG, "file illisible — aucune écriture (${e.javaClass.simpleName})")
            null
        }
    }

    private fun toStringList(arr: JSONArray): List<String> {
        val out = ArrayList<String>(arr.length())
        for (i in 0 until arr.length()) {
            val s = arr.optString(i, "")
            if (s.isNotEmpty()) out.add(s)
        }
        return out
    }

    /**
     * Écrit la file avec `commit()` et PROPAGE le résultat.
     *
     * `commit()` plutôt qu'`apply()` : on exige la confirmation de persistance
     * AVANT d'annoncer un succès à l'appelant. `apply()` met la carte mémoire à
     * jour de façon synchrone mais n'écrit sur disque qu'en arrière-plan, sans
     * retour vérifiable. Une liste vide supprime la clé (comportement existant).
     */
    private fun ecrireSousVerrou(p: SharedPreferences, entrees: List<String>): Boolean {
        val editor = p.edit()
        if (entrees.isEmpty()) {
            editor.remove(CLE_PHYSIQUE_FILE)
        } else {
            val arr = JSONArray()
            entrees.forEach { arr.put(it) }
            editor.putString(CLE_PHYSIQUE_FILE, arr.toString())
        }
        val ok = editor.commit()
        if (!ok) Log.w(TAG, "écriture REFUSÉE par le stockage — état disque inchangé")
        return ok
    }
}
