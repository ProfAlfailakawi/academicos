package kw.edu.academicos.app;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.HashMap;
import java.util.Map;
import java.security.MessageDigest;
import java.nio.charset.StandardCharsets;
import kw.edu.livekit.LiveFcm;
import org.junit.Test;

public class AcademicLiveLogicTest {
    private static final int KUWAIT = 3 * 3600;
    private static final long NOW = 1796558400000L;   // 2026-12-06T12:00:00Z

    private static AcademicLiveLogic.Item item(String date, String type, String kind, boolean received, String project) {
        return new AcademicLiveLogic.Item(date, type, kind, received, project);
    }

    @Test public void aDateAloneFallsAtTheEndOfThatDayInThePersonsZone() {
        long[] m = AcademicLiveLogic.moment("2026-12-06", KUWAIT);
        assertNotNull(m);
        assertEquals(0, m[1]);
        assertEquals(1796590799000L, m[0]);   // 2026-12-06T20:59:59Z = 23:59:59 in Kuwait
    }

    @Test public void aZonelessTimeIsADateAloneLikeTheServerAndThePhoneReadIt() {
        long[] m = AcademicLiveLogic.moment("2026-12-06T18:00:00", KUWAIT);
        assertEquals(0, m[1]);
        assertEquals(1796590799000L, m[0]);
    }

    @Test public void aTimeWithAZoneIsTakenAsItIs() {
        assertEquals(1796565600000L, AcademicLiveLogic.moment("2026-12-06T14:00:00.000Z", KUWAIT)[0]);
        assertEquals(1, AcademicLiveLogic.moment("2026-12-06T14:00:00.000Z", KUWAIT)[1]);
        assertEquals(1796565600000L, AcademicLiveLogic.moment("2026-12-06T17:00:00+03:00", 0)[0]);
        assertNull(AcademicLiveLogic.moment("soon", 0));
        assertNull(AcademicLiveLogic.moment("2026-13-45", 0));
        assertNull(AcademicLiveLogic.moment("2026-02-30", 0));
    }

    @Test public void startsOnlyInsideTheWindowAndCountsTheRestOfTheWeek() {
        List<AcademicLiveLogic.Item> items = Arrays.asList(
                item("2026-12-06T14:00:00.000Z", "deadline", "defense", false, "p"),
                item("2026-12-08", "deadline", null, false, "q"),
                item("2027-03-01", "deadline", null, false, "r"));
        AcademicLiveLogic.State s = AcademicLiveLogic.state(items, NOW, KUWAIT);
        assertNotNull(s);
        assertEquals("defense", s.kind);
        assertEquals(1, s.others);
        assertTrue(s.hasTime);
        assertNull(AcademicLiveLogic.state(Arrays.asList(item("2026-12-09", "deadline", null, false, "q")), NOW, KUWAIT));
        assertNull(AcademicLiveLogic.state(new ArrayList<AcademicLiveLogic.Item>(), NOW, KUWAIT));
    }

    @Test public void aKindThatIsNotOneOfTheThreeNeverReachesTheCard() {
        AcademicLiveLogic.State s = AcademicLiveLogic.state(Arrays.asList(
                item("2026-12-06T14:00:00.000Z", "deadline", "<b>سري</b>", false, "p")), NOW, KUWAIT);
        assertNull(s.kind);
        assertEquals("موعد تسليم", AcademicLiveLogic.title(s, true));
        assertEquals("Deadline", AcademicLiveLogic.title(s, false));
    }

    @Test public void handedInSaysReceivedAndItsMilestonesStaySilent() {
        List<AcademicLiveLogic.Item> items = Arrays.asList(
                item("2026-12-06T14:00:00.000Z", "deadline", "project", true, "p"),
                item("2026-12-06T13:00:00.000Z", "milestone", null, false, "p"));
        assertNull(AcademicLiveLogic.state(items, NOW, KUWAIT));
        AcademicLiveLogic.State r = AcademicLiveLogic.received(items, NOW, KUWAIT);
        assertNotNull(r);
        assertTrue(r.received);
        assertEquals("تم الاستلام", AcademicLiveLogic.title(r, true));
        assertEquals("Received", AcademicLiveLogic.title(r, false));
        assertFalse(AcademicLiveLogic.title(r, true).isEmpty());
    }

    @Test public void aPassedDeadlineEndsTheCard() {
        assertNull(AcademicLiveLogic.state(Arrays.asList(item("2026-12-06T11:00:00.000Z", "deadline", null, false, "p")), NOW, KUWAIT));
    }

    @Test public void theKeyMatchesTheServersWholeSecondKey() {
        AcademicLiveLogic.State s = AcademicLiveLogic.state(Arrays.asList(item("2026-12-06T14:00:00.000Z", "deadline", null, false, "p")), NOW, KUWAIT);
        assertEquals("1796565600", s.key());
    }

    @Test public void theWordsForTheRestOfTheWeek() {
        assertEquals("", AcademicLiveLogic.others(0, true));
        assertEquals("وموعد آخر هذا الأسبوع", AcademicLiveLogic.others(1, true));
        assertEquals("و3 مواعيد أخرى هذا الأسبوع", AcademicLiveLogic.others(3, true));
        assertEquals("2 more this week", AcademicLiveLogic.others(2, false));
    }

    @Test public void serverStartedInstructorCardUsesOnlyCountsAndTheStableMomentKey() {
        AcademicLiveLogic.State s = new AcademicLiveLogic.State(1796565600000L, true, 1, null, false,
                "t1796565600", "teach", 12, 40);
        assertEquals("t1796565600", s.key());
        assertEquals("موعد تسليم طلابك", AcademicLiveLogic.title(s, true));
        assertEquals("Your students' deadline", AcademicLiveLogic.title(s, false));
        assertEquals("سلّم 12 من 40", AcademicLiveLogic.detail(s, true));
        assertEquals("12 of 40 submitted", AcademicLiveLogic.detail(s, false));
    }

    @Test public void remoteFcmRequiresTheCurrentDeviceKeyAndAWellFormedUnexpiredEvent() throws Exception {
        String key = "0123456789abcdef0123456789abcdef";
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(key.getBytes(StandardCharsets.UTF_8));
        StringBuilder hash = new StringBuilder(); for (byte b : digest) hash.append(String.format(java.util.Locale.ROOT, "%02x", b));
        Map<String, String> data = new HashMap<>();
        data.put("liveVersion", "1"); data.put("liveAction", "start"); data.put("liveKind", "academic");
        data.put("liveKey", "t1796565600"); data.put("liveExpiresAt", Long.toString(NOW + 3600000)); data.put("liveDeviceKeyHash", hash.toString());
        assertTrue(AcademicLiveFcmBinding.isBoundToDeviceKey(data, key));
        assertFalse(AcademicLiveFcmBinding.isBoundToDeviceKey(data, "fedcba9876543210fedcba9876543210"));
        assertNotNull(LiveFcm.parse(data, NOW));
        data.put("liveExpiresAt", Long.toString(NOW - 1));
        assertNull(LiveFcm.parse(data, NOW));
        data.put("liveAction", "notify-user");
        assertNull(LiveFcm.parse(data, NOW));
    }
}
