import test from "node:test";
import assert from "node:assert/strict";
import express from "express";
import { createDemoFirestore } from "../src/server/demoFirestore";
import {
  APPLE_EPOCH_S, LIVE_LINGER_S, liveActivityAps, liveMoments, liveState, momentKey, nearAlertDue, nearAlertText, nextWakes, pickStart,
  planLive, teachKey, teachMoments, waitingBehind, type LiveTeaching, type Moment,
} from "../src/server/academic-live";
import { calmFromStored, hasCalmFields, inQuietHours, kindOff, parseCalm, soundAllowed } from "../src/server/academic-live-calm";
import { createAcademicLive, LIVE_COLLECTIONS, MIN_UPDATE_GAP_MS } from "../src/server/academic-live-service";
import { registerAcademicLiveOpenRoutes } from "../src/server/routes/academic-live";

/*
 * The calm charter on AcademicOS's cards (phase 9): two kinds (a student's deadline, an instructor's assignment), one card per
 * person, one decisive alert (an hour left on a deadline with a stated time) told exactly once, the person's own switches
 * honoured by the SERVER, counts and fixed phrases only. In-memory store, fake APNs, no real send.
 */

const H = 3600_000;
const KUWAIT = 3 * 3600;
const NOW = Date.parse("2026-12-06T12:00:00Z");
const TOKEN = "a".repeat(64), TOKEN2 = "b".repeat(64), TOKEN3 = "c".repeat(64);
const SECRET = "asg-SECRET-title-9";
const U = { userId: "u1", tenantId: "t1" };

const project = (over: Record<string, unknown> = {}) => ({ id: "p1", status: "active", deadlines: { final: "2026-12-06T14:00:00.000Z", milestones: [] }, ...over });
const assignment = (over: Partial<LiveTeaching> = {}): LiveTeaching => ({ assignmentId: SECRET, courseId: "c1", deadline: "2026-12-06T15:00:00.000Z", groupMode: "individual", ...over });

function harness(opts: { projects?: any[]; teaching?: LiveTeaching[]; counts?: { delivered: number; enrolled: number }; now?: { at: number }; db?: any } = {}) {
  const db = opts.db ?? createDemoFirestore();
  const clock = opts.now ?? { at: NOW };
  const pushes: { token: string; aps: any; priority?: number }[] = [];
  const booked: { name: string; at: number }[] = [];
  const state = { projects: opts.projects ?? [project()], submissions: [] as any[], teaching: opts.teaching ?? [], counts: opts.counts ?? { delivered: 12, enrolled: 40 }, counted: [] as string[], gone: new Set<string>() };
  const make = () => createAcademicLive({
    db: () => db,
    listProjects: async () => state.projects,
    listSubmissions: async () => state.submissions,
    listTeaching: async () => state.teaching,
    countTeaching: async (item: any) => { state.counted.push(item.assignmentId); return state.counts; },
    sender: { configured: () => true, sendLiveActivity: async (token, aps, extra) => { pushes.push({ token, aps, priority: extra?.priority }); return state.gone.has(token) ? { ok: false, gone: true } : { ok: true, gone: false }; } },
    book: async (name, at) => { booked.push({ name, at }); return true; },
    now: () => clock.at,
  });
  return { db, live: make(), restart: make, pushes, booked, state, clock };
}
const reg = (over: Record<string, unknown> = {}) => ({ activityId: "activity-0001", token: TOKEN, deviceId: "device-0001", arabic: true, due: momentKey(Date.parse("2026-12-06T14:00:00Z")), tzOffset: KUWAIT, ...over });
const calmBody = (over: Record<string, unknown> = {}) => ({ quiet: "off", tz: "180", alerts: "1", off: "", ...over });

// MARK: - pure rules

test("calm fields: a window, an offset, the alert switch and the kinds off; anything odd is no choice", () => {
  assert.deepEqual(parseCalm({ quiet: "1320-420", tz: "180", alerts: "0", off: "teach, nonsense,deadline" }),
    { quiet: { start: 1320, end: 420, offset: 180 }, alerts: false, off: ["deadline", "teach"] });
  assert.deepEqual(parseCalm({ quiet: "off", tz: "180", alerts: "1", off: "" }), {});
  assert.deepEqual(parseCalm({ quiet: "1320-1320", tz: "180" }), {}, "an empty window is no window");
  assert.deepEqual(parseCalm({ quiet: "1320-420" }), {}, "no offset: the window cannot be placed, so it is not a choice");
  assert.deepEqual(parseCalm({ quiet: "9999-1", tz: "180" }), {});
  assert.equal(hasCalmFields({}), false); assert.equal(hasCalmFields({ quiet: "off" }), true);
  assert.equal(hasCalmFields(undefined), false);
});

