/**
 * جسر بيانات الصفحة إلى الشاشات الأصلية في تطبيق Apple (apple/ios/App/App/Screens).
 *
 * الجلسة هنا رمز Firebase (ID token) ورمز App Check وترويسات ثقة الجهاز، وكلها تعيش في الصفحة فقط.
 * فلا يملك التطبيق الأصلي شيئًا منها: يقرأ لقطة قراءة صغيرة (`window.__nativeData` + الحدث `native-data`)،
 * وأي طلب أصلي إلى الخادم يمرّ من `window.__nativeRequest` — دالةٌ تنفّذ fetch داخل الصفحة نفسها بترويساتها،
 * فلا يخرج رمز ولا ترويسة إلى Swift. في المتصفح وفي أندرويد لا يقرأ شيئًا من هذا أحد.
 *
 * قائمة مغلقة: لا يمرّ إلا ما تحتاجه الشاشات الأصلية (المشاريع، التقويم، الإشعارات، مقررات الأستاذ)،
 * وما عداها يُرفض هنا قبل أن يصل إلى الشبكة. لا أسعار ولا باقات ولا فوترة (App Store 3.1.1).
 */
export type NativeData = {
  v: 1;
  /** مفتاح الكاش الأصلي: معرّف الحساب؛ null = زائر. */
  account: string | null;
  authenticated: boolean;
  /** دور الحساب كما يعرفه الخادم (للعرض فقط؛ الخادم هو الفيصل). */
  role: string | null;
  /** لغة الصفحة الحالية (الأصلي يعرض العربية والإنجليزية فقط؛ غيرهما يبقى ويبًا). */
  locale: string;
  /** المسار الحالي للصفحة: الشاشة الأصلية تظهر فقط حين يكون المسار جذر وجهتها. */
  path: string;
  /** البيئة التجريبية المعزولة (بيانات وهمية، لا حساب حقيقي). */
  demo: boolean;
};

export function buildNativeData(input: {
  accountId?: string | null;
  role?: string | null;
  authenticated: boolean;
  locale?: string | null;
  path?: string | null;
  demo?: boolean;
}): NativeData {
  const key = input.accountId ? String(input.accountId).slice(0, 80) : null;
  const authed = input.authenticated && !!key;
  return {
    v: 1,
    account: authed ? key : null,
    authenticated: authed,
    role: authed && input.role ? String(input.role).slice(0, 40) : null,
    locale: String(input.locale || "ar").slice(0, 8),
    path: String(input.path || "").split(/[?#]/)[0].slice(0, 200),
    demo: authed && !!input.demo,
  };
}

export function publishNativeData(data: NativeData) {
  if (typeof window === "undefined") return;
  (window as any).__nativeData = data;
  try {
    window.dispatchEvent(new Event("native-data"));
  } catch {
    /* */
  }
}

/** الخروج من الحساب أو مغادرة التخطيط: لا يبقى شيء من صاحبه عند الغلاف. */
export function clearNativeData() {
  if (typeof window === "undefined") return;
  (window as any).__nativeData = null;
  try {
    window.dispatchEvent(new Event("native-data"));
  } catch {
    /* */
  }
}

const ID = "[A-Za-z0-9_-]{1,80}";
const ALLOWED: Record<string, RegExp[]> = {
  GET: [
    /^\/api\/(projects|dashboard|notifications|notification-preferences|courses|faculty\/automation)$/,
  ],
  POST: [
    /^\/api\/notifications\/read-all$/,
    /^\/api\/courses$/,
    new RegExp(`^/api/courses/${ID}/join-codes$`),
    /^\/api\/faculty\/copilot$/,
    // Deadline Live Activity: the phone hands its push tokens to the server through the signed-in page.
    /^\/api\/academic-live\/(register|start-token)$/,
    // Home Screen widgets: the app asks for its widgets' read-only key through the signed-in page.
    /^\/api\/widget\/enroll$/,
  ],
  PATCH: [
    // Announcements reach the list as `announcement:<uuid>` (listNotifications), and the page marks them like any other.
    new RegExp(`^/api/notifications/(announcement:)?${ID}/(read|state)$`),
    /^\/api\/notification-preferences$/,
  ],
};

/** هل يحقّ لشاشة أصلية أن تطلب هذا؟ (مسار نسبي إلى /api فقط، بلا مضيف ولا مسارات التفافية.) */
export function isNativeApiRequest(method: string, path: string): boolean {
  if (typeof path !== "string" || !path.startsWith("/api/") || path.includes("..") || path.includes("//")) return false;
  const bare = path.split("?")[0];
  const rules = ALLOWED[String(method || "").toUpperCase()];
  return !!rules && rules.some((r) => r.test(bare));
}

export type NativeRequestInput = {
  method: string;
  path: string;
  body?: string | null;
  headers?: Record<string, string>;
  timeoutMs?: number;
};
export type NativeRequestResult = { status: number; type: string; text: string };

/** يسجّل منفّذ الطلبات الأصلية. `perform` تضيف ترويسات الصفحة (الرمز، App Check، الثقة) وتعيد المحاولة برمز جديد عند الانتهاء. */
export function registerNativeRequest(
  perform: (input: NativeRequestInput) => Promise<NativeRequestResult>,
) {
  if (typeof window === "undefined") return () => {};
  const fn = async (input: NativeRequestInput): Promise<NativeRequestResult> => {
    if (!input || !isNativeApiRequest(input.method, input.path)) {
      return { status: 403, type: "application/json", text: JSON.stringify({ error: "NATIVE_REQUEST_NOT_ALLOWED", code: "NATIVE_REQUEST_NOT_ALLOWED" }) };
    }
    return perform(input);
  };
  (window as any).__nativeRequest = fn;
  return () => {
    if ((window as any).__nativeRequest === fn) delete (window as any).__nativeRequest;
  };
}
