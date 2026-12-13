package kw.edu.academicos.app;

import android.Manifest;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Notification;
import android.graphics.Color;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;

/**
 * The deadline card on Android: one ongoing notification with a counting-down chronometer, started by the page when a deadline
 * falls inside the next seven hours and gone at the deadline. It carries the kind and a count, never a title, a name or a grade,
 * and makes no sound. Android has no push-to-start for a notification this way, so the card follows the page (the app has to
 * have loaded the dashboard); it is not started from the server while the app is closed.
 */
final class AcademicLiveNotifier {
    static final String CHANNEL = "academic_live_deadline";
    static final int ID = 7101;
    private static final String PREFS = "academic.live", HIDDEN = "hiddenDue", RECEIVED = "receivedShown";

    private AcademicLiveNotifier() {}

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE); }

    static boolean canPost(Context c) {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false;
        return NotificationManagerCompat.from(c).areNotificationsEnabled();
    }

    private static void channel(Context c) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        if (nm.getNotificationChannel(CHANNEL) != null) return;
        NotificationChannel ch = new NotificationChannel(CHANNEL, "مواعيد التسليم", NotificationManager.IMPORTANCE_LOW);
        ch.setSound(null, null);
        ch.enableVibration(false);
        ch.setShowBadge(false);
        nm.createNotificationChannel(ch);
    }

    /** The permission is asked once; a refusal is respected until the person turns notifications on in Settings. */
    static boolean asked(Context c) { return prefs(c).getBoolean("asked", false); }
    static void markAsked(Context c) { prefs(c).edit().putBoolean("asked", true).apply(); }

    static void cancel(Context c) { NotificationManagerCompat.from(c).cancel(ID); }

    /** Another person or signed out: nothing of the last one stays. */
    static void clear(Context c) {
        cancel(c);
        boolean asked = asked(c);
        prefs(c).edit().clear().putBoolean("asked", asked).apply();
    }

    static void hide(Context c, String due) {
        if (due != null) prefs(c).edit().putString(HIDDEN, due).apply();
        cancel(c);
    }

    /** Shows, updates or removes the card for `state` (null: none). Returns false when the permission is missing. */
    static boolean apply(Context c, AcademicLiveLogic.State state, boolean arabic, long nowMs) {
        SharedPreferences p = prefs(c);
        if (state == null) { cancel(c); return true; }
        if (!state.received && state.key().equals(p.getString(HIDDEN, null))) { cancel(c); return true; }
        if (state.received && state.key().equals(p.getString(RECEIVED, null))) return true;   // said once, then left to go
        if (!canPost(c)) return false;
        channel(c);
        Intent hideIntent = new Intent(c, AcademicLiveHideReceiver.class).putExtra("due", state.key());
        PendingIntent hide = PendingIntent.getBroadcast(c, 0, hideIntent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        PendingIntent tap = open == null ? null : PendingIntent.getActivity(c, 1, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification publicVersion = new NotificationCompat.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_deadline)
                .setContentTitle("AcademicOS")
                .setContentText(arabic ? "لديك تحديث" : "You have an update")
                .build();
        NotificationCompat.Builder b = new NotificationCompat.Builder(c, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_deadline)
                .setContentTitle(AcademicLiveLogic.title(state, arabic))
                .setOngoing(!state.received)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(publicVersion)
                .setColor(Color.rgb(35, 52, 107))
                .setContentIntent(tap);
        if (state.received) {
            p.edit().putString(RECEIVED, state.key()).apply();
            b.setTimeoutAfter(AcademicLiveLogic.LINGER_MS);
        } else {
            String more = AcademicLiveLogic.others(state.others, arabic);
            String detail = AcademicLiveLogic.detail(state, arabic);
            if (!detail.isEmpty()) b.setContentText(detail);
            else if (!more.isEmpty()) b.setContentText(more);
            b.setShowWhen(true).setWhen(state.dueMs).setUsesChronometer(true).setChronometerCountDown(true)
                    .setTimeoutAfter(Math.max(1000, state.dueMs - nowMs))
                    .addAction(0, arabic ? "إخفاء" : "Hide", hide);
        }
        // Checked here as well as in canPost(): the permission may be withdrawn between the two.
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false;
        try {
            NotificationManagerCompat.from(c).notify(ID, b.build());
        } catch (SecurityException e) {
            return false;
        }
        return true;
    }
}
