package com.racepredictor.predict;

import io.flutter.embedding.engine.FlutterJNI;
import java.nio.ByteBuffer;

/** A36: utilise les vraies TaskQueues des plugins, sans remplacer leur codec,
 * leur stockage ou leur logique. Le SDK appelle ces méthodes depuis tout thread. */
public final class JniStockageMoteur extends FlutterJNI {
    private final BarriereStockageMoteur barriere = new BarriereStockageMoteur();
    private volatile Object identite;

    public void lier(Object moteur) {
        if (identite != null) throw new IllegalStateException("Moteur deja lie");
        identite = moteur;
    }

    @Override public void handlePlatformMessage(String canal, ByteBuffer message,
                                                int replyId, long messageData) {
        if (!BarriereStockageMoteur.estStockage(canal)) {
            super.handlePlatformMessage(canal, message, replyId, messageData);
            return;
        }
        Object moteur = identite;
        if (moteur != null && ProprietaireMoteurGains.estProprietaire(moteur)
                && barriere.admettre(replyId)) {
            // Le compteur précède DartMessenger.dispatchMessageToQueue.
            // Une exception avant preuve d'acquittement conserve la propriété.
            super.handlePlatformMessage(canal, message, replyId, messageData);
            return;
        }
        // Pas de dispatch au plugin si l'ancien moteur est fermé ou si le
        // nouveau moteur n'a pas encore acquis la propriété. Aucun faux succès.
        try {
            super.invokePlatformMessageEmptyResponseCallback(replyId);
        } finally {
            cleanupMessageData(messageData);
        }
    }

    @Override public void invokePlatformMessageResponseCallback(int id, ByteBuffer message,
                                                                 int position) {
        // Le greffon a déjà produit son résultat (commit, requête SQL, etc.).
        // Même si le VM a été détaché, FlutterJNI revient de cette méthode :
        // la fin du greffon n'est pas confondue avec la réception côté Dart.
        super.invokePlatformMessageResponseCallback(id, message, position);
        barriere.acquitter(id);
    }

    @Override public void invokePlatformMessageEmptyResponseCallback(int id) {
        super.invokePlatformMessageEmptyResponseCallback(id);
        barriere.acquitter(id);
    }

    public int nombreEnVol() { return barriere.nombreEnVol(); }
    public boolean estIncertaine() { return barriere.estIncertaine(); }
    public void fermerEtDrainer(Runnable fin) {
        barriere.fermerEtDrainer(fin);
    }
}
