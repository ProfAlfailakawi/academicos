package kw.edu.academicos.app;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.GregorianCalendar;
import java.util.List;
import java.util.Locale;
import java.util.TimeZone;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * The widgets' reading, as src/server/academic-widget.ts sends it: opaque project ids, the kind of submission, «received» and
 * recorded moments. Rules and words follow apple/ios/App/Shared/AcademicGlance.swift. No Android types, so unit tests run it.
 */
final class AcademicGlance {
    static final class Station {
        /** Milliseconds. */
        long at;
        boolean time, last;
    }

    static final class Project {
        String kind = "";
        boolean received;
        final List<Station> stations = new ArrayList<>();
    }

    static final class Next {
        final Station station;
        final String kind;
        final boolean teach;

        Next(Station station, String kind, boolean teach) {
            this.station = station;
            this.kind = kind;
            this.teach = teach;
        }
    }

    boolean english, teacher;
    final List<Project> projects = new ArrayList<>();
    final List<Station> teach = new ArrayList<>();

    /** Null when there is no reading at all. */
    static AcademicGlance parse(JSONObject json) {
        JSONArray list = json == null ? null : json.optJSONArray("projects");
        if (list == null) return null;
        AcademicGlance glance = new AcademicGlance();
        glance.english = json.optBoolean("english");
        glance.teacher = "teacher".equals(json.optString("role"));
        for (int i = 0; i < list.length() && i < 8; i++) {
            JSONObject o = list.optJSONObject(i);
            if (o == null) continue;
            Project project = new Project();
            project.kind = o.optString("kind");
            project.received = o.optBoolean("received");
            stations(o.optJSONArray("stations"), project.stations);
            glance.projects.add(project);
        }
        stations(json.optJSONArray("teach"), glance.teach);
        return glance;
    }

    private static void stations(JSONArray list, List<Station> into) {
        for (int i = 0; list != null && i < list.length() && i < 12; i++) {
            JSONObject o = list.optJSONObject(i);
            if (o == null) continue;
            Station station = new Station();
            station.at = o.optLong("at") * 1000;
            station.time = o.optBoolean("time");
            station.last = o.optBoolean("final");
            into.add(station);
        }
    }

    boolean empty() {
        return projects.isEmpty() && teach.isEmpty();
    }

    /** The nearest moment still ahead: an own project not yet handed in, or a students' deadline. */
    Next next(long now) {
        Next best = null;
        for (Project p : projects) {
            if (p.received) continue;
            for (Station s : p.stations) if (s.at > now && (best == null || s.at < best.station.at)) best = new Next(s, p.kind, false);
        }
        for (Station s : teach) if (s.at > now && (best == null || s.at < best.station.at)) best = new Next(s, "", true);
        return best;
    }

    /** The project with the nearest moment, else the first one. */
    Project soonest(long now) {
        Project best = null;
        long at = Long.MAX_VALUE;
        for (Project p : projects) {
            if (p.received) continue;
            for (Station s : p.stations) {
                if (s.at > now && s.at < at) {
                    at = s.at;
                    best = p;
                }
            }
        }
        return best != null ? best : projects.isEmpty() ? null : projects.get(0);
    }

    /** At most five around the next one; the last station is always among them. */
    static List<Station> window(List<Station> all, long now) {
        if (all.size() <= 5) return all;
        int next = all.size() - 1;
        for (int i = 0; i < all.size(); i++) {
            if (all.get(i).at > now) {
                next = i;
                break;
            }
        }
        int start = Math.max(0, Math.min(next - 2, all.size() - 5));
        List<Station> out = new ArrayList<>(all.subList(start, start + 5));
        out.set(4, all.get(all.size() - 1));
        return out;
    }

    private static Calendar calendar(long ms, TimeZone zone) {
        Calendar calendar = new GregorianCalendar(zone, Locale.ROOT);
        calendar.setTimeInMillis(ms);
        return calendar;
    }

    private static long day(long ms, TimeZone zone) {
        return Math.floorDiv(ms + zone.getOffset(ms), 86_400_000L);
    }

