package kw.edu.academicos.app;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The deadline card's rules on Android, with no Android classes so a plain JVM test runs them. Mirrors the iPhone's
 * AcademicLiveBuild and the server's liveMoment: a time with a zone is taken as it is; a date alone, or a time with no zone, falls
 * at the end of that day in the person's own zone. Nothing here sees a title, a course, a name or a grade: the page sends only
 * the date, the kind, whether it was handed in and the project id.
 */
final class AcademicLiveLogic {
    static final long WINDOW_MS = 7L * 3600_000L;
    static final long LOOKAHEAD_MS = 7L * 24 * 3600_000L;
    static final long LINGER_MS = 15L * 60_000L;

    private AcademicLiveLogic() {}

    /** One upcoming entry as the page's dashboard lists it, minus its title. */
    static final class Item {
        final String date, type, kind, projectId;
        final boolean received;
        Item(String date, String type, String kind, boolean received, String projectId) {
            this.date = date; this.type = type; this.kind = knownKind(kind); this.received = received; this.projectId = projectId;
        }
    }

    static final class State {
        final long dueMs;
        final boolean hasTime, received;
        final int others;
        final String kind, explicitKey, moment;
        final int done, total;
        State(long dueMs, boolean hasTime, int others, String kind, boolean received) { this(dueMs, hasTime, others, kind, received, null, null, -1, -1); }
        State(long dueMs, boolean hasTime, int others, String kind, boolean received, String explicitKey) { this(dueMs, hasTime, others, kind, received, explicitKey, null, -1, -1); }
        State(long dueMs, boolean hasTime, int others, String kind, boolean received, String explicitKey, String moment, int done, int total) {
            this.dueMs = dueMs; this.hasTime = hasTime; this.others = others; this.kind = kind; this.received = received;
            this.explicitKey = explicitKey; this.moment = "teach".equals(moment) ? "teach" : "deadline"; this.done = done; this.total = total;
        }
        /** The key the card follows (whole seconds, like the server's moment key). */
        String key() { return explicitKey == null ? Long.toString(dueMs / 1000) : explicitKey; }
    }

    static String knownKind(String raw) {
        return "assignment".equals(raw) || "project".equals(raw) || "defense".equals(raw) ? raw : null;
    }

    private static final Pattern ZONED = Pattern.compile("^(\\d{4})-(\\d{2})-(\\d{2})[T ](\\d{2}):(\\d{2})(?::(\\d{2}))?(?:\\.\\d+)?(Z|z|[+-]\\d{2}:?\\d{2})$");
    private static final Pattern DAY = Pattern.compile("^(\\d{4})-(\\d{2})-(\\d{2})");