test("quiet hours wrap past midnight in the person's own zone, and take only the sound", () => {
  const calm = parseCalm({ quiet: "1320-420", tz: "180", alerts: "1" });   // 22:00 - 07:00, Kuwait
  const at = (iso: string) => Date.parse(iso);
  assert.equal(inQuietHours(calm, at("2026-12-06T20:00:00Z")), true, "23:00 in Kuwait");
  assert.equal(inQuietHours(calm, at("2026-12-06T02:00:00Z")), true, "05:00 in Kuwait");
  assert.equal(inQuietHours(calm, at("2026-12-06T12:00:00Z")), false, "15:00 in Kuwait");
  assert.equal(soundAllowed(calm, at("2026-12-06T12:00:00Z")), true);
  assert.equal(soundAllowed(calm, at("2026-12-06T20:00:00Z")), false);
  assert.equal(soundAllowed(parseCalm({ alerts: "0" }), at("2026-12-06T12:00:00Z")), false);
  assert.equal(kindOff(parseCalm({ off: "teach" }), "teach"), true);
  assert.equal(kindOff(parseCalm({ off: "teach" }), "deadline"), false);
});

test("instructor moments: the class total only for an individual assignment; never a title or an id on the state", () => {
  const ms = teachMoments([assignment(), assignment({ assignmentId: "g", groupMode: "group", deadline: "2026-12-06T16:00:00Z", delivered: 5, enrolled: 40 }),
    assignment({ assignmentId: "x", deadline: undefined }), assignment({ assignmentId: "y", deadline: "soon" })], KUWAIT);
  assert.equal(ms.length, 2);
  assert.equal(ms[0].key, teachKey(Date.parse("2026-12-06T15:00:00Z")));
  assert.match(ms[0].key, /^t\d{9,11}$/);
  const counted = teachMoments([assignment({ delivered: 12, enrolled: 40 }), assignment({ assignmentId: "g", groupMode: "either", deadline: "2026-12-06T16:00:00Z", delivered: 5, enrolled: 40 }),
    assignment({ assignmentId: "z", deadline: "2026-12-06T17:00:00Z", delivered: 50, enrolled: 40 })], KUWAIT);
  assert.deepEqual([counted[0].done, counted[0].total], [12, 40]);
  assert.deepEqual([counted[1].done, counted[1].total], [5, null], "a group submits once per group: no class total");
  assert.deepEqual([counted[2].done, counted[2].total], [50, 50], "the total never reads smaller than what came in");
  const s = JSON.stringify(liveState(counted[0], 0, true));
  assert.equal(s.includes(SECRET), false);
});

test("deadline moments carry «ready of all» for the project, not titles", () => {
  const ms = liveMoments([project({ deliverables: [{ status: "ready", title: "سري" }, { status: "completed" }, { status: "pending" }, { status: "in_progress" }, {}] })], [], KUWAIT);
  assert.deepEqual([ms[0].done, ms[0].total], [2, 5]);
  assert.equal(JSON.stringify(liveState(ms[0], 0, true)).includes("سري"), false);
  assert.deepEqual([liveMoments([project()], [], KUWAIT)[0].done, liveMoments([project()], [], KUWAIT)[0].total], [null, null]);
});

