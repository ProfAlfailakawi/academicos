/**
 * «حسابٌ واحد» في المتصفح وتطبيق iPhone: نداءات الخادم، وصفحة العودة، وجسر ورقة الدخول.
 *
 * - المتصفح: الخادم يعيد رابط المزوّد و`bind` (سرٌّ لهذا التبويب). نحفظ `bind` في sessionStorage ثم
 *   ننتقل؛ صفحة العودة (/auth/identity/:provider/return) تقرؤه وتمحوه، فعودةٌ مزروعة في متصفحٍ آخر
 *   لا تكتمل. رمز الهوية في «#» يُقرأ ويُمحى من العنوان قبل أن يُرسم أي شيء (main.tsx).
 * - تطبيق iPhone (iOS 17.4+): الصفحة تولّد verifier وتسجّل challenge = SHA-256(verifier) عند الخادم، ثم
 *   تطلب من التطبيق فتح ورقة ASWebAuthenticationSession. الورقة تعيد كوداً لمرةٍ واحدة لا يُصرف إلا مع
 *   الـverifier الذي بقي في هذه الصفحة.
 * - Android وتطبيق Mac ونسخ iPhone الأقدم: لا أزرار (لا ورقة آمنة لها بعد).
 */
import { identityApiRequest } from "./api";
import {
  IDENTITY_AUTHORIZE_URL_PATTERN,
  IDENTITY_BIND_STORAGE_KEY,
  IDENTITY_RETURN_PATH_PATTERN,
  IDENTITY_TOKEN_PATTERN,
  isIdentityOutcome,
  isIdentityProvider,
  type IdentityOutcome,
  type IdentityProvider,
} from "./linked-sign-in";

export type IdentitySurface = "web" | "ios-sheet" | "none";
export type IdentityEnv = { userAgent: string; capacitorNative: boolean; iosSheetBridge: boolean };

/** اسم جسر الورقة في تطبيق iPhone، والحدث الذي يعيد به النتيجة (apple/ios/App/App/Screens/Logic/IdentitySheetLogic.swift). */
export const IOS_IDENTITY_HANDLER = "academicosIdentity";
export const IOS_IDENTITY_EVENT = "academicos-identity";

/** أين تظهر الأزرار. دالة نقية تُختبر بلا متصفح. */
export function identitySurface(env: IdentityEnv): IdentitySurface {
  if (/AcademicOSMac/.test(env.userAgent)) return "none";
  if (env.iosSheetBridge) return "ios-sheet";
  if (env.capacitorNative) return "none";
  return "web";
}

type WebkitWindow = Window & {
  webkit?: { messageHandlers?: Record<string, { postMessage: (body: unknown) => void } | undefined> };
  Capacitor?: { isNativePlatform?: () => boolean };
};

export function currentIdentityEnv(): IdentityEnv {
  if (typeof window === "undefined") return { userAgent: "", capacitorNative: false, iosSheetBridge: false };
  const w = window as WebkitWindow;
  let capacitorNative = false;
  try {
    capacitorNative = Boolean(w.Capacitor?.isNativePlatform?.());
  } catch {
    capacitorNative = false;
  }
  return {
    userAgent: typeof navigator !== "undefined" ? navigator.userAgent || "" : "",
    capacitorNative,
    iosSheetBridge: Boolean(w.webkit?.messageHandlers?.[IOS_IDENTITY_HANDLER]),
  };
}

/* ── صفحة العودة ─────────────────────────────────────────────────────────────── */
export type CapturedReturn = { provider: IdentityProvider; state: string; idToken: string; error: string };
let captured: CapturedReturn | null = null;

/**
 * يقرأ «#» صفحة العودة ويمحوه من العنوان وسجلّ التنقّل فوراً. يُنادى أول شيءٍ في main.tsx،
 * فلا يبقى رمز الهوية في العنوان ولا يراه شيءٌ آخر في الصفحة.
 */
