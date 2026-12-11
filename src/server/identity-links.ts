/**
 * ── «حسابٌ واحد»: ربط حساب أبل أو قوقل بحساب AcademicOS قائم، والدخول به ─────────────
 *
 * الحساب يُنشأ كما هو اليوم (بريد وكلمة مرور في Firebase Authentication)، ولا يتغيّر.
 * حساب أبل أو قوقل **يُربط** بحسابٍ موجود بيد صاحبه وهو داخل، ثم يصير باباً آخر إلى الحساب
 * نفسه. هويةٌ غير مربوطة تُرفض («غير مربوط») ولا تُنشئ حساباً أبداً.
 *
 *   ما يُعرض في شاشة الدخول:  GET    /api/auth/identity/providers
 *   الدخول (بلا جلسة):        POST   /api/auth/identity/signin/start       {provider, native?}
 *   الربط (بجلسة):            POST   /api/auth/identity/link/start         {provider, native?}
 *   ورقة التطبيق (آيفون):     GET    /api/auth/identity/app/start?challenge=…  (قبل App Check)
 *   سكربت صفحة البدء:         GET    /api/auth/identity/start.js              (قبل App Check)
 *   إكمال العودة:             POST   /api/auth/identity/:provider/complete {state, id_token, bind}
 *   إكمال الدخول:             POST   /api/auth/identity/redeem             {ticket, verifier?}
 *   إكمال الربط (بجلسة):      POST   /api/auth/identity/link/confirm       {ticket, verifier?}
 *   حساباتي المربوطة:         GET    /api/auth/identity/links
 *   إلغاء الربط:              DELETE /api/auth/identity/links/:provider
 *   نهاية ورقة التطبيق:       GET    /app-handoff/done   (صفحة صامتة؛ الورقة تلتقط العنوان قبل تحميله)
 *
 * صفحة العودة من أبل وقوقل (/auth/identity/:provider/return) صفحةٌ في الواجهة نفسها: تقرأ «#»
 * وتمحوه، ثم تنادي complete بنداءات الواجهة المعتادة (ومعها App Check).
 *
 * القرارات:
 *  - OpenID Connect بلا سرّ عميل: رمز الهوية يعود في «#» (قوقل response_type=id_token، وأبل
 *    «code id_token» بلا نطاقات مع response_mode=fragment). لا سرّ ولا مفتاح يُحفظ، والـcode لا يُبدَّل.
 *  - رمز الهوية يُفحص بمفاتيح المزوّد المعلنة (RS256 وحده)، والمُصدِر، والمستلم، وazp، والعمر
 *    (15 دقيقة)، والـnonce بمقارنةٍ ثابتة الزمن، ثم يُرمى: لا يُحفظ ولا يُسجَّل.
 *  - الهوية تُعرف بـ sha256(provider|sub) وحده، **لا بالبريد أبداً**. بريد أبل أو قوقل لا يُكتب في
 *    حساب Firebase ولا يُمرَّر إلى أي فحص دور: الدخول يصدر «رمزاً مخصصاً» لـ uid الحساب المربوط بلا
 *    أي مطالبة إضافية، فالدور والبريد في رمز الجلسة هما ما في سجل الحساب نفسه.
 *  - لا يُستعمل ربط مزوّدات Firebase (linkWithPopup): ذاك يطابق الحسابات بالبريد وينشئ حساباً لهويةٍ جديدة.
 *  - الحالة (state) والـnonce وسرّ الربط (bind) عشوائية لمرةٍ واحدة وعشر دقائق في Firestore (Cloud Run
 *    متعدد النسخ). Firebase Hosting يحذف الكعكات إلا __session، فسرّ الربط في sessionStorage للتبويب
 *    الذي بدأ: رابط عودةٍ مزروع في متصفحٍ آخر لا يُكمل شيئاً.
 *  - نتيجة الإكمال «تذكرة» لمرةٍ واحدة ودقيقتين. في التطبيق تُربط بتحدّي PKCE لا يملك الـverifier له إلا
 *    الصفحة التي بدأت، وتعود في «#» عنوان https لنطاقنا لا يلتقطه إلا تطبيقنا (webcredentials).
 *  - الربط يطلب دخولاً بكلمة المرور قبل أقل من عشر دقائق (sign_in_provider=password وauth_time).
 *    جلسةٌ دخلت بأبل أو قوقل لا تزرع باباً آخر دون كلمة المرور. محاولات الكلمة الخاطئة يحدّها Firebase.
 *  - كل حسابٍ دوره خارج LINKABLE_ROLES (المنع افتراضي) والحسابات المحمية بالتحقق بخطوتين لا تُربط، ولا يُدخل
 *    إليها بأبل أو قوقل: الرمز المخصص لا يحمل العامل الثاني.
 *  - الإسقاط: كل ربطٍ يحفظ tokensValidAfterTime لحظة الربط. Firebase يغيّره عند تغيير كلمة المرور أو
 *    إعادة تعيينها أو البريد، وعند «الخروج من كل الجلسات» وإيقاف الحساب وتغيير دوره؛ فأي تغييرٍ منها يُسقط
 *    الربط. وطلب حذف الحساب يُسقطه صراحةً، والحساب المحذوف لا يُدخل إليه.
 *  - هويةٌ واحدة لحسابٍ واحد، وهويةٌ واحدة لكل مزوّد في الحساب، في معاملة Firestore واحدة.
 *  - كل ربطٍ وإلغاءٍ ودخولٍ ومحاولةٍ مرفوضة سطرٌ في سجل التدقيق، بلا sub ولا رمز ولا بريد.
 *  - لا تعمل الميزة لمزوّدٍ لم يُضبط (IDENTITY_GOOGLE_CLIENT_ID / IDENTITY_APPLE_SERVICES_ID)، ولا على
 *    عنوانٍ خارج القائمة، ولا في البيئة التجريبية ولا لجلسة انتحال.
 */
import type { Express, NextFunction, Request, RequestHandler, Response } from "express";
import rateLimit from "express-rate-limit";
import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import { createRemoteJWKSet, jwtVerify, type JWTVerifyGetKey } from "jose";
import {
  IDENTITY_APP_DONE_PATH,
  IDENTITY_APP_START_PATH,
  IDENTITY_BIND_STORAGE_KEY,
  IDENTITY_PROVIDERS,
  IDENTITY_TOKEN_PATTERN,
  IDENTITY_VERIFIER_PATTERN,
  identityReturnPath,
  isIdentityProvider,
  type IdentityOutcome,
  type IdentityProvider,
} from "../lib/linked-sign-in";
import type { UserRole } from "../types";
import type { AuthenticatedRequest } from "./routes/types";
import type { DocumentData, Firestore } from "firebase-admin/firestore";

export const IDENTITY_FLOW_TTL_MS = 10 * 60 * 1000;
export const IDENTITY_TICKET_TTL_MS = 2 * 60 * 1000;
/** دخولٌ بكلمة المرور أحدث من هذا يكفي للربط. */
export const IDENTITY_FRESH_LOGIN_MS = 10 * 60 * 1000;

