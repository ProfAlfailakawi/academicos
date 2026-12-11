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
        AcademicLiveNotifier.clear(getContext());
        call.resolve();
    }
}
