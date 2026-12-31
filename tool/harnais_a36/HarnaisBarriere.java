package com.racepredictor.predict;

import java.io.File;
import java.nio.file.Files;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/** Gestion de la propriété / acquittements réels de la barrière.
 * Les événements du moteur sont pilotés, pas un FlutterEngine réel. */
public final class HarnaisBarriere {
    private static int ok;
    private static void exige(boolean v, String m) {
        if (!v) throw new AssertionError(m);
        System.out.println("OK " + (++ok) + " " + m);
    }
    private static void finir(Object identite) {
        try {
            ProprietaireMoteurGains.terminer(identite);
        } catch (Exception e) {
            throw new AssertionError(e);
        }
    }

    public static void main(String[] args) throws Exception {
        File racine = Files.createTempDirectory("a36-stockage-").toFile();
        Object ui = new Object(), worker = new Object(), suivante = new Object();
        ProprietaireMoteurGains.inscrire(ui);
        exige(ProprietaireMoteurGains.essayer(racine, ui, true), "UI propriétaire");
        BarriereStockageMoteur b = new BarriereStockageMoteur();
        exige(b.admettre(11) && b.admettre(12), "deux messages avant TaskQueue");
        AtomicInteger vidanges = new AtomicInteger();
        // La vidange ne libère PAS elle-même le verrou : on simule le
        // retour de destroy séparément, comme le moteur de production.
        b.fermerEtDrainer(vidanges::incrementAndGet);
        exige(vidanges.get() == 0 && b.nombreEnVol() == 2, "fermeture attend les deux retours");
        exige(!ProprietaireMoteurGains.essayer(racine, worker, false), "Worker refusé pendant vidange");
        b.acquitter(999);
        exige(b.nombreEnVol() == 2, "réponse non concernée ignorée");
        b.acquitter(12);
        exige(vidanges.get() == 0 && b.nombreEnVol() == 1, "réponse hors ordre");
        exige(b.admettre(13), "continuation COMMIT admise tant que requête attend");
        b.acquitter(13);
        exige(vidanges.get() == 0, "une réponse manque encore");
        CountDownLatch depart = new CountDownLatch(1);
        Thread fin = new Thread(() -> {
            try { depart.await(); b.acquitter(11); }
            catch (InterruptedException e) { throw new AssertionError(e); }
        });
        fin.start(); depart.countDown(); fin.join();
        exige(vidanges.get() == 1 && b.nombreEnVol() == 0, "dernière réponse sur autre thread");
        exige(!b.admettre(14), "aucune écriture tardive après quiescence");
        b.acquitter(11); b.acquitter(14);
        exige(vidanges.get() == 1, "pas de second destroy");
        exige(!ProprietaireMoteurGains.essayer(racine, worker, false), "vidange seule ne libère pas");
        finir(ui); // confirmation simulée de retour de destroy()
        exige(ProprietaireMoteurGains.essayer(racine, worker, false), "Worker admis même processus");
        exige(ProprietaireMoteurGains.estProprietaire(worker), "propriété effective");
        ProprietaireMoteurGains.inscrire(suivante);
        exige(!ProprietaireMoteurGains.essayer(racine, suivante, true), "UI attend le Worker");
        finir(worker);
        exige(ProprietaireMoteurGains.essayer(racine, suivante, true), "UI suivante admise");
        exige(!b.admettre(15), "ancien moteur toujours fermé après nouvelle admission");
        finir(suivante);
        exige(ProprietaireMoteurGains.essayer(racine, worker, false), "second Worker admis");
        finir(worker);

        BarriereStockageMoteur vide = new BarriereStockageMoteur();
        AtomicInteger n = new AtomicInteger();
        vide.fermerEtDrainer(n::incrementAndGet);
        exige(n.get() == 1 && !vide.admettre(1), "quiescence immédiate sans messages");

        BarriereStockageMoteur inconnue = new BarriereStockageMoteur();
        inconnue.admettre(2); inconnue.admettre(2); inconnue.acquitter(2);
        AtomicInteger jamais = new AtomicInteger();
        inconnue.fermerEtDrainer(jamais::incrementAndGet);
        exige(inconnue.estIncertaine() && jamais.get() == 0, "identité ambiguë : pas de faux retour");
        BarriereStockageMoteur manquante = new BarriereStockageMoteur();
        manquante.admettre(3);
        manquante.fermerEtDrainer(jamais::incrementAndGet);
        exige(jamais.get() == 0, "réponse manquante : aucune libération sur délai");
        exige(BarriereStockageMoteur.estStockage(
          "dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi.setString"), "vrai canal prefs");
        exige(BarriereStockageMoteur.estStockage(
          "dev.flutter.pigeon.shared_preferences_android.SharedPreferencesAsyncApi.setString.data_store"), "canal async");
        exige(BarriereStockageMoteur.estStockage("com.tekartik.sqflite"), "vrai canal SQLite");
        exige(BarriereStockageMoteur.estStockage("com.racepredictor.predict/file_notifs"), "vrai canal file");
        exige(BarriereStockageMoteur.estStockage("com.racepredictor.predict/widget"), "vrai canal widget");
        exige(!BarriereStockageMoteur.estStockage("com.racepredictor.predict/permissions"), "permission distincte");
        exige(!BarriereStockageMoteur.estStockage("flutter/navigation"), "navigation distincte");

        // Test de course entre réception et fermeture : aucune admission
        // acceptée ne peut être suivie d'une fin AVANT son acquittement.
        for (int i = 0; i < 200; i++) {
            BarriereStockageMoteur race = new BarriereStockageMoteur();
            CountDownLatch go = new CountDownLatch(1);
            AtomicInteger retour = new AtomicInteger();
            AtomicReference<Boolean> accepte = new AtomicReference<>();
            Thread t = new Thread(() -> {
                try { go.await(); accepte.set(race.admettre(77)); }
                catch (InterruptedException e) { throw new AssertionError(e); }
            });
            t.start(); go.countDown();
            race.fermerEtDrainer(retour::incrementAndGet);
            t.join();
            if (Boolean.TRUE.equals(accepte.get())) {
                if (retour.get() != 0) throw new AssertionError("course sur admission");
                race.acquitter(77);
            }
            if (retour.get() != 1 || race.admettre(78)) throw new AssertionError("cloture");
        }
        exige(true, "200 courses admission/fermeture");
        System.out.println("RESULTAT : " + ok + " assertions, 0 echec");
    }
}
