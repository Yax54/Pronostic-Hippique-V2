package com.racepredictor.predict;

import java.io.File;
import java.nio.file.Files;

/** Exécute les deux classes Java de production, sans les recopier. */
public final class HarnaisVidange {
    private static int ok;
    private static File racine;
    private static void exige(boolean vrai, String message) {
        if (!vrai) throw new AssertionError(message);
        System.out.println("OK " + (++ok) + " " + message);
    }
    private static void finir(Object identite) {
        try {
            ProprietaireMoteurGains.terminer(identite);
        } catch (Exception e) {
            throw new AssertionError(e);
        }
    }

    /** Contre-épreuve portable sur l'ancien code : le verrou est libéré
     * après la clôture attestée, mais premierPlanConnu bloque encore. */
    public static void main(String[] args) throws Exception {
        racine = Files.createTempDirectory("a36-vidange-").toFile();
        Object ui = new Object();
        Object worker = new Object();
        ProprietaireMoteurGains.inscrire(ui);
        exige(ProprietaireMoteurGains.essayer(racine, ui, true), "UI possède le verrou");
        exige(!ProprietaireMoteurGains.essayer(racine, worker, false), "Worker exclu pendant UI");
        finir(ui);
        exige(ProprietaireMoteurGains.essayer(racine, worker, false),
            "Worker admis après fin UI dans le MEME processus");
        finir(worker);
        System.out.println("RESULTAT : " + ok + " assertions, 0 echec");
    }
}
