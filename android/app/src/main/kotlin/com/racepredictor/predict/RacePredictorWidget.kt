package com.racepredictor.predict

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextPaint
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class RacePredictorWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        Companion.onUpdate(context, manager, ids)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager,
                                            id: Int, options: Bundle) {
        Companion.onUpdate(context, manager, intArrayOf(id))
    }

    companion object {
        const val PREFS_NAME = "RacePredictorWidgetData"

        // Aucune dérivation de classement. Le système peut rappeler ceci
        // au démarrage ou hors Flutter, uniquement pour relire le dernier état.
        fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray): Boolean {
            var succes = true
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val snapshot = try {
                if (prefs.all.isEmpty()) null else WidgetSnapshot.relire(prefs.all)
            } catch (e: Exception) {
                succes = false
                Log.w("RaceWidget", "Instantané absent ou invalide", e)
                null
            }
            for (id in ids) {
                try {
                    manager.updateAppWidget(id, rendre(context, id, manager.getAppWidgetOptions(id), snapshot))
                } catch (e: Exception) {
                    succes = false
                    Log.e("RaceWidget", "Publication impossible pour $id", e)
                    // Un échec ne doit pas masquer les autres instances.
                    runCatching { manager.updateAppWidget(id, rendre(context, id, Bundle(), null)) }
                        .onFailure { Log.e("RaceWidget", "Échec de la vue de secours", it) }
                }
            }
            return succes
        }

        private fun ligne(nom: String, cases: List<WidgetSnapshot.Case>): CharSequence {
            val texte = SpannableStringBuilder(nom)
            for (p in cases) {
                texte.append(" ")
                val debut = texte.length
                texte.append(p.numero)
                if (p.aura != "aucune") {
                    texte.append(if (p.aura == "jaune") "↑" else "↓")
                    val couleur = if (p.aura == "jaune") "#FFDA51" else "#FF7379"
                    texte.setSpan(BackgroundColorSpan(Color.parseColor(couleur)), debut,
                        texte.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    texte.setSpan(ForegroundColorSpan(Color.BLACK), debut, texte.length,
                        Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
            }
            return texte
        }

        private fun decrire(cases: List<WidgetSnapshot.Case>) = cases.joinToString(", ") {
            "rang ${it.rang}, numéro ${it.numero}, aura ${it.aura}"
        }

        private fun rendre(ctx: Context, id: Int, opts: Bundle, brut: WidgetSnapshot?): RemoteViews {
            val now = System.currentTimeMillis()
            val s = brut?.takeUnless { it.expire(now) }
            val v = RemoteViews(ctx.packageName, R.layout.race_predictor_widget)
            val largeur = opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 180).takeIf { it > 0 } ?: 180
            val hauteur = opts.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110).takeIf { it > 0 } ?: 110
            val dm = ctx.resources.displayMetrics
            val taille = if (largeur >= 250 && hauteur >= 138) 15f else 11f
            val police = TextPaint().apply {
                textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, taille, dm)
            }
            val place = ((hauteur - 8) * dm.density / (police.fontSpacing + 2 * dm.density)).toInt()
            fun tient(t: CharSequence) = police.measureText(t.toString()) <= (largeur - 12) * dm.density
            fun ligneVue(ref: Int, t: CharSequence) {
                v.setTextViewTextSize(ref, TypedValue.COMPLEX_UNIT_SP, taille)
                v.setTextViewText(ref, t)
                v.setViewVisibility(ref, if (t.isEmpty()) View.GONE else View.VISIBLE)
            }
            fun heure(ms: Long) = SimpleDateFormat("HH:mm", Locale.FRANCE).format(Date(ms))
            val d = s?.data.orEmpty()
            val rc = d["widget_rc"] ?: "Programme"
            val titre = if (s?.cle != null) "$rc · ${heure(s.depart!!)}" else "Pronostic"
            val status = when {
                s == null && brut != null -> "À actualiser"
                s == null -> "Ouvrir l’appli"
                s.etat == "vide" -> "Aucune course"
                s.etat == "identite" -> "Date à vérifier"
                s.etat == "hors_course" -> "Champ modifié"
                s.etat != "disponible" -> "En attente"
                s.nonConfirme(now) -> "T−10 à vérifier"
                s.verrou -> "T−10 verrouillé"
                d["widget_b"] == "0" -> "PMU en attente"
                else -> "Actualisé"
            }
            val a = if (s != null) ligne("IA",s.ia) else ""
            val b = if (s != null) ligne("IA+PMU",s.pmu) else ""
            val publiable = s?.etat == "disponible" && !s.nonConfirme(now)
            val complet = publiable && place >= 4 && tient(a) && tient(b)
            val avis = if (publiable && !complet) "Agrandir" else status
            val horodate = if (s != null) "$avis · ${heure(s.date)}" else avis
            ligneVue(R.id.widget_titre, if (place >= 2 && tient(titre)) titre else "")
            ligneVue(R.id.widget_ia, if (complet) a else "")
            ligneVue(R.id.widget_pmu, if (complet) b else "")
            ligneVue(R.id.widget_etat, when {
                tient(horodate) -> horodate
                tient(avis) -> avis
                else -> "Ouvrir"
            })
            val detail = "${d["widget_hippodrome"]} · ${d["widget_course_name"]}"
            val course = "${d["widget_type_pari"]} · ${d["widget_confiance"]} · ${d["widget_nb_courses"]} course(s)"
            ligneVue(R.id.widget_details, if (place >= 5 && s?.cle != null && tient(detail)) detail else "")
            ligneVue(R.id.widget_course, if (place >= 6 && complet && tient(course)) course else "")
            val cheval = "N°${d["widget_horse_num"]} · ${d["widget_horse_name"]}"
            val memeCheval = complet &&
                s.ia.first().numero == d["widget_horse_num"] && s.pmu.first().numero == d["widget_horse_num"]
            ligneVue(R.id.widget_cheval, if (place >= 7 && memeCheval && tient(cheval)) cheval else "")
            val gain = "Simple gagnant 10 € · net estimé ${d["widget_gain"]}"
            ligneVue(R.id.widget_gain, if (place >= 8 && memeCheval &&
                d["widget_type_pari"].equals("Simple Gagnant", ignoreCase = true) &&
                d["widget_gain"]?.startsWith("~") == true && tient(gain)) gain else "")
            val resume = if (publiable)
                "IA ${decrire(s.ia)}. IA et PMU ${decrire(s.pmu)}." else ""
            v.setContentDescription(R.id.widget_root, "$titre. $horodate. $resume Ouvrir la course ou le programme.")
            val cle = s?.cle ?: "programme"
            val intent = Intent(ctx, MainActivity::class.java).apply {
                action = "${ctx.packageName}.WIDGET.$id.$cle"
                flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("deep_link_course_key",cle)
                putExtra("deep_link_tab","widget_course")
            }
            v.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(ctx,id,intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            return v
        }
    }
}
