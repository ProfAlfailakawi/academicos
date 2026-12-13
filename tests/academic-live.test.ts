import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { createDemoFirestore } from "../src/server/demoFirestore";
import {
  APPLE_EPOCH_S, LIVE_LINGER_S, LIVE_WINDOW_S, decideLive, liveActivityAps, liveMoment, liveMoments, liveState, momentKey,
  nearestAhead, nextWakes, planLive, wakeTaskName, type Moment,
} from "../src/server/academic-live";
import { liveClientKey, liveTriggerAuth, startOncePerDevice, triggerClaimsAllowed, wakeQueue, WindowBudget } from "../src/server/live-trigger";
import { createAcademicLive, LIVE_COLLECTIONS, LiveError } from "../src/server/academic-live-service";
import { createWakeBooker } from "../src/server/live-tasks";
import { createApnsSender } from "../src/server/apns-push";
import { academicLiveFcmData, createAcademicLiveFcmSender } from "../src/server/academic-live-fcm";
import { createHash, generateKeyPairSync } from "node:crypto";
import { EventEmitter } from "node:events";

/*
 * بطاقة الموعد الحيّة في AcademicOS: قواعد خالصة + موزّع بمخزن في الذاكرة ومرسل APNs مزيّف. لا إرسال حقيقي.
 */

const H = 3600_000;
const KUWAIT = 3 * 3600;
const NOW = Date.parse("2026-12-06T12:00:00Z");
const TOKEN = "a".repeat(64);
const TOKEN2 = "b".repeat(64);
const TITLE = "ورقة نهائية سرية";

test("a date alone falls at the end of that day in the person's zone; a zone-less time is a date alone", () => {
  const day = liveMoment("2026-12-06", KUWAIT)!;
  assert.equal(day.hasTime, false);
  assert.equal(new Date(day.dueMs).toISOString(), "2026-12-06T20:59:59.000Z"); // 23:59:59 in Kuwait
  assert.equal(liveMoment("2026-12-06T18:00:00", KUWAIT)!.hasTime, false);
  const exact = liveMoment("2026-12-06T18:00:00.000Z", KUWAIT)!;
  assert.deepEqual([exact.hasTime, exact.dueMs], [true, Date.parse("2026-12-06T18:00:00Z")]);
  assert.equal(liveMoment("soon", 0), null);
  assert.equal(liveMoment("2026-13-45", 0), null);
});

const project = (over: Record<string, unknown> = {}) => ({ id: "p1", status: "active", deadlines: { final: "2026-12-06T14:00:00.000Z", milestones: [] }, ...over });

test("moments: completed projects are silent, submitted ones say received, kind rides the final deadline only", () => {
  const ms = liveMoments([
    project({ submissionType: "defense", deadlines: { final: "2026-12-06T14:00:00.000Z", milestones: [{ id: "m", date: "2026-12-08" }] } }),
    project({ id: "done", status: "completed" }),
    project({ id: "sent", submissionType: "project" }),
    project({ id: "back" }),
  ], [{ projectId: "sent", status: "submitted", submittedAtMs: NOW }, { projectId: "back", status: "returned" }], KUWAIT);
  const final = ms.find((m) => m.projectId === "p1" && m.kind)!;
  assert.equal(final.kind, "defense");
  assert.equal(ms.some((m) => m.projectId === "done"), false);
  assert.equal(ms.find((m) => m.projectId === "sent")!.receivedAtMs, NOW);
  assert.equal(ms.find((m) => m.projectId === "back")!.receivedAtMs, null, "a returned submission does not count");
  assert.equal(ms.filter((m) => m.projectId === "sent").length, 1, "milestones of a submitted project are over");
  assert.equal(ms.find((m) => m.projectId === "p1" && !m.kind)!.kind, null);
});

const at = (iso: string, extra: Partial<Moment> = {}): Moment => {
  const dueMs = Date.parse(iso);
  return { key: momentKey(dueMs), dueMs, hasTime: true, kind: null, receivedAtMs: null, projectId: "p", ...extra };
};

test("plan: follows the nearest deadline inside the window and counts the rest of the week", () => {
  const a = at("2026-12-06T14:00:00Z"), b = at("2026-12-08T12:00:00Z"), far = at("2027-03-01T00:00:00Z");
  const plan = planLive("", [a, b, far], true, NOW)!;
  assert.equal(plan.event, "update");
  assert.equal(plan.state.others, 1);
  assert.equal(plan.state.due, a.dueMs / 1000 - APPLE_EPOCH_S);
  assert.equal(nearestAhead([far], NOW)!.others, 0);
  // Outside the window nothing is pushed to a card that does not follow a deadline.
  assert.equal(planLive(a.key, [at("2026-12-06T22:00:00Z")], true, NOW)!.event, "end");
});

