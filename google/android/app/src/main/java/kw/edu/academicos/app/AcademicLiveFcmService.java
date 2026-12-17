package kw.edu.academicos.app;

import android.content.Context;
import android.content.SharedPreferences;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import java.util.Map;
import kw.edu.glancekit.GlanceKit;
import kw.edu.livekit.LiveFcm;

/** Data-only server events: validate the device binding and allowlisted fields, then render locally without network access. */
public final class AcademicLiveFcmService extends FirebaseMessagingService {
    @Override public void onMessageReceived(RemoteMessage message) {
        Map<String, String> data = message.getData();
        // A widget nudge carries no data about anyone: it only says «ask again».
        if (GlanceKit.onMessage(getApplicationContext(), data)) return;
        SharedPreferences p = getSharedPreferences("academic.live", Context.MODE_PRIVATE);
        String targetUser = p.getString("fcmTargetUserId", "");
        if (targetUser.isEmpty() || !targetUser.equals(p.getString("fcmRegisteredUserId", ""))) return;
        String key = p.getString("fcmDeviceKey", "");
        if (!AcademicLiveFcmBinding.isBoundToDeviceKey(data, key)) return;
        LiveFcm.Event event = LiveFcm.parse(data, System.currentTimeMillis());
        if (event == null || !"academic".equals(event.kind)) return;
        boolean arabic = "1".equals(data.get("liveArabic"));
        boolean received = "1".equals(data.get("liveReceived"));
        long dueMs = number(data.get("liveDueAt"), 0);
        long endsAt = number(data.get("liveExpiresAt"), 0);
        long revisionAt = number(data.get("liveRevisionAt"), 0);
        if (dueMs <= 0 || (!"end".equals(event.action) && endsAt <= System.currentTimeMillis())) return;
        if (revisionAt <= p.getLong("fcmRevisionAt", 0)) return;
        String current = p.getString("fcmCurrentKey", "");
        if ("update".equals(event.action) && !event.key.equals(current)) return;
        if ("end".equals(event.action)) {
            if (!event.key.equals(current)) return;
            if (received && endsAt > System.currentTimeMillis()) {
                AcademicLiveLogic.State state = state(data, event.key, dueMs, true);
                AcademicLiveNotifier.apply(getApplicationContext(), state, arabic, System.currentTimeMillis());
            } else AcademicLiveNotifier.cancel(getApplicationContext());
            p.edit().remove("fcmCurrentKey").putLong("fcmRevisionAt", revisionAt).apply();
            return;
        }
        if (!"start".equals(event.action) && !"update".equals(event.action)) return;
        AcademicLiveLogic.State state = state(data, event.key, dueMs, received);
        if (AcademicLiveNotifier.apply(getApplicationContext(), state, arabic, System.currentTimeMillis())) {
            p.edit().putString("fcmCurrentKey", event.key).putLong("fcmRevisionAt", revisionAt).apply();
        }
    }

    @Override public void onNewToken(String token) {
        GlanceKit.onNewToken(getApplicationContext());
        // The next authenticated dashboard request re-registers the refreshed token.
        getSharedPreferences("academic.live", Context.MODE_PRIVATE).edit().remove("fcmRegisteredToken").apply();
    }

    private static AcademicLiveLogic.State state(Map<String, String> d, String key, long dueMs, boolean received) {
        String kind = d.get("liveType");
        if (!"assignment".equals(kind) && !"project".equals(kind) && !"defense".equals(kind)) kind = null;
        return new AcademicLiveLogic.State(dueMs, true, clamp(d.get("liveOthers")), kind, received, key,
                d.get("liveMoment"), clampOptional(d.get("liveDone")), clampOptional(d.get("liveTotal")));
    }
    private static int clamp(String s) { try { return Math.max(0, Math.min(1000, Integer.parseInt(s))); } catch (Exception e) { return 0; } }
    private static int clampOptional(String s) { try { if (s == null || s.isEmpty()) return -1; return Math.max(0, Math.min(100000, Integer.parseInt(s))); } catch (Exception e) { return -1; } }
    private static long number(String s, long fallback) { try { return Long.parseLong(s); } catch (Exception e) { return fallback; } }
}