const TOKEN = IDENTITY_TOKEN_PATTERN;
const VERIFIER = IDENTITY_VERIFIER_PATTERN;
const ID_TOKEN = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const SUBJECT = /^[\x21-\x7e]{1,255}$/;

/* ── المزوّدان ───────────────────────────────────────────────────────────────── */
export type ProviderConfig = {
  id: IdentityProvider;
  clientId: string;
  authorizeUrl: string;
  jwksUrl: string;
  /** القيم المقبولة لـ iss حرفياً (قوقل تُصدر بالبادئة وبدونها). */
  issuers: string[];
  responseType: string;
  scope: string;
  extraParams: Record<string, string>;
  /** للاختبار وحده: مفاتيح محلية بدل مفاتيح المزوّد المعلنة. */
  keys?: JWTVerifyGetKey;
};
export type ProviderSet = Partial<Record<IdentityProvider, ProviderConfig>>;

const GOOGLE_CLIENT_ID = /^[0-9]{6,}-[a-z0-9]+\.apps\.googleusercontent\.com$/;
const APPLE_SERVICES_ID = /^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/;
const warned = new Set<string>();
const warnOnce = (key: string, text: string) => {
  if (!warned.has(key)) {
    warned.add(key);
    console.warn(`[identity] ${text}`);
  }
};

/** المزوّدان من متغيّرات الخادم. ناقصٌ أو مشوّهٌ لا يُشغَّل (ويُنبَّه مرةً في السجل، بلا قيمة). */
export function providersFromEnv(env: Record<string, string | undefined> = process.env): ProviderSet {
  const set: ProviderSet = {};
  const googleId = String(env.IDENTITY_GOOGLE_CLIENT_ID || "").trim();
  if (googleId) {
    if (GOOGLE_CLIENT_ID.test(googleId)) {
      set.google = {
        id: "google",
        clientId: googleId,
        authorizeUrl: "https://accounts.google.com/o/oauth2/v2/auth",
        jwksUrl: "https://www.googleapis.com/oauth2/v3/certs",
        issuers: ["https://accounts.google.com", "accounts.google.com"],
        responseType: "id_token",
        scope: "openid email",
        extraParams: { response_mode: "fragment", prompt: "select_account" },
      };
    } else warnOnce("google", "IDENTITY_GOOGLE_CLIENT_ID is not a web client ID: Google sign-in stays off.");
  }
  const servicesId = String(env.IDENTITY_APPLE_SERVICES_ID || "").trim();
  if (servicesId) {
    if (APPLE_SERVICES_ID.test(servicesId)) {
      set.apple = {
        id: "apple",
        clientId: servicesId,
        authorizeUrl: "https://appleid.apple.com/auth/authorize",
        jwksUrl: "https://appleid.apple.com/auth/keys",
        issuers: ["https://appleid.apple.com"],
        /* بلا نطاقات (لا اسم ولا بريد) تسمح أبل بـ«#»؛ والـcode المرافق لا يُبدَّل أبداً فيموت بعد دقائق. */
        responseType: "code id_token",
        scope: "",
        extraParams: { response_mode: "fragment" },
      };
    } else warnOnce("apple", "IDENTITY_APPLE_SERVICES_ID is not a Services ID: Apple sign-in stays off.");
  }
  return set;
}

/* ── العنوان الذي يُقبل عليه الرجوع ────────────────────────────────────────────── */
/** النطاق الرسمي. أصلٌ آخر يُضاف بـ IDENTITY_EXTRA_ORIGINS ويُسجَّل عند أبل وقوقل. */
export const IDENTITY_OFFICIAL_ORIGINS = ["https://academicos-edu.web.app"];

/** المضيف كما رآه المتصفح: Firebase Hosting يمرّره في X-Forwarded-Host، والتشغيل المحلي في Host. */
export function requestHost(req: Request): string {
  const forwarded = String(req.headers["x-forwarded-host"] || "").split(",")[0].trim();
  return (forwarded || String(req.get("host") || "")).trim().toLowerCase();
}

/** أصل العنوان المسجَّل عند أبل وقوقل لهذا الطلب، أو null. رابط الرجوع يُبنى منه حرفياً. */
export function identityOriginFor(
  hostHeader: string,
  options: { production: boolean; env?: Record<string, string | undefined> },
): string | null {
  const host = String(hostHeader || "").trim().toLowerCase();
  if (!/^[a-z0-9.-]+(:\d{1,5})?$/.test(host)) return null;
  const hostname = host.replace(/:\d{1,5}$/, "");
  const env = options.env || process.env;
  const candidate = `https://${host}`;
  if (IDENTITY_OFFICIAL_ORIGINS.includes(candidate)) return candidate;
  const extra = String(env.IDENTITY_EXTRA_ORIGINS || "")
    .split(",")
    .map((item) => item.trim().toLowerCase().replace(/\/$/, ""))
    .filter((item) => /^https:\/\/[a-z0-9.-]+(:\d{1,5})?$/.test(item));
  if (extra.includes(candidate)) return candidate;
  /* التطوير المحلي وحده: لا يُقبل localhost على خادمٍ يعمل بوضع الإنتاج. */
  if (!options.production && (hostname === "localhost" || hostname === "127.0.0.1")) return `http://${host}`;
  return null;
}
export const identityReturnUrl = (origin: string, provider: IdentityProvider) => `${origin}${identityReturnPath(provider)}`;

/* ── الحساب والمخزن ─────────────────────────────────────────────────────────── */
/** ما يلزم من حساب Firebase. يُقرأ من سجل الحساب نفسه (getUser)، لا من أبل أو قوقل. */
export type IdentityAccount = {
  uid: string;
  tenantId: string;
  role: UserRole;
  /** كل دورٍ آخر قد يناله الحساب (claim خام، أو superadmin من قائمة بريد المالك). أي دورٍ خارج القائمة يمنع. */
  otherRoles?: readonly string[];
  disabled: boolean;
  mfaEnrolled: boolean;
  /** tokensValidAfterTime كما هو (نصّاً). يتغيّر مع كلمة المرور وإبطال الجلسات. */
  validSince: string;
};

export type IdentityLinkRecord = {
  /** `<provider>.<sha256(provider|sub)>`: لا معرّف خام ولا بريد. */
  id: string;
  provider: IdentityProvider;
  subHash: string;
  uid: string;
  /** اسمٌ مختصر لصاحب الحساب وحده («حساب أبل» أو بريد قوقل مقنّعاً). */
  label: string;
  linkedAt: string;
  linkedAtMs: number;
  /** tokensValidAfterTime لحظة الربط؛ إن تغيّر سقط الربط. */
  validSince: string;
  lastUsedAt?: string;
};

export type OnceKind = "flow" | "intent" | "ticket";

export type IdentityTx = {
  getLink(id: string): Promise<IdentityLinkRecord | null>;
  linksFor(uid: string): Promise<IdentityLinkRecord[]>;
  /** الكتابة تُطبَّق بعد كل القراءات (قاعدة معاملات Firestore). */
  putLink(record: IdentityLinkRecord): void;
  deleteLink(id: string): void;
};

