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
 * Lock Screen text. The owner wants the notice to say what happened (who, which assignment, how much) so nobody has to open the
 * app to find out: an icon, a short title and one line. The text is built HERE, in the RECIPIENT's language
 * (profiles/{userId}.language), from `pushVars` that each call site passes next to `pushKind`; the stored inbox title/body (built
 * in the ACTOR's language) are never copied. With no pushKind, or when a kind's variables are missing, the old generic text is
 * used. The inbox, bell and email keep the full text as before.
 *
 * Grade scores are the one sensitive field: shown by default, but hidden for school / minor tenants (an institution record typed
 * as a school, or an active minor-user policy) and for any person who switched «show the grade on the Lock Screen» off.
 */
export type PushKind = "grade" | "returned" | "submission" | "clarification" | "teacher-request" | "account" | "generic";

export type PushVars = {
  assignment?: string; name?: string; attempt?: number | string; score?: number | string; max?: number | string;
  reason?: string; answer?: string; institution?: string; approved?: boolean; date?: string;
};

type Text = { title: string; body: string };
type Lang = "ar" | "en";

const GENERIC: Record<PushKind, { ar: [string, string]; en: [string, string] }> = {
  grade: { ar: ["تم نشر درجة جديدة", "افتح التطبيق للاطلاع على التفاصيل."], en: ["A new grade is available", "Open the app to see the details."] },
  returned: { ar: ["أُعيد تسليم للمراجعة", "افتح التطبيق لمراجعة الملاحظات."], en: ["A submission was returned", "Open the app to review the notes."] },
  submission: { ar: ["وصل تسليم جديد", "افتح التطبيق للمراجعة."], en: ["New submission received", "Open the app to review it."] },
  clarification: { ar: ["وصل توضيح جديد على أحد مشاريعك", "افتح التطبيق لقراءته."], en: ["A new clarification on one of your projects", "Open the app to read it."] },
  "teacher-request": { ar: ["وصل قرار بشأن طلبك", "افتح الإعدادات للاطلاع عليه."], en: ["A decision on your request is ready", "Open Settings to see it."] },
  account: { ar: ["تم تسجيل طلبك", "التفاصيل في الإعدادات."], en: ["Your request was recorded", "The details are in Settings."] },
  generic: { ar: ["لديك إشعار جديد", "افتح التطبيق للاطلاع عليه."], en: ["You have a new notification", "Open the app to see it."] },
};

const TITLE_MAX = 60;
const BODY_MAX = 140;
const URL_OR_ID = /https?:\/\/\S+|www\.\S+|\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b|\b[0-9a-f]{24,}\b/gi;

/** Free text typed by a person: links and long ids removed, whitespace collapsed, cut to `max` characters. */
export function cleanPushText(value: unknown, max: number): string {
  const text = String(value ?? "").replace(URL_OR_ID, " ").replace(/\s+/g, " ").trim();
  return text.length > max ? `${text.slice(0, Math.max(0, max - 1)).trimEnd()}…` : text;
}

const clip = (title: string, body: string): Text => ({ title: cleanPushText(title, TITLE_MAX), body: cleanPushText(body, BODY_MAX) });
const has = (v: unknown) => cleanPushText(v, 200).length > 0;
const num = (v: unknown) => (v === undefined || v === null || v === "" ? "" : String(v));

/** A date (ISO or date-only) in the recipient's language; unparseable input is returned as typed. */
export function formatPushDate(value: unknown, lang: Lang): string {
  const raw = String(value ?? "").trim();
  if (!raw) return "";
  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return cleanPushText(raw, 40);
  return new Intl.DateTimeFormat(lang === "ar" ? "ar-u-nu-latn" : "en", { dateStyle: "medium", timeZone: "UTC" }).format(d);
}

export const langOf = (language?: string): Lang => (String(language || "ar").toLowerCase().startsWith("ar") ? "ar" : "en");

/**
 * The visible push text. `showGrade` false hides the score (title only mentions the assignment). Anything but Arabic gets English
 * (the app is bilingual on the Lock Screen). Missing variables fall back to the generic text of the kind.
 */
export function pushTextFor(kind: PushKind | undefined, language?: string, vars: PushVars = {}, opts: { showGrade?: boolean } = {}): Text {
  const lang = langOf(language);
  const k: PushKind = kind && kind in GENERIC ? kind : "generic";
  const generic = (): Text => ({ title: GENERIC[k][lang][0], body: GENERIC[k][lang][1] });
  const ar = lang === "ar";
  switch (k) {
    case "submission":
      if (!has(vars.name) || !has(vars.assignment)) return generic();
      return clip(ar ? "📄 تسليم جديد" : "📄 New submission",
        `${cleanPushText(vars.name, 40)} · ${cleanPushText(vars.assignment, 60)}${num(vars.attempt) ? ` · ${ar ? "محاولة" : "attempt"} ${num(vars.attempt)}` : ""}`);
    case "grade": {
      if (!has(vars.assignment)) return generic();
      const title = ar ? `📊 درجة ${cleanPushText(vars.assignment, 40)}` : `📊 Grade · ${cleanPushText(vars.assignment, 40)}`;
      if (opts.showGrade === false || !num(vars.score) || !num(vars.max)) {
        return clip(title, ar ? "نُشرت درجتك. افتح التطبيق للاطلاع عليها." : "Your grade is published. Open the app to see it.");
      }
      return clip(title, `${num(vars.score)}/${num(vars.max)}`);
    }
    case "returned": {
      if (!has(vars.assignment)) return generic();
      const title = ar ? `↩️ أُعيد ${cleanPushText(vars.assignment, 40)}` : `↩️ Returned · ${cleanPushText(vars.assignment, 40)}`;
      const reason = cleanPushText(vars.reason, 100);
      return clip(title, reason || (ar ? "راجع ملاحظات المعلم ثم أعد التسليم." : "Review the instructor's notes, then resubmit."));
    }
    case "clarification":
      if (!has(vars.assignment) || !has(vars.answer)) return generic();
      return clip(ar ? `💡 توضيح · ${cleanPushText(vars.assignment, 40)}` : `💡 Clarification · ${cleanPushText(vars.assignment, 40)}`, cleanPushText(vars.answer, 120));
    case "teacher-request":
      if (vars.approved === true) {
        return clip(ar ? "✅ قُبل حساب المعلم" : "✅ Teacher account approved", cleanPushText(vars.institution, 100) || (ar ? "أصبح بإمكانك إنشاء المقررات." : "You can now create courses."));
      }
      if (vars.approved === false) {
        return clip(ar ? "لم يُقبل طلب حساب المعلم" : "Teacher account not approved", has(vars.reason) ? `${ar ? "السبب" : "Reason"}: ${cleanPushText(vars.reason, 100)}` : GENERIC[k][lang][1]);
      }
      return generic();
    case "account": {
      const date = formatPushDate(vars.date, lang);
      if (!date) return generic();
      return clip(ar ? "🗑 سُجّل طلب الحذف" : "🗑 Deletion request recorded", ar ? `التراجع حتى ${date}` : `You can undo until ${date}`);
    }
    default:
      return generic();
  }
}

const SCHOOL_TYPES = new Set(["school", "k12", "k-12", "primary", "secondary", "high_school", "highschool", "kindergarten", "مدرسة"]);

/**
 * Whether a score may show on this person's Lock Screen. Default yes. No when the person turned it off
 * (notificationPreferences.showGradeOnLock === false), the institution is a school or marks itself hide-grade, or the tenant has an
 * active minor-user policy. A read that fails hides it (safe side).
 */
export async function gradeVisibleOnLock(tenantId: string, userId: string): Promise<boolean> {
  try {
    const pref = await store().collection(PREFERENCES).doc(`${tenantId}__${userId}`).get();
    if (pref.exists && pref.data()?.showGradeOnLock === false) return false;
    const institutions = await store().collection("platform_institutions").where("tenantId", "==", tenantId).limit(20).get();
    for (const doc of institutions.docs) {
      const row = doc.data() || {};
      if (row.deletedAt) continue;
      const data = row.data || {};
      const kind = String(data.type || data.kind || data.institutionType || "").toLowerCase();
      if (SCHOOL_TYPES.has(kind) || data.hideGradeOnLock === true) return false;
    }
    const minors = await store().collection("platform_minorUserPolicies").where("tenantId", "==", tenantId).limit(20).get();
    for (const doc of minors.docs) {
      const row = doc.data() || {};
      if (!row.deletedAt && row.status === "active") return false;
    }
    return true;
  } catch {
    return false;
  }
}

/** يُستدعى بعد حفظ كل إشعار شخصي. يُطلق ولا يُنتظر. */
export function pushForNotification(item: { tenantId: string; userId: string; title?: string; body?: string; targetPath?: string; groupKey?: string; type?: string; id: string; pushKind?: PushKind; pushVars?: PushVars }) {
  if (!item.userId || !item.tenantId || !sender.configured()) return;
  if (!storeOverride && DemoSandbox.currentFirestore()) return;
  const url = item.targetPath && item.targetPath.startsWith("/") && !item.targetPath.startsWith("//") ? item.targetPath : "/app/notifications";
  /* tag/url come from the ORIGINAL item (unchanged); only the visible title/body are built from pushKind + pushVars. */
  const tag = (item.groupKey || item.type || "notice").slice(0, 64);
  void (async () => {
    let language = "ar";
    try {
      const profile = await store().collection("profiles").doc(item.userId).get();
      if (profile.exists && typeof profile.data()?.language === "string") language = profile.data().language;
    } catch { /* the Arabic text is the safe default */ }
    const showGrade = item.pushKind === "grade" ? await gradeVisibleOnLock(item.tenantId, item.userId) : true;
    const text = pushTextFor(item.pushKind, language, item.pushVars || {}, { showGrade });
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