export function captureIdentityReturn(
  location: Pick<Location, "pathname" | "hash" | "search">,
  history: Pick<History, "replaceState" | "state">,
): CapturedReturn | null {
  const match = IDENTITY_RETURN_PATH_PATTERN.exec(location.pathname);
  if (!match) return null;
  const params = new URLSearchParams(String(location.hash || "").replace(/^#/, ""));
  try {
    history.replaceState(history.state, "", location.pathname);
  } catch {
    /* لا شيء: العنوان يبقى، والصفحة تكمل */
  }
  const provider = match[1];
  if (!isIdentityProvider(provider)) return null;
  captured = {
    provider,
    state: String(params.get("state") || "").slice(0, 200),
    idToken: String(params.get("id_token") || "").slice(0, 8192),
    error: String(params.get("error") || "").slice(0, 64),
  };
  return captured;
}

/** ما التقطته صفحة العودة، مرةً واحدة. */
export function takeCapturedReturn(): CapturedReturn | null {
  const value = captured;
  captured = null;
  return value;
}

/** سرّ الربط الذي حفظته الصفحة التي بدأت، مرةً واحدة. */
export function takeBind(storage: Pick<Storage, "getItem" | "removeItem"> | null): string {
  if (!storage) return "";
  try {
    const value = storage.getItem(IDENTITY_BIND_STORAGE_KEY) || "";
    storage.removeItem(IDENTITY_BIND_STORAGE_KEY);
    return IDENTITY_TOKEN_PATTERN.test(value) ? value : "";
  } catch {
    return "";
  }
}

/** ما يحمله العنوان بعد العودة: `?idp=<outcome>&provider=<p>`. */
/* ── علامة الجهاز: أي المزوّدين مربوطٌ بحسابٍ استُعمل على هذا الجهاز ───────────────────────
 * قرار المالك: لا تظهر أزرار أبل/قوقل في شاشة الدخول إلا لمزوّدٍ مربوطٍ بحسابٍ على هذا الجهاز.
 * المخزَّن أسماء المزوّدين فقط ("apple" / "google") — لا معرّف ولا بريد ولا sub ولا رمز.
 * تُحدَّث بعد ربطٍ ناجح، وبعد دخولٍ مربوطٍ ناجح، وكلما جُلبت قائمة الروابط؛ وتُحذف عند فكّ الربط،
 * وتُمحى حين تعود القائمة فارغة. هذه علامة عرضٍ فقط؛ قواعد الخادم لا تتغيّر بها. */
export const LINKED_PROVIDERS_STORAGE_KEY = "academicos.linkedProviders";
type FlagStorage = Pick<Storage, "getItem" | "setItem" | "removeItem">;

export function deviceStorage(): FlagStorage | null {
  try {
    return typeof window !== "undefined" ? window.localStorage : null;
  } catch {
    return null;
  }
}

export function readLinkedProviders(storage: FlagStorage | null = deviceStorage()): IdentityProvider[] {
  try {
    const parsed = JSON.parse(storage?.getItem(LINKED_PROVIDERS_STORAGE_KEY) || "[]");
    if (!Array.isArray(parsed)) return [];
    return IDENTITY_PROVIDER_ORDER.filter((p) => parsed.includes(p));
  } catch {
    return [];
  }
}

export function writeLinkedProviders(providers: readonly unknown[], storage: FlagStorage | null = deviceStorage()) {
  const clean = IDENTITY_PROVIDER_ORDER.filter((p) => providers.includes(p));
  try {
    if (!clean.length) storage?.removeItem(LINKED_PROVIDERS_STORAGE_KEY);
    else storage?.setItem(LINKED_PROVIDERS_STORAGE_KEY, JSON.stringify(clean));
  } catch {
    /* تخزينٌ ممتلئ أو محظور: لا أزرار، وهذا هو الوضع الآمن */
  }
  return clean;
}

export const rememberLinkedProvider = (provider: IdentityProvider, storage: FlagStorage | null = deviceStorage()) =>
  writeLinkedProviders([...readLinkedProviders(storage), provider], storage);

export const forgetLinkedProvider = (provider: IdentityProvider, storage: FlagStorage | null = deviceStorage()) =>
  writeLinkedProviders(readLinkedProviders(storage).filter((p) => p !== provider), storage);

/** أزرار شاشة الدخول = ما فعّله الخادم ∩ ما رُبط على هذا الجهاز (والسطح يسمح). */
export function visibleSignInProviders(
  surface: IdentitySurface,
  enabled: Record<IdentityProvider, boolean>,
  linkedHere: readonly IdentityProvider[],
): IdentityProvider[] {
  if (surface === "none") return [];
  return IDENTITY_PROVIDER_ORDER.filter((p) => enabled[p] && linkedHere.includes(p));
}

const IDENTITY_PROVIDER_ORDER: IdentityProvider[] = ["apple", "google"];

/**
 * قاعدة المالك: الحساب الذي لا يحقّ له الربط (أدوار الإدارة، التحقق بخطوتين، الحساب التجريبي،
 * الموقوف، أو أي رفض) لا يرى واجهة الربط إطلاقاً: لا بطاقة ولا صفوف ولا أزرار «ربط» معطّلة.
 * يبقى له سطرٌ واحد فقط إن عاد من تدفّقٍ برسالة (notice).
 */
export type LinkingView = "hidden" | "notice-only" | "rows";
export function linkingView(input: {
  surface: IdentitySurface;
  loaded: boolean;
  available: boolean;
  reason: string | null;
  enabled: Record<IdentityProvider, boolean>;
  hasNotice: boolean;
}): LinkingView {
  if (input.surface === "none" || !input.loaded) return "hidden";
  const anyEnabled = IDENTITY_PROVIDER_ORDER.some((p) => input.enabled[p]);
  if (!input.available || input.reason || !anyEnabled) return input.hasNotice ? "notice-only" : "hidden";
  return "rows";
}

export function parseIdentityNotice(search: string): { outcome: IdentityOutcome; provider: IdentityProvider | null } | null {
  const params = new URLSearchParams(search);
  const outcome = params.get("idp");
  if (!isIdentityOutcome(outcome)) return null;
  const provider = params.get("provider");
  return { outcome, provider: isIdentityProvider(provider) ? provider : null };
}

export function identityNoticeSearch(outcome: IdentityOutcome, provider?: IdentityProvider | null): string {
  return `?${new URLSearchParams({ idp: outcome, ...(provider ? { provider } : {}) }).toString()}`;
}

/* ── PKCE ───────────────────────────────────────────────────────────────────── */
const base64url = (bytes: Uint8Array) => {
  let text = "";
  for (const byte of bytes) text += String.fromCharCode(byte);
  return btoa(text).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

export async function createPkcePair(): Promise<{ verifier: string; challenge: string }> {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  const verifier = base64url(bytes);
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier));
  return { verifier, challenge: base64url(new Uint8Array(digest)) };
}

/* ── النداءات ────────────────────────────────────────────────────────────────── */
export type IdentityApiResult = { ok: boolean; status: number; data: any };

/** رمز النتيجة من ردّ الخادم. */
export function outcomeOf(result: IdentityApiResult): IdentityOutcome {
  const code = result.data?.outcome || result.data?.code;
  if (isIdentityOutcome(code)) return code;
  if (result.status === 429) return "too-many";
  return "failed";
}

export const fetchIdentityProviders = () => identityApiRequest("GET", "/api/auth/identity/providers");
export const fetchIdentityLinks = () => identityApiRequest("GET", "/api/auth/identity/links");
export const unlinkIdentity = (provider: IdentityProvider) =>
  identityApiRequest("DELETE", `/api/auth/identity/links/${provider}`);
export const completeIdentityReturn = (value: CapturedReturn, bind: string) =>
  identityApiRequest("POST", `/api/auth/identity/${value.provider}/complete`, {
    state: value.state,
    id_token: value.idToken,
    ...(value.error ? { error: value.error } : {}),
    bind,
  });
export const redeemIdentityTicket = (ticket: string, verifier?: string) =>
  identityApiRequest("POST", "/api/auth/identity/redeem", verifier ? { ticket, verifier } : { ticket });
export const confirmIdentityLink = (ticket: string, verifier?: string) =>
  identityApiRequest("POST", "/api/auth/identity/link/confirm", verifier ? { ticket, verifier } : { ticket });

/** ما ينتهي إليه بدء التدفّق: انتقالٌ تمّ، أو نتيجةٌ نعرضها، أو تذكرة من ورقة التطبيق. */
export type IdentityStartResult =
  | { kind: "navigating" }
  | { kind: "outcome"; outcome: IdentityOutcome }
  | { kind: "native-ticket"; ticket: string; verifier: string };

const NATIVE_WAIT_MS = 10 * 60 * 1000;

/** يفتح ورقة الدخول في تطبيق iPhone وينتظر الكود أو الخطأ منها. */
function openIosSheet(challenge: string): Promise<{ code?: string; error?: string }> {
  return new Promise((resolve) => {
    const handler = (window as WebkitWindow).webkit?.messageHandlers?.[IOS_IDENTITY_HANDLER];
    if (!handler) return resolve({ error: "unavailable" });
    let settled = false;
    const finish = (value: { code?: string; error?: string }) => {
      if (settled) return;
      settled = true;
      window.removeEventListener(IOS_IDENTITY_EVENT, listener as EventListener);
      clearTimeout(timer);
      resolve(value);
    };
    const listener = (event: CustomEvent) => {
      const detail = event.detail || {};
      if (detail.challenge !== challenge) return;
      const code = String(detail.code || "");
      if (IDENTITY_TOKEN_PATTERN.test(code)) finish({ code });
      else finish({ error: isIdentityOutcome(detail.error) ? detail.error : "failed" });
    };
    const timer = setTimeout(() => finish({ error: "expired" }), NATIVE_WAIT_MS);
    window.addEventListener(IOS_IDENTITY_EVENT, listener as EventListener);
    try {
      handler.postMessage({ challenge });
    } catch {
      finish({ error: "unavailable" });
    }
  });
}

export async function startIdentityFlow(
  kind: "signin" | "link",
  provider: IdentityProvider,
  options: { surface: IdentitySurface; forceRefresh?: boolean },
): Promise<IdentityStartResult> {
  if (options.surface === "none") return { kind: "outcome", outcome: "unavailable" };
  const body: Record<string, unknown> = { provider };
  let pkce: { verifier: string; challenge: string } | null = null;
  if (options.surface === "ios-sheet") {
    pkce = await createPkcePair();
    body.native = { challenge: pkce.challenge };
  }
  const started = await identityApiRequest("POST", `/api/auth/identity/${kind}/start`, body, {
    forceRefresh: options.forceRefresh,
  });
  if (!started.ok) return { kind: "outcome", outcome: outcomeOf(started) };
  if (pkce) {
    if (!started.data?.native) return { kind: "outcome", outcome: "failed" };
    const back = await openIosSheet(pkce.challenge);
    if (!back.code) return { kind: "outcome", outcome: isIdentityOutcome(back.error) ? back.error : "failed" };
    return { kind: "native-ticket", ticket: back.code, verifier: pkce.verifier };
  }
  const url = String(started.data?.url || "");
  const bind = String(started.data?.bind || "");
  if (!IDENTITY_AUTHORIZE_URL_PATTERN.test(url) || !IDENTITY_TOKEN_PATTERN.test(bind))
    return { kind: "outcome", outcome: "failed" };
  try {
    sessionStorage.setItem(IDENTITY_BIND_STORAGE_KEY, bind);
  } catch {
    return { kind: "outcome", outcome: "failed" };
  }
  window.location.assign(url);
  return { kind: "navigating" };
}