test("one card for the person: the sooner moment wins, the other is a number; a student's deadline first on a tie", () => {
  const deadline = liveMoments([project()], [], KUWAIT);              // 14:00Z
  const teach = teachMoments([assignment({ delivered: 3, enrolled: 40 })], KUWAIT); // 15:00Z
  const both = [...deadline, ...teach];
  const pick = pickStart(both, NOW)!;
  assert.equal(pick.moment.moment, "deadline"); assert.equal(pick.waiting, 1);
  assert.equal(pickStart(both, NOW, ["deadline"])!.moment.moment, "teach", "a kind switched off is not a candidate");
  assert.equal(pickStart(both, NOW, ["deadline", "teach"]), null);
  const tie = teachMoments([assignment({ deadline: "2026-12-06T14:00:00Z" })], KUWAIT);
  assert.equal(pickStart([...tie, ...deadline], NOW)!.moment.moment, "deadline");
  assert.equal(waitingBehind(both, "deadline", NOW), 1);
  assert.equal(waitingBehind(deadline, "deadline", NOW), 0);
  // A running card follows its own kind and never swaps to the other.
  const plan = planLive(deadline[0].key, both, true, NOW)!;
  assert.equal(plan.state.moment, "deadline"); assert.equal(plan.state.waiting, 1); assert.equal(plan.follows, deadline[0].key);
  const mine = planLive(teach[0].key, both, true, NOW)!;
  assert.equal(mine.state.moment, "teach"); assert.equal(mine.follows, teach[0].key);
});

test("the one decisive moment: an hour left on a deadline with a stated time, never a date-only one, never an instructor's", () => {
  const dl = liveMoments([project()], [], KUWAIT)[0];
  const planAt = (ms: number, m: Moment = dl) => planLive(m.key, [m], true, ms)!;
  assert.equal(nearAlertDue(planAt(dl.dueMs - 3 * H), 0 as never), false);
  assert.equal(nearAlertDue(planAt(dl.dueMs - 3 * H), dl.dueMs - 3 * H), false, "three hours left: not yet");
  assert.equal(nearAlertDue(planAt(dl.dueMs - 3598_000), dl.dueMs - 3598_000), true, "the near wake lands two seconds past the hour mark");
  assert.equal(nearAlertDue(planAt(dl.dueMs - 3350_000), dl.dueMs - 3350_000), true, "a little late is still an hour left");
  for (const left of [50 * 60_000, 40 * 60_000, 5 * 60_000, 2 * 60_000]) {
    assert.equal(nearAlertDue(planAt(dl.dueMs - left), dl.dueMs - left), false, `${left / 60_000} minutes left: «one hour left» would be false, so no alert`);
  }
  assert.equal(nearAlertDue(planAt(dl.dueMs - 30_000), dl.dueMs - 30_000), false, "the last minute is no longer news");
  assert.equal(nearAlertDue(planAt(dl.dueMs - 3598_000, { ...dl, hasTime: false }), dl.dueMs - 3598_000), false);
  const teach = teachMoments([assignment({ delivered: 1, enrolled: 2 })], KUWAIT)[0];
  assert.equal(nearAlertDue(planAt(teach.dueMs - 3598_000, teach), teach.dueMs - 3598_000), false);
  // The words are fixed phrases.
  const text = JSON.stringify([nearAlertText(true, true), nearAlertText(false, false)]);
  assert.match(text, /بقيت ساعة واحدة/); assert.match(text, /One hour left/);
  assert.equal(nearAlertText(true, false).sound, undefined); assert.equal(nearAlertText(true, true).sound, "default");
  // Wakes: one before the deadline for the alert, none for a date-only deadline.
  const wakes = nextWakes([dl], { hasStartToken: true, hasActivity: true }, NOW);
  assert.ok(wakes.some((w) => w.kind === "near" && w.at === Math.ceil((dl.dueMs - H + 2000) / 1000) * 1000));
  assert.equal(nextWakes([{ ...dl, hasTime: false }], { hasStartToken: true, hasActivity: true }, NOW).some((w) => w.kind === "near"), false);
});

test("never 0:00 or a frozen number: a passed moment ends with its own words, and counts ride a stale-date at the moment", () => {
  const m = teachMoments([assignment({ delivered: 7, enrolled: 40 })], KUWAIT)[0];
  const late = planLive(m.key, [m], true, m.dueMs + 60_000)!;
  assert.equal(late.event, "end");
  assert.equal(late.dismissAtS, Math.floor(m.dueMs / 1000) + LIVE_LINGER_S, "gone fifteen minutes after the moment");
  const aps = liveActivityAps("update", planLive(m.key, [m], true, NOW)!.state, { now: NOW });
  assert.equal(aps["stale-date"], m.dueMs / 1000, "stale at the moment: the card shows it is old instead of a number presented as fresh");
});

// MARK: - dispatcher

