package kw.edu.academicos.app;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Map;

/** Pure-Java local proof check so the session-binding rule is unit-testable without an Android runtime. */
final class AcademicLiveFcmBinding {
    private AcademicLiveFcmBinding() {}

    static boolean isBoundToDeviceKey(Map<String, String> data, String key) {
        return data != null && key != null && key.length() >= 32 && key.length() <= 128
                && constantTimeEquals(sha256(key), data.get("liveDeviceKeyHash"));
    }

    private static String sha256(String value) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8));
            StringBuilder out = new StringBuilder(64); for (byte b : hash) out.append(String.format(java.util.Locale.ROOT, "%02x", b)); return out.toString();
        } catch (Exception e) { return ""; }
    }

    private static boolean constantTimeEquals(String a, String b) {
        if (a == null || b == null || a.length() != 64 || b.length() != 64) return false;
        int diff = 0; for (int i = 0; i < a.length(); i++) diff |= a.charAt(i) ^ b.charAt(i); return diff == 0;
    }
}
