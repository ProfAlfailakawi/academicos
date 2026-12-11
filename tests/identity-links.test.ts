import test from "node:test";
import assert from "node:assert/strict";
import { createHash, randomBytes } from "node:crypto";
import type { Server } from "node:http";
import express from "express";
import { SignJWT, createLocalJWKSet, exportJWK, generateKeyPair, type JWK } from "jose";
import {
  IDENTITY_ROUTES,
  LINKABLE_ROLES,
  START_SCRIPT,
  accountBlock,
  createIdentityLinks,
  createMemoryIdentityStore,
  identityOriginFor,
  labelFor,
  pkceChallenge,
  providersFromEnv,
  type IdentityAccount,
  type IdentityAuditEntry,
  type ProviderSet,
} from "../src/server/identity-links";
import { readFileSync } from "node:fs";
import { IDENTITY_APP_DONE_PATH, IDENTITY_BIND_STORAGE_KEY } from "../src/lib/linked-sign-in";

/*
 * «حسابٌ واحد»: مزوّد هوية مزيّف بمفاتيح محلية (لا اتصال بأبل ولا قوقل ولا Firebase).
 * الحسابات في خريطة تحاكي getUser، والرمز المخصص يُسجَّل بدل أن يُصدر.
 */

const GOOGLE_ID = "123456789-abcdef.apps.googleusercontent.com";
const APPLE_ID = "com.example.academicos.web";
const OWNER_EMAIL = "owner@academicos.example";

type Keys = { privateKey: CryptoKey; jwks: ReturnType<typeof createLocalJWKSet>; kid: string };
async function makeKeys(kid: string): Promise<Keys> {
  const { privateKey, publicKey } = await generateKeyPair("RS256");
  const jwk = (await exportJWK(publicKey)) as JWK;
  jwk.kid = kid;
  jwk.alg = "RS256";
  jwk.use = "sig";
  return { privateKey: privateKey as CryptoKey, jwks: createLocalJWKSet({ keys: [jwk] }), kid };
}

async function idToken(
  keys: Keys,
  claims: { iss: string; aud: string; sub: string; nonce?: string; email?: string; email_verified?: boolean; azp?: string },
  options: { iatOffsetSec?: number; alg?: string } = {},
) {
  const { iss, aud, sub, ...rest } = claims;
  const iat = Math.floor(Date.now() / 1000) + (options.iatOffsetSec || 0);
  return new SignJWT(rest as Record<string, unknown>)
    .setProtectedHeader({ alg: options.alg || "RS256", kid: keys.kid })
    .setIssuer(iss)
    .setAudience(aud)
    .setSubject(sub)
    .setIssuedAt(iat)
    .setExpirationTime(iat + 600)
    .sign(keys.privateKey);
}

type Actor = {
  userId: string;
  tenantId: string;
  role: string;
  displayName: string;
  signInProvider?: string;
  authTime?: number;
  impersonatorId?: string;
};