test("plan: submitted ends the card with «received», a passed deadline lingers, a deleted one ends at once", () => {
  const a = at("2026-12-06T14:00:00Z");
  const sent = planLive(a.key, [{ ...a, receivedAtMs: NOW - 60_000 }], true, NOW)!;
  assert.equal(sent.event, "end"); assert.equal(sent.state.received, true);
  assert.equal(sent.dismissAtS, Math.floor((NOW - 60_000) / 1000) + LIVE_LINGER_S);
  const late = planLive(a.key, [a], true, a.dueMs + 60_000)!;
  assert.deepEqual([late.event, late.state.received], ["end", false]);
  assert.equal(late.dismissAtS, Math.floor(a.dueMs / 1000) + LIVE_LINGER_S);
  const gone = planLive(a.key, [], true, NOW)!;
  assert.deepEqual([gone.event, gone.dismissAtS], ["end", Math.floor(NOW / 1000)]);
  assert.equal(planLive(a.key, [{ ...a, receivedAtMs: NOW - 3600_000 }], true, NOW)!.dismissAtS, Math.floor(NOW / 1000));
});

test("receivedAt: only the store's real hand-in time rides a received card; never now, never a guess, omitted when unknown", () => {
  const a = at("2026-12-06T14:00:00Z");
  const real = planLive(a.key, [{ ...a, receivedAtMs: NOW - 30_000 }], true, NOW)!.state;
  assert.equal(real.received, true);
  assert.equal(real.receivedAt, appleSecondsOf(NOW - 30_000), "the store's own time, in Apple seconds");
  // A store record with no usable time (0 / missing) is still «received», but carries no time: the app then never celebrates.
  for (const bad of [0, Number.NaN, -5]) {
    const st = planLive(a.key, [{ ...a, receivedAtMs: bad }], true, NOW)!.state;
    assert.equal(st.received, true);
    assert.equal("receivedAt" in st, false, `no receivedAt for ${bad}`);
  }
  // Not received: the key never exists, whatever time is passed.
  assert.equal("receivedAt" in liveState(a, 0, true, false, 0, NOW), false);
  assert.equal("receivedAt" in liveState(a, 0, true, true), false, "no time passed: no key (no now fallback)");
  // The same moment re-planned later keeps the SAME receivedAt (it is the store's time, not the plan's clock).
  const later = planLive(a.key, [{ ...a, receivedAtMs: NOW - 30_000 }], true, NOW + 120_000)!.state;
  assert.equal(later.receivedAt, real.receivedAt);
});
const appleSecondsOf = (ms: number) => ms / 1000 - APPLE_EPOCH_S;

test("decide: the same state is never pushed twice, and nothing but the one alert is priority 10", () => {
  const a = at("2026-12-06T14:00:00Z");
  const first = planLive("", [a], true, NOW)!;
  const d1 = decideLive({}, first, null)!;
  assert.equal(d1.priority, 5, "a first state, a moved deadline, an end: silent and not urgent");
  assert.equal(decideLive({ lastPushHash: d1.hash }, first, first.state.due), null);
  const more = planLive("", [a, at("2026-12-07T10:00:00Z")], true, NOW)!;
  assert.equal(decideLive({ lastPushHash: d1.hash }, more, first.state.due)!.priority, 5);
  const moved = planLive("", [at("2026-12-06T15:00:00Z")], true, NOW)!;
  assert.equal(decideLive({ lastPushHash: d1.hash }, moved, first.state.due)!.priority, 5);
});

test("aps: dates in 2001 seconds, stale-date is the deadline, start names the attributes, nothing identifying", () => {
  const a = at("2026-12-06T14:00:00Z", { kind: "assignment" });
  const state = liveState(a, 2, true);
  const start = liveActivityAps("start", state, { now: NOW });
  assert.equal(start.event, "start"); assert.equal(start["attributes-type"], "AcademicLiveAttributes");
  assert.equal(start["stale-date"], a.dueMs / 1000);
  assert.equal(start["input-push-token"], 1);
  assert.deepEqual(Object.keys(start.alert as object).sort(), ["body", "title"], "the alert key stays on a start, with words and no sound");
  assert.equal((start.alert as any).sound, undefined);
  assert.equal(liveActivityAps("update", state, { now: NOW }).alert, undefined, "an ordinary update carries no alert");
  const end = liveActivityAps("end", { ...state, received: true }, { now: NOW, dismissAtS: 5 });
  assert.equal(end["dismissal-date"], 5);
  const text = JSON.stringify([start, end, state]);
  assert.equal(text.includes(TITLE), false);
  assert.deepEqual(Object.keys(state).sort(), ["arabic", "done", "due", "hasTime", "kind", "moment", "others", "received", "total", "waiting"]);
});