export type IdentityStore = {
  getLink(id: string): Promise<IdentityLinkRecord | null>;
  linksFor(uid: string): Promise<IdentityLinkRecord[]>;
  deleteLink(id: string): Promise<boolean>;
  touchLink(id: string, iso: string): Promise<void>;
  /** قيمة لمرةٍ واحدة بمهلة. */
  putOnce(kind: OnceKind, key: string, value: Record<string, unknown>, expiresAtMs: number): Promise<void>;
  /** يأخذ القيمة ويمحوها في خطوةٍ ذرّية واحدة؛ null إن لم توجد أو انتهت مهلتها. */
  takeOnce<T = Record<string, unknown>>(kind: OnceKind, key: string): Promise<T | null>;
  revokedAt(uid: string): Promise<number>;
  markRevoked(uid: string, atMs: number): Promise<void>;
  transaction<T>(fn: (tx: IdentityTx) => Promise<T>): Promise<T>;
};

export type IdentityAuditEntry = {
  uid?: string;
  tenantId?: string;
  provider: IdentityProvider;
  action:
    | "identity.link"
    | "identity.link.refused"
    | "identity.unlink"
    | "identity.signin"
    | "identity.signin.refused"
    | "identity.revoke";
  outcome: string;
};

export type IdentityRateLimits = {
  providers: number;
  signinStart: number;
  linkStart: number;
  appStart: number;
  complete: number;
  redeemFailures: number;
  linkConfirm: number;
  links: number;
  unlink: number;
};
/** في الدقيقة لكل IP. سخيّة عمداً (طلاب كلية خلف NAT واحد)؛ الحماية الأساسية رموزٌ 256 بت لمرةٍ واحدة. */
export const IDENTITY_RATE_LIMITS: IdentityRateLimits = {
  providers: 600,
  signinStart: 240,
  linkStart: 120,
  appStart: 240,
  complete: 300,
  redeemFailures: 60,
  linkConfirm: 120,
  links: 600,
  unlink: 120,
};

export type IdentityDeps = {
  store: IdentityStore;
  production: boolean;
  /** مصادقة الجلسة المعتادة (تضع req.actor أو تردّ 401). */
  authenticate: RequestHandler;
  findAccount(uid: string): Promise<IdentityAccount | null>;
  /** رمز Firebase مخصص لـ uid وحده، بلا أي مطالبة إضافية (لا دور ولا بريد). */
  mintSignInToken(uid: string): Promise<string>;
  /** جلسة البيئة التجريبية (لا ربط فيها). */
  isDemoActor(actor: NonNullable<AuthenticatedRequest["actor"]>): boolean;
  audit(entry: IdentityAuditEntry): Promise<void> | void;
  /** للاختبار وحده. */
  providers?: ProviderSet;
  env?: Record<string, string | undefined>;
  now?: () => number;
  limits?: Partial<IdentityRateLimits>;
};

/* ── أدوات ────────────────────────────────────────────────────────────────────── */
const sha256hex = (text: string) => createHash("sha256").update(text).digest("hex");
const newToken = () => randomBytes(32).toString("base64url");
export const pkceChallenge = (verifier: string) => createHash("sha256").update(verifier).digest("base64url");
const sameText = (a: string, b: string) => {
  const x = Buffer.from(String(a));
  const y = Buffer.from(String(b));
  return x.length === y.length && timingSafeEqual(x, y);
};
export const subjectHash = (provider: IdentityProvider, sub: string) => sha256hex(`${provider}|${sub}`);
export const linkId = (provider: IdentityProvider, subHash: string) => `${provider}.${subHash}`;
const noStore = (res: Response) => {
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("Referrer-Policy", "no-referrer");
};

/**
 * المنع افتراضي: لا يُربط ولا يُدخل بأبل/قوقل إلا حسابٌ كل أدواره في هذه القائمة (مستخدمون عاديون،
 * كمعلّمي ميراث غير الإداريين). كل دورٍ آخر — department_admin وcollege_admin وcourse_coordinator
 * وأدوار المنصّة والمستأجر والمالك وأي دورٍ جديد يُضاف لاحقاً — مرفوض (admin-excluded).
 */
export const LINKABLE_ROLES: ReadonlySet<string> = new Set<UserRole>([
  "student",
  "student_group_leader",
  "teaching_assistant",
  "professor",
  "employer",
]);

export function linkableRoles(account: Pick<IdentityAccount, "role" | "otherRoles">): boolean {
  const roles = [account.role, ...(account.otherRoles || [])];
  return roles.length > 0 && roles.every((role) => typeof role === "string" && LINKABLE_ROLES.has(role));
}

/** حسابٌ لا يُربط ولا يُدخل إليه بأبل أو قوقل، أو null. */
export function accountBlock(account: IdentityAccount): IdentityOutcome | null {
  if (!linkableRoles(account)) return "admin-excluded";
  if (account.mfaEnrolled) return "mfa-protected";
  if (account.disabled) return "inactive";
  return null;
}

/* ── التحقق من رمز الهوية ──────────────────────────────────────────────────────── */
class IdentityFailure extends Error {}
const jwksCache = new Map<string, JWTVerifyGetKey>();
const keysFor = (provider: ProviderConfig): JWTVerifyGetKey => {
  if (provider.keys) return provider.keys;
  let set = jwksCache.get(provider.jwksUrl);
  if (!set) {
    set = createRemoteJWKSet(new URL(provider.jwksUrl), {
      timeoutDuration: 5000,
      cooldownDuration: 30_000,
      cacheMaxAge: 10 * 60_000,
    });
    jwksCache.set(provider.jwksUrl, set);
  }
  return set;
};

/** يفحص رمز الهوية: التوقيع (RS256 وحده)، والمُصدِر، والمستلم، وazp، والعمر، والـnonce. يرجع sub والبريد الموثّق (للعرض المقنّع وحده). */
export async function verifyIdentityToken(
  provider: ProviderConfig,
  idToken: string,
  nonce: string,
): Promise<{ sub: string; email?: string }> {
  const { payload } = await jwtVerify(idToken, keysFor(provider), {
    issuer: provider.issuers,
    audience: provider.clientId,
    algorithms: ["RS256"],
    clockTolerance: 60,
    maxTokenAge: "15m",
    requiredClaims: ["sub", "iat", "exp", "nonce"],
  });
  if (typeof payload.nonce !== "string" || !sameText(payload.nonce, nonce)) throw new IdentityFailure("nonce");
  if (Array.isArray(payload.aud) && payload.aud.length > 1 && payload.azp !== provider.clientId)
    throw new IdentityFailure("azp");
  if (payload.azp !== undefined && payload.azp !== provider.clientId) throw new IdentityFailure("azp");
  if (typeof payload.sub !== "string" || !SUBJECT.test(payload.sub)) throw new IdentityFailure("sub");
  const verified = payload.email_verified === true || payload.email_verified === "true";
  return { sub: payload.sub, ...(typeof payload.email === "string" && verified ? { email: payload.email } : {}) };
}

