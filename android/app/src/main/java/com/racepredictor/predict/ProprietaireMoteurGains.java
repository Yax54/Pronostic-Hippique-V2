package com.racepredictor.predict;

import java.io.File;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.channels.FileLock;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Set;

/** A36: aucune coexistence de deux moteurs écrivains. Le verrou est détenu
 * jusqu'à la destruction effective du moteur, libéré par l'OS à la mort du
 * processus. Ne jamais effacer ce fichier ni voler un verrou sur délai. */
public final class ProprietaireMoteurGains {
    private ProprietaireMoteurGains() {}
    private static final Set<Object> premiersPlans =
        Collections.newSetFromMap(new IdentityHashMap<>());
    // Une destruction Flutter n'atteste pas que la TaskQueue native du
    // greffon SharedPreferences a drainé toutes ses écritures. Après un
    // premier plan détruit, différer le Worker jusqu'au prochain processus
    // plutôt que prendre un verrou sur une clôture non prouvée.
    private static boolean premierPlanConnu;
    private static Object proprietaire;
    private static RandomAccessFile fichier;
    private static FileLock verrou;

    public static synchronized void inscrire(Object moteur) {
        premiersPlans.add(moteur);
        premierPlanConnu = true;
    }

    public static synchronized boolean inscrit(Object moteur) {
        return premiersPlans.contains(moteur);
    }

    public static synchronized boolean essayer(File racine, Object moteur,
                                                 boolean premierPlan) throws IOException {
        if (premierPlan ? !premiersPlans.contains(moteur) : premierPlanConnu)
            return false;
        if (proprietaire != null) return proprietaire == moteur;
        RandomAccessFile candidat = new RandomAccessFile(
            new File(racine, "gains_tardifs_moteur.lock"), "rw");
        boolean garde = false;
        try {
            FileLock pris = candidat.getChannel().tryLock();
            if (pris == null) return false;
            fichier = candidat;
            verrou = pris;
            proprietaire = moteur;
            garde = true;
            return true;
        } finally {
            if (!garde) candidat.close();
        }
    }

    public static synchronized void terminer(Object moteur) throws IOException {
        premiersPlans.remove(moteur);
        if (proprietaire != moteur) return;
        // Si la fermeture échoue, ne jamais autoriser un autre moteur sur
        // une preuve de libération absente.
        verrou.release();
        fichier.close();
        proprietaire = null;
        verrou = null;
        fichier = null;
    }
}