test("wakes: start when the window opens, end at the deadline, a heartbeat while a card is up; never past 29 days", () => {
  const a = at("2026-12-09T12:00:00Z");
  const wakes = nextWakes([a], { hasStartToken: true, hasActivity: true }, NOW);
  assert.ok(wakes.some((w) => w.kind === "start" && w.at === a.dueMs - LIVE_WINDOW_S * 1000 + 2000));
  assert.ok(wakes.some((w) => w.kind === "end" && w.at === a.dueMs + 2000));
  const beat = wakes.find((w) => w.kind === "check")!;
  assert.ok(beat.at > NOW && beat.at - NOW <= 20 * 60_000);
  assert.deepEqual(nextWakes([at("2027-06-01T00:00:00Z")], { hasStartToken: true, hasActivity: false }, NOW), []);
  assert.equal(nextWakes([a], { hasStartToken: false, hasActivity: false }, NOW).length, 0);
  assert.match(wakeTaskName("user@example.com", beat), /^acad-live-[0-9a-f]{24}-check-\d+$/);
});

// MARK: - trigger auth

const claims = (over: Record<string, unknown> = {}) => ({ email: "sa@p.iam.gserviceaccount.com", email_verified: true, aud: "https://app.example.com/api/academic-live/wake", ...over });
test("OIDC: only the signing account, verified, with an audience on a listed host", () => {
  const sa = "sa@p.iam.gserviceaccount.com", hosts = "app.example.com|other.run.app";
  assert.equal(triggerClaimsAllowed(claims(), sa, hosts), true);
  assert.equal(triggerClaimsAllowed(claims({ email: "x@y.com" }), sa, hosts), false);
  assert.equal(triggerClaimsAllowed(claims({ email_verified: false }), sa, hosts), false);
  assert.equal(triggerClaimsAllowed(claims({ aud: "https://evil.example.org/x" }), sa, hosts), false);
  assert.equal(triggerClaimsAllowed(claims({ aud: "http://app.example.com/x" }), sa, hosts), false);
  assert.equal(triggerClaimsAllowed(claims(), "", hosts), false, "no configured account: nobody");
  assert.equal(triggerClaimsAllowed(undefined, sa, hosts), false);
});

test("OIDC middleware: 401 without or with a bad token, 403 for the wrong caller, next() for the right one", async () => {
  const seen: number[] = [];
  const res = () => ({ status(code: number) { seen.push(code); return { end: () => undefined }; } });
  const mw = liveTriggerAuth({
    serviceAccount: () => "sa@p.iam.gserviceaccount.com", audienceHosts: () => "app.example.com",
    verify: async (t) => { if (t === "bad") throw new Error("sig"); return t === "good" ? claims() : claims({ email: "other@x.com" }); },
  });
  let ran = 0;
  await mw({ headers: {} }, res(), () => ran++);
  await mw({ headers: { authorization: "Bearer bad" } }, res(), () => ran++);
  await mw({ headers: { authorization: "Bearer other" } }, res(), () => ran++);
  await mw({ headers: { authorization: "Bearer good" } }, res(), () => ran++);
  assert.deepEqual(seen, [401, 401, 403]); assert.equal(ran, 1);
});

test("a caller's rate-limit key is the unforgeable last public hop", () => {
  assert.equal(liveClientKey("10.0.0.1", "1.2.3.4, 203.0.113.9, 10.1.1.1"), "203.0.113.9");
  assert.equal(liveClientKey("::ffff:198.51.100.7", undefined), "198.51.100.7");
});

test("window budget counts and expires", () => {
  const b = new WindowBudget(2, 1000);
  b.spend("k", 0); assert.equal(b.exhausted("k", 1), false); b.spend("k", 2);
  assert.equal(b.exhausted("k", 3), true); assert.equal(b.exhausted("k", 2000), false);
});

// MARK: - wake queue

test("wake queue: one owner awaits the run; other callers return at once; spacing and budget overflow to tasks", async () => {
  let release!: () => void;
  const gate = new Promise<void>((r) => (release = r));
  const ran: string[] = [], later: string[] = [];
  const q = wakeQueue({ run: async (id) => { ran.push(id); if (id === "a") await gate; }, overflow: async (ids) => void later.push(...ids), perUserMinMs: 50 });
  const owner = q.wake(["a"]);
  let second = false;
  await q.wake(["b"]).then(() => (second = true));
  assert.equal(second, true, "a second caller does not wait for the first run");
  release(); await owner;
  assert.deepEqual(ran, ["a", "b"]);
  // The same person again inside the gap is not read again: it is booked for later.
  await q.wake(["a"]);
  assert.deepEqual(later, ["a"]); assert.equal(ran.length, 2);
  // A run over its budget hands the rest to tasks.
  let t = 0;
  const slow = wakeQueue({ run: async () => void (t += 100), overflow: async (ids) => void later.push(...ids), budgetMs: 150, perUserMinMs: 0, now: () => t });
  await slow.wake(["x", "y", "z", "w"]);
  assert.ok(later.includes("w"));
});

