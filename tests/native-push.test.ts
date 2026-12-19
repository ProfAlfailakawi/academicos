import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { EventEmitter } from "node:events";
import { createDemoFirestore } from "../src/server/demoFirestore";
import { createApnsSender, apnsPayload } from "../src/server/apns-push";
import {
  deviceId, devicesFor, pushForNotification, pushTextFor, pushToUser, removeDevice, saveDevice, setNativePushTestHooks,
} from "../src/server/native-push";

/*
 * تنبيهات iOS (APNs) بعميل HTTP/2 محاكى ومخزنٍ في الذاكرة — لا اتصال بـ Apple ولا بـ Firestore.
 */

const TOKEN_A = "a".repeat(64);
const TOKEN_B = "b".repeat(64);
const TENANT = "t1";

function fakeApns(replies: Record<string, { status: number; reason?: string }> = {}) {
  const sent: { headers: Record<string, string>; body: string }[] = [];
  const connect = () => {
    const client: any = new EventEmitter();
    client.close = () => undefined;
    client.request = (headers: Record<string, string>) => {
      const request: any = new EventEmitter();
      request.setEncoding = () => undefined;
      request.end = (body: string) => {
        sent.push({ headers, body });
        const token = String(headers[":path"]).split("/").pop() || "";
        const reply = replies[token] || { status: 200 };
        setImmediate(() => {
          request.emit("response", { ":status": reply.status });
          if (reply.reason) request.emit("data", JSON.stringify({ reason: reply.reason }));
          request.emit("end");
        });
      };
      return request;
    };
    return client;
  };
  return { sent, connect };
}

const key = generateKeyPairSync("ec", { namedCurve: "prime256v1" }).privateKey.export({ type: "pkcs8", format: "pem" }).toString();
const apnsEnv = { APNS_KEY_P8: key.replace(/\n/g, "\\n"), APNS_KEY_ID: "KEYID12345", APNS_TEAM_ID: "TEAMID1234", APNS_TOPIC: "com.dralfailakawi.academicos" };
const settle = () => new Promise((resolve) => setTimeout(resolve, 30));

test("without APNs env nothing is sent", async () => {
  const fake = fakeApns();
  setNativePushTestHooks({ store: createDemoFirestore(), sender: createApnsSender({ env: () => ({}), connect: fake.connect as never }) });
  await saveDevice(TENANT, "u1", TOKEN_A);
  assert.deepEqual(await pushToUser(TENANT, "u1", { title: "x" }), { sent: 0, dropped: 0 });
  assert.equal(fake.sent.length, 0);
});