async function harness(options: { env?: Record<string, string> } = {}) {
  const google = await makeKeys("g1");
  const apple = await makeKeys("a1");
  const base = providersFromEnv({ IDENTITY_GOOGLE_CLIENT_ID: GOOGLE_ID, IDENTITY_APPLE_SERVICES_ID: APPLE_ID, ...(options.env || {}) });
  const providers: ProviderSet = {
    ...(base.google ? { google: { ...base.google, keys: google.jwks } } : {}),
    ...(base.apple ? { apple: { ...base.apple, keys: apple.jwks } } : {}),
  };
  const accounts = new Map<string, IdentityAccount & { email: string }>();
  const addAccount = (uid: string, extra: Partial<IdentityAccount & { email: string }> = {}) => {
    accounts.set(uid, {
      uid,
      tenantId: `individual_${uid}`,
      role: "student",
      disabled: false,
      mfaEnrolled: false,
      validSince: "Wed, 10 Dec 2026 08:00:00 GMT",
      email: `${uid}@academicos.example`,
      ...extra,
    });
  };
  addAccount("stu1");
  addAccount("stu2");
  const minted: unknown[][] = [];
  const audits: IdentityAuditEntry[] = [];
  const store = createMemoryIdentityStore();
  const runtime = createIdentityLinks({
    store,
    production: false,
    providers,
    authenticate: (req: any, res, next) => {
      const raw = req.headers["x-test-actor"];
      if (!raw) return res.status(401).json({ code: "AUTH_REQUIRED" });
      req.actor = JSON.parse(String(raw));
      next();
    },
    async findAccount(uid) {
      const account = accounts.get(uid);
      if (!account) return null;
      const { email: _email, ...rest } = account;
      return { ...rest };
    },
    async mintSignInToken(...args: unknown[]) {
      minted.push(args);
      return `custom-token-for-${String(args[0])}`;
    },
    isDemoActor: (actor) => actor.tenantId === "demo_tenant_academicos",
    audit: (entry) => {
      audits.push(entry);
    },
  });
  const app = express();
  runtime.registerPages(app);
  app.use(express.json());
  runtime.registerApi(app);
  const server: Server = await new Promise((resolve) => {
    const s = app.listen(0, "127.0.0.1", () => resolve(s));
  });
  const port = (server.address() as { port: number }).port;
  const origin = `http://127.0.0.1:${port}`;
  const call = async (method: string, path: string, body?: unknown, actor?: Actor, headers: Record<string, string> = {}) => {
    const res = await fetch(`${origin}${path}`, {
      method,
      redirect: "manual",
      headers: {
        ...(body === undefined ? {} : { "content-type": "application/json" }),
        ...(actor ? { "x-test-actor": JSON.stringify(actor) } : {}),
        ...headers,
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    let data: any = {};
    try {
      data = JSON.parse(text);
    } catch {
      data = { text };
    }
    return { status: res.status, data, text, location: res.headers.get("location") || "" };
  };
  const now = () => Math.floor(Date.now() / 1000);
  const freshActor = (uid: string, extra: Partial<Actor> = {}): Actor => ({
    userId: uid,
    tenantId: `individual_${uid}`,
    role: "student",
    displayName: uid,
    signInProvider: "password",
    authTime: now() - 30,
    ...extra,
  });
  const keysFor = { google, apple };
  const issuerFor = { google: "https://accounts.google.com", apple: "https://appleid.apple.com" };
  const audFor = { google: GOOGLE_ID, apple: APPLE_ID };

  /** يبدأ تدفّقاً ويعيد ما يلزم لإكماله. */
  async function begin(kind: "signin" | "link", provider: "google" | "apple", actor?: Actor) {
    const started = await call("POST", `/api/auth/identity/${kind}/start`, { provider }, actor);
    assert.equal(started.status, 200, JSON.stringify(started.data));
    const url = new URL(started.data.url);
    return { url, bind: started.data.bind as string, state: url.searchParams.get("state")!, nonce: url.searchParams.get("nonce")! };
  }
  async function finishWith(
    provider: "google" | "apple",
    flow: { state: string; bind: string; nonce: string },
    sub: string,
    extra: { email?: string; email_verified?: boolean; nonce?: string; aud?: string; iss?: string } = {},
    tokenOptions: { iatOffsetSec?: number } = {},
    keys?: Keys,
  ) {
    const token = await idToken(
      keys || keysFor[provider],
      {
        iss: extra.iss || issuerFor[provider],
        aud: extra.aud || audFor[provider],
        sub,
        nonce: extra.nonce ?? flow.nonce,
        ...(extra.email ? { email: extra.email, email_verified: extra.email_verified ?? true } : {}),
      },
      tokenOptions,
    );
    const done = await call("POST", `/api/auth/identity/${provider}/complete`, { state: flow.state, id_token: token, bind: flow.bind });
    return { done, token };
  }
  async function linkIdentity(uid: string, provider: "google" | "apple", sub: string, email?: string) {
    const actor = freshActor(uid);
    const flow = await begin("link", provider, actor);
    const { done } = await finishWith(provider, flow, sub, email ? { email } : {});
    assert.equal(done.data.outcome, "continue");
    assert.equal(done.data.kind, "link");
    return call("POST", "/api/auth/identity/link/confirm", { ticket: done.data.ticket }, actor);
  }
  async function signIn(provider: "google" | "apple", sub: string, email?: string) {
    const flow = await begin("signin", provider);
    const { done, token } = await finishWith(provider, flow, sub, email ? { email } : {});
    if (done.data.outcome !== "continue") return { done, token, redeemed: null as null | Awaited<ReturnType<typeof call>> };
    const redeemed = await call("POST", "/api/auth/identity/redeem", { ticket: done.data.ticket });
    return { done, token, redeemed };
  }
  return {
    app,
    server,
    origin,
    call,
    accounts,
    addAccount,
    minted,
    audits,
    store,
    runtime,
    freshActor,
    begin,
    finishWith,
    linkIdentity,
    signIn,
    keysFor,
    close: () => new Promise<void>((resolve) => { server.close(() => resolve()); server.closeAllConnections?.(); }),
  };
}

test("providers stay off until configured; malformed IDs never switch them on", () => {
  assert.deepEqual(providersFromEnv({}), {});
  assert.deepEqual(providersFromEnv({ IDENTITY_GOOGLE_CLIENT_ID: "not-a-client-id", IDENTITY_APPLE_SERVICES_ID: "nodots" }), {});
  const both = providersFromEnv({ IDENTITY_GOOGLE_CLIENT_ID: GOOGLE_ID, IDENTITY_APPLE_SERVICES_ID: APPLE_ID });
  assert.equal(both.google?.responseType, "id_token");
  assert.equal(both.google?.extraParams.response_mode, "fragment");
  assert.equal(both.apple?.responseType, "code id_token");
  assert.equal(both.apple?.scope, "", "Apple asks for no name and no email");
});

test("with no env vars every route answers 'unavailable' and the login screen shows nothing", async () => {
  const h = await harness({ env: { IDENTITY_GOOGLE_CLIENT_ID: "", IDENTITY_APPLE_SERVICES_ID: "" } });
  try {
    // harness builds providers from env merged with test IDs; rebuild with none:
    const off = createIdentityLinks({
      store: createMemoryIdentityStore(),
      production: true,
      env: {},
      authenticate: (_req, _res, next) => next(),
      findAccount: async () => null,
      mintSignInToken: async () => "x",
      isDemoActor: () => false,
      audit: () => undefined,
    });
    assert.deepEqual(off.providers, {});
    const app = express();
    app.use(express.json());
    off.registerApi(app);
    const server: Server = await new Promise((r) => {
      const s = app.listen(0, "127.0.0.1", () => r(s));
    });
    const base = `http://127.0.0.1:${(server.address() as { port: number }).port}`;
    const providers = await (await fetch(`${base}/api/auth/identity/providers`)).json();
    assert.deepEqual(providers, { apple: false, google: false });
    const start = await fetch(`${base}/api/auth/identity/signin/start`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ provider: "google" }),
    });
    assert.equal(start.status, 400);
    assert.equal((await start.json()).code, "unavailable");
    await new Promise<void>((r) => { server.close(() => r()); server.closeAllConnections?.(); });
  } finally {
    await h.close();
  }
});