test("start ledger: one start per device and deadline, freed when the send fails", async () => {
  const db = createDemoFirestore();
  const ledger = () => { const ref = db.collection("l").doc("d1"); return { id: "d1", create: async (d: any) => { if ((await ref.get()).exists) throw Object.assign(new Error("x"), { code: 6 }); await ref.set(d); }, delete: () => ref.delete() }; };
  const seen = new Set<string>();
  assert.deepEqual(await startOncePerDevice(ledger(), seen, {}, async () => ({ sent: false })), { sent: false });
  assert.equal((await db.collection("l").doc("d1").get()).exists, false, "a failed send frees the entry");
  assert.deepEqual(await startOncePerDevice(ledger(), seen, {}, async () => ({ sent: true })), { sent: true });
  assert.equal(await startOncePerDevice(ledger(), new Set(), {}, async () => ({ sent: true })), null, "another instance sees ALREADY_EXISTS");
  assert.equal(await startOncePerDevice(ledger(), seen, {}, async () => ({ sent: true })), null);
});

// MARK: - Cloud Tasks

test("booker: OIDC task with name, schedule and audience; 409 counts as booked; unconfigured books nothing", async () => {
  const calls: any[] = [];
  const env = { LIVE_WAKE_QUEUE: "projects/p/locations/r/queues/q", LIVE_WAKE_URL: "https://app.example.com/api/academic-live/wake", LIVE_TRIGGER_SA: "sa@p.iam.gserviceaccount.com" };
  const book = createWakeBooker({ env: () => env, accessToken: async () => "tok", fetcher: (async (url: string, init: any) => { calls.push({ url, init }); return { ok: false, status: 409 } as Response; }) as any });
  assert.equal(await book("acad-live-x-check-1", NOW, "u1"), true);
  const body = JSON.parse(calls[0].init.body).task;
  assert.equal(body.httpRequest.oidcToken.audience, env.LIVE_WAKE_URL);
  assert.equal(body.name, "projects/p/locations/r/queues/q/tasks/acad-live-x-check-1");
  assert.equal(JSON.parse(Buffer.from(body.httpRequest.body, "base64").toString()).userId, "u1");
  assert.equal(await createWakeBooker({ env: () => ({}), accessToken: async () => "t" })("n", NOW, "u"), false);
});

// MARK: - service

function liveHarness(opts: { projects?: any[]; submissions?: any[]; now?: () => number } = {}) {
  const db = createDemoFirestore();
  const pushes: { token: string; aps: any; priority?: number }[] = [];
  const booked: string[] = [];
  const androidPushes: { token: string; data: Record<string, string>; highPriority?: boolean }[] = [];
  const state = { projects: opts.projects ?? [project()], submissions: opts.submissions ?? [], gone: new Set<string>() };
  const live = createAcademicLive({
    db: () => db,
    listProjects: async () => state.projects,
    listSubmissions: async () => state.submissions,
    sender: { configured: () => true, sendLiveActivity: async (token, aps, extra) => { pushes.push({ token, aps, priority: extra?.priority }); return state.gone.has(token) ? { ok: false, gone: true } : { ok: true, gone: false }; } },
    fcm: { configured: () => true, send: async (token, data, highPriority) => { androidPushes.push({ token, data, highPriority }); return { ok: true }; } },
    book: async (name) => { booked.push(name); return true; },
    now: opts.now ?? (() => NOW),
  });
  return { db, live, pushes, androidPushes, booked, state };
}
const U = { userId: "u1", tenantId: "t1" };
const reg = (over: Record<string, unknown> = {}) => ({ activityId: "activity-0001", token: TOKEN, deviceId: "device-0001", arabic: true, due: momentKey(Date.parse("2026-12-06T14:00:00Z")), tzOffset: KUWAIT, ...over });

test("register books a heartbeat and the end; an unchanged card is not pushed; a moved deadline is", async () => {
  const h = liveHarness();
  await h.live.registerActivity(U, reg());
  assert.ok(h.booked.some((n) => n.includes("-end-")) && h.booked.some((n) => n.includes("-check-")), "register books the heartbeat");
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.length, 1, "first reading pushes the state once");
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.length, 1, "unchanged: nothing");
  h.state.projects = [project({ deadlines: { final: "2026-12-06T15:00:00.000Z", milestones: [] } })];
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.length, 2); assert.equal(h.pushes[1].aps.event, "update"); assert.equal(h.pushes[1].priority, 5);
  assert.equal(JSON.stringify(h.pushes).includes(TITLE), false);
});

test("a deadline deleted on the server ends the card; submitting says received; a dead token is dropped", async () => {
  const h = liveHarness();
  await h.live.registerActivity(U, reg());
  h.state.projects = [];
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.at(-1)!.aps.event, "end");
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs.length, 0, "an ended card leaves no registration");

  const s = liveHarness();
  await s.live.registerActivity(U, reg());
  s.state.submissions = [{ projectId: "p1", status: "submitted", submittedAtMs: NOW }];
  await s.live.reconcileUser("u1");
  const last = s.pushes.at(-1)!.aps;
  assert.deepEqual([last.event, last["content-state"].received], ["end", true]);

  const d = liveHarness();
  await d.live.registerActivity(U, reg());
  d.state.gone.add(TOKEN);
  d.state.projects = [project({ deadlines: { final: "2026-12-06T15:00:00.000Z", milestones: [] } })];
  await d.live.reconcileUser("u1");
  assert.equal((await d.db.collection(LIVE_COLLECTIONS.activities).get()).docs.length, 0);
});

