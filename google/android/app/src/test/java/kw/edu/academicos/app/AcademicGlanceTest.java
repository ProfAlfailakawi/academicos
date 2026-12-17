package kw.edu.academicos.app;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import java.util.TimeZone;
import org.json.JSONObject;
import org.junit.Test;

public class AcademicGlanceTest {
    private static final TimeZone KUWAIT = TimeZone.getTimeZone("GMT+03:00");
    /** 2027-01-10 11:00 in Kuwait. */
    private static final long NOW = 1799568000000L;
    private static final long S = NOW / 1000;

    private static AcademicGlance reading() throws Exception {
        return AcademicGlance.parse(new JSONObject("{\"english\":false,\"role\":\"student\",\"teach\":[],\"projects\":["
            + "{\"id\":\"a\",\"kind\":\"project\",\"received\":false,\"stations\":[{\"at\":" + (S - 86400) + ",\"time\":false,\"final\":false},"
            + "{\"at\":" + (S + 3 * 86400) + ",\"time\":true,\"final\":true}]}]}"));
    }

    @Test public void readsTheNearestMoment() throws Exception {
        AcademicGlance g = reading();
        AcademicGlance.Next next = g.next(NOW);
        assertEquals("تسليم مشروع", AcademicGlance.kind(next, false));
        assertEquals(3, AcademicGlance.days(next.station.at, NOW, KUWAIT));
        assertEquals("13/1 · 11:00", AcademicGlance.date(next.station, KUWAIT));
        assertEquals("مضى 1 · بقي 1", AcademicGlance.path(g.soonest(NOW), NOW, false));
        assertNull(g.next(NOW + 4 * 86_400_000L));
    }

    @Test public void movesOnlyForward() throws Exception {
        for (long at : AcademicGlance.moments(reading(), NOW, KUWAIT)) assertTrue(at > NOW);
        assertNull(AcademicGlance.parse(new JSONObject()));
    }
}