    static int days(long to, long from, TimeZone zone) {
        return (int) Math.max(0, day(to, zone) - day(from, zone));
    }

    static long nextMidnight(long now, TimeZone zone) {
        Calendar c = calendar(now, zone);
        c.set(Calendar.HOUR_OF_DAY, 0);
        c.set(Calendar.MINUTE, 0);
        c.set(Calendar.SECOND, 0);
        c.set(Calendar.MILLISECOND, 0);
        c.add(Calendar.DATE, 1);
        return c.getTimeInMillis();
    }

    static String say(String ar, String en, boolean english) {
        return english ? en : ar;
    }

    static String when(long at, long now, boolean english, TimeZone zone) {
        int n = days(at, now, zone);
        if (english) return n == 0 ? "Today" : n == 1 ? "Tomorrow" : "In " + n + " days";
        return n == 0 ? "اليوم" : n == 1 ? "غدًا" : n == 2 ? "بعد يومين" : n <= 10 ? "بعد " + n + " أيام" : "بعد " + n + " يومًا";
    }

    static String unit(int n, boolean english) {
        if (n == 0) return say("اليوم", "today", english);
        if (english) return n == 1 ? "day" : "days";
        return n == 1 ? "يوم" : n == 2 ? "يومان" : n <= 10 ? "أيام" : "يومًا";
    }

    private static String clock(Calendar c) {
        int minute = c.get(Calendar.MINUTE);
        return c.get(Calendar.HOUR_OF_DAY) + ":" + (minute < 10 ? "0" : "") + minute;
    }

    private static String dayMonth(Calendar c) {
        return c.get(Calendar.DAY_OF_MONTH) + "/" + (c.get(Calendar.MONTH) + 1);
    }

    /** A fixed moment, so a widget drawn once never goes wrong with time. */
    static String date(Station s, TimeZone zone) {
        Calendar c = calendar(s.at, zone);
        return dayMonth(c) + (s.time ? " · " + clock(c) : "");
    }

    static String stale(long at, long now, boolean english, TimeZone zone) {
        Calendar c = calendar(at, zone);
        return say("آخر تحديث ", "Updated ", english) + (day(at, zone) == day(now, zone) ? clock(c) : dayMonth(c) + " · " + clock(c));
    }

    static String kind(Next m, boolean english) {
        if (m.teach) return say("تسليم طلابك", "Your students' deadline", english);
        if (!m.station.last) return say("مرحلة في المشروع", "Project stage", english);
        switch (m.kind) {
            case "assignment": return say("تسليم واجب", "Assignment due", english);
            case "project": return say("تسليم مشروع", "Project due", english);
            case "defense": return say("مناقشة", "Defense", english);
            default: return say("التسليم النهائي", "Final deadline", english);
        }
    }

    static String path(Project p, long now, boolean english) {
        if (p.received) return say("تم استلام تسليمك", "Your submission is in", english);
        int passed = 0;
        for (Station s : p.stations) if (s.at <= now) passed++;
        int left = p.stations.size() - passed;
        if (left == 0) return say("مضى الموعد النهائي", "The final date has passed", english);
        return english ? passed + " passed · " + left + " ahead" : "مضى " + passed + " · بقي " + left;
    }

    static String nothing(AcademicGlance g) {
        return g.teacher ? say("لا مواعيد لطلابك خلال 7 أيام", "No student deadlines in 7 days", g.english)
            : say("لا مواعيد قادمة", "No deadlines ahead", g.english);
    }

    /** The instants after {@code now} at which the words change by the clock alone. */
    static long[] moments(AcademicGlance glance, long now, TimeZone zone) {
        List<Long> all = new ArrayList<>();
        all.add(nextMidnight(now, zone));
        if (glance != null) {
            for (Project p : glance.projects) for (Station s : p.stations) all.add(s.at);
            for (Station s : glance.teach) all.add(s.at);
        }
        return all.stream().filter(at -> at > now).mapToLong(Long::longValue).toArray();
    }
}