test("remote start: a device with a start token and a deadline in the window starts once, never over a card it has", async () => {
  const h = liveHarness();
  const out = await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", tzOffset: KUWAIT });
  assert.equal(typeof out.deviceKey, "string");
  await h.live.reconcileUser("u1");
  const starts = h.pushes.filter((p) => p.aps.event === "start");
  assert.equal(starts.length, 1); assert.equal(starts[0].token, TOKEN2);
  await h.live.reconcileUser("u1");
  assert.equal(h.pushes.filter((p) => p.aps.event === "start").length, 1, "never twice for the same deadline");
  // A device that already shows the card (it registered one) is not started again.
  const g = liveHarness();
  await g.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  await g.live.registerActivity(U, reg({ deviceId: "device-0002" }));
  await g.live.reconcileUser("u1");
  assert.equal(g.pushes.filter((p) => p.aps.event === "start").length, 0);
  // Far deadlines wait: a start wake is booked for when the window opens.
  const f = liveHarness({ projects: [project({ deadlines: { final: "2026-12-09T12:00:00.000Z", milestones: [] } })] });
  await f.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  await f.live.reconcileUser("u1");
  assert.equal(f.pushes.length, 0); assert.ok(f.booked.some((n) => n.includes("-start-")));
});

test("Android FCM: an authenticated device receives a data-only allowlisted start without academic text", async () => {
  const h = liveHarness();
  const token = "FCM_" + "x".repeat(120);
  const registrationId = "a".repeat(32);
  const { deviceKey } = await h.live.registerStartToken(U, { fcmToken: token, deviceId: "android-0002", registrationId, tzOffset: KUWAIT });
  assert.equal(typeof deviceKey, "string");
  await h.live.reconcileUser("u1");
  assert.equal(h.androidPushes.length, 1);
  const sent = h.androidPushes[0];
  assert.equal(sent.data.liveAction, "start");
  assert.equal(sent.data.liveKind, "academic");
  assert.equal(sent.highPriority, true);
  assert.equal(sent.data.liveDeviceKeyHash, createHash("sha256").update(deviceKey!).digest("hex"));
  assert.equal(JSON.stringify(sent.data).includes(TITLE), false);
  assert.deepEqual(Object.keys(sent.data).sort(), ["liveAction", "liveArabic", "liveDeviceKeyHash", "liveDone", "liveDueAt", "liveExpiresAt", "liveKey", "liveKind", "liveMoment", "liveOthers", "liveReceived", "liveRevisionAt", "liveTotal", "liveType", "liveVersion", "liveWaiting"].sort());
  await h.live.reconcileUser("u1");
  assert.equal(h.androidPushes.length, 1, "unchanged card is not sent again");
  h.state.projects = [project({ deliverables: [{ status: "ready" }, { status: "in_progress" }] })];
  await h.live.reconcileUser("u1");
  assert.equal(h.androidPushes.at(-1)?.data.liveAction, "update");
  h.state.submissions = [{ projectId: "p1", status: "submitted", submittedAtMs: NOW }];
  await h.live.reconcileUser("u1");
  assert.equal(h.androidPushes.at(-1)?.data.liveAction, "end");
  assert.equal(h.androidPushes.at(-1)?.data.liveReceived, "1", "a real, recent hand-in gets its short received state");
  assert.equal(h.androidPushes.at(-1)?.data.liveExpiresAt, String(NOW + LIVE_LINGER_S * 1000));
  assert.equal(JSON.stringify(h.androidPushes).includes(TITLE), false);
  await h.live.removeStartToken({ deviceId: "android-0002", registrationId, fcmToken: "FCM_" + "y".repeat(120) });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs.length, 1, "wrong token cannot unregister the device");
  await h.live.removeStartToken({ deviceId: "android-0002", registrationId, fcmToken: token });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs.length, 0);
  await assert.rejects(h.live.registerStartToken(U, { fcmToken: token, deviceId: "android-0002", registrationId }), (e: any) => e.code === "FORBIDDEN", "late request from a signed-out generation is tombstoned");
  await h.live.registerStartToken(U, { fcmToken: token, deviceId: "android-0003", registrationId: "b".repeat(32) });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs.length, 1, "a fresh installation generation can register");
});

test("Android FCM sender: fake only, data-only, bounded high priority and fail-closed default", async () => {
  const sent: any[] = [];
  const sender = createAcademicLiveFcmSender({ enabled: () => false, messaging: () => ({ send: async (m) => { sent.push(m); return "id"; } }) });
  assert.deepEqual(await sender.send("x".repeat(100), { liveVersion: "1" }), { ok: false, skipped: true, reason: "FCM_DISABLED" });
  assert.equal(sent.length, 0);
  const enabled = createAcademicLiveFcmSender({ enabled: () => true, messaging: () => ({ send: async (m) => { sent.push(m); return "id"; } }) });
  await enabled.send("x".repeat(100), { liveVersion: "1" }, true);
  assert.deepEqual(sent[0].data, { liveVersion: "1" });
  assert.equal(sent[0].notification, undefined, "FCM is data-only");
  assert.equal(sent[0].android.priority, "high");
  assert.equal(sent[0].android.ttl, 15 * 60 * 1000);
});

