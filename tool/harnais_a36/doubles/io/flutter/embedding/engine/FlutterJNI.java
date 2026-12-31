package io.flutter.embedding.engine;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;
/** Double de transport : ne simule ni Flutter, ni stockage, ni métier.
 * Enregistre les dispatchs et les acquittements que le test commande. */
public class FlutterJNI {
    public final List<Integer> transmis = new ArrayList<>();
    public final List<Integer> reponses = new ArrayList<>();
    public int nettoyages;
    public void handlePlatformMessage(String c, ByteBuffer m, int id, long data) {
        transmis.add(id);
    }
    public void invokePlatformMessageResponseCallback(int id, ByteBuffer m, int position) {
        reponses.add(id);
    }
    public void invokePlatformMessageEmptyResponseCallback(int id) { reponses.add(id); }
    public void cleanupMessageData(long data) { nettoyages++; }
}