/** اسمٌ يميّز الحساب المربوط لصاحبه: بريد قوقل مقنّعاً، أو اسم المزوّد. لا يُستعمل في أي فحص. */
export function labelFor(provider: IdentityProvider, email?: string): string {
  if (provider === "google" && email) {
    const at = email.lastIndexOf("@");
    const local = email.slice(0, at);
    const domain = email.slice(at + 1);
    if (at > 0 && domain)
      // eslint-disable-next-line no-control-regex -- strips control characters from the label on purpose
      return `${local.slice(0, 2)}•••@${domain}`.replace(/[\u0000-\u001f\u007f<>"'&]/g, "").slice(0, 80);
  }
  return provider === "apple" ? "Apple" : "Google";
}

/* ── الحالة العابرة ────────────────────────────────────────────────────────────── */
type Flow = {
  kind: "signin" | "link";
  provider: IdentityProvider;
  nonce: string;
  bindHash: string;
  origin: string;
  uid?: string;
  challenge?: string;
  startedAtMs: number;
};
type Intent = { kind: "signin" | "link"; provider: IdentityProvider; uid?: string };
type Ticket = {
  kind: "signin" | "link";
  provider: IdentityProvider;
  subHash: string;
  label: string;
  uid?: string;
  linkId?: string;
  challenge?: string;
  flowStartedAtMs: number;
};

/* ── صفحات صغيرة (سكربتٌ من الموقع نفسه، بلا سكربتٍ مضمَّن) ───────────────────── */
const PAGE_HEAD = `<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><meta name="referrer" content="no-referrer"><title>AcademicOS</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;font:16px system-ui,sans-serif;text-align:center;padding:24px}</style></head>`;
const DONE_PAGE = `${PAGE_HEAD}<body><p>انتهت هذه الخطوة. ارجع إلى تطبيق AcademicOS وأعد المحاولة منه إن لزم.</p></body></html>`;
const escapeAttr = (text: string) =>
  text.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const startPage = (bind: string, url: string) =>
  `${PAGE_HEAD}<body><p id="idp" data-bind="${escapeAttr(bind)}" data-url="${escapeAttr(url)}">جارٍ فتح صفحة الدخول…</p><script src="/api/auth/identity/start.js"></script></body></html>`;
const PAGE_CSP =
  "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

/** صفحة البدء في ورقة التطبيق: تحفظ سرّ الربط في التبويب ثم تذهب إلى المزوّد.
 *  نصٌّ حرفيٌّ بالكامل (بلا قيمٍ مُدرجة)؛ الاختبار يتحقق أن المسار والمفتاح يطابقان الثوابت. */
export const START_SCRIPT = `(function(){var e=document.getElementById("idp");var b=e&&e.getAttribute("data-bind")||"";var u=e&&e.getAttribute("data-url")||"";if(!/^[A-Za-z0-9_-]{43}$/.test(b)||!/^https:\\/\\/(accounts\\.google\\.com|appleid\\.apple\\.com)\\//.test(u)){location.replace("/app-handoff/done#error=failed");return}try{sessionStorage.setItem("academicos_idp_bind",b)}catch(x){}location.replace(u)})();`;

/* ── المسارات ──────────────────────────────────────────────────────────────────── */
/** القائمة الحرفية للمسارات (طريقةً ومساراً). الاختبار يقارنها بما سُجّل فعلاً. */
export const IDENTITY_ROUTES: ReadonlyArray<readonly [string, string]> = [
  ["GET", IDENTITY_APP_START_PATH],
  ["GET", "/api/auth/identity/start.js"],
  ["GET", IDENTITY_APP_DONE_PATH],
  ["GET", "/api/auth/identity/providers"],
  ["POST", "/api/auth/identity/signin/start"],
  ["POST", "/api/auth/identity/link/start"],
  ["POST", "/api/auth/identity/:provider/complete"],
  ["POST", "/api/auth/identity/redeem"],
  ["POST", "/api/auth/identity/link/confirm"],
  ["GET", "/api/auth/identity/links"],
  ["DELETE", "/api/auth/identity/links/:provider"],
];

export type IdentityLinks = {
  providers: ProviderSet;
  /** صفحتا ورقة التطبيق ونهايتها: تُسجَّلان قبل App Check (تنقّلٌ في المتصفح لا يحمل رمزه). */
  registerPages(app: Express): void;
  /** بقية المسارات: بعد App Check وقارئ JSON. */
  registerApi(app: Express): void;
  /** يُسقط كل ربطٍ للحساب (حذف الحساب وما شابه). يرجع عدد ما حُذف. */
  revoke(uid: string, reason: string): Promise<number>;
};

export function createIdentityLinks(deps: IdentityDeps): IdentityLinks {
  const providers = deps.providers ?? providersFromEnv(deps.env);
  const now = deps.now ?? (() => Date.now());
  const store = deps.store;
  const limits: IdentityRateLimits = { ...IDENTITY_RATE_LIMITS, ...(deps.limits || {}) };
  const limiter = (key: keyof IdentityRateLimits, options: { failuresOnly?: boolean } = {}): RequestHandler =>
    rateLimit({
      windowMs: 60_000,
      limit: limits[key],
      standardHeaders: true,
      legacyHeaders: false,
      skipSuccessfulRequests: options.failuresOnly === true,
      message: { error: "Too many requests", code: "too-many" },
    });

  const originOf = (req: Request) => identityOriginFor(requestHost(req), { production: deps.production, env: deps.env });

  /**
   * طلبات POST/DELETE من صفحتنا فقط: Sec-Fetch-Site وOrigin من المتصفح. يُقبل same-origin أو أصلٌ
   * في القائمة. ما سواه يُرفض قبل أي عمل. عميلٌ ليس متصفحاً لا يحمل جلسة أحد.
   */
  const sameOriginOnly: RequestHandler = (req, res, next) => {
    const site = String(req.headers["sec-fetch-site"] || "").toLowerCase();
    const origin = String(req.headers.origin || "").trim().toLowerCase().replace(/\/$/, "");
    const allowedOrigin = (value: string) => {
      const match = /^(https?):\/\/([a-z0-9.-]+(?::\d{1,5})?)$/.exec(value);
      if (!match) return false;
      return identityOriginFor(match[2], { production: deps.production, env: deps.env }) === value;
    };
    const originOk = origin && origin !== "null" ? allowedOrigin(origin) : false;
    if (origin && !originOk) return refuse(res, 403, "failed");
    if (site && site !== "same-origin" && site !== "none" && !originOk) return refuse(res, 403, "failed");
    next();
  };
  const refuse = (res: Response, status: number, outcome: IdentityOutcome, provider?: IdentityProvider | null) => {
    res.status(status).json({ error: outcome, code: outcome, ...(provider ? { provider } : {}) });
  };
  const enabled = (req: Request): Record<IdentityProvider, boolean> => {
    const on = Boolean(originOf(req));
    return { apple: on && Boolean(providers.apple), google: on && Boolean(providers.google) };
  };
  const audit = async (entry: IdentityAuditEntry) => {
    try {
      await deps.audit(entry);
    } catch {
      console.error("[identity] audit write failed");
    }
  };
  /** المزوّد المطلوب وأصل العنوان، أو يردّ بالرفض ويرجع null. */
  const context = (req: Request, res: Response): { origin: string; provider: ProviderConfig } | null => {
    const requested = req.body?.provider;
    const provider = isIdentityProvider(requested) ? providers[requested] : undefined;
    const origin = originOf(req);
    if (!provider || !origin) {
      refuse(res, 400, "unavailable", isIdentityProvider(requested) ? requested : null);
      return null;
    }
    return { origin, provider };
  };
  /** تحدّي التطبيق (sha256 لـ verifier عنده)، أو "" للمتصفح، أو null لتحدٍّ مشوّه. */
  const nativeChallenge = (body: any): string | null => {
    if (body?.native === undefined) return "";
    const challenge = String(body?.native?.challenge || "");
    return TOKEN.test(challenge) ? challenge : null;
  };

  /** ربطٌ قائم: الحساب موجود ومسموح، ولم تتغيّر جلساته (كلمة المرور…) منذ الربط، ولم يُسقَط. */
  const liveAccount = async (link: IdentityLinkRecord | null): Promise<IdentityAccount | null> => {
    if (!link) return null;
    const account = await deps.findAccount(link.uid);
    if (!account) return null;
    const block = accountBlock(account);
    if (block === "admin-excluded" || block === "mfa-protected") return null;
    if (String(account.validSince || "") !== String(link.validSince || "")) return null;
    if (Number(link.linkedAtMs || 0) <= Number((await store.revokedAt(link.uid)) || 0)) return null;
    return account;
  };

  /** جلسة صاحب الحساب نفسه، صالحةً للربط، أو يردّ بالرفض. */
  const linkingActor = async (
    req: AuthenticatedRequest,
    res: Response,
    provider: IdentityProvider | null,
    options: { requireFresh: boolean },
  ): Promise<{ uid: string; account: IdentityAccount } | null> => {
    const actor = req.actor;
    if (!actor) {
      refuse(res, 401, "session-ended", provider);
      return null;
    }
    if (deps.isDemoActor(actor)) {
      refuse(res, 403, "demo", provider);
      return null;
    }
    if (actor.impersonatorId) {
      refuse(res, 403, "unavailable", provider);
      return null;
    }
    const account = await deps.findAccount(actor.userId);
    if (!account) {
      refuse(res, 401, "session-ended", provider);
      return null;
    }
    const block = accountBlock({ ...account, otherRoles: [...(account.otherRoles || []), String(actor.role || "")] });
    if (block) {
      refuse(res, 403, block, provider);
      return null;
    }
    if (options.requireFresh) {
      /* جلسةٌ مسروقة أو جلسةٌ دخلت بأبل/قوقل لا تزرع باباً دائماً: دخولٌ بكلمة المرور قبل أقل من عشر دقائق. */
      const fresh =
        actor.signInProvider === "password" &&
        Number(actor.authTime || 0) > 0 &&
        now() - Number(actor.authTime) * 1000 < IDENTITY_FRESH_LOGIN_MS;
      if (!fresh) {
        refuse(res, 403, "password-required", provider);
        return null;
      }
    }
    return { uid: actor.userId, account };
  };

  /** يبدأ تدفّقاً: حالةٌ ونونس وسرّ ربطٍ لمرةٍ واحدة، ورابط المزوّد. */
  const startFlow = async (
    provider: ProviderConfig,
    origin: string,
    fields: Pick<Flow, "kind" | "uid" | "challenge">,
  ): Promise<{ url: string; bind: string }> => {
    const state = newToken();
    const nonce = newToken();
    const bind = newToken();
    const startedAtMs = now();
    const flow: Flow = {
      kind: fields.kind,
      provider: provider.id,
      nonce,
      bindHash: sha256hex(bind),
      origin,
      ...(fields.uid ? { uid: fields.uid } : {}),
      ...(fields.challenge ? { challenge: fields.challenge } : {}),
      startedAtMs,
    };
    await store.putOnce("flow", sha256hex(state), flow, startedAtMs + IDENTITY_FLOW_TTL_MS);
    const url = new URL(provider.authorizeUrl);
    const params: Record<string, string> = {
      client_id: provider.clientId,
      redirect_uri: identityReturnUrl(origin, provider.id),
      response_type: provider.responseType,
      state,
      nonce,
      ...(provider.scope ? { scope: provider.scope } : {}),
      ...provider.extraParams,
    };
    for (const [name, value] of Object.entries(params)) url.searchParams.set(name, value);
    return { url: url.toString(), bind };
  };

  /* النتيجة في «#» لا في الاستعلام: رمز الإكمال لا يصل خادماً ولا سجلّ وصول. */
  const appTarget = (origin: string, result: string) => `${origin}${IDENTITY_APP_DONE_PATH}#${result}`;

  type CompleteResult =
    | { outcome: "continue"; kind: "signin" | "link"; ticket: string }
    | { outcome: IdentityOutcome; kind?: "signin" | "link" }
    | { redirect: string };

  /** يُكمل تدفّقاً برمز الهوية الذي أرسلته صفحة العودة. */
  const complete = async (req: Request): Promise<CompleteResult> => {
    const providerId = String(req.params.provider || "");
    const provider = isIdentityProvider(providerId) ? providers[providerId] : undefined;
    const state = String(req.body?.state || "");
    const bind = String(req.body?.bind || "");
    if (!provider || !TOKEN.test(state)) return { outcome: "expired" };
    const flow = await store.takeOnce<Flow>("flow", sha256hex(state));
    if (!flow || flow.provider !== provider.id) return { outcome: "expired" };
    const finish = (outcome: IdentityOutcome): CompleteResult =>
      flow.challenge ? { redirect: appTarget(flow.origin, `error=${outcome}`) } : { outcome, kind: flow.kind };
    /* التبويب الذي بدأ وحده يُكمل: رابط رجوعٍ مسروقٌ أو مدسوسٌ في متصفحٍ آخر لا يربط ولا يُدخل. */
    if (!TOKEN.test(bind) || !sameText(sha256hex(bind), flow.bindHash)) {
      console.warn("[identity] return without the browser binding of its flow; refused.");
      return finish("expired");
    }
    if (req.body?.error) return finish("cancelled");
    const idToken = String(req.body?.id_token || "");
    if (idToken.length > 8192 || !ID_TOKEN.test(idToken)) return finish("failed");
    let sub: string;
    let email: string | undefined;
    try {
      ({ sub, email } = await verifyIdentityToken(provider, idToken, flow.nonce));
    } catch (error) {
      const reason = error instanceof IdentityFailure ? error.message : String((error as any)?.code || "verification failed");
      console.warn(`[identity] ${provider.id} token refused: ${reason}`);
      await audit({
        uid: flow.uid,
        provider: provider.id,
        action: flow.kind === "link" ? "identity.link.refused" : "identity.signin.refused",
        outcome: "failed",
      });
      return finish("failed");
    }
    const subHash = subjectHash(provider.id, sub);
    const label = labelFor(provider.id, email);
    const ticketCode = newToken();
    const expiresAt = now() + IDENTITY_TICKET_TTL_MS;

    if (flow.kind === "signin") {
      const id = linkId(provider.id, subHash);
      const link = await store.getLink(id);
      const account = await liveAccount(link);
      if (!link || !account) {
        /* لا يُنشأ شيء: هويةٌ غير مربوطة تُرفض وحسب، أيّاً كان بريدها. */
        console.warn(`[identity] ${provider.id} sign-in refused: not linked`);
        await audit({ provider: provider.id, action: "identity.signin.refused", outcome: "not-linked" });
        return finish("not-linked");
      }
      if (account.disabled) {
        await audit({ uid: account.uid, tenantId: account.tenantId, provider: provider.id, action: "identity.signin.refused", outcome: "inactive" });
        return finish("inactive");
      }
      const ticket: Ticket = {
        kind: "signin",
        provider: provider.id,
        subHash,
        label,
        uid: account.uid,
        linkId: id,
        ...(flow.challenge ? { challenge: flow.challenge } : {}),
        flowStartedAtMs: flow.startedAtMs,
      };
      await store.putOnce("ticket", sha256hex(ticketCode), ticket, expiresAt);
      return flow.challenge
        ? { redirect: appTarget(flow.origin, `code=${ticketCode}`) }
        : { outcome: "continue", kind: "signin", ticket: ticketCode };
    }

    /* الربط لا يُكتب هنا: تؤكّده الصفحة بجلسة الحساب نفسه (وفي التطبيق بالـ verifier أيضاً). */
    if (!flow.uid) return finish("session-ended");
    const ticket: Ticket = {
      kind: "link",
      provider: provider.id,
      subHash,
      label,
      uid: flow.uid,
      ...(flow.challenge ? { challenge: flow.challenge } : {}),
      flowStartedAtMs: flow.startedAtMs,
    };
    await store.putOnce("ticket", sha256hex(ticketCode), ticket, expiresAt);
    return flow.challenge
      ? { redirect: appTarget(flow.origin, `code=${ticketCode}`) }
      : { outcome: "continue", kind: "link", ticket: ticketCode };
  };

  /** يأخذ تذكرةً لمرةٍ واحدة، من النوع المطلوب، وبالـ verifier إن صدرت لورقة التطبيق. */
  const takeTicket = async (body: any, kind: Ticket["kind"]): Promise<Ticket | null> => {
    const code = String(body?.ticket || "");
    const verifier = body?.verifier === undefined ? "" : String(body.verifier);
    if (!TOKEN.test(code) || (verifier && !VERIFIER.test(verifier))) return null;
    const ticket = await store.takeOnce<Ticket>("ticket", sha256hex(code));
    if (!ticket || ticket.kind !== kind) return null;
    if (ticket.challenge) {
      if (!verifier || !sameText(ticket.challenge, pkceChallenge(verifier))) return null;
    } else if (verifier) return null;
    return ticket;
  };

  /**
   * يربط الهوية بالحساب في معاملة واحدة: هويةٌ مربوطةٌ بحسابٍ قائم لا تُربط بآخر، وللحساب هويةٌ
   * واحدة لكل مزوّد. سجلٌّ ساقط (تغيّرت كلمة المرور بعده) لا يحجز شيئاً.
   */
  const commitLink = async (ticket: Ticket, uid: string): Promise<IdentityOutcome> => {
    const account = await deps.findAccount(uid);
    if (!account) return "session-ended";
    const block = accountBlock(account);
    if (block) return block;
    const validSinceMs = Date.parse(account.validSince || "") || 0;
    /* ربطٌ بدأ قبل تغيير كلمة المرور أو إسقاطٍ وقع أثناءه لا يُحيا بعده. */
    if (ticket.flowStartedAtMs < validSinceMs) return "session-ended";
    if (ticket.flowStartedAtMs <= Number((await store.revokedAt(uid)) || 0)) return "session-ended";
    const id = linkId(ticket.provider, ticket.subHash);
    return store.transaction(async (tx) => {
      const existing = await tx.getLink(id);
      const mine = await tx.linksFor(uid);
      const existingLive = existing ? await liveAccount(existing) : null;
      if (existing && existingLive) return existing.uid === uid ? "already-linked" : "linked-elsewhere";
      for (const row of mine) {
        if (row.provider !== ticket.provider || row.id === id) continue;
        if (await liveAccount(row)) return "provider-taken";
      }
      for (const row of mine) if (row.provider === ticket.provider && row.id !== id) tx.deleteLink(row.id);
      const linkedAtMs = Math.max(now(), Number((await store.revokedAt(uid)) || 0) + 1);
      tx.putLink({
        id,
        provider: ticket.provider,
        subHash: ticket.subHash,
        uid,
        label: ticket.label,
        linkedAt: new Date(linkedAtMs).toISOString(),
        linkedAtMs,
        validSince: String(account.validSince || ""),
      });
      return "linked";
    });
  };

  const registerPages = (app: Express) => {
    /* ورقة التطبيق: تبدأ تدفّق المزوّد لنيّةٍ سجّلها التطبيق للتوّ لهذا التحدّي. */
    app.get(IDENTITY_APP_START_PATH, limiter("appStart"), async (req: Request, res: Response, next: NextFunction) => {
      noStore(res);
      try {
        const origin = originOf(req);
        const challenge = String(req.query.challenge || "");
        const bounce = (outcome: IdentityOutcome) =>
          res.redirect(302, appTarget(origin || IDENTITY_OFFICIAL_ORIGINS[0], `error=${outcome}`));
        if (!origin) return bounce("unavailable");
        if (!TOKEN.test(challenge)) return bounce("expired");
        const intent = await store.takeOnce<Intent>("intent", sha256hex(challenge));
        if (!intent) return bounce("expired");
        const provider = providers[intent.provider];
        if (!provider) return bounce("unavailable");
        const started = await startFlow(provider, origin, { kind: intent.kind, uid: intent.uid, challenge });
        res.setHeader("Content-Security-Policy", PAGE_CSP);
        res.type("html").send(startPage(started.bind, started.url));
      } catch (error) {
        next(error);
      }
    });
    app.get("/api/auth/identity/start.js", (_req: Request, res: Response) => {
      res.setHeader("Cache-Control", "no-cache");
      res.type("application/javascript").send(START_SCRIPT);
    });
    /* نهاية ورقة التطبيق: الورقة تلتقط العنوان قبل أن يُحمَّل. في متصفحٍ عادي صفحةٌ صامتة لا تعرض شيئاً ولا تشغّل سكربتاً. */
    app.get(IDENTITY_APP_DONE_PATH, (_req: Request, res: Response) => {
      noStore(res);
      res.setHeader(
        "Content-Security-Policy",
        "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
      );
      res.type("html").send(DONE_PAGE);
    });
  };

  const registerApi = (app: Express) => {
    app.get("/api/auth/identity/providers", limiter("providers"), (req: Request, res: Response) => {
      noStore(res);
      res.json(enabled(req));
    });

    app.post(
      "/api/auth/identity/signin/start",
      sameOriginOnly,
      limiter("signinStart"),
      async (req: Request, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const ctx = context(req, res);
          if (!ctx) return;
          const challenge = nativeChallenge(req.body);
          if (challenge === null) return refuse(res, 400, "expired");
          if (challenge) {
            await store.putOnce("intent", sha256hex(challenge), { kind: "signin", provider: ctx.provider.id }, now() + IDENTITY_TICKET_TTL_MS);
            return res.json({ native: true });
          }
          res.json(await startFlow(ctx.provider, ctx.origin, { kind: "signin" }));
        } catch (error) {
          next(error);
        }
      },
    );

    app.post(
      "/api/auth/identity/link/start",
      sameOriginOnly,
      limiter("linkStart"),
      deps.authenticate,
      async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const ctx = context(req, res);
          if (!ctx) return;
          const owner = await linkingActor(req, res, ctx.provider.id, { requireFresh: true });
          if (!owner) return;
          const challenge = nativeChallenge(req.body);
          if (challenge === null) return refuse(res, 400, "expired");
          if (challenge) {
            await store.putOnce(
              "intent",
              sha256hex(challenge),
              { kind: "link", provider: ctx.provider.id, uid: owner.uid },
              now() + IDENTITY_TICKET_TTL_MS,
            );
            return res.json({ native: true });
          }
          res.json(await startFlow(ctx.provider, ctx.origin, { kind: "link", uid: owner.uid }));
        } catch (error) {
          next(error);
        }
      },
    );

    app.post(
      "/api/auth/identity/:provider/complete",
      sameOriginOnly,
      limiter("complete"),
      async (req: Request, res: Response, next: NextFunction) => {
        noStore(res);
        if (!isIdentityProvider(String(req.params.provider || ""))) return res.status(404).json({ code: "unavailable" });
        try {
          res.json(await complete(req));
        } catch (error) {
          next(error);
        }
      },
    );

    app.post(
      "/api/auth/identity/redeem",
      sameOriginOnly,
      limiter("redeemFailures", { failuresOnly: true }),
      async (req: Request, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const ticket = await takeTicket(req.body, "signin");
          if (!ticket || !ticket.linkId || !ticket.uid) return refuse(res, 400, "expired");
          /* الربط ما زال قائماً وللحساب نفسه منذ صدرت التذكرة. */
          const link = await store.getLink(ticket.linkId);
          const account = await liveAccount(link);
          if (!link || !account || link.uid !== ticket.uid) {
            await audit({ uid: ticket.uid, provider: ticket.provider, action: "identity.signin.refused", outcome: "not-linked" });
            return refuse(res, 401, "not-linked", ticket.provider);
          }
          if (account.disabled) {
            await audit({ uid: account.uid, tenantId: account.tenantId, provider: ticket.provider, action: "identity.signin.refused", outcome: "inactive" });
            return refuse(res, 403, "inactive", ticket.provider);
          }
          /* رمزٌ مخصص لـ uid وحده: لا دور ولا بريد ولا أي مطالبة من أبل أو قوقل. */
          const customToken = await deps.mintSignInToken(account.uid);
          await store.touchLink(link.id, new Date(now()).toISOString());
          await audit({ uid: account.uid, tenantId: account.tenantId, provider: ticket.provider, action: "identity.signin", outcome: "signed-in" });
          res.json({ outcome: "signed-in", provider: ticket.provider, customToken });
        } catch (error) {
          next(error);
        }
      },
    );

    app.post(
      "/api/auth/identity/link/confirm",
      sameOriginOnly,
      limiter("linkConfirm"),
      deps.authenticate,
      async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const ticket = await takeTicket(req.body, "link");
          if (!ticket || !ticket.uid) return refuse(res, 400, "expired");
          const owner = await linkingActor(req, res, ticket.provider, { requireFresh: false });
          if (!owner) return;
          /* الجلسة لصاحب الحساب الذي بدأ الربط، لا لغيره: لا يربط أحدٌ هوية غيره بحسابه. */
          if (owner.uid !== ticket.uid) return refuse(res, 401, "session-ended", ticket.provider);
          const outcome = await commitLink(ticket, owner.uid);
          const ok = outcome === "linked" || outcome === "already-linked";
          await audit({
            uid: owner.uid,
            tenantId: owner.account.tenantId,
            provider: ticket.provider,
            action: ok ? "identity.link" : "identity.link.refused",
            outcome,
          });
          res.status(ok ? 200 : outcome === "session-ended" ? 401 : 409).json({
            outcome,
            code: outcome,
            provider: ticket.provider,
            ...(ok ? {} : { error: outcome }),
          });
        } catch (error) {
          next(error);
        }
      },
    );

    app.get(
      "/api/auth/identity/links",
      limiter("links"),
      deps.authenticate,
      async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const switches = enabled(req);
          const actor = req.actor!;
          if (deps.isDemoActor(actor)) return res.json({ available: false, reason: "demo", providers: switches, links: [] });
          if (actor.impersonatorId) return res.json({ available: false, reason: "unavailable", providers: switches, links: [] });
          const account = await deps.findAccount(actor.userId);
          if (!account) return refuse(res, 401, "session-ended");
          const block = accountBlock({ ...account, otherRoles: [...(account.otherRoles || []), String(actor.role || "")] });
          if (block === "admin-excluded" || block === "mfa-protected")
            return res.json({ available: false, reason: block, providers: switches, links: [] });
          const rows = await store.linksFor(actor.userId);
          const live: IdentityLinkRecord[] = [];
          for (const row of rows) if (await liveAccount(row)) live.push(row);
          const links = live
            .sort((a, b) => IDENTITY_PROVIDERS.indexOf(a.provider) - IDENTITY_PROVIDERS.indexOf(b.provider))
            .map((row) => ({ provider: row.provider, label: row.label, linkedAt: row.linkedAt, lastUsedAt: row.lastUsedAt || null }));
          res.json({ available: Boolean(originOf(req)), providers: switches, links });
        } catch (error) {
          next(error);
        }
      },
    );

    app.delete(
      "/api/auth/identity/links/:provider",
      sameOriginOnly,
      limiter("unlink"),
      deps.authenticate,
      async (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
        noStore(res);
        try {
          const provider = String(req.params.provider || "");
          if (!isIdentityProvider(provider)) return res.status(404).json({ code: "unavailable" });
          const actor = req.actor!;
          if (deps.isDemoActor(actor)) return refuse(res, 403, "demo", provider);
          if (actor.impersonatorId) return refuse(res, 403, "unavailable", provider);
          const rows = (await store.linksFor(actor.userId)).filter((row) => row.provider === provider);
          let live = false;
          for (const row of rows) if (await liveAccount(row)) live = true;
          for (const row of rows) await store.deleteLink(row.id);
          if (!live) return refuse(res, 404, "not-linked", provider);
          const account = await deps.findAccount(actor.userId);
          await audit({ uid: actor.userId, tenantId: account?.tenantId, provider, action: "identity.unlink", outcome: "unlinked" });
          res.json({ outcome: "unlinked", provider });
        } catch (error) {
          next(error);
        }
      },
    );
  };

  const revoke = async (uid: string, reason: string) => {
    const removed = await revokeIdentityLinks(store, uid, now());
    if (removed) {
      const account = await deps.findAccount(uid).catch(() => null);
      for (const provider of IDENTITY_PROVIDERS)
        await audit({ uid, tenantId: account?.tenantId, provider, action: "identity.revoke", outcome: reason });
    }
    return removed;
  };

  return { providers, registerPages, registerApi, revoke };
}

