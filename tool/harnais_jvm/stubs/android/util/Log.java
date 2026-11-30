package android.util;

/**
 * ══════════════════════════════════════════════════════════════════════════
 * STUB DE COMPILATION — `android.util.Log`
 * ══════════════════════════════════════════════════════════════════════════
 *
 * ⚠️ CE FICHIER N'EST **PAS** DU CODE ANDROID. Il n'est jamais livré dans
 *    l'APK : il vit sous `tool/harnais_jvm/`, hors de `android/app/src/`.
 *
 * Rôle : permettre à `kotlinc` de compiler `FileNotifsNative.kt` et
 * `NotifCodec.kt` SANS le SDK Android. `android.jar` déclare bien ces
 * classes, mais ses méthodes lèvent `RuntimeException("Stub!")` : il ne
 * sert qu'à compiler, pas à exécuter. Pour EXÉCUTER sur JVM, il faut une
 * implémentation réelle — c'est cette classe.
 *
 * Fidélité : les méthodes de `Log` sont de simples effets de bord (écriture
 * console). Leur sémantique n'influence aucun comportement du composant testé.
 * Les messages sont conservés afin de pouvoir VÉRIFIER ce que le composant
 * réel trace en cas de refus de stockage.
 */
public final class Log {

    private Log() {}

    /** Conservés pour que le harnais puisse inspecter la trace produite. */
    public static final java.util.List<String> JOURNAL = new java.util.ArrayList<>();

    private static int log(String niveau, String tag, String msg, Throwable tr) {
        String ligne = niveau + "/" + tag + ": " + msg;
        JOURNAL.add(ligne);
        System.out.println("[LOG] " + ligne);
        if (tr != null) tr.printStackTrace(System.out);
        return 0;
    }

    public static int v(String tag, String msg) { return log("V", tag, msg, null); }
    public static int v(String tag, String msg, Throwable tr) { return log("V", tag, msg, tr); }
    public static int d(String tag, String msg) { return log("D", tag, msg, null); }
    public static int d(String tag, String msg, Throwable tr) { return log("D", tag, msg, tr); }
    public static int i(String tag, String msg) { return log("I", tag, msg, null); }
    public static int i(String tag, String msg, Throwable tr) { return log("I", tag, msg, tr); }
    public static int w(String tag, String msg) { return log("W", tag, msg, null); }
    public static int w(String tag, String msg, Throwable tr) { return log("W", tag, msg, tr); }
    public static int e(String tag, String msg) { return log("E", tag, msg, null); }
    public static int e(String tag, String msg, Throwable tr) { return log("E", tag, msg, tr); }

    public static String getStackTraceString(Throwable tr) {
        if (tr == null) return "";
        java.io.StringWriter sw = new java.io.StringWriter();
        tr.printStackTrace(new java.io.PrintWriter(sw));
        return sw.toString();
    }
}
