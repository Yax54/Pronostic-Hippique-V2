package com.racepredictor.predict;

import android.content.Context;
import android.os.Handler;
import java.io.File;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.util.Arrays;

/** Exécute JniStockageMoteur et MoteurProtegeGains de production.
 * JNI/Android sont des doubles, pas une preuve sur un FlutterEngine réel. */
public final class HarnaisRaccordement {
    private static int ok;
    private static final String PREFS =
        "dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi.setString";
    private static final String SQL = "com.tekartik.sqflite";
    private static void exige(boolean vrai, String message) {
        if (!vrai) throw new AssertionError(message);
        System.out.println("OK " + (++ok) + " " + message);
    }
    private static void message(MoteurProtegeGains m, String c, int id) {
        m.transport.handlePlatformMessage(c, ByteBuffer.allocateDirect(0), id, id);
    }
    private static void reponse(MoteurProtegeGains m, int id) {
        m.transport.invokePlatformMessageResponseCallback(id, ByteBuffer.allocateDirect(0), 0);
    }
    public static void main(String[] args) throws Exception {
        File racine = Files.createTempDirectory("a36-raccord-").toFile();
        Context contexte = new Context();
        MoteurProtegeGains ui = new MoteurProtegeGains(contexte, null, true, null);
        ProprietaireMoteurGains.inscrire(ui);
        message(ui, PREFS, 1);
        exige(ui.transport.transmis.isEmpty() && ui.transport.nettoyages == 1,
            "avant autorisation : pas de tâche de stockage dispatchée");
        exige(ProprietaireMoteurGains.essayer(racine, ui, true), "admission UI");
        message(ui, PREFS, 2);
        message(ui, SQL, 3);
        exige(ui.transport.transmis.equals(Arrays.asList(2, 3)), "vrai adapter : deux dispatchs");
        ui.destroy(); ui.destroy();
        exige(ui.destructions == 0 && Handler.taille() == 0, "destroy différé, pas de double");
        Object idWorker = new Object();
        exige(!ProprietaireMoteurGains.essayer(racine, idWorker, false), "Worker exclu");
        reponse(ui, 2);
        exige(ui.destructions == 0 && Handler.taille() == 0, "réponse prefs seule insuffisante");
        message(ui, SQL, 4);
        exige(ui.transport.transmis.contains(4), "continuation SQL admise");
        ui.transport.invokePlatformMessageEmptyResponseCallback(3);
        exige(Handler.taille() == 0, "un retour manque");
        reponse(ui, 4);
        exige(Handler.taille() == 1 && ui.destructions == 0, "destroy programmé sur Main");
        message(ui, PREFS, 5);
        exige(!ui.transport.transmis.contains(5) && ui.transport.nettoyages == 2,
            "après fermeture : tâche tardive bloquée au dispatch");
        exige(!ProprietaireMoteurGains.essayer(racine, idWorker, false),
            "avant retour destroy : propriétaire conservé");
        Handler.jouer();
        exige(ui.destructions == 1, "vrai override appelle destroy une seule fois");
        exige(ProprietaireMoteurGains.essayer(racine, idWorker, false),
            "nouveau Worker admis même processus");
        MoteurProtegeGains bg = new MoteurProtegeGains(contexte, null, false, idWorker);
        message(bg, PREFS, 6);
        exige(bg.transport.transmis.contains(6), "identité Worker raccordée au transport");
        message(ui, PREFS, 7);
        exige(!ui.transport.transmis.contains(7), "ancien moteur ne peut plus écrire");
        MoteurProtegeGains ui2 = new MoteurProtegeGains(contexte, null, true, null);
        ProprietaireMoteurGains.inscrire(ui2);
        exige(!ProprietaireMoteurGains.essayer(racine, ui2, true), "UI2 attend");
        bg.destroy(); reponse(bg, 6);
        Handler.jouer();
        exige(bg.destructions == 1 && ProprietaireMoteurGains.essayer(racine, ui2, true),
            "Worker détruit puis UI2 admise");
        // Exception de destruction : surtout ne pas libérer sur un échec.
        ui2.refuseDestruction = true;
        ui2.destroy();
        Handler.jouer();
        exige(ui2.destructions == 1 && ProprietaireMoteurGains.estProprietaire(ui2),
            "destroy en échec : verrou conservé, pas de crash de Main");
        exige(!ProprietaireMoteurGains.essayer(racine, new Object(), false), "aucun vol du verrou");
        System.out.println("RESULTAT : " + ok + " assertions, 0 echec (doubles de transport)");
    }
}