/**
 * يُسقط كل ربطٍ لحساب: علامة الإسقاط تُكتب أولاً وتُفحص عند كل دخول، ثم تُحذف السجلات.
 * يرجع عدد ما حُذف.
 */
export async function revokeIdentityLinks(store: IdentityStore, uid: string, atMs: number = Date.now()): Promise<number> {
  if (!uid) return 0;
  await store.markRevoked(uid, Math.max(atMs, Number((await store.revokedAt(uid)) || 0) + 1));
  let removed = 0;
  for (const row of await store.linksFor(uid)) if (await store.deleteLink(row.id)) removed += 1;
  return removed;
}

/* ── المخزن في الذاكرة (للاختبار) ───────────────────────────────────────────────── */
export function createMemoryIdentityStore(now: () => number = () => Date.now()): IdentityStore & {
  dump(): { links: IdentityLinkRecord[]; once: Array<[string, unknown]> };
} {
  const links = new Map<string, IdentityLinkRecord>();
  const once = new Map<string, { value: Record<string, unknown>; expiresAtMs: number }>();
  const revoked = new Map<string, number>();
  let queue: Promise<unknown> = Promise.resolve();
  const exclusive = <T>(fn: () => Promise<T>): Promise<T> => {
    const run = queue.then(fn, fn);
    queue = run.catch(() => undefined);
    return run;
  };
  const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value));
  return {
    async getLink(id) {
      const row = links.get(id);
      return row ? clone(row) : null;
    },
    async linksFor(uid) {
      return [...links.values()].filter((row) => row.uid === uid).map(clone);
    },
    async deleteLink(id) {
      return links.delete(id);
    },
    async touchLink(id, iso) {
      const row = links.get(id);
      if (row) row.lastUsedAt = iso;
    },
    async putOnce(kind, key, value, expiresAtMs) {
      once.set(`${kind}:${key}`, { value: clone(value), expiresAtMs });
    },
    async takeOnce<T>(kind: OnceKind, key: string) {
      return exclusive(async () => {
        const entry = once.get(`${kind}:${key}`);
        if (!entry) return null;
        once.delete(`${kind}:${key}`);
        return entry.expiresAtMs > now() ? (entry.value as T) : null;
      });
    },
    async revokedAt(uid) {
      return revoked.get(uid) || 0;
    },
    async markRevoked(uid, atMs) {
      revoked.set(uid, atMs);
    },
    async transaction(fn) {
      return exclusive(async () => {
        const writes: Array<() => void> = [];
        const result = await fn({
          getLink: async (id) => (links.has(id) ? clone(links.get(id)!) : null),
          linksFor: async (uid) => [...links.values()].filter((row) => row.uid === uid).map(clone),
          putLink: (record) => writes.push(() => links.set(record.id, clone(record))),
          deleteLink: (id) => writes.push(() => links.delete(id)),
        });
        for (const write of writes) write();
        return result;
      });
    },
    dump() {
      return { links: [...links.values()].map(clone), once: [...once.entries()].map(([k, v]) => [k, v.value]) };
    },
  };
}

