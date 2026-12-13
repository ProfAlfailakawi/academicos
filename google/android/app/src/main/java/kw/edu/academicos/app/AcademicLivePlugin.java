package kw.edu.academicos.app;

import android.Manifest;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import com.google.firebase.messaging.FirebaseMessaging;
import java.util.ArrayList;
import java.util.List;
import java.util.TimeZone;
import org.json.JSONObject;

/**
 * The page hands this plugin the dashboard's upcoming deadlines (date, type, kind, handed in, project id: no titles) and it
 * keeps one ongoing countdown notification in step. The notification permission is asked for only when a card is actually due
 * to show. Silent, no speech.
 */
@CapacitorPlugin(name = "AcademicLive", permissions = {@Permission(strings = {Manifest.permission.POST_NOTIFICATIONS}, alias = "notifications")})
public class AcademicLivePlugin extends Plugin {

    @PluginMethod
    public void registration(PluginCall call) {
        try {
            if (!AcademicLiveNotifier.canPost(getContext())) { call.resolve(new JSObject()); return; }
            android.content.SharedPreferences p = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
            String deviceId = p.getString("fcmDeviceId", "");
            if (deviceId.isEmpty()) {
                deviceId = java.util.UUID.randomUUID().toString().replace("-", "");
                p.edit().putString("fcmDeviceId", deviceId).apply();
            }
            final String stableId = deviceId;
            FirebaseMessaging.getInstance().getToken().addOnSuccessListener(token -> {
                JSObject out = new JSObject();
                out.put("token", token);
                out.put("deviceId", stableId);
                out.put("deviceKey", p.getString("fcmDeviceKey", ""));
                out.put("registeredToken", p.getString("fcmRegisteredToken", ""));
                out.put("registeredAt", p.getLong("fcmRegisteredAt", 0));
                call.resolve(out);
            }).addOnFailureListener(error -> call.resolve(new JSObject()));
        } catch (RuntimeException error) { call.resolve(new JSObject()); }
    }

    @PluginMethod
    public void markRegistered(PluginCall call) {
        String token = call.getString("token", ""), key = call.getString("deviceKey", ""), deviceId = call.getString("deviceId", "");
        if (token.length() < 80 || token.length() > 4096 || key.length() < 32 || key.length() > 128) { call.reject("invalid registration"); return; }
        android.content.SharedPreferences p = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
        // A late HTTP reply from the previous account must not restore its key after sign-out cleared the install id.
        if (!deviceId.equals(p.getString("fcmDeviceId", ""))) { JSObject out = new JSObject(); out.put("stored", false); call.resolve(out); return; }
        p.edit()
                .putString("fcmDeviceKey", key).putString("fcmRegisteredToken", token).putLong("fcmRegisteredAt", System.currentTimeMillis()).apply();
        JSObject out = new JSObject(); out.put("stored", true); call.resolve(out);
    }

    @PluginMethod
    public void sync(PluginCall call) {
        run(call, false);
    }

    private void run(PluginCall call, boolean alreadyAsked) {
        try {
            List<AcademicLiveLogic.Item> items = new ArrayList<>();
            JSArray raw = call.getArray("items");
            if (raw != null) {
                for (int i = 0; i < Math.min(raw.length(), 60); i++) {
                    JSONObject o = raw.getJSONObject(i);
                    items.add(new AcademicLiveLogic.Item(o.optString("date", ""), o.optString("type", ""), o.optString("kind", null),
                            o.optBoolean("received", false), o.optString("projectId", null)));
                }
            }
            boolean arabic = !"en".equals(call.getString("locale", "ar"));
            long now = System.currentTimeMillis();
            int offset = TimeZone.getDefault().getOffset(now) / 1000;
            AcademicLiveLogic.State state = AcademicLiveLogic.state(items, now, offset);
            if (state == null) state = AcademicLiveLogic.received(items, now, offset);
            boolean needsPermission = state != null && !AcademicLiveNotifier.canPost(getContext());
            if (needsPermission && !alreadyAsked && !AcademicLiveNotifier.asked(getContext()) && getPermissionState("notifications") != PermissionState.GRANTED) {
                requestPermissionForAlias("notifications", call, "afterPermission");
                return;
            }
            boolean shown = AcademicLiveNotifier.apply(getContext(), state, arabic, now);
            JSObject out = new JSObject();
            out.put("shown", shown && state != null);
            call.resolve(out);
        } catch (Exception e) {
            call.reject("sync failed");
        }
    }

    @PermissionCallback
    private void afterPermission(PluginCall call) {
        // Asked once, ever (AcademicLiveNotifier.asked): a refusal is respected until notifications are turned on in Settings.
        AcademicLiveNotifier.markAsked(getContext());
        run(call, true);
    }

    @PluginMethod
    public void clear(PluginCall call) {
        android.content.SharedPreferences p = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
        String token = p.getString("fcmRegisteredToken", ""), deviceId = p.getString("fcmDeviceId", "");
        if (token.length() >= 80 && !deviceId.isEmpty()) {
            new Thread(() -> removeFcmRegistration(token, deviceId)).start();
        }
        AcademicLiveNotifier.clear(getContext());
        p.edit()
                .remove("fcmDeviceKey").remove("fcmDeviceId").remove("fcmRegisteredToken").remove("fcmRegisteredAt").apply();
        call.resolve();
    }

    private static void removeFcmRegistration(String token, String deviceId) {
        java.net.HttpURLConnection connection = null;
        try {
            java.net.URL url = new java.net.URL("https://" + MainActivity.APP_LINK_HOST + "/api/academic-live/start-token/remove");
            connection = (java.net.HttpURLConnection) url.openConnection();
            connection.setConnectTimeout(5000); connection.setReadTimeout(5000); connection.setRequestMethod("POST");
            connection.setRequestProperty("Content-Type", "application/json"); connection.setDoOutput(true);
            org.json.JSONObject body = new org.json.JSONObject().put("deviceId", deviceId).put("fcmToken", token);
            try (java.io.OutputStream out = connection.getOutputStream()) { out.write(body.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8)); }
            connection.getResponseCode();
        } catch (Exception ignored) { /* local device binding is already cleared; the server token ages out if offline */ }
        finally { if (connection != null) connection.disconnect(); }
    }
}