    /** Days since 1970-01-01 of a civil date (Howard Hinnant's algorithm), or Long.MIN_VALUE when it is not a real date. */
    private static long days(int y, int m, int d) {
        if (m < 1 || m > 12 || d < 1) return Long.MIN_VALUE;
        int[] len = {31, (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
        if (d > len[m - 1]) return Long.MIN_VALUE;
        long yy = m <= 2 ? y - 1 : y;
        long era = (yy >= 0 ? yy : yy - 399) / 400;
        long yoe = yy - era * 400;
        long doy = (153L * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
        long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }

    /** {dueMs, hasTime(0/1)} or null. `offsetSeconds` is the person's zone, east of UTC. */
    static long[] moment(String raw, int offsetSeconds) {
        if (raw == null) return null;
        String s = raw.trim();
        if (s.length() < 10) return null;
        Matcher z = ZONED.matcher(s);
        if (s.length() > 10 && z.matches()) {
            long day = days(Integer.parseInt(z.group(1)), Integer.parseInt(z.group(2)), Integer.parseInt(z.group(3)));
            if (day != Long.MIN_VALUE) {
                long local = day * 86400L + Integer.parseInt(z.group(4)) * 3600L + Integer.parseInt(z.group(5)) * 60L
                        + (z.group(6) == null ? 0 : Integer.parseInt(z.group(6)));
                String zone = z.group(7);
                long off = 0;
                if (!zone.equalsIgnoreCase("Z")) {
                    String digits = zone.substring(1).replace(":", "");
                    off = (Integer.parseInt(digits.substring(0, 2)) * 3600L + Integer.parseInt(digits.substring(2)) * 60L) * (zone.charAt(0) == '-' ? -1 : 1);
                }
                return new long[] {(local - off) * 1000, 1};
            }
        }
        Matcher d = DAY.matcher(s);
        if (!d.find()) return null;
        long day = days(Integer.parseInt(d.group(1)), Integer.parseInt(d.group(2)), Integer.parseInt(d.group(3)));
        if (day == Long.MIN_VALUE) return null;
        int off = Math.max(-14 * 3600, Math.min(14 * 3600, offsetSeconds));
        return new long[] {(day * 86400L + 86400L - 1 - off) * 1000, 0};
    }

    private static final class Entry {
        long dueMs; boolean hasTime, received; String kind;
    }

    private static List<Entry> entries(List<Item> items, int offsetSeconds) {
        Set<String> handedIn = new HashSet<>();
        for (Item i : items) if (i.received && i.projectId != null) handedIn.add(i.projectId);
        List<Entry> out = new ArrayList<>();
        for (int n = 0; n < Math.min(items.size(), 60); n++) {
            Item i = items.get(n);
            boolean milestone = "milestone".equals(i.type);
            if (milestone && i.projectId != null && handedIn.contains(i.projectId)) continue;
            long[] m = moment(i.date, offsetSeconds);
            if (m == null) continue;
            Entry e = new Entry();
            e.dueMs = m[0]; e.hasTime = m[1] == 1; e.kind = milestone ? null : i.kind; e.received = i.received;
            out.add(e);
        }
        Collections.sort(out, new Comparator<Entry>() {
            @Override public int compare(Entry a, Entry b) { return Long.compare(a.dueMs, b.dueMs); }
        });
        return out;
    }

    /** The card to show now: the nearest deadline inside the seven-hour window, or null (then any card is removed). */
    static State state(List<Item> items, long nowMs, int offsetSeconds) {
        List<Entry> ahead = new ArrayList<>();
        for (Entry e : entries(items, offsetSeconds)) if (!e.received && e.dueMs > nowMs) ahead.add(e);
        if (ahead.isEmpty() || ahead.get(0).dueMs - nowMs > WINDOW_MS) return null;
        int others = 0;
        for (int i = 1; i < ahead.size(); i++) if (ahead.get(i).dueMs - nowMs <= LOOKAHEAD_MS) others++;
        Entry first = ahead.get(0);
        return new State(first.dueMs, first.hasTime, others, first.kind, false);
    }

    /** A deadline the person handed in and that is still ahead: the card says «received» for a while. */
    static State received(List<Item> items, long nowMs, int offsetSeconds) {
        for (Entry e : entries(items, offsetSeconds)) if (e.received && e.dueMs > nowMs) return new State(e.dueMs, e.hasTime, 0, e.kind, true);
        return null;
    }

    static String title(State s, boolean arabic) {
        if (s.received) return arabic ? "تم الاستلام" : "Received";
        if ("teach".equals(s.moment)) return arabic ? "موعد تسليم طلابك" : "Your students' deadline";
        if ("assignment".equals(s.kind)) return arabic ? "واجب" : "Assignment";
        if ("project".equals(s.kind)) return arabic ? "مشروع" : "Project";
        if ("defense".equals(s.kind)) return arabic ? "مناقشة" : "Defense";
        return arabic ? "موعد تسليم" : "Deadline";
    }

    static String detail(State s, boolean arabic) {
        if ("teach".equals(s.moment) && s.done >= 0) {
            if (s.total >= 0) return arabic ? "سلّم " + s.done + " من " + s.total : s.done + " of " + s.total + " submitted";
            return arabic ? "سلّم " + s.done + " طالبًا" : s.done + " submitted";
        }
        return others(s.others, arabic);
    }

    static String others(int n, boolean arabic) {
        if (n <= 0) return "";
        if (arabic) {
            if (n == 1) return "وموعد آخر هذا الأسبوع";
            if (n == 2) return "وموعدان آخران هذا الأسبوع";
            if (n <= 10) return "و" + n + " مواعيد أخرى هذا الأسبوع";
            return "و" + n + " موعدًا آخر هذا الأسبوع";
        }
        return n == 1 ? "1 more this week" : n + " more this week";
    }
}