test("device key: an installation without a page proves itself; a wrong key and a stranger's token do nothing", async () => {
  const h = liveHarness();
  const { deviceKey } = await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  assert.deepEqual(await h.live.authorizeDevice("device-0002", deviceKey), U);
  assert.equal(await h.live.authorizeDevice("device-0002", "x".repeat(48)), null);
  assert.equal(await h.live.authorizeDevice("device-0009", deviceKey), null);
  // The key is shown once: registering again with it keeps it.
  assert.deepEqual(await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002", deviceKey }), {});
  await h.live.registerActivity(U, reg());
  await h.live.unregisterActivity({ activityId: "activity-0001", token: TOKEN2 });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs.length, 1, "wrong token: nothing is removed");
  await h.live.unregisterActivity({ activityId: "activity-0001", token: TOKEN });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.activities).get()).docs.length, 0);
  await h.live.removeStartToken({ deviceId: "device-0002", token: TOKEN2 });
  assert.equal((await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs.length, 0);
});

test("limits and validation: bad ids and tokens are refused, a person cannot take another's activity, caps hold", async () => {
  const h = liveHarness();
  await assert.rejects(h.live.registerActivity(U, reg({ token: "nothex" })), (e: any) => e instanceof LiveError && e.code === "INVALID");
  await assert.rejects(h.live.registerActivity(U, reg({ activityId: "x" })), (e: any) => e.code === "INVALID");
  await h.live.registerActivity(U, reg());
  await assert.rejects(h.live.registerActivity({ userId: "u2", tenantId: "t1" }, reg()), (e: any) => e.code === "FORBIDDEN");
  for (let i = 0; i < 5; i++) await h.live.registerActivity(U, reg({ activityId: `activity-10${i}` }));
  await assert.rejects(h.live.registerActivity(U, reg({ activityId: "activity-999" })), (e: any) => e.code === "TOO_MANY");
});

test("changes: a project edit books one wake for people who have a card; people with none cost no task", async () => {
  const h = liveHarness();
  await h.live.noteProjectChanged({ userIds: ["u1"] });
  assert.equal(h.booked.length, 0, "nothing registered, nothing booked");
  await h.live.registerActivity(U, reg());
  const before = h.booked.length;
  await h.live.noteProjectChanged({ userIds: ["u1", "u1"] });
  await h.live.noteProjectChanged({ userIds: ["u1"] });
  assert.equal(new Set(h.booked.slice(before)).size, 1, "a burst of edits is one task slot");
});

// MARK: - APNs live sender

test("APNs live activity: own topic and push type, priority, expiration; start is worth delivering late", async () => {
  const key = generateKeyPairSync("ec", { namedCurve: "prime256v1" }).privateKey.export({ type: "pkcs8", format: "pem" }).toString();
  const env = { APNS_KEY_P8: key.replace(/\n/g, "\\n"), APNS_KEY_ID: "KEYID12345", APNS_TEAM_ID: "TEAMID1234", APNS_TOPIC: "com.dralfailakawi.academicos" };
  const sent: Record<string, string>[] = [];
  const connect = () => { const c: any = new EventEmitter(); c.close = () => undefined; c.request = (h: any) => { sent.push(h); const r: any = new EventEmitter(); r.setEncoding = () => undefined; r.end = () => setImmediate(() => { r.emit("response", { ":status": 200 }); r.emit("end"); }); return r; }; return c; };
  const sender = createApnsSender({ env: () => env, connect: connect as never, now: () => NOW });
  assert.equal((await sender.sendLiveActivity(TOKEN, { event: "update" }, { priority: 5 })).ok, true);
  await sender.sendLiveActivity(TOKEN, { event: "start" });
  assert.equal(sent[0]["apns-topic"], "com.dralfailakawi.academicos.push-type.liveactivity");
  assert.equal(sent[0]["apns-push-type"], "liveactivity");
  assert.equal(sent[0]["apns-priority"], "5"); assert.equal(sent[0]["apns-expiration"], "0");
  assert.equal(sent[1]["apns-priority"], "10"); assert.equal(sent[1]["apns-expiration"], String(Math.floor(NOW / 1000) + 3600));
  assert.equal((await createApnsSender({ env: () => ({}) }).sendLiveActivity(TOKEN, {})).skipped, true);
});

// MARK: - contract with the app