test("return origins: official host, explicit extras, localhost only outside production", () => {
  assert.equal(identityOriginFor("academicos-edu.web.app", { production: true, env: {} }), "https://academicos-edu.web.app");
  assert.equal(identityOriginFor("evil.example", { production: true, env: {} }), null);
  assert.equal(identityOriginFor("localhost:3000", { production: true, env: {} }), null);
  assert.equal(identityOriginFor("localhost:3000", { production: false, env: {} }), "http://localhost:3000");
  assert.equal(
    identityOriginFor("staging.example.org", { production: true, env: { IDENTITY_EXTRA_ORIGINS: "https://staging.example.org" } }),
    "https://staging.example.org",
  );
  assert.equal(identityOriginFor("academicos-edu.web.app/evil", { production: true, env: {} }), null);
});

test("the provider URL carries state, nonce, our exact return URL and fragment mode", async () => {
  const h = await harness();
  try {
    const flow = await h.begin("signin", "google");
    assert.equal(flow.url.origin + flow.url.pathname, "https://accounts.google.com/o/oauth2/v2/auth");
    assert.equal(flow.url.searchParams.get("client_id"), GOOGLE_ID);
    assert.equal(flow.url.searchParams.get("redirect_uri"), `${h.origin}/auth/identity/google/return`);
    assert.equal(flow.url.searchParams.get("response_type"), "id_token");
    assert.equal(flow.url.searchParams.get("response_mode"), "fragment");
    assert.match(flow.state, /^[A-Za-z0-9_-]{43}$/);
    assert.match(flow.nonce, /^[A-Za-z0-9_-]{43}$/);
    assert.match(flow.bind, /^[A-Za-z0-9_-]{43}$/);
    const appleFlow = await h.begin("signin", "apple");
    assert.equal(appleFlow.url.searchParams.get("scope"), null);
    assert.equal(appleFlow.url.searchParams.get("response_type"), "code id_token");
  } finally {
    await h.close();
  }
});

test("an identity that is not linked is refused and creates nothing", async () => {
  const h = await harness();
  try {
    const before = h.accounts.size;
    const result = await h.signIn("google", "google-sub-unknown", "someone@gmail.com");
    assert.equal(result.done.data.outcome, "not-linked");
    assert.equal(result.done.data.ticket, undefined);
    assert.equal(h.minted.length, 0, "no session is minted");
    assert.equal(h.accounts.size, before, "no account is created");
    assert.equal(h.store.dump().links.length, 0, "no link is written");
    assert.ok(h.audits.some((a) => a.action === "identity.signin.refused" && a.outcome === "not-linked"));
  } finally {
    await h.close();
  }
});

