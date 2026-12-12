import { createHash } from "node:crypto";
import { getAppFirestore } from "./firebase-services";
import { DemoSandbox } from "./demoSandbox";
import { calmFromStored, soundAllowed } from "./academic-live-calm";
import { APNS_TOKEN_PATTERN, createApnsSender, type ApnsSender, type PushMessage } from "./apns-push";

/*
 * تنبيهات تطبيق iOS (APNs).
 *
 * داخل التطبيق يسجّل الجهاز نفسه لدى Apple بلمسةٍ واحدة على «فعّل التنبيهات»،
 * فيُحفظ توكنه في pushDevices مربوطاً بالمستخدم والمؤسسة. ومن ثَمّ كل إشعارٍ
 * شخصي يُنشأ في مخزن الإشعارات (notifications.ts) يصل كذلك إلى أجهزة صاحبه،
 * ولمسُه يفتح targetPath.
 *
 *   ١. بلا مفاتيح APNs في البيئة لا يُرسل شيء ولا يظهر خطأ.
 *   ٢. التوكن الذي ترفضه Apple (410 / BadDeviceToken / Unregistered) يُحذف.
 *   ٣. الإرسال لا يُعطّل الطلب ولا يُسقطه.
 *   ٤. الصندوق التجريبي لا يُنبّه أحداً.
 */

const COLLECTION = "pushDevices";
const PREFERENCES = "notificationPreferences";

let storeOverride: any = null;
let sender: ApnsSender = createApnsSender();

const store = (): any => storeOverride || getAppFirestore();

/** للاختبار: مخزنٌ في الذاكرة ومرسِلٌ بعميل HTTP/2 محاكى. */
export function setNativePushTestHooks(hooks: { store?: any; sender?: ApnsSender | null }) {
  if ("store" in hooks) storeOverride = hooks.store || null;
  if ("sender" in hooks) sender = hooks.sender || createApnsSender();
}

export const isValidDeviceToken = (token: unknown): token is string => typeof token === "string" && APNS_TOKEN_PATTERN.test(token);

/** بصمة التوكن كما تحسبها الواجهة (sha256 لـ "apns:<token>") — ومعرّف المستند. */
export const deviceId = (token: string) => createHash("sha256").update(`apns:${token.toLowerCase()}`).digest("hex");

export async function saveDevice(tenantId: string, userId: string, token: string) {
  const at = new Date().toISOString();
  const id = deviceId(token);
  const ref = store().collection(COLLECTION).doc(id);
  // The same person registering the same token again keeps the Lock Screen choices stored on it (a plain set() would wipe `calm`,
  // and the ordinary notification would ring in quiet hours until the next settings post). Another person starts clean.
  const existing = await ref.get();
  const prior = existing.exists ? existing.data() : null;
  const same = !!prior && prior.userId === userId && prior.tenantId === tenantId;
  await ref.set({
    token: token.toLowerCase(), tenantId, userId, platform: "ios", createdAt: same && prior?.createdAt ? prior.createdAt : at, updatedAt: at,
    ...(same && prior?.calm ? { calm: prior.calm } : {}),
  });
  return id;
}

export async function removeDevice(token: string, owner?: { tenantId: string; userId: string }) {
  const ref = store().collection(COLLECTION).doc(deviceId(token));
  if (owner) {
    const snap = await ref.get();
    const data = snap.exists ? snap.data() : null;
    if (!data || data.userId !== owner.userId || data.tenantId !== owner.tenantId) return false;
  }
  await ref.delete();
  return true;
}

/**
 * The person's Lock Screen choices (quiet hours, the alert switch) for ONE of their phones, kept on that phone's push record so the
 * ordinary notification follows them too: outside them it rings as it always did, inside them it arrives with no sound. The phone
 * proves which token is its own only by being signed in as the record's owner.
 */
export async function setDeviceCalm(owner: { tenantId: string; userId: string }, token: string, calm: Record<string, unknown>): Promise<boolean> {
  if (!isValidDeviceToken(token)) return false;
  const ref = store().collection(COLLECTION).doc(deviceId(token));
  const snap = await ref.get();
  const data = snap.exists ? snap.data() : null;
  if (!data || data.userId !== owner.userId || data.tenantId !== owner.tenantId) return false;
  await ref.set({ calm }, { merge: true });
  return true;
}

export async function devicesFor(tenantId: string, userId: string): Promise<string[]> {
  const snap = await store().collection(COLLECTION).where("tenantId", "==", tenantId).where("userId", "==", userId).limit(20).get();
  return snap.docs.map((doc: any) => String(doc.data()?.token || "")).filter(Boolean);
}

async function pushAllowed(tenantId: string, userId: string) {
  const doc = await store().collection(PREFERENCES).doc(`${tenantId}__${userId}`).get();
  /* لا تفضيلات محفوظة: تسجيلُ الجهاز نفسه هو الموافقة. وإطفاءُ «إشعارات فورية» يُسكته. */
  return !doc.exists || doc.data()?.push !== false;
}

