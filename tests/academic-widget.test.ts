import test from "node:test";
import assert from "node:assert/strict";
import { createAcademicWidget, MAX_MISSES, studentReading, teacherReading, widgetOwner } from "../src/server/academic-widget";
import { GLANCE_MIN_GAP_MS, glanceApns, glanceSha, type GlanceRecord, type GlanceStore } from "../src/server/widget-glance";

const key = "ab".repeat(32), other = "cd".repeat(32), push = "ef".repeat(32);
const NOW = Date.parse("2026-12-17T09:00:00Z");
const project = (over: Record<string, unknown> = {}) => ({
  id: "p1", status: "in_progress", submissionType: "project", title: "SECRET TITLE", course: "SECRET COURSE", grade: 97,
  deadlines: { final: "2026-12-24", milestones: [{ id: "m1", title: "SECRET STAGE", date: "2026-12-19" }] }, ...over,
});

function setup() {
  const map = new Map<string, GlanceRecord>();
  const calls = { get: 0, set: 0, byOwner: 0 };
  const accounts: Record<string, any> = {};
  const store: GlanceStore = {
    get: async (id) => { calls.get++; return map.get(id) ?? null; },
    set: async (id, v) => { calls.set++; map.set(id, v); },
    patch: async (id, v) => { const old = map.get(id); if (old) map.set(id, { ...old, ...v }); },
    remove: async (id) => { map.delete(id); },
    byOwner: async (owner) => { calls.byOwner++; return [...map].filter(([, r]) => r.owner === owner).map(([id, record]) => ({ id, record })); },
  };
  const clock = { at: NOW };
  const sent: string[] = [];
  const out = { ok: true };
  const widget = createAcademicWidget({
    store, now: () => clock.at, env: () => ({}),
    account: async (userId) => userId in accounts ? accounts[userId] : { disabled: false, validAfterMs: 0, role: "student", tenantId: "t1" },
    send: async (kind, token) => { sent.push(`${kind}:${token}`); return { sent: out.ok }; },
    sendFcm: async (token) => { sent.push(`fcm:${token.slice(0, 4)}`); return { sent: out.ok }; },
  });
  return { map, calls, clock, sent, out, widget, accounts };
}
const actor = { userId: "u1", tenantId: "t1", role: "student" };
const enroll = (t: ReturnType<typeof setup>, k = key, a = actor) => t.widget.enroll(a, { key: k, deviceId: "d1", language: "ar", tzOffset: 10800 });

test("the reading carries moments and ids only: no title, course, name or grade", () => {
  const rows = studentReading([project()], new Set(), 10800, NOW);
  assert.equal(rows.length, 1);
  assert.deepEqual(rows[0].stations.map((s) => s.final), [false, true]);
  assert.ok(!/SECRET|"grade"|"title"|"course"|:97[,}]/.test(JSON.stringify(rows)));
});

test("completed projects leave, a handed-in one says received", () => {
  assert.equal(studentReading([project({ status: "completed" })], new Set(), 0, NOW).length, 0);
  assert.equal(studentReading([project({ status: "completed" })], new Set(["p1"]), 0, NOW)[0].received, true);
});

test("a teacher reads assignment moments of the coming week only", () => {
  const rows = teacherReading([{ assignmentId: "a", deadline: "2026-12-18" }, { assignmentId: "b", deadline: "2027-02-01" }], 0, NOW);
  assert.equal(rows.length, 1);
});

test("nothing loaded is not an empty reading; what was loaded is answered without a new read", async () => {
  const t = setup();
  assert.equal((await enroll(t)).status, 200);
  assert.equal((await t.widget.snapshot(key, {})).status, 503);
  t.widget.note({ userId: "u1", tenantId: "t1", role: "student", projects: [project()], submissions: [] });
  const first: any = await t.widget.snapshot(key, {});
  assert.equal(first.status, 200);
  const reads = t.calls.get;
  assert.deepEqual((await t.widget.snapshot(key, { known: first.body.hash }) as any).body, { same: true });
  assert.equal(t.calls.get, reads);
  t.clock.at += 31 * 60 * 1000;
  assert.equal((await t.widget.snapshot(key, {})).status, 503);
});

test("keys open their owner only; role change and administrators are refused", async () => {
  const t = setup();
  await enroll(t);
  assert.equal((await t.widget.snapshot(other, {})).status, 401);
  assert.equal((await enroll(t, key, { ...actor, userId: "u2" })).status, 403);
  assert.equal((await enroll(t, other, { ...actor, role: "superadmin" })).status, 403);
  t.widget.note({ userId: "u1", tenantId: "t1", role: "professor" });
  assert.equal((await t.widget.snapshot(key, {})).status, 401);
  assert.equal(t.map.size, 0);
});