test("an instructor's card starts by itself with the app closed: counts only, a silent alert key, priority 5", async () => {
  const h = harness({ projects: [], teaching: [assignment()] });
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody() });
  await h.live.reconcileUser("u1");
  const starts = h.pushes.filter((p) => p.aps.event === "start");
  assert.equal(starts.length, 1);
  const aps = starts[0].aps;
  assert.equal(aps["content-state"].moment, "teach");
  assert.deepEqual([aps["content-state"].done, aps["content-state"].total], [12, 40]);
  assert.equal(starts[0].priority, 5);
  assert.deepEqual(aps.attributes, { kind: "teach" }, "the phone keys its one card per kind by this");
  assert.ok(aps.alert && aps.alert.title && aps.alert.body, "the alert key stays on a start");
  assert.equal(aps.alert.sound, undefined, "a quiet start");
  assert.equal(JSON.stringify(h.pushes).includes(SECRET), false, "no assignment id, title or course leaves the server");
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.event === "start").length, 1, "never twice for the same moment");
});

test("a class handing in at once is one update a minute, and the held count is looked at again", async () => {
  const h = harness({ projects: [], teaching: [assignment()] });
  const key = teachKey(Date.parse("2026-12-06T15:00:00Z"));
  await h.live.registerActivity(U, reg({ due: key, deviceId: "device-0002", token: TOKEN2, activityId: "activity-0002" }));
  await h.live.reconcileUser("u1");
  const first = h.pushes.length;
  assert.equal(first, 1); assert.equal(h.pushes[0].priority, 5);
  h.state.counts = { delivered: 13, enrolled: 40 };
  h.clock.at = NOW + 10_000;
  const bookedBefore = h.booked.length;
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.length, first, "ten seconds later: held");
  assert.ok(h.booked.slice(bookedBefore).some((b) => b.name.includes("-check-") && b.at >= NOW + MIN_UPDATE_GAP_MS), "a wake is booked for when the gap has passed");
  h.clock.at = NOW + MIN_UPDATE_GAP_MS + 6000;
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.length, first + 1);
  assert.equal(h.pushes.at(-1)!.aps["content-state"].done, 13);
});

test("the alert: exactly once per device and moment, even after a re-register or a restart; quiet hours take the sound; alerts off sends none", async () => {
  const dueAt = Date.parse("2026-12-06T14:00:00Z");
  const clock = { at: dueAt - 3598_000 };
  const h = harness({ now: clock });
  await h.live.registerActivity(U, reg(calmBody()));
  await h.live.reconcileUser("u1");
  const first = h.pushes.at(-1)!;
  assert.equal(first.priority, 10, "the decisive moment is the one priority 10");
  assert.equal(first.aps.alert.sound, "default");
  assert.match(first.aps.alert.title, /موعد التسليم قريب/);
  assert.equal(h.pushes.filter((p) => p.aps.alert).length, 1);
  // The same card told again (heartbeat), a NEW card for the same device and moment (hide, restart), a fresh instance of the server.
  await h.live.reconcileUser("u1");
  clock.at += 61_000;
  await h.live.registerActivity(U, reg({ ...calmBody(), activityId: "activity-0009", token: TOKEN3 }));
  await h.live.reconcileUser("u1");
  const again = h.restart();
  await again.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.alert).length, 1, "told once");
  assert.equal(h.pushes.filter((p) => p.priority === 10).length, 1, "and priority 10 only that once");
  // A second device of the same person is its own device: it is told once as well.
  await h.live.registerActivity(U, reg({ ...calmBody(), activityId: "activity-0010", token: TOKEN2, deviceId: "device-0002" }));
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.alert).length, 2);

  // Quiet hours 16:00-17:00 in Kuwait; the moment is 16:20 there, so the words come and the sound does not.
  const quiet = harness({ now: { at: dueAt - 3598_000 } });
  await quiet.live.registerActivity(U, reg(calmBody({ quiet: "960-1020", tz: "180" })));
  await quiet.live.reconcileUser("u1");
  const q = quiet.pushes.find((p) => p.aps.alert)!;
  assert.ok(q, "the banner still comes");
  assert.equal(q.aps.alert.sound, undefined, "silent in the person's quiet hours");

  // Alerts off: no alert at all, the card still updates.
  const off = harness({ now: { at: dueAt - 3598_000 } });
  await off.live.registerActivity(U, reg(calmBody({ alerts: "0" })));
  await off.live.reconcileUser("u1");
  assert.equal(off.pushes.length, 1); assert.equal(off.pushes[0].aps.alert, undefined); assert.equal(off.pushes[0].priority, 5);

  // A failed send frees the one-time entry, so the next look tries again.
  const fail = harness({ now: { at: dueAt - 3598_000 } });
  await fail.live.registerActivity(U, reg(calmBody()));
  fail.state.gone.add(TOKEN);
  await fail.live.reconcileUser("u1");
  assert.equal((await fail.db.collection(LIVE_COLLECTIONS.alerts).get()).docs.length, 0);
});

