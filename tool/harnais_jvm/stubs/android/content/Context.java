package android.content;

/**
 * ══════════════════════════════════════════════════════════════════════════
 * STUB DE COMPILATION — `android.content.Context`
 * ══════════════════════════════════════════════════════════════════════════
 *
 * Seuls les membres réellement utilisés par le composant testé sont déclarés.
 * `FileNotifsNative` n'emploie que `getApplicationContext()`,
 * `getSharedPreferences(String, int)` et `Context.MODE_PRIVATE`.
 *
 * `FauxContext` (classe de test) fournit l'implémentation réelle.
 */
public abstract class Context {

    public static final int MODE_PRIVATE = 0;
    public static final int MODE_WORLD_READABLE = 1;
    public static final int MODE_WORLD_WRITEABLE = 2;
    public static final int MODE_MULTI_PROCESS = 4;

    public abstract Context getApplicationContext();

    public abstract SharedPreferences getSharedPreferences(String name, int mode);
}
