package com.racepredictor.predict;

import java.util.HashSet;
import java.util.Set;

/**
 * A36: compte les messages AVANT leur mise en TaskQueue, pas seulement les
 * appels déjà en cours dans le plugin. Le retour natif du plugin constitue
 * l'acquittement. Une destruction de moteur n'est pas cet acquittement.
 *
 * Aucun délai de reprise. Si une réponse manque, la propriété reste détenue.
 * Les opérations disjointes (dialogues, UI, permissions) ne bloquent pas le
 * transfert de propriété du stockage.
 */
public final class BarriereStockageMoteur {
    private final Set<Integer> enVol = new HashSet<>();
    private boolean fermetureDemandee;
    private boolean fermee;
    private boolean incertaine;
    private Runnable apresVidange;

    public static boolean estStockage(String canal) {
        return canal.startsWith("dev.flutter.pigeon.shared_preferences_android.")
            || canal.equals("com.tekartik.sqflite")
            || canal.equals("com.racepredictor.predict/file_notifs")
            || canal.equals("com.racepredictor.predict/widget");
    }

    /** Appelé avant dispatch, sur n'importe quel thread Flutter. */
    public synchronized boolean admettre(int id) {
        if (fermee) return false;
        // Aucune preuve de fin possible si un identifiant ne permet pas de
        // distinguer deux opérations. Ne pas inventer d'acquittement.
        if (id == 0 || !enVol.add(id)) incertaine = true;
        return true;
    }

    public void acquitter(int id) {
        Runnable action;
        synchronized (this) {
            enVol.remove(id);
            action = prendreFin();
        }
        if (action != null) action.run();
    }

    /** Attendre la première vraie quiescence, puis fermer l'admission
     * atomiquement. Tant qu'une opération est en attente, conserver les
     * continuations Dart : une requête SQLite peut attendre le COMMIT
     * d'une transaction existante. Refuser ce COMMIT bloquerait la vidange.
     * Le moteur reste seul propriétaire pendant toute cette période. */
    public void fermerEtDrainer(Runnable action) {
        Runnable fin;
        synchronized (this) {
            if (fermetureDemandee) throw new IllegalStateException("Cloture moteur deja demandee");
            fermetureDemandee = true;
            apresVidange = action;
            fin = prendreFin();
        }
        if (fin != null) fin.run();
    }

    private Runnable prendreFin() {
        if (!fermetureDemandee || fermee || incertaine || !enVol.isEmpty()) return null;
        fermee = true;
        Runnable action = apresVidange;
        apresVidange = null;
        return action;
    }

    public synchronized int nombreEnVol() { return enVol.size(); }
    public synchronized boolean estIncertaine() { return incertaine; }
}