test("a kind the person switched off ends its card and is never started; the others carry on", async () => {
  const h = harness({ teaching: [assignment()] });
  const tKey = teachKey(Date.parse("2026-12-06T15:00:00Z"));
  await h.live.registerActivity(U, reg({ due: tKey, deviceId: "device-0002", token: TOKEN2, activityId: "activity-0002", ...calmBody({ off: "teach" }) }));
  await h.live.reconcileUser("u1");
  const end = h.pushes.at(-1)!;
  assert.equal(end.aps.event, "end"); assert.equal(end.aps["dismissal-date"], Math.floor(NOW / 1000));
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs.length, 0, "its registration goes");

  // Start: a device that switched «deadline» off gets the instructor card instead, and the one that switched both off gets none.
  const s = harness({ teaching: [assignment()] });
  await s.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody({ off: "deadline" }) });
  await s.live.registerStartToken(U, { token: TOKEN3, deviceId: "device-0003", tzOffset: KUWAIT, ...calmBody({ off: "deadline,teach" }) });
  await s.live.reconcileUser("u1");
  const starts = s.pushes.filter((p) => p.aps.event === "start");
  assert.deepEqual(starts.map((p) => [p.token, p.aps["content-state"].moment]), [[TOKEN2, "teach"]]);
});

test("two moments at once: one card, the sooner; the other starts when it ends; the chip counts it", async () => {
  const h = harness({ teaching: [assignment({ deadline: "2026-12-06T14:30:00Z" })] });   // after the 14:00Z deadline
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody() });
  await h.live.reconcileUser("u1");
  const started = h.pushes.filter((p) => p.aps.event === "start");
  assert.equal(started.length, 1, "one card for the person on this device");
  assert.equal(started[0].aps["content-state"].moment, "deadline");
  assert.equal(started[0].aps["content-state"].waiting, 1);
  // While that card is up the other is not started over it.
  await h.live.registerActivity(U, reg({ deviceId: "device-0002", token: TOKEN3, activityId: "activity-0003" }));
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.event === "start").length, 1);
  // The deadline passes and its card ends; the next look starts the instructor's card for the device that has no card now.
  h.clock.at = Date.parse("2026-12-06T14:20:00Z");
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.some((p) => p.aps.event === "end" && p.token === TOKEN3), true);
  // ONE pass did both: the card ended and the instructor's card started on the now-free phone (no second look needed).
  const next = h.pushes.filter((p) => p.aps.event === "start");
  assert.equal(next.length, 2);
  assert.equal(next[1].aps["content-state"].moment, "teach");
});

test("hide then a new event: a hidden moment is not started again, the next one is", async () => {
  const h = harness();
  const hidden = momentKey(Date.parse("2026-12-06T14:00:00Z"));
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, due: hidden });
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.event === "start").length, 0, "this moment was hidden on the phone");
  h.state.projects = [project({ deadlines: { final: "2026-12-06T16:00:00.000Z", milestones: [] } })];
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.event === "start").length, 1, "a new moment is a new event");
});

