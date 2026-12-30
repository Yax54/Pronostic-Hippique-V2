package com.racepredictor.predict

import android.content.SharedPreferences
import android.util.Log
import org.json.JSONObject

/**
 * ══════════════════════════════════════════════════════════════════════════
 * AlertConfigNative — LECTEUR NATIF UNIQUE DE `alert_config_v2` (LOT 4 / A31)
 * ══════════════════════════════════════════════════════════════════════════
 *
 * POURQUOI CE FICHIER EXISTE (A31, mesuré le 30/12/2026 sur 631ef40)
 *
 *   `AlertConfig` (Dart, `alert_service.dart`) écrit 18 champs dans la clé
 *   `alert_config_v2` (physiquement `flutter.alert_config_v2`).
 *   `HippiqueWorker` n'en lisait QUE TROIS — `scopeToutes`, `scopeFavoris`,
 *   `scopeSuivies` (`lireScopeConfig`, l.928-942). Les 15 autres réglages
 *   n'atteignaient donc jamais le travail en arrière-plan : l'utilisateur
 *   pouvait couper une alerte depuis l'écran, le Worker la produisait quand
 *   même.
 *
 * CE QUE CE COMPOSANT EST
 *   • UN LECTEUR PUR : `JSONObject` + le texte brut en entrée, une valeur
 *     décodée en sortie. Aucun accès à `Context`, à `SharedPreferences`, à
 *     `NotificationManager`, au réseau ni au disque : il est donc instanciable
 *     et exécutable sur une JVM nue (harnais `tool/harnais_jvm`).
 *   • L'UNIQUE CHEMIN DE LECTURE : `HippiqueWorker` lui délègue la lecture de
 *     la configuration. Il ne subsiste aucune seconde lecture des mêmes clés.
 *
 * CE QUE CE COMPOSANT N'EST PAS
 *   • Ce n'est PAS un second moteur d'alertes : aucune porte, aucune fenêtre
 *     horaire, aucun seuil de score n'est décidé ici. La décision « faut-il
 *     émettre » reste là où elle était (Worker pour ses propres tâches,
 *     `AlertService` pour ce qu'il produit lui-même).
 *   • Il n'ÉCRIT RIEN : une lecture ne remplace jamais un choix par défaut
 *     sur le disque. Une valeur explicite valide est restituée telle quelle ;
 *     une valeur absente prend le DÉFAUT DART ; une valeur de type inadéquat
 *     prend le MÊME défaut et n'est pas destructivement corrigée.
 *
 * PARITÉ AVEC `AlertConfig.fromJson` (dart) — RÈGLE PAR RÈGLE
 *
 *   | cas dans le JSON                  | Dart                          | ici |
 *   |-----------------------------------|-------------------------------|-----|
 *   | clé absente                       | `?? <défaut>`                 | idem |
 *   | `true` / `false` explicite        | valeur                        | idem |
 *   | type inadéquat (`"x"`, 3, {}, …)  | `as bool?` rend null → défaut | idem |
 *   | entier attendu, `3.7` (JSON seul) | `as int?` rend null → défaut  | idem |
 *   | nombre entier en `double`         | `as int?` rend null → défaut  | idem |
 *   | `scopeToutes` présent             | trois drapeaux lus            | idem |
 *   | `scopeToutes` absent, `scopeAlerte` présent | index 0/1/2 migré | idem |
 *   | ni l'un ni l'autre                | `true/false/false`            | idem |
 *   | texte non JSON / non objet        | `json.decode` LÈVE           | repli surfacturé (voir ci-dessous) |
 *
 *   ⚠️ LAST EXCEPTION ASSUMÉE ET DOCUMENTÉE : côté Dart, un `alert_config_v2`
 *      qui n'est pas un OBJET JSON (texte corrompu, tableau, nombre) fait
 *      LEVER `json.decode` / le cast, l'exception est attrapée par `_load`
 *      (`catch (e) { if (kDebugMode) debugPrint(...) }`) et TOUTE la config
 *      retombe alors sur `AlertConfig.defaut`. Le Worker, lui, doit toujours
 *      pouvoir décider quelque chose : il applique donc le même résultat
 *      (`AlertConfigNative.defaut`) en le TRACANT. Le résultat observable est
 *      identique (défauts), la seule différence est qu'aucune exception n'est
 *      propagée. Une valeur corrompue n'est NI effacée NI réécrite.
 */
object AlertConfigNative {

    private const val TAG = "AlertConfigNative"

    /** Clé PHYSIQUE de la configuration (clé logique `alert_config_v2`). */
    const val CLE_PHYSIQUE = "flutter.alert_config_v2"

