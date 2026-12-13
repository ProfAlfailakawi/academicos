/**
 * بطاقة الموعد على أندرويد: الصفحة تمرّر إلى إضافة Capacitor «AcademicLive» (google/android) قائمة المواعيد القادمة من
 * لوحة التحكم، فتُبقي إشعارًا واحدًا بعدّ تنازلي. لا عناوين ولا أسماء ولا درجات تغادر الصفحة: التاريخ والنوع (واجب/مشروع/مناقشة)
 * و«تم التسليم» ومعرّف المشروع فقط. في المتصفح وفي iPhone لا يفعل شيئًا.
 */
type UpcomingItem = { date?: string; type?: string; kind?: string; received?: boolean; projectId?: string };
type LivePlugin = {
  sync?: (o: { items: unknown[]; locale: string; userId: string }) => unknown;
  setActiveUser?: (o: { userId: string }) => unknown;
  clear?: (o?: { preserveTargetUser?: boolean }) => unknown;
  registration?: () => Promise<{ token?: string; deviceId?: string; registrationId?: string; deviceKey?: string; registeredToken?: string; registeredAt?: number; registeredUserId?: string }>;
  markRegistered?: (o: { token: string; deviceKey: string; deviceId: string; registrationId: string; userId: string }) => Promise<{ stored?: boolean }>;
};

function plugin(): LivePlugin | null {
  try {
    if (typeof window === "undefined") return null;
    const cap = (window as unknown as { Capacitor?: { isNativePlatform?: () => boolean; getPlatform?: () => string; Plugins?: { AcademicLive?: LivePlugin } } }).Capacitor;
    if (!cap?.isNativePlatform?.() || cap.getPlatform?.() !== "android") return null;
    return cap.Plugins?.AcademicLive ?? null;
  } catch {
    return null;
  }
}

export const androidLiveAvailable = () => plugin() !== null;

let accountWork: Promise<unknown> = Promise.resolve();
let activeAndroidUserId = "";
export function setActiveAndroidLiveUser(userId: string) {
  activeAndroidUserId = userId;
  const p = plugin();
  if (p?.setActiveUser) quiet(() => p.setActiveUser!({ userId }));
}
export const isActiveAndroidLiveUser = (userId: string) => Boolean(userId) && userId === activeAndroidUserId;
/** Serialize account changes, registration requests and sign-out cleanup so an older dashboard reply cannot win last. */
export function serializeAndroidLive<T>(operation: () => Promise<T>): Promise<T> {
  const next = accountWork.then(operation, operation);
  accountWork = next.then(() => undefined, () => undefined);
  return next;
}

export async function androidLiveRegistration() {
  try { return await plugin()?.registration?.() ?? null; } catch { return null; }
}

export async function markAndroidLiveRegistered(token: string, deviceKey: string, deviceId: string, registrationId: string, userId: string) {
  try { return (await plugin()?.markRegistered?.({ token, deviceKey, deviceId, registrationId, userId }))?.stored === true; } catch { return false; }
}

/** The payload the plugin gets: the titles of the dashboard's entries are dropped here, before anything leaves the page. */
export function androidLiveItems(upcoming: UpcomingItem[]) {
  return upcoming.slice(0, 60).map((u) => ({
    date: String(u.date || "").slice(0, 40),
    type: u.type === "milestone" ? "milestone" : "deadline",
    kind: u.kind === "assignment" || u.kind === "project" || u.kind === "defense" ? u.kind : "",
    received: u.received === true,
    projectId: String(u.projectId || "").slice(0, 120),
  }));
}

function quiet(call: () => unknown) {
  try {
    const result = call() as { catch?: (fn: () => void) => unknown } | undefined;
    if (result && typeof result.catch === "function") result.catch(() => {});
  } catch {
    /* the card is an extra: it never fails the page */
  }
}

export function syncAndroidLive(upcoming: UpcomingItem[], locale: string, userId: string) {
  if (!userId || userId !== activeAndroidUserId) return;
  const p = plugin();
  if (p?.sync) quiet(() => p.sync!({ items: androidLiveItems(upcoming), locale: locale === "en" ? "en" : "ar", userId }));
}

export async function clearAndroidLiveAndWait() {
  return serializeAndroidLive(async () => {
    try { await plugin()?.clear?.(); } catch { /* local card cleanup remains best effort */ }
  });
}

/** Used only from a serialized registration operation; does not enqueue behind itself. */
export async function clearAndroidLiveNow() {
  try { await plugin()?.clear?.({ preserveTargetUser: true }); } catch { /* local card cleanup remains best effort */ }
}
