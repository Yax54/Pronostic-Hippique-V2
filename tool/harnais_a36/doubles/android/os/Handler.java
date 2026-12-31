package android.os;
import java.util.ArrayDeque;
import java.util.Queue;
/** Boucle Main pilotée par le harnais : aucun appel automatique. */
public final class Handler {
    private static final Queue<Runnable> file = new ArrayDeque<>();
    public Handler(Looper looper) {}
    public boolean post(Runnable action) { file.add(action); return true; }
    public static int taille() { return file.size(); }
    public static void jouer() { while (!file.isEmpty()) file.remove().run(); }
}