test("an IdP email equal to the admin address grants nothing (never matched, never minted as a claim)", async () => {
  const h = await harness();
  try {
    h.addAccount("owner", { role: "superadmin", email: OWNER_EMAIL });
    // 1) Unlinked Google identity carrying the owner's verified email: refused, nothing minted.
    const first = await h.signIn("google", "attacker-google-sub", OWNER_EMAIL);
    assert.equal(first.done.data.outcome, "not-linked");
    assert.equal(h.minted.length, 0);
    // 2) The same identity linked by a student to the student's own account signs into the
    //    student account only. The minted token names the uid and carries no claims at all.
    const linked = await h.linkIdentity("stu1", "google", "attacker-google-sub", OWNER_EMAIL);
    assert.equal(linked.data.outcome, "linked");
    const second = await h.signIn("google", "attacker-google-sub", OWNER_EMAIL);
    assert.equal(second.redeemed?.status, 200);
    assert.equal(second.redeemed?.data.customToken, "custom-token-for-stu1");
    assert.deepEqual(h.minted, [["stu1"]], "createCustomToken(uid) with no developer claims");
    // 3) The stored link holds no email and no raw subject.
    const stored = JSON.stringify(h.store.dump());
    assert.ok(!stored.includes(OWNER_EMAIL));
    assert.ok(!stored.includes("attacker-google-sub"));
    // 4) The owner's own account can never be linked (admin roles are excluded).
    const ownerStart = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("owner", { role: "superadmin" }));
    assert.equal(ownerStart.status, 403);
    assert.equal(ownerStart.data.code, "admin-excluded");
  } finally {
    await h.close();
  }
});

test("the server mints Firebase custom tokens for the uid only (no role, no email claims)", () => {
  const source = readFileSync(new URL("../server.ts", import.meta.url), "utf8");
  assert.match(source, /mintSignInToken: \(uid\) => getAuth\(\)\.createCustomToken\(uid\),/);
  const module = readFileSync(new URL("../src/server/identity-links.ts", import.meta.url), "utf8");
  assert.ok(!/\.(updateUser|createUser|getUserByEmail|linkWithCredential|linkWithPopup)\(/.test(module), "no Firebase account writes or email lookups");
});

test("link then sign in: one tap into the same account", async () => {
  const h = await harness();
  try {
    const linked = await h.linkIdentity("stu1", "apple", "apple-sub-1");
    assert.equal(linked.status, 200);
    assert.equal(linked.data.outcome, "linked");
    const result = await h.signIn("apple", "apple-sub-1");
    assert.equal(result.done.data.kind, "signin");
    assert.equal(result.redeemed?.data.outcome, "signed-in");
    assert.equal(result.redeemed?.data.customToken, "custom-token-for-stu1");
    const links = await h.call("GET", "/api/auth/identity/links", undefined, h.freshActor("stu1"));
    assert.equal(links.data.links.length, 1);
    assert.equal(links.data.links[0].provider, "apple");
    assert.ok(links.data.links[0].lastUsedAt);
    // a ticket is single-use
    const flow = await h.begin("signin", "apple");
    const { done } = await h.finishWith("apple", flow, "apple-sub-1");
    assert.equal((await h.call("POST", "/api/auth/identity/redeem", { ticket: done.data.ticket })).status, 200);
    assert.equal((await h.call("POST", "/api/auth/identity/redeem", { ticket: done.data.ticket })).data.code, "expired");
  } finally {
    await h.close();
  }
});

test("linking needs a password sign-in from the last ten minutes", async () => {
  const h = await harness();
  try {
    const stale = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("stu1", { authTime: Math.floor(Date.now() / 1000) - 3600 }));
    assert.equal(stale.data.code, "password-required");
    const viaIdp = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("stu1", { signInProvider: "custom" }));
    assert.equal(viaIdp.data.code, "password-required", "a session opened with Apple/Google cannot plant another door");
    const none = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" });
    assert.equal(none.status, 401);
  } finally {
    await h.close();
  }
});

test("forged, replayed and mismatched tokens are refused", async () => {
  const h = await harness();
  try {
    await h.linkIdentity("stu1", "google", "g-sub");
    const otherKeys = await makeKeys("g1");
    const cases: Array<[string, (flow: any) => ReturnType<typeof h.finishWith>]> = [
      ["wrong signing key", (flow) => h.finishWith("google", flow, "g-sub", {}, {}, otherKeys)],
      ["wrong nonce", (flow) => h.finishWith("google", flow, "g-sub", { nonce: "x".repeat(43) })],
      ["wrong audience", (flow) => h.finishWith("google", flow, "g-sub", { aud: "999999-other.apps.googleusercontent.com" })],
      ["wrong issuer", (flow) => h.finishWith("google", flow, "g-sub", { iss: "https://evil.example" })],
      ["too old", (flow) => h.finishWith("google", flow, "g-sub", {}, { iatOffsetSec: -3600 })],
    ];
    for (const [name, run] of cases) {
      const flow = await h.begin("signin", "google");
      const { done } = await run(flow);
      assert.equal(done.data.outcome, "failed", name);
      assert.equal(done.data.ticket, undefined, name);
    }
    // the state is single-use
    const flow = await h.begin("signin", "google");
    const first = await h.finishWith("google", flow, "g-sub");
    assert.equal(first.done.data.outcome, "continue");
    const replay = await h.call("POST", "/api/auth/identity/google/complete", { state: flow.state, id_token: first.token, bind: flow.bind });
    assert.equal(replay.data.outcome, "expired");
    // a return planted in another browser (no bind) completes nothing
    const planted = await h.begin("signin", "google");
    const token = (await h.finishWith("google", { ...planted, bind: "y".repeat(43) }, "g-sub")).done;
    assert.equal(token.data.outcome, "expired");
    // alg=none / HS256 tokens never verify
    const hs = await new SignJWT({ nonce: "n" }).setProtectedHeader({ alg: "HS256" }).setSubject("g-sub").setIssuer("https://accounts.google.com").setAudience(GOOGLE_ID).setIssuedAt().setExpirationTime("5m").sign(randomBytes(32));
    const f2 = await h.begin("signin", "google");
    const r2 = await h.call("POST", "/api/auth/identity/google/complete", { state: f2.state, id_token: hs, bind: f2.bind });
    assert.equal(r2.data.outcome, "failed");
    assert.equal(h.minted.length, 0, "nothing here was redeemed, so no session was minted");
  } finally {
    await h.close();
  }
});

