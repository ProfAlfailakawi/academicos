import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { EventEmitter } from "node:events";
import { createDemoFirestore } from "../src/server/demoFirestore";
import { createApnsSender, apnsPayload } from "../src/server/apns-push";
import {
  deviceId, devicesFor, pushForNotification, pushToUser, removeDevice, saveDevice, setNativePushTestHooks,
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

/* ── Notification privacy ─────────────────────────────────────────────────── */
const SENSITIVE = ["سارة المطيري", "Sara Almutairi", "مقال الأدب الحديث", "Modern Lit Essay", "97/100", "88.5", "0551234567", "sara@example.com", "لماذا اخترنا هذه المنهجية؟", "تعليق المعلم السري", "KWD 25", "CONFIDENTIAL-REASON"];

async function pushOf(item: Record<string, unknown>, profile?: Record<string, unknown>) {
  const store = createDemoFirestore();
  const fake = fakeApns();
  setNativePushTestHooks({ store, sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  if (profile) await store.collection("profiles").doc("student").set(profile);
  await saveDevice(TENANT, "student", TOKEN_A);
  pushForNotification({ id: "n", tenantId: TENANT, userId: "student", ...item } as never);
  await settle();
  assert.equal(fake.sent.length, 1);
  return { payload: JSON.parse(fake.sent[0].body), headers: fake.sent[0].headers, raw: fake.sent[0].body };
}

test("privacy: every push kind carries no name, title, score, phone, email, free text or amount; route, tag and thread are unchanged", async () => {
  const kinds = ["grade", "returned", "submission", "clarification", "teacher-request", "account", "generic", undefined] as const;
  for (const kind of kinds) {
    for (const language of ["ar", "en", "tr"]) {
      const { payload, raw, headers } = await pushOf({
        pushKind: kind, type: "assignment", groupKey: "clarification:thread-9", targetPath: "/app/project/p-77",
        title: `تم نشر درجة ${SENSITIVE[2]} — ${SENSITIVE[0]} ${SENSITIVE[4]}`,
        body: SENSITIVE.join(" | "),
      }, { language });
      for (const secret of SENSITIVE) assert.ok(!raw.includes(secret), `${kind}/${language} leaked ${secret}`);
      assert.ok(!/\d{2,}/.test(`${payload.aps.alert.title} ${payload.aps.alert.body}`), "no digits or counts of anything personal");
      assert.equal(payload.url, "/app/project/p-77", "route unchanged");
      assert.equal(payload.aps.category, "ACADEMIC_NOTICE");
      assert.equal(payload.aps["thread-id"], "clarification:thread-9");
      assert.equal(headers["apns-collapse-id"], "clarification:thread-9", "tag/collapse id still computed from the original groupKey");
      assert.ok(payload.aps.alert.title.length > 0 && payload.aps.alert.body.length > 0);
    }
  }
});

test("privacy: Arabic and English text per kind, and an old app still gets a normal alert title and body", async () => {
  const ar = await pushOf({ pushKind: "grade", title: "x", body: "y" });
  assert.deepEqual(ar.payload.aps.alert, { title: "تم نشر درجة جديدة", body: "افتح التطبيق للاطلاع على التفاصيل." });
  const en = await pushOf({ pushKind: "submission", title: "x", body: "y" }, { language: "en" });
  assert.deepEqual(en.payload.aps.alert, { title: "New submission received", body: "Open the app to review it." });
  assert.equal((await pushOf({ pushKind: "returned" })).payload.aps.alert.title, "أُعيد تسليم للمراجعة");
  assert.equal((await pushOf({ pushKind: "clarification" })).payload.aps.alert.title, "وصل توضيح جديد على أحد مشاريعك");
  assert.equal((await pushOf({ pushKind: "teacher-request" })).payload.aps.alert.title, "وصل قرار بشأن طلبك");
  assert.equal((await pushOf({ pushKind: "account" })).payload.aps.alert.title, "تم تسجيل طلبك");
  assert.deepEqual(Object.keys(ar.payload.aps.alert).sort(), ["body", "title"], "the alert shape old apps read is unchanged");
  assert.equal(ar.payload.aps["thread-id"], "notice", "thread-id is the unchanged tag");
  setNativePushTestHooks({ store: null, sender: null });
});

test("privacy: createNotification keeps the full text in the inbox record, strips pushKind, and pushes only the generic text", async () => {
  const { createNotification } = await import("../src/server/notifications");
  const { DemoSandbox } = await import("../src/server/demoSandbox");
  const fake = fakeApns();
  setNativePushTestHooks({ store: createDemoFirestore(), sender: createApnsSender({ env: () => apnsEnv, connect: fake.connect as never }) });
  await saveDevice(TENANT, "student", TOKEN_A);
  const token = DemoSandbox.create(60_000);
  let saved: any = null;
  let stored: any = null;
  const done = new Promise<void>((resolve, reject) => {
    DemoSandbox.run(token, 60_000, () => {
      void (async () => {
        saved = await createNotification({
          tenantId: TENANT, userId: "student", type: "assignment", priority: "important", channels: ["in_app"], groupKey: "g1",
          title: `تم نشر درجة ${SENSITIVE[2]}`, body: `درجتك ${SENSITIVE[4]}`, targetPath: "/app/project/p1", pushKind: "grade",
        });
        stored = (await DemoSandbox.currentFirestore().collection("notifications").doc(saved.id).get()).data();
      })().then(resolve, reject);
    });
  });
  await done;
  await settle();
  assert.ok(stored.title.includes(SENSITIVE[2]) && stored.body.includes(SENSITIVE[4]), "inbox keeps the full text");
  assert.equal("pushKind" in stored, false, "pushKind is not stored");
  assert.equal(fake.sent.length, 1);
  const body = JSON.parse(fake.sent[0].body);
  assert.equal(body.aps.alert.title, "تم نشر درجة جديدة");
  assert.equal(body.aps["thread-id"], "g1");
  assert.equal(body.url, "/app/project/p1");
  assert.ok(!fake.sent[0].body.includes(SENSITIVE[2]) && !fake.sent[0].body.includes(SENSITIVE[4]));
  setNativePushTestHooks({ store: null, sender: null });
});