    /**
     * Les 18 champs de `AlertConfig.toJson` (`alert_service.dart:460-481`),
     * avec le DÉFAUT Dart (`AlertConfig` constructeur, l.437-457).
     *
     * L'ordre est celui de `toJson` : un test de parité peut donc comparer
     * les clés dans cet ordre.
     */
    data class Config(
        val courseImminente: Boolean = true,
        val courseCommence: Boolean = true,
        val courseEnCours: Boolean = false,
        val resultats: Boolean = true,
        val rappelMise: Boolean = true,
        val minutesAvant: Int = 15,
        val vibrations: Boolean = true,
        val sons: Boolean = true,
        val scopeToutes: Boolean = true,
        val scopeFavoris: Boolean = false,
        val scopeSuivies: Boolean = false,
        val activerConseilIA: Boolean = true,
        val activerCoteChute: Boolean = true,
        val activerDerniereChance: Boolean = true,
        val activerRappelQuotidien: Boolean = false,
        val rappelHeure: Int = 9,
        val rappelMinute: Int = 0,
        val activerProgressionElo: Boolean = true,
    ) {
        /**
         * Périmètre : même règle que Dart (`_coursePasseFiltre`, l.4264) —
         * aucun drapeau coché ⇒ laisser passer ; `scopeToutes` ⇒ laisser
         * passer ; sinon l'union favoris/suivies est testée par l'appelant.
         */
        val aucunDrapeau: Boolean get() = !scopeToutes && !scopeFavoris && !scopeSuivies

        val laisserPasserTout: Boolean get() = aucunDrapeau || scopeToutes

        /**
         * ★ A31 — ULTIME CONTRÔLE AVANT ÉMISSION, selon la PROVENANCE.
         *
         * POURQUOI IL PORTE SUR `src` ET NON SUR `cat` : une catégorie est un
         * CANAL, pas un ÉVÉNEMENT. `depart10` reçoit `courseCommence` ET les
         * deux producteurs `rappelMise` (confirmation de suivi, rappel
         * quotidien) ; décider depuis `cat` désactiverait trois réglages
         * distincts d'un coup — ou en inventerait un.
         *
         * RÈGLE, ET RIEN DE PLUS :
         *   • `src` ABSENT (ancienne entrée, entrée héritée, producteur sans
         *     provenance) ⇒ `true` : comportement HISTORIQUE, aucune origine
         *     n'est devinée, l'entrée n'est ni supprimée ni réécrite ;
         *   • `src` présent ET porteur d'un réglage ⇒ le drapeau correspondant ;
         *   • `src` présent SANS réglage dédié (non-partant, disqualification,
         *     retrait, réanalyse, résultat officiel) ⇒ `true` : il n'existe
         *     pas de commande à respecter, on n'en invente pas.
         */
        fun autoriseProvenance(src: String?): Boolean {
            if (src == null) return true
            return when (src) {
                "courseCommence"    -> courseCommence
                "courseImminente"   -> courseImminente
                "courseEnCours"     -> courseEnCours
                "derniereChance"    -> activerDerniereChance
                "conseilIA"         -> activerConseilIA
                "progressionElo"    -> activerProgressionElo
                "resultats"         -> resultats
                "gainTardif"        -> resultats
                "rappelQuotidien"   -> activerRappelQuotidien
                "resultatOfficiel"  -> resultats
                // Réglage applicable à « ✅ Course suivie » : l'écran de
                // réglages porte sur `activerRappelMise` le libellé
                // « Rappel de mise » et le sous-titre « Confirmation quand
                // vous ajoutez un suivi » (alert_settings_widgets.dart:285).
                "confirmationSuivi" -> rappelMise
                "rappelMise"        -> rappelMise
                // Événements sans réglage dédié dans AlertConfig.
                else                -> true
            }
        }
    }

    /** Configuration par défaut : identique à `AlertConfig.defaut`. */
    val defaut: Config = Config()

    /**
     * Décode la configuration depuis le TEXTE BRUT de la clé.
     *
     * @param brut le contenu de `flutter.alert_config_v2`, ou `null` si la clé
     *             est ABSENTE. L'absence est un cas normal, pas une erreur.
     */
    fun decoder(brut: String?): Config {
        if (brut == null) return defaut
        return try {
            // Un JSON valide mais qui n'est pas un OBJET (tableau, nombre,
            // chaîne, `null`) n'est pas une configuration : même résultat que
            // Dart (défauts), tracé.
            val o = JSONObject(brut)
            depuisObjet(o)
        } catch (e: Exception) {
            // Texte non JSON : Dart laisse lever puis retombe sur les défauts.
            // Ici : mêmes défauts, aucune exception propagée, aucune écriture.
            Log.w(TAG, "config illisible (${e.javaClass.simpleName}) — défauts appliqués, rien n'est effacé")
            defaut
        }
    }