test("sends with the app topic and drops tokens Apple rejects", async () => {
  const fake = fakeApns({ [TOKEN_B]: { status: 410, reason: "Unregistered" } });
  setNativePushTestHooks({ store: createDemoFirestore(), sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  await saveDevice(TENANT, "u1", TOKEN_A);
  await saveDevice(TENANT, "u1", TOKEN_B);
  assert.deepEqual(await pushToUser(TENANT, "u1", { title: "درجة", url: "/app/courses" }), { sent: 1, dropped: 1 });
  assert.equal(fake.sent[0].headers["apns-topic"], "com.dralfailakawi.academicos");
  assert.deepEqual(await devicesFor(TENANT, "u1"), [TOKEN_A]);

  const bad = fakeApns({ [TOKEN_A]: { status: 400, reason: "BadDeviceToken" } });
  setNativePushTestHooks({ sender: createApnsSender({ env: () => apnsEnv, connect: bad.connect as never }) });
  await pushToUser(TENANT, "u1", { title: "x" });
  assert.deepEqual(await devicesFor(TENANT, "u1"), []);
});

test("a new personal notification pushes its targetPath; push=false silences it", async () => {
  const store = createDemoFirestore();
  const fake = fakeApns();
  setNativePushTestHooks({ store, sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  await saveDevice(TENANT, "student", TOKEN_A);
  pushForNotification({ id: "n1", tenantId: TENANT, userId: "student", type: "assignment", title: "نُشرت درجتك", body: "المقال", targetPath: "/app/project/p1" });
  await settle();
  assert.equal(fake.sent.length, 1);
  const payload = JSON.parse(fake.sent[0].body);
  assert.equal(payload.url, "/app/project/p1");
  assert.equal(payload.aps.alert.title, "لديك إشعار جديد", "no pushKind: the generic text, never the stored title");
  assert.equal(payload.aps.category, "ACADEMIC_NOTICE");

  /* مسارٌ خارجي لا يُمرَّر: يفتح الإشعارات بدلاً منه. */
  pushForNotification({ id: "n2", tenantId: TENANT, userId: "student", title: "x", targetPath: "//evil.example" });
  await settle();
  assert.equal(JSON.parse(fake.sent[1].body).url, "/app/notifications");

  /* مستخدمٌ آخر في المؤسسة لا يتلقّى، ولا من مؤسسةٍ أخرى. */
  pushForNotification({ id: "n3", tenantId: "t2", userId: "student", title: "x" });
  await settle();
  assert.equal(fake.sent.length, 2);

  await store.collection("notificationPreferences").doc(`${TENANT}__student`).set({ push: false });
  pushForNotification({ id: "n4", tenantId: TENANT, userId: "student", title: "x" });
  await settle();
  assert.equal(fake.sent.length, 2);
  assert.ok(apnsPayload({ title: "t" }).includes('"sound":"default"'));
  // أزرار التنبيه: الفئة تُرسل داخل aps فقط إن سُمّيت.
  assert.equal(JSON.parse(apnsPayload({ title: "t", category: "ACADEMIC_NOTICE" })).aps.category, "ACADEMIC_NOTICE");
  assert.equal("category" in JSON.parse(apnsPayload({ title: "t" })).aps, false);
});

test("only the owner can remove a device", async () => {
  setNativePushTestHooks({ store: createDemoFirestore() });
  await saveDevice(TENANT, "owner", TOKEN_A);
  assert.equal(await removeDevice(TOKEN_A, { tenantId: TENANT, userId: "intruder" }), false);
  assert.equal(await removeDevice(TOKEN_A, { tenantId: TENANT, userId: "owner" }), true);
  assert.deepEqual(await devicesFor(TENANT, "owner"), []);
  assert.match(deviceId(TOKEN_A.toUpperCase()), /^[0-9a-f]{64}$/);
  setNativePushTestHooks({ store: null, sender: null });
});

test("the ordinary notification follows the phone's own quiet hours and alert switch: no sound, still delivered", async () => {
  const { setDeviceCalm } = await import("../src/server/native-push");
  const { calmRecord, parseCalm } = await import("../src/server/academic-live-calm");
  const store = createDemoFirestore();
  const fake = fakeApns();
  setNativePushTestHooks({ store, sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  await saveDevice(TENANT, "u1", TOKEN_A);
  await saveDevice(TENANT, "u1", TOKEN_B);
  const at = Date.parse("2026-12-06T20:00:00Z");           // 23:00 in Kuwait
  // Nothing chosen: every phone rings as it always did.
  await pushToUser(TENANT, "u1", { title: "x" }, at);
  assert.deepEqual(fake.sent.map((r) => JSON.parse(r.body).aps.sound), ["default", "default"]);
  // Only the phone that named its own token is changed, and only by its owner.
  const quiet = calmRecord(parseCalm({ quiet: "1320-420", tz: "180", alerts: "1" }));
  assert.equal(await setDeviceCalm({ tenantId: TENANT, userId: "other" }, TOKEN_A, quiet), false, "not the owner");
  assert.equal(await setDeviceCalm({ tenantId: "t2", userId: "u1" }, TOKEN_A, quiet), false, "not the tenant");
  assert.equal(await setDeviceCalm({ tenantId: TENANT, userId: "u1" }, "nope", quiet), false, "not a token");
  assert.equal(await setDeviceCalm({ tenantId: TENANT, userId: "u1" }, "f".repeat(64), quiet), false, "an unknown token creates nothing");
  assert.equal(await setDeviceCalm({ tenantId: TENANT, userId: "u1" }, TOKEN_A, quiet), true);
  fake.sent.length = 0;
  const result = await pushToUser(TENANT, "u1", { title: "x", body: "y", tag: "t" }, at);
  assert.equal(result.sent, 2, "both phones still get the banner");
  const bySound = fake.sent.map((r) => ({ token: String(r.headers[":path"]).split("/").pop(), sound: JSON.parse(r.body).aps.sound }));
  assert.equal(bySound.find((r) => r.token === TOKEN_A)!.sound, undefined, "quiet hours: no sound on that phone");
  assert.equal(bySound.find((r) => r.token === TOKEN_B)!.sound, "default", "the other phone is untouched");
  // Outside the window the same phone rings again; alerts off silences it at any hour.
  fake.sent.length = 0;
  await pushToUser(TENANT, "u1", { title: "x" }, Date.parse("2026-12-06T12:00:00Z"));
  assert.ok(fake.sent.every((r) => JSON.parse(r.body).aps.sound === "default"));
  await setDeviceCalm({ tenantId: TENANT, userId: "u1" }, TOKEN_B, calmRecord(parseCalm({ quiet: "off", alerts: "0" })));
  fake.sent.length = 0;
  await pushToUser(TENANT, "u1", { title: "x" }, Date.parse("2026-12-06T12:00:00Z"));
  assert.equal(JSON.parse(fake.sent.find((r) => String(r.headers[":path"]).endsWith(TOKEN_B))!.body).aps.sound, undefined);
  assert.equal(JSON.parse(apnsPayload({ title: "t", silent: true })).aps.sound, undefined);
});

test("registering the same token again keeps the phone's Lock Screen choices; another person's registration starts clean", async () => {
  const { setDeviceCalm } = await import("../src/server/native-push");
  const { calmRecord, parseCalm } = await import("../src/server/academic-live-calm");
  const store = createDemoFirestore();
  setNativePushTestHooks({ store, sender: createApnsSender({ env: () => apnsEnv, connect: fakeApns().connect as never }) });
  await saveDevice(TENANT, "u1", TOKEN_A);
  await setDeviceCalm({ tenantId: TENANT, userId: "u1" }, TOKEN_A, calmRecord(parseCalm({ quiet: "1320-420", tz: "180", alerts: "0" })));
  const read = async () => (await store.collection("pushDevices").doc(deviceId(TOKEN_A)).get()).data();
  const first = await read();
  assert.ok(first?.calm, "stored");
  await saveDevice(TENANT, "u1", TOKEN_A);
  const again = await read();
  assert.deepEqual(again?.calm, first?.calm, "a re-registration does not wipe the quiet hours");
  assert.equal(again?.createdAt, first?.createdAt);
  await saveDevice(TENANT, "u2", TOKEN_A);
  assert.equal((await read())?.calm, undefined, "another person on this phone starts with no choices of the last one");
  setNativePushTestHooks({ store: null, sender: null });
});

/* ── Lock Screen detail text ──────────────────────────────────────────────── */
async function pushOf(item: Record<string, unknown>, opts: { profile?: Record<string, unknown>; seed?: (store: any) => Promise<void> } = {}) {
  const store = createDemoFirestore();
  const fake = fakeApns();
  setNativePushTestHooks({ store, sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  if (opts.profile) await store.collection("profiles").doc("student").set(opts.profile);
  if (opts.seed) await opts.seed(store);
  await saveDevice(TENANT, "student", TOKEN_A);
  pushForNotification({ id: "n", tenantId: TENANT, userId: "student", ...item } as never);
  await settle();
  assert.equal(fake.sent.length, 1);
  return { payload: JSON.parse(fake.sent[0].body), headers: fake.sent[0].headers, raw: fake.sent[0].body };
}

test("detail: submission, grade, returned, clarification, decisions and deletion show who, which assignment and how much", () => {
  assert.deepEqual(pushTextFor("submission", "ar", { name: "سارة", assignment: "مقال الأدب", attempt: 2 }), { title: "📄 تسليم جديد", body: "سارة · مقال الأدب · محاولة 2" });
  assert.deepEqual(pushTextFor("grade", "ar", { assignment: "مقال الأدب", score: 88, max: 100 }), { title: "📊 درجة مقال الأدب", body: "88/100" });
  assert.deepEqual(pushTextFor("grade", "en", { assignment: "Essay", score: 88, max: 100 }), { title: "📊 Grade · Essay", body: "88/100" });
  assert.deepEqual(pushTextFor("returned", "ar", { assignment: "مقال", reason: "أضف مراجع" }), { title: "↩️ أُعيد مقال", body: "أضف مراجع" });
  assert.deepEqual(pushTextFor("clarification", "ar", { assignment: "مقال", answer: "التسليم PDF فقط" }), { title: "💡 توضيح · مقال", body: "التسليم PDF فقط" });
  assert.deepEqual(pushTextFor("teacher-request", "ar", { approved: true, institution: "جامعة الكويت" }), { title: "✅ قُبل حساب المعلم", body: "جامعة الكويت" });
  assert.deepEqual(pushTextFor("teacher-request", "ar", { approved: false, reason: "بيانات ناقصة" }), { title: "لم يُقبل طلب حساب المعلم", body: "السبب: بيانات ناقصة" });
  const del = pushTextFor("account", "en", { date: "2026-12-30T10:00:00.000Z" });
  assert.equal(del.title, "🗑 Deletion request recorded");
  assert.match(del.body, /Dec 30, 2026/);
  assert.match(pushTextFor("account", "ar", { date: "2026-12-30T10:00:00.000Z" }).body, /^التراجع حتى .*2026/);
});

test("detail: missing variables fall back to the old generic text; free text is cleaned and cut", () => {
  assert.deepEqual(pushTextFor("submission", "ar", {}), { title: "وصل تسليم جديد", body: "افتح التطبيق للمراجعة." });
  assert.deepEqual(pushTextFor(undefined, "en"), { title: "You have a new notification", body: "Open the app to see it." });
  assert.equal(pushTextFor("account", "ar", { date: "" }).title, "تم تسجيل طلبك");
  const long = pushTextFor("returned", "ar", { assignment: "ت".repeat(200), reason: `انظر https://evil.example/x?id=1 ${"س".repeat(400)}` });
  assert.ok(long.title.length <= 60 && long.body.length <= 140, "title <= 60, body <= 140");
  assert.ok(!long.body.includes("https"), "links are stripped from free text");
});

test("detail: grade score hidden by the person's switch, a school institution, a minor policy; shown by default", async () => {
  const vars = { assignment: "مقال", score: 91, max: 100 };
  const shown = await pushOf({ pushKind: "grade", pushVars: vars, title: "x", body: "y" });
  assert.deepEqual(shown.payload.aps.alert, { title: "📊 درجة مقال", body: "91/100" });
  const byUser = await pushOf({ pushKind: "grade", pushVars: vars }, { seed: async (s) => { await s.collection("notificationPreferences").doc(`${TENANT}__student`).set({ push: true, showGradeOnLock: false }); } });
  assert.ok(!byUser.raw.includes("91"), "user switched the score off");
  assert.equal(byUser.payload.aps.alert.title, "📊 درجة مقال");
  const school = await pushOf({ pushKind: "grade", pushVars: vars }, { seed: async (s) => { await s.collection("platform_institutions").doc("i1").set({ tenantId: TENANT, data: { type: "school" } }); } });
  assert.ok(!school.raw.includes("91"), "school institution hides the score");
  const minors = await pushOf({ pushKind: "grade", pushVars: vars }, { seed: async (s) => { await s.collection("platform_minorUserPolicies").doc("m1").set({ tenantId: TENANT, status: "active" }); } });
  assert.ok(!minors.raw.includes("91"), "active minor policy hides the score");
  const draftPolicy = await pushOf({ pushKind: "grade", pushVars: vars }, { seed: async (s) => { await s.collection("platform_minorUserPolicies").doc("m1").set({ tenantId: TENANT, status: "draft" }); } });
  assert.ok(draftPolicy.raw.includes("91/100"), "a draft policy does not hide it");
  const otherTenant = await pushOf({ pushKind: "grade", pushVars: vars }, { seed: async (s) => { await s.collection("platform_institutions").doc("i2").set({ tenantId: "other", data: { type: "school" } }); } });
  assert.ok(otherTenant.raw.includes("91/100"), "another tenant's institution does not matter");
});

test("detail: the text follows the recipient's language, route/tag/thread/category are unchanged", async () => {
  const item = { pushKind: "submission", pushVars: { name: "Sara", assignment: "Essay", attempt: 1 }, type: "assignment", groupKey: "g-9", targetPath: "/app/project/p-77", title: "تسليم جديد: مقال", body: "سارة سلّم" };
  const ar = await pushOf(item);
  assert.deepEqual(ar.payload.aps.alert, { title: "📄 تسليم جديد", body: "Sara · Essay · محاولة 1" });
  const en = await pushOf(item, { profile: { language: "en" } });
  assert.deepEqual(en.payload.aps.alert, { title: "📄 New submission", body: "Sara · Essay · attempt 1" }, "built in the recipient's language, not the actor's");
  for (const r of [ar, en]) {
    assert.equal(r.payload.url, "/app/project/p-77");
    assert.equal(r.payload.aps.category, "ACADEMIC_NOTICE");
    assert.equal(r.payload.aps["thread-id"], "g-9");
    assert.equal(r.headers["apns-collapse-id"], "g-9");
    assert.deepEqual(Object.keys(r.payload.aps.alert).sort(), ["body", "title"]);
  }
  const stored = await pushOf({ pushKind: "grade", title: "STORED-TITLE-SECRET", body: "STORED-BODY-SECRET" });
  assert.ok(!stored.raw.includes("SECRET"), "the stored inbox title/body never reach the push; without vars the generic text is used");
  assert.equal(stored.payload.aps.alert.title, "تم نشر درجة جديدة");
  setNativePushTestHooks({ store: null, sender: null });
});

test("detail: createNotification keeps the full inbox text, stores neither pushKind nor pushVars, and pushes the detail text", async () => {
  const { createNotification } = await import("../src/server/notifications");
  const { DemoSandbox } = await import("../src/server/demoSandbox");
  const fake = fakeApns();
  setNativePushTestHooks({ store: createDemoFirestore(), sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  await saveDevice(TENANT, "student", TOKEN_A);
  const token = DemoSandbox.create(60_000);
  let stored: any = null;
  await new Promise<void>((resolve, reject) => {
    DemoSandbox.run(token, 60_000, () => {
      void (async () => {
        const saved = await createNotification({
          tenantId: TENANT, userId: "student", type: "assignment", priority: "important", channels: ["in_app"], groupKey: "g1",
          title: "تم نشر درجة مقال", body: "درجتك 97/100. افتح الإيصال والتغذية الراجعة.", targetPath: "/app/project/p1",
          pushKind: "grade", pushVars: { assignment: "مقال", score: 97, max: 100 },
        });
        stored = (await DemoSandbox.currentFirestore().collection("notifications").doc(saved.id).get()).data();
      })().then(resolve, reject);
    });
  });
  await settle();
  assert.equal(stored.title, "تم نشر درجة مقال");
  assert.ok(stored.body.includes("97/100"), "inbox keeps the full text");
  assert.equal("pushKind" in stored, false);
  assert.equal("pushVars" in stored, false);
  assert.equal(fake.sent.length, 1);
  const body = JSON.parse(fake.sent[0].body);
  assert.deepEqual(body.aps.alert, { title: "📊 درجة مقال", body: "97/100" });
  assert.equal(body.aps["thread-id"], "g1");
  assert.equal(body.url, "/app/project/p1");
  setNativePushTestHooks({ store: null, sender: null });
});
