package io.flutter.embedding.engine;
import android.content.Context;
import io.flutter.plugin.platform.PlatformViewsController;
/** Double d'extrémité pour exercer les VRAIES surcharges de production.
 * La compilation des classes contre Flutter/Android véritables est distincte. */
public class FlutterEngine {
    public final FlutterJNI transport;
    public int destructions;
    public boolean refuseDestruction;
    public FlutterEngine(Context c, Object loader, FlutterJNI jni, PlatformViewsController v,
                         String[] args, boolean plugins, boolean restauration) {
        transport = jni;
    }
    public void destroy() {
        destructions++;
        if (refuseDestruction) throw new IllegalStateException("destruction refusée");
    }
}