test("the person's choices travel with the registration and with settings; another person's device cannot be changed", async () => {
  const h = harness();
  const { deviceKey } = await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT }) as { deviceKey: string };
  await h.live.registerActivity(U, reg({ deviceId: "device-0002", token: TOKEN3, activityId: "activity-0003" }));
  await h.live.saveSettings(U, { deviceId: "device-0002", ...calmBody({ quiet: "1320-420", alerts: "0", off: "teach" }) });
  const token = (await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs[0].data();
  const card = (await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs[0].data();
  for (const calm of [token.calm, card.calm]) assert.deepEqual(calmFromStored(calm), { quiet: { start: 1320, end: 420, offset: 180 }, alerts: false, off: ["teach"] });
  assert.ok(h.booked.some((b) => b.name.includes("-check-")), "the person is looked at soon");
  // Taken back: all three fields clear the stored copy.
  await h.live.saveSettings(U, { deviceId: "device-0002", ...calmBody() });
  assert.equal(calmFromStored((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs[0].data().calm), undefined, "taken back means cleared, not left behind");
  assert.equal(calmFromStored((await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs[0].data().calm), undefined);
  // The start-token record keeps the choices when an older app registers again with none.
  await h.live.saveSettings(U, { deviceId: "device-0002", ...calmBody({ off: "teach" }) });
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", deviceKey });
  assert.deepEqual(calmFromStored((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs[0].data().calm)?.off, ["teach"]);
  await assert.rejects(h.live.saveSettings({ userId: "u2", tenantId: "t1" }, { deviceId: "device-0002", ...calmBody() }), (e: any) => e.code === "FORBIDDEN");
  // The phone also names its APNs token, so the ordinary notification follows the same choices.
  const linked: any[] = [];
  const g = harness();
  const withPush = createAcademicLive({
    db: () => g.db, listProjects: async () => [], listSubmissions: async () => [],
    sender: { configured: () => true, sendLiveActivity: async () => ({ ok: true, gone: false }) },
    setPushCalm: async (owner, token, calm) => { linked.push({ owner, token, calm }); return true; }, now: () => NOW,
  });
  await withPush.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  await withPush.saveSettings(U, { deviceId: "device-0002", ...calmBody({ quiet: "1320-420", alerts: "0" }), apns: "ABCDEF".repeat(11) });
  assert.equal(linked.length, 1);
  assert.deepEqual(linked[0].owner, U);
  assert.equal(linked[0].token, "abcdef".repeat(11), "lower-cased");
  assert.deepEqual(calmFromStored(linked[0].calm), { quiet: { start: 1320, end: 420, offset: 180 }, alerts: false });
  await withPush.saveSettings(U, { deviceId: "device-0002", ...calmBody() });
  assert.equal(linked.length, 1, "no token named: nothing linked");
  await assert.rejects(h.live.saveSettings(U, { deviceId: "x", ...calmBody() }), (e: any) => e.code === "INVALID");
  await assert.rejects(h.live.saveSettings(U, { deviceId: "device-0002" }), (e: any) => e.code === "INVALID", "no calm fields is not a settings call");
});

test("a person with no registration costs no teaching read, and a person with no course costs none beyond the empty list", async () => {
  let teachingReads = 0, counts = 0;
  const db = createDemoFirestore();
  const live = createAcademicLive({
    db: () => db, listProjects: async () => [], listSubmissions: async () => [],
    listTeaching: async () => { teachingReads += 1; return []; }, countTeaching: async () => { counts += 1; return null; },
    sender: { configured: () => true, sendLiveActivity: async () => ({ ok: true, gone: false }) }, now: () => NOW,
  });
  await live.reconcileUser("nobody");
  assert.equal(teachingReads, 0);
  await live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  await live.reconcileUser("u1");
  assert.equal(teachingReads, 1); assert.equal(counts, 0);
});

test("counts are read only for the few assignments that can be a card now", async () => {
  let counts = 0;
  const db = createDemoFirestore();
  const many = Array.from({ length: 8 }, (_, i) => assignment({ assignmentId: `a${i}`, deadline: new Date(NOW + (i + 1) * 30 * 60_000).toISOString() }));
  many.push(assignment({ assignmentId: "far", deadline: "2027-02-01T00:00:00Z" }));
  const live = createAcademicLive({
    db: () => db, listProjects: async () => [], listSubmissions: async () => [],
    listTeaching: async () => many, countTeaching: async () => { counts += 1; return { delivered: 1, enrolled: 2 }; },
    sender: { configured: () => true, sendLiveActivity: async () => ({ ok: true, gone: false }) }, now: () => NOW,
  });
  await live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT });
  await live.reconcileUser("u1");
  assert.equal(counts, 3, "at most three assignments are counted per look");
});

test("a returned submission is not «in», and the instructor's count follows the store", async () => {
  const { firestoreStore } = await import("../src/server/db");
  const { DemoSandbox } = await import("../src/server/demoSandbox");
  const token = DemoSandbox.create(60_000);
  await new Promise<void>((resolve, reject) => {
    DemoSandbox.run(token, 60_000, () => {
      (async () => {
        const db: any = DemoSandbox.currentFirestore();
        for (const [id, status] of [["s1", "submitted"], ["s2", "graded"], ["s3", "returned"]] as const) await db.collection("courseSubmissions").doc(id).set({ id, tenantId: "t1", assignmentId: "A1", courseId: "C1", status });
        await db.collection("courseSubmissions").doc("other").set({ id: "other", tenantId: "t1", assignmentId: "A2", courseId: "C1", status: "submitted" });
        for (const [id, role, status] of [["e1", "student", "active"], ["e2", "student", "active"], ["e3", "student", "withdrawn"], ["e4", "teaching_assistant", "active"]] as const) await db.collection("enrollments").doc(id).set({ id, tenantId: "t1", courseId: "C1", role, status });
        assert.deepEqual(await firestoreStore.countLiveTeaching({ assignmentId: "A1", courseId: "C1" }, "t1"), { delivered: 2, enrolled: 2 });
        assert.deepEqual(await firestoreStore.countLiveTeaching({ assignmentId: "A1", courseId: "C1" }, "other-tenant"), { delivered: 0, enrolled: 0 });
      })().then(resolve, reject);
    });
  });
});

// MARK: - routes

test("settings routes: a device without its key is 401, a bad body 400, a good one 200, and the device key is the only proof", async () => {
  const h = harness();
  const { deviceKey } = await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" }) as { deviceKey: string };
  const app = express();
  registerAcademicLiveOpenRoutes(app, { live: h.live, authenticate: ((_q: any, _r: any, n: any) => n()) as any, isDemo: () => false, env: () => ({}) });
  const server = app.listen(0);
  try {
    const port = (server.address() as any).port;
    const post = (body: object) => fetch(`http://127.0.0.1:${port}/api/academic-live/settings-device`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) }).then((r) => r.status);
    assert.equal(await post({ deviceId: "device-0002", ...calmBody() }), 401);
    assert.equal(await post({ deviceId: "device-0002", deviceKey: "x".repeat(40), ...calmBody() }), 401);
    assert.equal(await post({ deviceId: "device-0002", deviceKey }), 400);
    assert.equal(await post({ deviceId: "device-0002", deviceKey, ...calmBody({ off: "teach" }) }), 200);
    assert.deepEqual(calmFromStored((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs[0].data().calm)?.off, ["teach"]);
  } finally { server.close(); }
});