    /** Lit la configuration depuis le fichier de préférences partagé. */
    fun lire(prefs: SharedPreferences): Config {
        val brut = try {
            prefs.getString(CLE_PHYSIQUE, null)
        } catch (e: Exception) {
            Log.w(TAG, "lecture de $CLE_PHYSIQUE impossible (${e.javaClass.simpleName})")
            null
        }
        return decoder(brut)
    }

    /**
     * Décodage d'un OBJET déjà parsé — le cœur de la parité.
     *
     * Chaque champ suit EXACTEMENT la règle de `AlertConfig.fromJson` :
     *   `j['clé'] as <type>? ?? <défaut>`
     * c'est-à-dire : valeur du bon type → telle quelle ; ABSENTE ou de type
     * inadéquat → défaut. On n'utilise donc PAS `optBoolean(clé, défaut)` seul,
     * qui convertirait une chaîne `"true"` en `true` alors que Dart rendrait
     * le défaut (`as bool?` sur une `String` rend `null`).
     */
    fun depuisObjet(o: JSONObject): Config {
        // ── Périmètre : migration rétrocompatible, IDENTIQUE à Dart ──────────
        var defToutes = true
        var defFavoris = false
        var defSuivies = false
        if (o.has("scopeToutes")) {
            defToutes = boolOu(o, "scopeToutes", true)
            defFavoris = boolOu(o, "scopeFavoris", false)
            defSuivies = boolOu(o, "scopeSuivies", false)
        } else if (o.has("scopeAlerte")) {
            // Ancien format : l'index 0/1/2 porte la portée, exactement comme
            // `defToutes = idx == 0` etc. dans `fromJson`.
            val idx = intOu(o, "scopeAlerte", 0).coerceIn(0, 2)
            defToutes = idx == 0
            defFavoris = idx == 1
            defSuivies = idx == 2
        }

        return Config(
            courseImminente = boolOu(o, "courseImminente", true),
            courseCommence  = boolOu(o, "courseCommence", true),
            courseEnCours   = boolOu(o, "courseEnCours", false),
            resultats       = boolOu(o, "resultats", true),
            rappelMise      = boolOu(o, "rappelMise", true),
            minutesAvant    = intOu(o, "minutesAvant", 15),
            vibrations      = boolOu(o, "vibrations", true),
            sons            = boolOu(o, "sons", true),
            scopeToutes     = defToutes,
            scopeFavoris    = defFavoris,
            scopeSuivies    = defSuivies,
            activerConseilIA       = boolOu(o, "activerConseilIA", true),
            activerCoteChute       = boolOu(o, "activerCoteChute", true),
            activerDerniereChance  = boolOu(o, "activerDerniereChance", true),
            activerRappelQuotidien = boolOu(o, "activerRappelQuotidien", false),
            rappelHeure            = intOu(o, "rappelHeure", 9),
            rappelMinute           = intOu(o, "rappelMinute", 0),
            activerProgressionElo  = boolOu(o, "activerProgressionElo", true),
        )
    }

    /**
     * `j['clé'] as bool? ?? défaut`.
     *
     * `JSONObject.optBoolean` convertit `"true"` (chaîne) en `true` et un
     * objet en `false` : ce n'est PAS le comportement de Dart. On lit donc la
     * valeur brute et on n'accepte QUE le type `Boolean`.
     */
    private fun boolOu(o: JSONObject, cle: String, defaut: Boolean): Boolean {
        if (!o.has(cle) || o.isNull(cle)) return defaut
        val v = o.opt(cle)
        return if (v is Boolean) v else defaut
    }

    /**
     * `j['clé'] as int? ?? défaut`.
     *
     * Seul un entier est accepté. Un `Double` — même de valeur entière — rend
     * le défaut, comme `as int?` côté Dart (un `double` JSON n'est pas un
     * `int` Dart). `Int`, `Long` (JSON très grand) sont acceptés comme int.
     */
    private fun intOu(o: JSONObject, cle: String, defaut: Int): Int {
        if (!o.has(cle) || o.isNull(cle)) return defaut
        return when (val v = o.opt(cle)) {
            is Int -> v
            is Long -> if (v in Int.MIN_VALUE..Int.MAX_VALUE) v.toInt() else defaut
            else -> defaut
        }
    }
}
