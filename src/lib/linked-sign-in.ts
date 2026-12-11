/**
 * «حسابٌ واحد» — الدخول بحساب أبل أو قوقل المربوط بحساب AcademicOS قائم.
 *
 * ثوابت يقرؤها الخادم (src/server/identity-links.ts) والواجهة
 * (src/components/LinkedSignIn.tsx و src/lib/linked-sign-in-client.ts) معاً.
 * النتيجة كلمةٌ قصيرة لا تحمل شيئاً عن الحساب؛ الواجهة تترجمها بـ t("identity.outcome.<code>").
 *
 * القاعدة: الحساب يُنشأ كما هو اليوم (بريد وكلمة مرور). حساب أبل أو قوقل لا يُنشئ
 * حساباً أبداً: يربطه صاحب الحساب وهو داخل، ثم يصير باباً آخر إلى الحساب نفسه.
 * الدور والصلاحيات تُقرأ من حساب AcademicOS وحده، لا من أبل أو قوقل ولا من بريدهما.
 */
export type IdentityProvider = "apple" | "google";
/** أبل أولاً، بالحجم نفسه (إرشادات Apple). */
export const IDENTITY_PROVIDERS: IdentityProvider[] = ["apple", "google"];
export const isIdentityProvider = (value: unknown): value is IdentityProvider =>
  value === "apple" || value === "google";

export const IDENTITY_OUTCOMES = [
  "continue",
  "signed-in",
  "linked",
  "unlinked",
  "already-linked",
  "not-linked",
  "linked-elsewhere",
  "provider-taken",
  "inactive",
  "password-required",
  "password-wrong",
  "session-ended",
  "cancelled",
  "expired",
  "failed",
  "unavailable",
  "demo",
  "admin-excluded",
  "mfa-protected",
  "too-many",
] as const;
export type IdentityOutcome = (typeof IDENTITY_OUTCOMES)[number];
export const isIdentityOutcome = (value: unknown): value is IdentityOutcome =>
  (IDENTITY_OUTCOMES as readonly string[]).includes(String(value));

/** نتائج تُعرض نجاحاً، وما عداها تنبيه. */
export const IDENTITY_SUCCESS: IdentityOutcome[] = ["signed-in", "linked", "unlinked", "already-linked"];

/** تحدّي PKCE ورمز الإكمال لمرةٍ واحدة وسرّ الربط: 43 حرفاً base64url (256 بت). */
export const IDENTITY_TOKEN_PATTERN = /^[A-Za-z0-9_-]{43}$/;
export const IDENTITY_VERIFIER_PATTERN = /^[A-Za-z0-9._~-]{43,128}$/;

/** مفتاح sessionStorage الذي ينقل سرّ الربط من الصفحة التي بدأت إلى صفحة العودة في التبويب نفسه. */
export const IDENTITY_BIND_STORAGE_KEY = "academicos_idp_bind";

/** صفحة العودة من أبل وقوقل: مسارٌ في الواجهة نفسها (فتمرّ نداءاتها بـ App Check كبقية الواجهة). */
export const identityReturnPath = (provider: IdentityProvider) => `/auth/identity/${provider}/return`;
export const IDENTITY_RETURN_PATH_PATTERN = /^\/auth\/identity\/(apple|google)\/return$/;

/** المسار الذي تنتهي عليه ورقة تطبيق iPhone (ASWebAuthenticationSession ‎.https‎، iOS 17.4+). */
export const IDENTITY_APP_DONE_PATH = "/app-handoff/done";
/** صفحة البدء التي تفتحها ورقة التطبيق. */
export const IDENTITY_APP_START_PATH = "/api/auth/identity/app/start";

/** نطاقا المزوّدَين الوحيدان اللذان يُنتقل إليهما. */
export const IDENTITY_AUTHORIZE_URL_PATTERN = /^https:\/\/(accounts\.google\.com|appleid\.apple\.com)\//;