test("the 2001 epoch: every date a card carries is seconds since 2001 and never a string", () => {
  const m = teachMoments([assignment({ delivered: 1, enrolled: 2 })], KUWAIT)[0];
  const state = liveState(m, 0, true);
  assert.equal(typeof state.due, "number");
  assert.equal(state.due, m.dueMs / 1000 - APPLE_EPOCH_S);
});

// MARK: - review round: the wrong hour, the end-then-start gap, the chip, old builds, the counted few

test("a card registered, or a wake arriving, late in the last hour gets NO «one hour left» alert: no sound, priority 5", async () => {
  const dueAt = Date.parse("2026-12-06T14:00:00Z");
  for (const left of [5 * 60_000, 20 * 60_000, 50 * 60_000]) {
    const h = harness({ now: { at: dueAt - left } });
    await h.live.registerActivity(U, reg(calmBody()));
    await h.live.reconcileUser("u1");
    await h.live.reconcileUser("u1");
    assert.equal(h.pushes.filter((p) => p.aps.alert).length, 0, `${left / 60_000} min left: no alert`);
    assert.equal(h.pushes.filter((p) => p.priority === 10).length, 0);
    assert.equal(JSON.stringify(h.pushes).includes("ساعة واحدة"), false);
    assert.equal((await h.db.collection(LIVE_COLLECTIONS.alerts).get()).docs.length, 0, "nothing was claimed");
  }
});