test("contract: the states the server builds, written for the app's own decoder test", () => {
  const a = at("2026-12-06T14:00:00Z", { kind: "defense" });
  const b = at("2026-12-07T10:00:00Z", { hasTime: false, kind: null });
  const cases = [
    { name: "assignment-with-time", state: liveState({ ...a, kind: "assignment" }, 1, false) },
    { name: "defense-arabic", state: liveState(a, 0, true) },
    { name: "date-only-no-kind", state: liveState(b, 2, true) },
    { name: "received", state: liveState({ ...a, kind: "project" }, 0, true, true) },
    { name: "received-with-real-time", state: liveState({ ...a, kind: "project" }, 0, true, true, 0, Date.parse("2026-12-06T13:59:30Z")) },
    { name: "deadline-with-readiness-and-chip", state: liveState({ ...a, kind: "project", done: 3, total: 5 }, 1, true, false, 1) },
    { name: "teach-individual", state: liveState({ ...at("2026-12-06T14:00:00Z"), moment: "teach", key: "t" + momentKey(Date.parse("2026-12-06T14:00:00Z")), done: 12, total: 40 }, 0, true) },
    { name: "teach-group-count-only-english", state: liveState({ ...at("2026-12-06T14:00:00Z"), moment: "teach", key: "t" + momentKey(Date.parse("2026-12-06T14:00:00Z")), done: 5, total: null }, 1, false) },
  ];
  // The file is committed and COMPARED: a server change that alters a state fails here until the file is regenerated on
  // purpose (UPDATE_LIVE_CONTRACT=1 npm run test:live) and the app's decoder test has been read against the new one.
  const dir = path.join(process.cwd(), "apple/NativeTests/Tests/NativeCoreTests");
  const file = path.join(dir, "academic-live-contract.json");
  const next = JSON.stringify(cases, null, 2) + "\n";
  if (process.env.UPDATE_LIVE_CONTRACT === "1") {
    mkdirSync(dir, { recursive: true });
    writeFileSync(file, next);
  }
  assert.equal(existsSync(file), true, "apple/NativeTests/.../academic-live-contract.json must be committed");
  assert.equal(readFileSync(file, "utf8"), next, "the server's states differ from the committed contract file: run with UPDATE_LIVE_CONTRACT=1 and review the diff");
  // The legacy shape (no kind, no received) must also stay decodable: written as a case the app test reads.
  // Ten keys always; `receivedAt` is the one optional extra, present only on a received card that has a real time.
  assert.equal(cases.every((c) => Object.keys(c.state).length === ("receivedAt" in c.state ? 11 : 10)), true);
  assert.equal(cases.filter((c) => "receivedAt" in c.state).map((c) => c.name).join(), "received-with-real-time");
});

// MARK: - submission type (store) and the wake route over HTTP

import { DemoSandbox } from "../src/server/demoSandbox";
import { firestoreStore } from "../src/server/db";
import express from "express";
import { registerAcademicLiveOpenRoutes } from "../src/server/routes/academic-live";

test("setSubmissionType: owner only, 404 path for others, one field changes, no revision or version written", async () => {
  const token = DemoSandbox.create(60_000);
  await new Promise<void>((resolve, reject) => {
    const ok = DemoSandbox.run(token, 60_000, () => {
      (async () => {
        const base: any = { id: "pst1", userId: "owner", tenantId: "t1", title: "ورقة", course: "c", projectType: "x", academicDomain: "d", status: "active", revision: 3, progress: 10, deadlines: { final: "2026-12-06", milestones: [] } };
        await (DemoSandbox.currentFirestore() as any).collection("projects").doc("pst1").set(base);
        const versionsBefore = Object.keys((DemoSandbox.currentFirestore() as any).stats()).length;
        const countVersions = async () => (await (DemoSandbox.currentFirestore() as any).collection("artifactVersions").get()).docs.length;
        const before = await countVersions();
        assert.equal(await firestoreStore.setSubmissionType("pst1", "stranger", "t1", "defense"), null, "not the owner");
        assert.equal(await firestoreStore.setSubmissionType("pst1", "owner", "other-tenant", "defense"), null, "another tenant");
        assert.equal(await firestoreStore.setSubmissionType("missing", "owner", "t1", "defense"), null);
        const raw = async () => (await (DemoSandbox.currentFirestore() as any).collection("projects").doc("pst1").get()).data();
        assert.equal((await raw()).submissionType, undefined, "refused calls wrote nothing");
        await firestoreStore.setSubmissionType("pst1", "owner", "t1", "defense");
        const after = await raw();
        assert.equal(after.submissionType, "defense");
        assert.deepEqual({ ...after, submissionType: undefined }, { ...(await Promise.resolve({ ...base, revision: 3 })), submissionType: undefined }, "nothing else changed");
        assert.equal(after.revision, 3);
        assert.equal(await countVersions(), before, "no version snapshot");
        await firestoreStore.setSubmissionType("pst1", "owner", "t1", null);
        assert.equal((await raw()).submissionType, undefined);
        void versionsBefore;
      })().then(resolve, reject);
    });
    if (!ok) reject(new Error("no sandbox"));
  });
});