/* ── المخزن في Firestore (الإنتاج) ───────────────────────────────────────────────── */
/**
 * مجموعات خادمية فقط (قواعد Firestore ترفض كل وصولٍ من العميل):
 *   identityLinks/{provider.subHash}   الربط
 *   identityOnce/{kind_key}            state/intent/ticket لمرةٍ واحدة (expiresAtTtl لسياسة TTL اختيارية)
 *   identityState/{uid}                علامة الإسقاط
 */
export function createFirestoreIdentityStore(db: Firestore, now: () => number = () => Date.now()): IdentityStore {
  const LINKS = "identityLinks";
  const ONCE = "identityOnce";
  const STATE = "identityState";
  const onceRef = (kind: OnceKind, key: string) => db.collection(ONCE).doc(`${kind}_${key}`);
  const asLink = (data: DocumentData | undefined): IdentityLinkRecord | null =>
    data && typeof data.uid === "string" ? (data as IdentityLinkRecord) : null;
  return {
    async getLink(id) {
      return asLink((await db.collection(LINKS).doc(id).get()).data());
    },
    async linksFor(uid) {
      const snap = await db.collection(LINKS).where("uid", "==", uid).limit(20).get();
      return snap.docs.map((doc) => asLink(doc.data())).filter((row): row is IdentityLinkRecord => Boolean(row));
    },
    async deleteLink(id) {
      const ref = db.collection(LINKS).doc(id);
      const exists = (await ref.get()).exists;
      if (exists) await ref.delete();
      return exists;
    },
    async touchLink(id, iso) {
      await db.collection(LINKS).doc(id).set({ lastUsedAt: iso }, { merge: true });
    },
    async putOnce(kind, key, value, expiresAtMs) {
      await onceRef(kind, key).set({ value, expiresAtMs, expiresAtTtl: new Date(expiresAtMs) });
    },
    async takeOnce<T>(kind: OnceKind, key: string) {
      const ref = onceRef(kind, key);
      return db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        if (!snap.exists) return null;
        tx.delete(ref);
        const data = snap.data() || {};
        return Number(data.expiresAtMs || 0) > now() ? (data.value as T) : null;
      });
    },
    async revokedAt(uid) {
      return Number((await db.collection(STATE).doc(uid).get()).data()?.revokedAtMs || 0);
    },
    async markRevoked(uid, atMs) {
      await db.collection(STATE).doc(uid).set({ revokedAtMs: atMs }, { merge: true });
    },
    async transaction(fn) {
      return db.runTransaction(async (tx) => {
        const writes: Array<() => void> = [];
        const result = await fn({
          getLink: async (id) => asLink((await tx.get(db.collection(LINKS).doc(id))).data()),
          linksFor: async (uid) =>
            (await tx.get(db.collection(LINKS).where("uid", "==", uid).limit(20))).docs
              .map((doc) => asLink(doc.data()))
              .filter((row): row is IdentityLinkRecord => Boolean(row)),
          putLink: (record) => writes.push(() => tx.set(db.collection(LINKS).doc(record.id), record)),
          deleteLink: (id) => writes.push(() => tx.delete(db.collection(LINKS).doc(id))),
        });
        for (const write of writes) write();
        return result;
      });
    },
  };
}