test("one identity per account and one account per identity", async () => {
  const h = await harness();
  try {
    assert.equal((await h.linkIdentity("stu1", "google", "shared-sub")).data.outcome, "linked");
    assert.equal((await h.linkIdentity("stu1", "google", "shared-sub")).data.outcome, "already-linked");
    const elsewhere = await h.linkIdentity("stu2", "google", "shared-sub");
    assert.equal(elsewhere.status, 409);
    assert.equal(elsewhere.data.outcome, "linked-elsewhere");
    const taken = await h.linkIdentity("stu1", "google", "second-sub");
    assert.equal(taken.data.outcome, "provider-taken");
  } finally {
    await h.close();
  }
});

test("a link ticket is confirmed only by the account that started it", async () => {
  const h = await harness();
  try {
    const flow = await h.begin("link", "google", h.freshActor("stu1"));
    const { done } = await h.finishWith("google", flow, "victim-sub");
    const stolen = await h.call("POST", "/api/auth/identity/link/confirm", { ticket: done.data.ticket }, h.freshActor("stu2"));
    assert.equal(stolen.status, 401);
    assert.equal(stolen.data.code, "session-ended");
    assert.equal(h.store.dump().links.length, 0);
  } finally {
    await h.close();
  }
});

test("revocation: password change or reset, sign-out-everywhere, disable, deletion request, deleted account", async () => {
  const h = await harness();
  try {
    // Firebase moves tokensValidAfterTime on password change/reset and on revokeRefreshTokens.
    await h.linkIdentity("stu1", "google", "rev-sub");
    assert.equal((await h.signIn("google", "rev-sub")).redeemed?.status, 200);
    h.accounts.get("stu1")!.validSince = "Thu, 11 Dec 2026 09:00:00 GMT";
    assert.equal((await h.signIn("google", "rev-sub")).done.data.outcome, "not-linked");
    assert.equal((await h.call("GET", "/api/auth/identity/links", undefined, h.freshActor("stu1"))).data.links.length, 0);

    // Disabled account: refused as inactive.
    await h.linkIdentity("stu2", "apple", "dis-sub");
    h.accounts.get("stu2")!.disabled = true;
    assert.equal((await h.signIn("apple", "dis-sub")).done.data.outcome, "inactive");
    h.accounts.get("stu2")!.disabled = false;

    // Account deletion request (server.ts calls revoke): every link dropped.
    assert.equal(await h.runtime.revoke("stu2", "account-deletion-request"), 1);
    assert.equal((await h.signIn("apple", "dis-sub")).done.data.outcome, "not-linked");
    assert.ok(h.audits.some((a) => a.action === "identity.revoke"));

    // Deleted account.
    h.addAccount("gone");
    await h.linkIdentity("gone", "google", "gone-sub");
    h.accounts.delete("gone");
    assert.equal((await h.signIn("google", "gone-sub")).done.data.outcome, "not-linked");

    // A link that started before a password change cannot be confirmed after it.
    h.addAccount("mid");
    const actor = h.freshActor("mid");
    const flow = await h.begin("link", "google", actor);
    const { done } = await h.finishWith("google", flow, "mid-sub");
    h.accounts.get("mid")!.validSince = new Date(Date.now() + 5000).toUTCString();
    const late = await h.call("POST", "/api/auth/identity/link/confirm", { ticket: done.data.ticket }, actor);
    assert.equal(late.data.outcome, "session-ended");
  } finally {
    await h.close();
  }
});

