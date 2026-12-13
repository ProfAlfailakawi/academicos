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
            String registrationId = p.getString("fcmRegistrationId", "");
            if (deviceId.isEmpty()) {
                deviceId = java.util.UUID.randomUUID().toString().replace("-", "");
            }
            if (registrationId.isEmpty()) registrationId = java.util.UUID.randomUUID().toString().replace("-", "");
            final String stableId = deviceId;
            final String stableRegistration = registrationId;
            p.edit().putString("fcmDeviceId", stableId).putString("fcmRegistrationId", stableRegistration).apply();
            FirebaseMessaging.getInstance().getToken().addOnSuccessListener(token -> {
                // Keep a pending token before returning to JS so sign-out can revoke an in-flight registration too.
                p.edit().putString("fcmPendingToken", token).apply();
                JSObject out = new JSObject();
                out.put("token", token);
                out.put("deviceId", stableId);
                out.put("registrationId", stableRegistration);
                out.put("deviceKey", p.getString("fcmDeviceKey", ""));
                out.put("registeredToken", p.getString("fcmRegisteredToken", ""));
                out.put("registeredAt", p.getLong("fcmRegisteredAt", 0));
                out.put("registeredUserId", p.getString("fcmRegisteredUserId", ""));
                call.resolve(out);
            }).addOnFailureListener(error -> call.resolve(new JSObject()));
        } catch (RuntimeException error) { call.resolve(new JSObject()); }
    }

    @PluginMethod
    public void markRegistered(PluginCall call) {
        String token = call.getString("token", ""), key = call.getString("deviceKey", ""), deviceId = call.getString("deviceId", "");
        String registrationId = call.getString("registrationId", ""), userId = call.getString("userId", "");
        if (token.length() < 80 || token.length() > 4096 || key.length() < 32 || key.length() > 128 || userId.isEmpty()) { call.reject("invalid registration"); return; }
        android.content.SharedPreferences p = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
        // A late HTTP reply from the previous account/generation must not restore its key after clear or account switch.
        if (!deviceId.equals(p.getString("fcmDeviceId", "")) || !registrationId.equals(p.getString("fcmRegistrationId", ""))
                || !userId.equals(p.getString("fcmTargetUserId", ""))) { JSObject out = new JSObject(); out.put("stored", false); call.resolve(out); return; }
        p.edit()
                .putString("fcmDeviceKey", key).putString("fcmRegisteredToken", token).putString("fcmPendingToken", token)
                .putString("fcmRegisteredUserId", userId).putLong("fcmRegisteredAt", System.currentTimeMillis()).apply();
        JSObject out = new JSObject(); out.put("stored", true); call.resolve(out);
    }

    @PluginMethod
    public void sync(PluginCall call) {
        run(call, false);
    }

    @PluginMethod
    public void setActiveUser(PluginCall call) {
        String userId = call.getString("userId", "");
        android.content.SharedPreferences p = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
        String previous = p.getString("fcmTargetUserId", "");
        p.edit().putString("fcmTargetUserId", userId).apply();
        if (!previous.equals(userId)) {
            // A prior account's page card must disappear immediately; keep its token/generation for the queued server revocation.
            AcademicLiveNotifier.clear(getContext());
            p.edit().remove("fcmCurrentKey").remove("fcmRevisionAt").apply();
        }
        call.resolve();
    }

    private void run(PluginCall call, boolean alreadyAsked) {
        try {
            String userId = call.getString("userId", "");
            android.content.SharedPreferences livePrefs = getContext().getSharedPreferences("academic.live", android.content.Context.MODE_PRIVATE);
            if (userId.isEmpty() || !userId.equals(livePrefs.getString("fcmTargetUserId", ""))) {
                AcademicLiveNotifier.clear(getContext());
                JSObject ignored = new JSObject(); ignored.put("shown", false); call.resolve(ignored); return;
            }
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
        boolean preserveTargetUser = call.getBoolean("preserveTargetUser", false);
        String targetUser = p.getString("fcmTargetUserId", "");
        String token = p.getString("fcmPendingToken", p.getString("fcmRegisteredToken", "")), deviceId = p.getString("fcmDeviceId", "");
        String registrationId = p.getString("fcmRegistrationId", "");
        AcademicLiveNotifier.clear(getContext());
        android.content.SharedPreferences.Editor cleared = p.edit()
                .remove("fcmDeviceKey").remove("fcmDeviceId").remove("fcmRegistrationId").remove("fcmPendingToken")
                .remove("fcmRegisteredToken").remove("fcmRegisteredAt").remove("fcmRegisteredUserId");
        if (preserveTargetUser) cleared.putString("fcmTargetUserId", targetUser); else cleared.remove("fcmTargetUserId");
        cleared.apply();
        new Thread(() -> {
            if (token.length() >= 80 && !deviceId.isEmpty() && registrationId.matches("[a-f0-9]{32}")) removeFcmRegistration(token, deviceId, registrationId);
            getActivity().runOnUiThread(call::resolve);
        }).start();
    }

    private static void removeFcmRegistration(String token, String deviceId, String registrationId) {
        java.net.HttpURLConnection connection = null;
        try {
            java.net.URL url = new java.net.URL("https://" + MainActivity.APP_LINK_HOST + "/api/academic-live/start-token/remove");
            connection = (java.net.HttpURLConnection) url.openConnection();
            connection.setConnectTimeout(5000); connection.setReadTimeout(5000); connection.setRequestMethod("POST");
            connection.setRequestProperty("Content-Type", "application/json"); connection.setDoOutput(true);
            org.json.JSONObject body = new org.json.JSONObject().put("deviceId", deviceId).put("registrationId", registrationId).put("fcmToken", token);
            try (java.io.OutputStream out = connection.getOutputStream()) { out.write(body.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8)); }
            connection.getResponseCode();
        } catch (Exception ignored) { /* local device binding is already cleared; the server token ages out if offline */ }
        finally { if (connection != null) connection.disconnect(); }
    }
}