test("a card that ends at its moment starts the other kind in the SAME pass, and books a look in case the start is refused", async () => {
  const h = harness({ teaching: [assignment({ deadline: "2026-12-06T14:30:00Z" })], now: { at: Date.parse("2026-12-06T13:59:00Z") } });
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody() });
  await h.live.registerActivity(U, reg({ deviceId: "device-0002", token: TOKEN3, activityId: "activity-0003", ...calmBody() }));
  h.clock.at = Date.parse("2026-12-06T14:00:05Z");
  const before = h.booked.length;
  await h.live.reconcileUser("u1");                                    // exactly one pass
  const end = h.pushes.find((p) => p.aps.event === "end" && p.token === TOKEN3);
  assert.ok(end, "the deadline's card ended");
  const start = h.pushes.find((p) => p.aps.event === "start");
  assert.ok(start, "the instructor's card started in that same pass");
  assert.equal(start!.aps["content-state"].moment, "teach");
  assert.ok(h.booked.slice(before).some((b) => b.name.includes("-check-") && b.at >= h.clock.at + 60_000), "a follow-up look is booked");
});

test("the chip never counts a kind the person switched off; and an older build never gets an instructor's card", async () => {
  const h = harness({ teaching: [assignment({ deadline: "2026-12-06T14:30:00Z" })] });
  await h.live.registerActivity(U, reg(calmBody({ off: "teach" })));
  await h.live.reconcileUser("u1");
  const sent = h.pushes.find((p) => p.aps["content-state"]);
  assert.equal(sent!.aps["content-state"].waiting, 0, "the server pushes no «+1» for a kind switched off (the app shows none either)");
  const w = harness({ teaching: [assignment({ deadline: "2026-12-06T14:30:00Z" })] });
  await w.live.registerActivity(U, reg({ ...calmBody({ off: "teach" }), activityId: "activity-0005", due: "" }));
  const both = [...liveMoments([project()], [], KUWAIT), ...teachMoments([assignment()], KUWAIT)];
  assert.equal(planLive(both[0].key, both, true, NOW, ["teach"])!.state.waiting, 0, "server and app agree: no «+1» for a kind that will never come");
  assert.equal(planLive(both[0].key, both, true, NOW, [])!.state.waiting, 1);
  assert.equal(waitingBehind(both, "deadline", NOW, ["teach"]), 0);

  // An older build (no calm fields anywhere on its records) has a widget that would draw a countless student-style card.
  const old = harness({ projects: [], teaching: [assignment()] });
  await old.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT });
  await old.live.reconcileUser("u1");
  assert.equal(old.pushes.filter((p) => p.aps.event === "start").length, 0, "no instructor card for a build that does not know it");
  // Once the person updates, its start registration carries the choices and the card starts.
  await old.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody() });
  await old.live.reconcileUser("u1");
  assert.equal(old.pushes.filter((p) => p.aps.event === "start").length, 1);
  // A student's own deadline start is unchanged for an older build.
  const stu = harness();
  await stu.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT });
  await stu.live.reconcileUser("u1");
  assert.equal(stu.pushes.filter((p) => p.aps.event === "start").length, 1);
});

test("wakes: a kind switched off books no start or near wake; the counted few are the nearest ahead, not past ties", async () => {
  const dl = liveMoments([project()], [], KUWAIT);
  const t = teachMoments([assignment({ deadline: "2026-12-06T20:00:00Z" })], KUWAIT);
  const kinds = (off: any[]) => nextWakes([...dl, ...t], { hasStartToken: true, hasActivity: false, off }, NOW - 8 * H).map((w) => w.kind);
  assert.ok(kinds([]).filter((k) => k === "start").length === 2);
  assert.equal(kinds(["teach"]).filter((k) => k === "start").length, 1);
  assert.equal(nextWakes([...dl, ...t], { hasStartToken: true, hasActivity: true, off: ["deadline"] }, NOW - 8 * H).some((w) => w.kind === "near"), false);

  // Three assignments that just passed in the same second must not crowd the upcoming one out of the counted three.
  const pastAt = new Date(NOW - 60_000).toISOString();
  const items = [1, 2, 3].map((n) => assignment({ assignmentId: `past-${n}`, deadline: pastAt }));
  const h = harness({ projects: [], teaching: [...items, assignment({ assignmentId: "upcoming", deadline: "2026-12-06T15:00:00Z" })] });
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT, ...calmBody() });
  await h.live.reconcileUser("u1");
  assert.equal(h.state.counted[0], "upcoming", "the one that can be the card is counted first");
  assert.ok(h.state.counted.length <= 3);
});