export async function pushToUser(tenantId: string, userId: string, message: PushMessage, nowMs: number = Date.now()) {
  if (!sender.configured()) return { sent: 0, dropped: 0 };
  if (!(await pushAllowed(tenantId, userId))) return { sent: 0, dropped: 0 };
  let sent = 0;
  let dropped = 0;
  const snap = await store().collection(COLLECTION).where("tenantId", "==", tenantId).where("userId", "==", userId).limit(20).get();
  for (const doc of snap.docs) {
    const token = String(doc.data()?.token || "");
    if (!token) continue;
    // A phone whose person chose quiet hours (or turned alerts off) gets this banner with no sound; every other phone is as before.
    const quiet = !soundAllowed(calmFromStored(doc.data()?.calm), nowMs);
    const result = await sender.send(token, quiet ? { ...message, silent: true } : message, message.tag ? { collapseId: message.tag } : {});
    if (result.ok) sent += 1;
    else if (result.gone) { await removeDevice(token); dropped += 1; }
  }
  return { sent, dropped };
}

/*
 * Notification privacy. A push is read on a Lock Screen, so it carries only WHAT KIND of thing happened, never who, which
 * assignment, what grade, or any text a person typed. The full detail stays in the in-app inbox (behind login) and the app opens
 * the notification's targetPath to show it. The visible text is chosen ONLY by `pushKind` (set by each call site); the stored
 * notification title/body are never copied into the push, so a new call site that forgets `pushKind` still gets the generic text.
 */
export type PushKind = "grade" | "returned" | "submission" | "clarification" | "teacher-request" | "account" | "generic";

const KIND_TEXT: Record<PushKind, { ar: [string, string]; en: [string, string] }> = {
  grade: { ar: ["تم نشر درجة جديدة", "افتح التطبيق للاطلاع على التفاصيل."], en: ["A new grade is available", "Open the app to see the details."] },
  returned: { ar: ["أُعيد تسليم للمراجعة", "افتح التطبيق لمراجعة الملاحظات."], en: ["A submission was returned", "Open the app to review the notes."] },
  submission: { ar: ["وصل تسليم جديد", "افتح التطبيق للمراجعة."], en: ["New submission received", "Open the app to review it."] },
  clarification: { ar: ["وصل توضيح جديد على أحد مشاريعك", "افتح التطبيق لقراءته."], en: ["A new clarification on one of your projects", "Open the app to read it."] },
  "teacher-request": { ar: ["وصل قرار بشأن طلبك", "افتح الإعدادات للاطلاع عليه."], en: ["A decision on your request is ready", "Open Settings to see it."] },
  account: { ar: ["تم تسجيل طلبك", "التفاصيل في الإعدادات."], en: ["Your request was recorded", "The details are in Settings."] },
  generic: { ar: ["لديك إشعار جديد", "افتح التطبيق للاطلاع عليه."], en: ["You have a new notification", "Open the app to see it."] },
};

/** The visible push text for a kind. Anything but Arabic gets English (the app is bilingual on the Lock Screen). */
export function pushTextFor(kind: PushKind | undefined, language?: string): { title: string; body: string } {
  const row = KIND_TEXT[kind && kind in KIND_TEXT ? kind : "generic"];
  const [title, body] = String(language || "ar").toLowerCase().startsWith("ar") ? row.ar : row.en;
  return { title, body };
}

/** يُستدعى بعد حفظ كل إشعار شخصي. يُطلق ولا يُنتظر. */
export function pushForNotification(item: { tenantId: string; userId: string; title?: string; body?: string; targetPath?: string; groupKey?: string; type?: string; id: string; pushKind?: PushKind }) {
  if (!item.userId || !item.tenantId || !sender.configured()) return;
  if (!storeOverride && DemoSandbox.currentFirestore()) return;
  const url = item.targetPath && item.targetPath.startsWith("/") && !item.targetPath.startsWith("//") ? item.targetPath : "/app/notifications";
  /* tag/url come from the ORIGINAL item (unchanged); only the visible title/body are replaced. */
  const tag = (item.groupKey || item.type || "notice").slice(0, 64);
  void (async () => {
    let language = "ar";
    try {
      const profile = await store().collection("profiles").doc(item.userId).get();
      if (profile.exists && typeof profile.data()?.language === "string") language = profile.data().language;
    } catch { /* the Arabic text is the safe default */ }
    const text = pushTextFor(item.pushKind, language);
    await pushToUser(item.tenantId, item.userId, {
      title: text.title,
      body: text.body,
      url,
      tag,
      /* أزرار «فتح» و«كل الإشعارات» تفتح التطبيق فقط ولا تغيّر شيئاً من شاشة القفل. */
      category: "ACADEMIC_NOTICE",
    });
  })().catch(() => undefined);
}

export const nativePushConfigured = () => sender.configured();