test("admin roles and two-step-protected accounts are never linkable nor reachable", async () => {
  const h = await harness();
  try {
    for (const role of ["admin", "superadmin", "root_owner", "university_admin", "finance_admin", "support_agent"]) {
      assert.equal(accountBlock({ uid: "x", tenantId: "t", role: role as any, disabled: false, mfaEnrolled: false, validSince: "" }), "admin-excluded", role);
    }
    h.addAccount("mfa", { mfaEnrolled: true });
    const mfa = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("mfa"));
    assert.equal(mfa.data.code, "mfa-protected");
    // a student who is later promoted (or enrols MFA) loses the door
    await h.linkIdentity("stu1", "google", "promo-sub");
    h.accounts.get("stu1")!.role = "university_admin";
    assert.equal((await h.signIn("google", "promo-sub")).done.data.outcome, "not-linked");
    h.accounts.get("stu1")!.role = "student";
    h.accounts.get("stu1")!.mfaEnrolled = true;
    assert.equal((await h.signIn("google", "promo-sub")).done.data.outcome, "not-linked");
    const listed = await h.call("GET", "/api/auth/identity/links", undefined, h.freshActor("stu1"));
    assert.equal(listed.data.available, false);
    assert.equal(listed.data.reason, "mfa-protected");
  } finally {
    await h.close();
  }
});

test("demo and impersonation sessions cannot link or unlink", async () => {
  const h = await harness();
  try {
    const demo = h.freshActor("demo_user_instructor", { tenantId: "demo_tenant_academicos" });
    assert.equal((await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, demo)).data.code, "demo");
    assert.equal((await h.call("DELETE", "/api/auth/identity/links/google", undefined, demo)).data.code, "demo");
    const imp = h.freshActor("stu1", { impersonatorId: "support1" });
    assert.equal((await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, imp)).data.code, "unavailable");
  } finally {
    await h.close();
  }
});

test("unlink removes the door; a second unlink says not-linked", async () => {
  const h = await harness();
  try {
    await h.linkIdentity("stu1", "google", "un-sub");
    const gone = await h.call("DELETE", "/api/auth/identity/links/google", undefined, h.freshActor("stu1"));
    assert.equal(gone.data.outcome, "unlinked");
    assert.equal((await h.signIn("google", "un-sub")).done.data.outcome, "not-linked");
    const again = await h.call("DELETE", "/api/auth/identity/links/google", undefined, h.freshActor("stu1"));
    assert.equal(again.status, 404);
  } finally {
    await h.close();
  }
});

test("iPhone sheet: PKCE-bound ticket returned in the fragment of our https done page", async () => {
  const h = await harness();
  try {
    await h.linkIdentity("stu1", "google", "ios-sub");
    const verifier = randomBytes(32).toString("base64url");
    const challenge = pkceChallenge(verifier);
    const started = await h.call("POST", "/api/auth/identity/signin/start", { provider: "google", native: { challenge } });
    assert.deepEqual(started.data, { native: true });
    const page = await h.call("GET", `/api/auth/identity/app/start?challenge=${challenge}`);
    assert.equal(page.status, 200);
    const bind = /data-bind="([^"]+)"/.exec(page.text)![1];
    const url = new URL(/data-url="([^"]+)"/.exec(page.text)![1].replace(/&amp;/g, "&"));
    assert.ok(!/<script(?![^>]*\ssrc=)[^>]*>/i.test(page.text), "no inline script: every script tag loads from src");
    // the intent is single-use
    const again = await h.call("GET", `/api/auth/identity/app/start?challenge=${challenge}`);
    assert.equal(again.status, 302);
    assert.match(again.location, /\/app-handoff\/done#error=expired$/);
    const flow = { state: url.searchParams.get("state")!, nonce: url.searchParams.get("nonce")!, bind };
    const { done } = await h.finishWith("google", flow, "ios-sub");
    const redirect = new URL(done.data.redirect);
    assert.equal(redirect.pathname, "/app-handoff/done");
    assert.equal(redirect.search, "", "the one-time code never travels in the query");
    const code = new URLSearchParams(redirect.hash.slice(1)).get("code")!;
    assert.match(code, /^[A-Za-z0-9_-]{43}$/);
    assert.equal((await h.call("POST", "/api/auth/identity/redeem", { ticket: code })).data.code, "expired", "no verifier, no session (and the ticket is burnt)");

    // second round with the right verifier
    const v2 = randomBytes(32).toString("base64url");
    const c2 = pkceChallenge(v2);
    await h.call("POST", "/api/auth/identity/signin/start", { provider: "google", native: { challenge: c2 } });
    const page2 = await h.call("GET", `/api/auth/identity/app/start?challenge=${c2}`);
    const bind2 = /data-bind="([^"]+)"/.exec(page2.text)![1];
    const url2 = new URL(/data-url="([^"]+)"/.exec(page2.text)![1].replace(/&amp;/g, "&"));
    const done2 = (await h.finishWith("google", { state: url2.searchParams.get("state")!, nonce: url2.searchParams.get("nonce")!, bind: bind2 }, "ios-sub")).done;
    const code2 = new URLSearchParams(new URL(done2.data.redirect).hash.slice(1)).get("code")!;
    const wrong = await h.call("POST", "/api/auth/identity/redeem", { ticket: code2, verifier: randomBytes(32).toString("base64url") });
    assert.equal(wrong.data.code, "expired");

    const v3 = randomBytes(32).toString("base64url");
    const c3 = pkceChallenge(v3);
    await h.call("POST", "/api/auth/identity/signin/start", { provider: "google", native: { challenge: c3 } });
    const page3 = await h.call("GET", `/api/auth/identity/app/start?challenge=${c3}`);
    const bind3 = /data-bind="([^"]+)"/.exec(page3.text)![1];
    const url3 = new URL(/data-url="([^"]+)"/.exec(page3.text)![1].replace(/&amp;/g, "&"));
    const done3 = (await h.finishWith("google", { state: url3.searchParams.get("state")!, nonce: url3.searchParams.get("nonce")!, bind: bind3 }, "ios-sub")).done;
    const code3 = new URLSearchParams(new URL(done3.data.redirect).hash.slice(1)).get("code")!;
    const ok = await h.call("POST", "/api/auth/identity/redeem", { ticket: code3, verifier: v3 });
    assert.equal(ok.data.customToken, "custom-token-for-stu1");

    // the done page shows nothing and runs nothing
    const donePage = await h.call("GET", "/app-handoff/done");
    assert.ok(!donePage.text.includes("<script"));
    assert.ok(START_SCRIPT.includes("(accounts\\.google\\.com|appleid\\.apple\\.com)"), "the sheet only ever leaves for Apple or Google");
    assert.ok(START_SCRIPT.includes(JSON.stringify(`${IDENTITY_APP_DONE_PATH}#error=failed`)), "literal done path matches the constant");
    assert.ok(START_SCRIPT.includes(JSON.stringify(IDENTITY_BIND_STORAGE_KEY)), "literal storage key matches the constant");
  } finally {
    await h.close();
  }
});

