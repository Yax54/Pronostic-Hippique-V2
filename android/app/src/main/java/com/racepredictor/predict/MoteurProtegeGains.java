package com.racepredictor.predict;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.platform.PlatformViewsController;
import java.io.IOException;

/**
 * A36: moteur Flutter normal, non conservé après fermeture de l'Activity.
 * La seule différence est la clôture attestée de ses messages de stockage.
 */
public final class MoteurProtegeGains extends FlutterEngine {
    private final JniStockageMoteur jni;
    private final Object identite;
    private boolean destructionDemandee;

    public MoteurProtegeGains(Context contexte, String[] arguments, boolean restauration,
                             Object identiteExterne) {
        this(contexte, arguments, restauration, identiteExterne, new JniStockageMoteur());
    }

    private MoteurProtegeGains(Context contexte, String[] arguments, boolean restauration,
                               Object identiteExterne, JniStockageMoteur jni) {
        // Même SDK, même contrôleur, mêmes arguments VM, même enregistrement
        // automatique des plugins. Pas de greffon dupliqué.
        super(contexte, null, jni, new PlatformViewsController(), arguments, true, restauration);
        this.jni = jni;
        this.identite = identiteExterne == null ? this : identiteExterne;
        jni.lier(this.identite);
    }

    public boolean estEnFermeture() { return destructionDemandee; }

    @Override public void destroy() {
        if (destructionDemandee) return;
        destructionDemandee = true;
        Log.i("GainsTardifsBG", "A36 fermeture demandée, stockage en vol="
            + jni.nombreEnVol() + ", incertain=" + jni.estIncertaine());
        // L'Activity peut se détacher immédiatement. Ne pas bloquer Main :
        // les greffons ont éventuellement besoin de Main pour répondre.
        // Les greffons restent attachés pendant les réponses et leurs
        // continuations (notamment le COMMIT SQLite). À la première vraie
        // quiescence, l'admission se ferme atomiquement AVANT destroy.
        jni.fermerEtDrainer(() ->
            new Handler(Looper.getMainLooper()).post(this::detruireEtLiberer));
    }

    private void detruireEtLiberer() {
        // Appelé une fois sur Main, uniquement après la vidange attestée.
        // Si destroy lève, NE PAS libérer. Pas d'autre moteur sur un échec.
        try {
            super.destroy();
        } catch (RuntimeException e) {
            Log.e("GainsTardifsBG", "A36 propriété conservée : destruction échouée", e);
            return;
        }
        try {
            ProprietaireMoteurGains.terminer(identite);
            Log.i("GainsTardifsBG", "A36 stockage drainé et moteur détruit");
        } catch (IOException e) {
            Log.e("GainsTardifsBG", "A36 propriété conservée : libération échouée", e);
        }
    }
}
