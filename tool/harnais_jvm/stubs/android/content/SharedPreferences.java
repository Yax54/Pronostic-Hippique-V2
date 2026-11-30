package android.content;

/**
 * ══════════════════════════════════════════════════════════════════════════
 * STUB DE COMPILATION — `android.content.SharedPreferences`
 * ══════════════════════════════════════════════════════════════════════════
 *
 * ⚠️ Interface reproduite à l'identique de la signature Android publique.
 *    Elle sert à compiler le composant réel ; l'IMPLÉMENTATION utilisée pour
 *    l'exécution est `FauxSharedPreferences`, qui reproduit la sémantique
 *    documentée de `commit()` / `apply()` et permet d'INJECTER des refus.
 */
public interface SharedPreferences {

    interface Editor {
        Editor putString(String key, String value);
        Editor putStringSet(String key, java.util.Set<String> values);
        Editor putInt(String key, int value);
        Editor putLong(String key, long value);
        Editor putFloat(String key, float value);
        Editor putBoolean(String key, boolean value);
        Editor remove(String key);
        Editor clear();
        /** Écriture SYNCHRONE, rend `false` si le stockage refuse. */
        boolean commit();
        /** Écriture asynchrone : AUCUN retour de persistance possible. */
        void apply();
    }

    java.util.Map<String, ?> getAll();
    String getString(String key, String defValue);
    java.util.Set<String> getStringSet(String key, java.util.Set<String> defValues);
    int getInt(String key, int defValue);
    long getLong(String key, long defValue);
    float getFloat(String key, float defValue);
    boolean getBoolean(String key, boolean defValue);
    boolean contains(String key);
    /**
     * Recharge la carte mémoire DEPUIS LE DISQUE (API Android publique).
     * Rend `false` si le disque n'a pas pu être lu : dans ce cas la mémoire
     * n'est PAS garantie resynchronisée.
     */
    boolean reload();
    Editor edit();
    void registerOnSharedPreferenceChangeListener(OnSharedPreferenceChangeListener listener);
    void unregisterOnSharedPreferenceChangeListener(OnSharedPreferenceChangeListener listener);

    interface OnSharedPreferenceChangeListener {
        void onSharedPreferenceChanged(SharedPreferences sharedPreferences, String key);
    }
}
