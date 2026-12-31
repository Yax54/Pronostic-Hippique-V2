package android.util;
public final class Log {
    public static int i(String tag, String message) { System.out.println(message); return 0; }
    public static int e(String tag, String message, Throwable e) { System.out.println(message); return 0; }
}