test("wake route over HTTP: 401 without a token, 401 for a bad one, 403 for another caller, 204 for the signer", async () => {
  let woke = 0;
  const live: any = { reconcileUser: async () => void woke++, bookWake: async () => undefined };
  const app = express();
  registerAcademicLiveOpenRoutes(app, {
    live, authenticate: ((_q: any, _r: any, n: any) => n()) as any, isDemo: () => false,
    env: () => ({ LIVE_TRIGGER_SA: "sa@p.iam.gserviceaccount.com", LIVE_EVENTS_HOSTS: "app.example.com" }),
    verify: async (t: string) => { if (t === "bad") throw new Error("sig"); return t === "good" ? claims() : claims({ email: "x@y.com" }); },
  });
  const server = app.listen(0);
  try {
    const port = (server.address() as any).port;
    const call = (auth?: string) => fetch(`http://127.0.0.1:${port}/api/academic-live/wake`, {
      method: "POST", headers: { "content-type": "application/json", ...(auth ? { authorization: `Bearer ${auth}` } : {}) }, body: JSON.stringify({ userId: "u1" }),
    }).then((r) => r.status);
    assert.equal(await call(), 401);
    assert.equal(await call("bad"), 401);
    assert.equal(await call("other"), 403);
    assert.equal(woke, 0);
    assert.equal(await call("good"), 204);
    assert.equal(woke, 1);
  } finally { server.close(); }
});

test("start token: another account cannot overwrite a device's registration without its token or key", async () => {
  const h = liveHarness();
  await h.live.registerStartToken(U, { token: TOKEN2, deviceId: "device-0002" });
  await assert.rejects(h.live.registerStartToken({ userId: "u2", tenantId: "t1" }, { token: TOKEN, deviceId: "device-0002" }), (e: any) => e.code === "FORBIDDEN");
  // The same install (same push token) after an account switch is let through.
  await h.live.registerStartToken({ userId: "u2", tenantId: "t1" }, { token: TOKEN2, deviceId: "device-0002" });
  const docs = (await h.db.collection(LIVE_COLLECTIONS.startTokens).get()).docs;
  assert.equal(docs[0].data().userId, "u2");
});

// MARK: - native guards (source-level: the Swift side cannot run in this suite)

test("native: card requests never use URLSession.shared, and the hide button is not called «سلّمت»", () => {
  const controller = readFileSync("apple/ios/App/App/Screens/AcademicLiveController.swift", "utf8");
  // URLSession.shared ignores AcademicWebTransport, so the register / start-token calls left with no Bearer and got 401.
  assert.equal(/URLSession\.shared/.test(controller.replace(/\/\/.*$/gm, "")), false, "AcademicLiveSend must use its own session");
  assert.match(controller, /cfg\.protocolClasses = \[AcademicWebTransport\.self\]/);
  // The button only hides the card; a label that says «handed in» promises a submission it never makes.
  for (const file of [
    "apple/ios/App/Shared/AcademicLiveFaces.swift",
    "google/android/app/src/main/java/kw/edu/academicos/app/AcademicLiveNotifier.java",
  ]) {
    const text = readFileSync(file, "utf8");
    assert.equal(/"سلّمت"/.test(text), false, `${file} labels the hide button as a submission`);
    assert.match(text, /"إخفاء"/);
  }
});

test("native Android live card: account target gates page sync, registration replies, and FCM display", () => {
  const plugin = readFileSync("google/android/app/src/main/java/kw/edu/academicos/app/AcademicLivePlugin.java", "utf8");
  const service = readFileSync("google/android/app/src/main/java/kw/edu/academicos/app/AcademicLiveFcmService.java", "utf8");
  const page = readFileSync("src/native/androidLive.ts", "utf8");
  assert.match(plugin, /userId\.equals\(p\.getString\("fcmTargetUserId"/);
  assert.match(plugin, /userId\.equals\(livePrefs\.getString\("fcmTargetUserId"/);
  assert.match(plugin, /preserveTargetUser/);
  assert.match(service, /targetUser\.equals\(p\.getString\("fcmRegisteredUserId"/);
  assert.match(page, /userId !== activeAndroidUserId/);
});

test("native: the Mac stub takes fromCache, the Live reference is iOS-only, a failed dashboard is not a live reading", () => {
  assert.match(readFileSync("apple/macos/Sources/MacShell.swift", "utf8"), /func updateLive\(upcoming: \[APUpcoming\], english: Bool, fromCache: Bool = false\)/);
  assert.match(readFileSync("apple/ios/App/App/Assistant/AcademicAssistant.swift", "utf8"), /#if os\(iOS\)\s+await AcademicLive\.hide\(\)\s+#endif/);
  const data = readFileSync("apple/ios/App/App/Screens/AcademicData.swift", "utf8");
  assert.match(data, /dashboardOK: dashboard != nil/);
  assert.match(data, /fromCache: !v\.isLiveReading\(stale: stale\)/);
});
