package kw.edu.academicos.app;

import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.view.View;
import android.widget.RemoteViews;
import java.util.Locale;
import java.util.TimeZone;
import kw.edu.glancekit.GlanceApp;
import kw.edu.glancekit.GlanceLimits;
import kw.edu.glancekit.GlanceState;
import kw.edu.glancekit.GlanceWidgetProvider;
import org.json.JSONObject;

/** This app's half of GlanceKit: a quiet research plan. A tap only opens the app. */
public final class AcademicGlanceApp implements GlanceApp {
    private static final int WIDE_DP = 220;

    @Override public String baseUrl() { return "https://" + MainActivity.APP_LINK_HOST; }
    @Override public String apiPath() { return "/api/widget"; }
    @Override public GlanceLimits limits() { return new GlanceLimits(12 * 60, 48 * 60); }
    @Override public boolean isActive(JSONObject reading) {
        AcademicGlance glance = AcademicGlance.parse(reading);
        return glance != null && !glance.empty();
    }
    @Override public long[] moments(JSONObject reading, long now) {
        return AcademicGlance.moments(AcademicGlance.parse(reading), now, TimeZone.getDefault());
    }

    @Override
    @SuppressWarnings("unchecked")
    public Class<? extends GlanceWidgetProvider>[] providers() {
        return new Class[] {AcademicNowWidget.class, AcademicPathWidget.class};
    }

    @Override
    public RemoteViews render(Context context, Class<? extends GlanceWidgetProvider> provider, int widthDp, int heightDp, GlanceState state) {
        AcademicGlance glance = AcademicGlance.parse(state.reading);
        boolean english = glance != null ? glance.english : !"ar".equals(Locale.getDefault().getLanguage());
        String open = AcademicGlance.say("افتح التطبيق لتظهر مواعيدك", "Open the app to see your deadlines", english);
        if (state.locked || state.kind == GlanceState.Kind.SIGNED_OUT) return quiet(context, english, "AcademicOS", open);
        if (state.kind == GlanceState.Kind.EXPIRED) {
            return quiet(context, english, "AcademicOS", AcademicGlance.say("مضى وقت على آخر تحديث. افتح التطبيق.", "Out of date. Open the app.", english));
        }
        if (glance == null) return quiet(context, english, "AcademicOS", open);
        long now = System.currentTimeMillis();
        boolean old = state.kind == GlanceState.Kind.OLD;
        boolean wide = widthDp >= WIDE_DP;
        TimeZone zone = TimeZone.getDefault();
        String stale = old ? AcademicGlance.stale(state.checkedAt, now, english, zone) : "";

        if (provider == AcademicPathWidget.class) {
            AcademicGlance.Project project = glance.soonest(now);
            if (project == null || project.stations.isEmpty()) {
                return quiet(context, english, AcademicGlance.say("مسار المشروع", "Project path", english), AcademicGlance.nothing(glance));
            }
            RemoteViews views = base(context, R.layout.widget_academic_path, english);
            String title = AcademicGlance.say("مسار المشروع", "Project path", english);
            String line = AcademicGlance.path(project, now, english);
            AcademicGlance.Station due = project.stations.get(project.stations.size() - 1);
            String date = AcademicGlance.say("النهائي ", "Final ", english) + AcademicGlance.date(due, zone);
            views.setTextViewText(R.id.gw_title, title);
            views.setImageViewBitmap(R.id.gw_track, AcademicArt.track(context, AcademicGlance.window(project.stations, now),
                project.received, now, !english, widthDp));
            views.setTextViewText(R.id.gw_words, line);
            views.setTextViewText(R.id.gw_when, old ? stale : date);
            views.setContentDescription(android.R.id.background, title + ", " + line + ", " + date + (old ? ", " + stale : ""));
            return views;
        }

        AcademicGlance.Next next = glance.next(now);
        if (next == null) return quiet(context, english, "AcademicOS", AcademicGlance.nothing(glance));
        int days = AcademicGlance.days(next.station.at, now, zone);
        RemoteViews views = base(context, wide ? R.layout.widget_academic_now_wide : R.layout.widget_academic_now, english);
        String kind = AcademicGlance.kind(next, english);
        String when = AcademicGlance.when(next.station.at, now, english, zone);
        String date = AcademicGlance.date(next.station, zone);
        views.setImageViewBitmap(R.id.gw_seal, AcademicArt.seal(context, days, AcademicGlance.unit(days, english)));
        views.setTextViewText(R.id.gw_title, kind);
        views.setTextViewText(R.id.gw_when, wide ? when + " · " + date : date);
        views.setTextViewText(R.id.gw_time, stale);
        views.setViewVisibility(R.id.gw_time, old ? View.VISIBLE : View.GONE);
        views.setContentDescription(android.R.id.background, kind + ", " + when + ", " + date + (old ? ", " + stale : ""));
        return views;
    }

    private static RemoteViews base(Context context, int layout, boolean english) {
        RemoteViews views = new RemoteViews(context.getPackageName(), layout);
        views.setInt(android.R.id.background, "setLayoutDirection", english ? View.LAYOUT_DIRECTION_LTR : View.LAYOUT_DIRECTION_RTL);
        views.setOnClickPendingIntent(android.R.id.background, open(context));
        return views;
    }

    private static RemoteViews quiet(Context context, boolean english, String title, String line) {
        RemoteViews views = base(context, R.layout.widget_academic_quiet, english);
        views.setTextViewText(R.id.gw_title, title);
        views.setTextViewText(R.id.gw_words, line);
        return views;
    }

    /** Just the app. Nothing is changed by a tap. */
    private static PendingIntent open(Context context) {
        Intent intent = new Intent(context, MainActivity.class).setAction(Intent.ACTION_MAIN);
        return PendingIntent.getActivity(context, 40, intent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }
}