test("cross-site requests are refused before any work", async () => {
  const h = await harness();
  try {
    const evil = await h.call("POST", "/api/auth/identity/signin/start", { provider: "google" }, undefined, { origin: "https://evil.example" });
    assert.equal(evil.status, 403);
    const site = await h.call("POST", "/api/auth/identity/redeem", { ticket: "x".repeat(43) }, undefined, { "sec-fetch-site": "cross-site" });
    assert.equal(site.status, 403);
  } finally {
    await h.close();
  }
});

test("no token, subject, ticket or email reaches the logs or the audit trail", async () => {
  const lines: string[] = [];
  const original = { log: console.log, info: console.info, warn: console.warn, error: console.error };
  for (const name of ["log", "info", "warn", "error"] as const)
    console[name] = (...args: unknown[]) => {
      lines.push(args.map((a) => (typeof a === "string" ? a : JSON.stringify(a))).join(" "));
    };
  const h = await harness();
  const secrets: string[] = [];
  try {
    const sub = "leak-check-subject-123";
    const email = "leak.check@gmail.com";
    secrets.push(sub, email);
    const link = await h.linkIdentity("stu1", "google", sub, email);
    assert.equal(link.data.outcome, "linked");
    const result = await h.signIn("google", sub, email);
    secrets.push(result.token, result.done.data.ticket, result.redeemed?.data.customToken);
    const refused = await h.signIn("google", "unknown-subject-xyz", "x@gmail.com");
    secrets.push(refused.token, "unknown-subject-xyz", "x@gmail.com");
    const flow = await h.begin("signin", "google");
    const bad = await h.finishWith("google", flow, sub, { nonce: "z".repeat(43) });
    secrets.push(bad.token, flow.state, flow.nonce, flow.bind);
  } finally {
    Object.assign(console, original);
    await h.close();
  }
  const haystack = lines.join("\n") + "\n" + JSON.stringify(h.audits);
  for (const secret of secrets.filter(Boolean)) assert.ok(!haystack.includes(String(secret)), `leaked: ${String(secret).slice(0, 12)}…`);
  assert.ok(lines.some((l) => l.includes("[identity]")), "refusals are still logged, just without identifiers");
  // The stored label for Google is masked (two letters + domain), never the full address.
  assert.equal(labelFor("google", "leak.check@gmail.com"), "le•••@gmail.com");
  assert.equal(labelFor("apple", "x@privaterelay.appleid.com"), "Apple");
});

test("route allowlist: exactly the declared routes are registered", async () => {
  const h = await harness();
  try {
    const registered: Array<[string, string]> = [];
    for (const layer of (h.app as any)._router.stack) {
      if (!layer.route) continue;
      for (const method of Object.keys(layer.route.methods)) registered.push([method.toUpperCase(), layer.route.path]);
    }
    const norm = (rows: ReadonlyArray<readonly [string, string]>) => rows.map(([m, p]) => `${m} ${p}`).sort();
    assert.deepEqual(norm(registered), norm(IDENTITY_ROUTES));
  } finally {
    await h.close();
  }
});