test("revoking: an unknown key writes nothing; a user's keys all go", async () => {
  const t = setup();
  await enroll(t);
  const writes = t.calls.set;
  await t.widget.revoke(other);
  assert.equal(t.calls.set, writes);
  await t.widget.revokeUser("t1", "u1");
  assert.equal(t.map.has(glanceSha(key)), false);
});

test("a change pushes once, a failed or deferred push is not recorded as delivered", async () => {
  const t = setup();
  await enroll(t);
  t.map.get(glanceSha(key))!.push = push;
  const note = (date: string) => t.widget.note({ userId: "u1", tenantId: "t1", projects: [project({ deadlines: { final: date } })], submissions: [] });
  note("2026-12-24");
  t.out.ok = false;
  await t.widget.flush();
  assert.equal(t.map.get(glanceSha(key))!.told, undefined);
  t.out.ok = true;
  note("2026-12-24");
  await t.widget.flush();
  assert.equal(t.sent.length, 2);
  const told = t.map.get(glanceSha(key))!.told;
  assert.ok(told);
  note("2026-12-26");
  await t.widget.flush();
  assert.equal(t.sent.length, 2, "inside the gap");
  assert.equal(t.map.get(glanceSha(key))!.told, told);
  t.clock.at += GLANCE_MIN_GAP_MS + 1;
  note("2026-12-26");
  await t.widget.flush();
  assert.equal(t.sent.length, 3);
});

test("without a key holder nothing is read for a change; owners are per tenant", async () => {
  const t = setup();
  t.widget.note({ userId: "u1", tenantId: "t2", projects: [project()], submissions: [] });
  await t.widget.flush();
  assert.equal(t.sent.length, 0);
  assert.equal(widgetOwner("t2", "u1"), "t2|u1");
});

test("the push carries no data", () => {
  assert.equal(glanceApns("widgets", "x").body, JSON.stringify({ aps: { "content-changed": true } }));
});

test("a password change, a disable, a deletion or another role kills the key", async () => {
  const ok = { disabled: false, validAfterMs: 0, role: "student", tenantId: "t1" };
  for (const changed of [{ ...ok, validAfterMs: NOW + 1000 }, { ...ok, disabled: true }, null, { ...ok, role: "professor" }]) {
    const t = setup();
    assert.equal((await enroll(t)).status, 200);
    t.accounts.u1 = changed;
    t.clock.at += 6 * 60 * 1000;
    assert.equal((await t.widget.snapshot(key, {})).status, 401);
    assert.equal(t.map.size, 0);
  }
  const t = setup();
  t.accounts.u1 = { ...ok, validAfterMs: NOW };
  assert.equal((await t.widget.enroll({ ...actor, authTime: NOW / 1000 - 60 }, { key, deviceId: "d1" })).status, 403);
});

test("repeat enrolment and changes for people without widgets cost no write and one lookup", async () => {
  const t = setup();
  await enroll(t);
  const writes = t.calls.set;
  await enroll(t);
  assert.equal(t.calls.set, writes);
  const before = t.calls.byOwner;
  for (let i = 0; i < 3; i++) {
    t.widget.note({ userId: "nobody", tenantId: "t1", projects: [project()], submissions: [] });
    await t.widget.flush();
  }
  assert.equal(t.calls.byOwner, before + 1);
});

test("junk keys are remembered, capped, and never block a known key", async () => {
  const t = setup();
  await enroll(t);
  await t.widget.snapshot(other, {});
  const reads = t.calls.get;
  await t.widget.snapshot(other, {});
  assert.equal(t.calls.get, reads);
  for (let i = 0; i < MAX_MISSES + 20; i++) await t.widget.snapshot(glanceSha(`junk${i}`), {});
  assert.ok(t.calls.get <= MAX_MISSES + 2);
  t.widget.note({ userId: "u1", tenantId: "t1", role: "student", projects: [project()], submissions: [] });
  assert.equal((await t.widget.snapshot(key, {})).status, 200);
});

test("removal from a project withdraws the key and tells the phone", async () => {
  const t = setup();
  await enroll(t);
  t.map.get(glanceSha(key))!.push = push;
  await t.widget.removedFromProject("t1", "u1", "p1");
  assert.deepEqual(t.sent, [`widgets:${push}`]);
  assert.equal((await t.widget.snapshot(key, {})).status, 401);
});

test("an Android widget is nudged over FCM, on a change and when its key is withdrawn", async () => {
  const t = setup();
  await enroll(t);
  t.widget.note({ userId: "u1", tenantId: "t1", role: "student", projects: [project()], submissions: [] });
  await t.widget.snapshot(key, { fcm: "f".repeat(90) });
  t.widget.note({ userId: "u1", tenantId: "t1", role: "student", projects: [], submissions: [] });
  await t.widget.flush();
  assert.deepEqual(t.sent, ["fcm:ffff"]);
  await t.widget.revokeUser("t1", "u1", { tell: true });
  assert.deepEqual(t.sent, ["fcm:ffff", "fcm:ffff"]);
});