test("Firestore rules keep identity collections server-only", () => {
  const rules = readFileSync(new URL("../firestore.rules", import.meta.url), "utf8");
  assert.match(rules, /match \/\{collection\}\/\{docId\} \{\s*allow read, write: if false;/);
  assert.ok(!/identity/i.test(rules), "no client rule opens identityLinks/identityOnce/identityState");
  const hash = createHash("sha256").update("google|abc").digest("hex");
  assert.equal(hash.length, 64);
});

test("default deny: the role allowlist is exactly the five ordinary roles; every other UserRole is refused", () => {
  const source = readFileSync(new URL("../src/types/index.ts", import.meta.url), "utf8");
  const union = /export type UserRole =([^;]+);/.exec(source)![1];
  const allRoles = [...union.matchAll(/"([a-z_]+)"/g)].map((m) => m[1]);
  assert.ok(allRoles.length >= 18, "parsed the whole UserRole union");
  const allowed = ["employer", "professor", "student", "student_group_leader", "teaching_assistant"];
  assert.deepEqual([...LINKABLE_ROLES].sort(), allowed);
  for (const role of allRoles) {
    const block = accountBlock({ uid: "x", tenantId: "t", role: role as any, disabled: false, mfaEnrolled: false, validSince: "" });
    assert.equal(block, allowed.includes(role) ? null : "admin-excluded", role);
  }
  for (const role of ["department_admin", "college_admin", "course_coordinator", "root_owner", "superadmin", "admin"])
    assert.ok(!LINKABLE_ROLES.has(role), role);
  // mixed / unknown roles: any role off the list refuses
  const base = { uid: "x", tenantId: "t", role: "student" as const, disabled: false, mfaEnrolled: false, validSince: "" };
  assert.equal(accountBlock({ ...base, otherRoles: ["student"] }), null);
  assert.equal(accountBlock({ ...base, otherRoles: ["college_admin"] }), "admin-excluded");
  assert.equal(accountBlock({ ...base, otherRoles: ["superadmin"] }), "admin-excluded", "owner-email fallback counts");
  assert.equal(accountBlock({ ...base, otherRoles: ["some_future_role"] }), "admin-excluded", "unknown claims are refused");
  assert.equal(accountBlock({ ...base, otherRoles: [""] }), "admin-excluded");
  // server.ts feeds the raw claim and the owner-email fallback into otherRoles
  const server = readFileSync(new URL("../server.ts", import.meta.url), "utf8");
  assert.match(server, /otherRoles: \[\s*\.\.\.\(user\.customClaims\?\.role !== undefined/);
  assert.match(server, /isPlatformOwnerEmail\(String\(user\.email \|\| ""\)\.toLowerCase\(\), Boolean\(user\.emailVerified\)\) \? \["superadmin"\]/);
});

test("department, college and course-coordinator accounts cannot link, and a session role off the list is refused", async () => {
  const h = await harness();
  try {
    for (const role of ["department_admin", "college_admin", "course_coordinator"]) {
      h.addAccount(role, { role: role as any });
      const res = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor(role, { role }));
      assert.equal(res.status, 403, role);
      assert.equal(res.data.code, "admin-excluded", role);
      const listed = await h.call("GET", "/api/auth/identity/links", undefined, h.freshActor(role, { role }));
      assert.equal(listed.data.available, false, role);
      assert.equal(listed.data.reason, "admin-excluded", role);
    }
    // the account record says student but the live session carries an admin role: refused
    const mixed = await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("stu1", { role: "college_admin" }));
    assert.equal(mixed.data.code, "admin-excluded");
    // a record with a mixed role set is refused too
    h.addAccount("mix", { otherRoles: ["student", "department_admin"] } as any);
    assert.equal((await h.call("POST", "/api/auth/identity/link/start", { provider: "google" }, h.freshActor("mix"))).data.code, "admin-excluded");
  } finally {
    await h.close();
  }
});

test("granting a privileged role kills existing links (role check and revokeRefreshTokens)", async () => {
  const h = await harness();
  try {
    await h.linkIdentity("stu1", "google", "grant-sub");
    assert.equal((await h.signIn("google", "grant-sub")).redeemed?.status, 200);
    // server.ts user management: setCustomUserClaims(role) then revokeRefreshTokens → validSince moves
    const acct = h.accounts.get("stu1")!;
    acct.role = "department_admin" as any;
    acct.validSince = "Fri, 12 Dec 2026 10:00:00 GMT";
    assert.equal((await h.signIn("google", "grant-sub")).done.data.outcome, "not-linked");
    // demoting back does not revive the door: the link snapshot no longer matches
    acct.role = "student";
    assert.equal((await h.signIn("google", "grant-sub")).done.data.outcome, "not-linked");
    const server = readFileSync(new URL("../server.ts", import.meta.url), "utf8");
    assert.match(server, /if \(nextRole !== targetRole \|\| updates\.disabled !== undefined\)\s*await auth\.revokeRefreshTokens\(uid\);/);
  } finally {
    await h.close();
  }
});
