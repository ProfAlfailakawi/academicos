import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  IOS_IDENTITY_EVENT,
  IOS_IDENTITY_HANDLER,
  LINKED_PROVIDERS_STORAGE_KEY,
  captureIdentityReturn,
  forgetLinkedProvider,
  readLinkedProviders,
  rememberLinkedProvider,
  visibleSignInProviders,
  writeLinkedProviders,
  identityNoticeSearch,
  identitySurface,
  linkingView,
  outcomeOf,
  parseIdentityNotice,
  takeBind,
  takeCapturedReturn,
} from "../src/lib/linked-sign-in-client";
import { IDENTITY_BIND_STORAGE_KEY, IDENTITY_OUTCOMES } from "../src/lib/linked-sign-in";

const read = (path: string) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

test("buttons appear on the web and the iOS 17.4+ app; never in the Mac app, Android or older iPhone builds", () => {
  const safari = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1";
  assert.equal(identitySurface({ userAgent: safari, capacitorNative: false, iosSheetBridge: false }), "web");
  assert.equal(identitySurface({ userAgent: safari, capacitorNative: true, iosSheetBridge: true }), "ios-sheet");
  assert.equal(identitySurface({ userAgent: safari, capacitorNative: true, iosSheetBridge: false }), "none", "iOS < 17.4 / older app build");
  const android = "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Chrome/131.0 Mobile Safari/537.36";
  assert.equal(identitySurface({ userAgent: android, capacitorNative: true, iosSheetBridge: false }), "none");
  const mac = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15 AcademicOSMac";
  assert.equal(identitySurface({ userAgent: mac, capacitorNative: false, iosSheetBridge: true }), "none");
});

test("the return page reads the fragment once and wipes it from the address bar", () => {
  const replaced: string[] = [];
  const history = { state: null, replaceState: (_s: unknown, _t: string, url?: string | URL | null) => void replaced.push(String(url)) };
  const value = captureIdentityReturn(
    { pathname: "/auth/identity/google/return", hash: "#state=s1&id_token=a.b.c&authuser=0", search: "" },
    history as unknown as History,
  );
  assert.deepEqual(value, { provider: "google", state: "s1", idToken: "a.b.c", error: "" });
  assert.deepEqual(replaced, ["/auth/identity/google/return"]);
  assert.deepEqual(takeCapturedReturn(), value);
  assert.equal(takeCapturedReturn(), null, "single use");
  assert.equal(captureIdentityReturn({ pathname: "/login", hash: "#id_token=x", search: "" }, history as unknown as History), null);
  assert.equal(replaced.length, 1, "other pages are untouched");
});

test("the browser binding is read once and must look like a token", () => {
  const map = new Map<string, string>([[IDENTITY_BIND_STORAGE_KEY, "A".repeat(43)]]);
  const storage = { getItem: (k: string) => map.get(k) ?? null, removeItem: (k: string) => void map.delete(k) };
  assert.equal(takeBind(storage), "A".repeat(43));
  assert.equal(takeBind(storage), "");
  map.set(IDENTITY_BIND_STORAGE_KEY, "<script>");
  assert.equal(takeBind(storage), "");
});

test("notices in the URL carry only an outcome word and a provider", () => {
  assert.deepEqual(parseIdentityNotice(identityNoticeSearch("not-linked", "apple")), { outcome: "not-linked", provider: "apple" });
  assert.equal(parseIdentityNotice("?idp=<b>"), null);
  assert.deepEqual(parseIdentityNotice("?idp=linked&provider=evil"), { outcome: "linked", provider: null });
  assert.equal(outcomeOf({ ok: false, status: 429, data: {} }), "too-many");
  assert.equal(outcomeOf({ ok: false, status: 409, data: { outcome: "linked-elsewhere" } }), "linked-elsewhere");
  assert.equal(outcomeOf({ ok: false, status: 500, data: { code: "INTERNAL" } }), "failed");
});

test("every outcome has formal Arabic copy and all eight locales", () => {
  const messages = read("src/lib/i18n-messages.ts");
  for (const outcome of IDENTITY_OUTCOMES) {
    const line = messages.split("\n").find((l) => l.includes(`"identity.outcome.${outcome}": UI(`));
    assert.ok(line, `missing identity.outcome.${outcome}`);
  }
  for (const key of ["identity.signinApple", "identity.signinGoogle", "identity.cardTitle", "identity.cardNote", "identity.linkApple", "identity.linkGoogle", "identity.unlink"]) {
    assert.ok(messages.includes(`"${key}": UI(`), key);
  }
  assert.ok(messages.includes(`"identity.signinApple": UI("الدخول بحساب أبل"`));
  assert.ok(messages.includes(`"identity.signinGoogle": UI("الدخول بحساب قوقل"`));
});

test("UI wiring: login buttons, settings card, return route; no literal colours in the component", () => {
  assert.match(read("src/pages/Login.tsx"), /\{mode === "login" && <LinkedSignInButtons \/>\}/);
  assert.match(read("src/pages/Settings.tsx"), /<LinkedAccountsCard className=\{`lg:col-span-2 \$\{tabCls\("security"\)\}`\} \/>/);
  assert.match(read("src/App.tsx"), /path="\/auth\/identity\/:provider\/return"/);
  assert.match(read("src/main.tsx"), /captureIdentityReturn\(window\.location, window\.history\)/);
  const component = read("src/components/LinkedSignIn.tsx");
  assert.ok(!/#[0-9a-fA-F]{3,8}\b/.test(component), "colours come from --idp-* tokens");
  const css = read("src/index.css");
  for (const token of ["--idp-apple-bg", "--idp-apple-fg", "--idp-google-bg", "--idp-google-fg", "--idp-google-line"])
    assert.equal(css.split(`${token}:`).length - 1, 2, `${token} defined for light and dark`);
  assert.ok(read("DESIGN.md").includes("--idp-apple-bg"), "tokens documented in DESIGN.md");
});

test("iPhone shell: native sheet gated to iOS 17.4+, names match, webcredentials and AASA, build bumped", () => {
  const swiftLogic = read("apple/ios/App/App/Screens/Logic/IdentitySheetLogic.swift");
  assert.ok(swiftLogic.includes(`static let handlerName = "${IOS_IDENTITY_HANDLER}"`));
  assert.ok(swiftLogic.includes(`static let eventName = "${IOS_IDENTITY_EVENT}"`));
  assert.ok(swiftLogic.includes(`static let host = "academicos-edu.web.app"`));
  const sheet = read("apple/ios/App/App/IdentitySheet.swift");
  assert.match(sheet, /@available\(iOS 17\.4, \*\)/);
  assert.match(sheet, /callback: \.https\(host:/);
  assert.match(read("apple/ios/App/App/MainViewController.swift"), /if #available\(iOS 17\.4, \*\) \{ IdentitySheetHandler\.install\(on: webView\) \}/);
  assert.match(read("apple/ios/App/App/App.entitlements"), /<string>webcredentials:academicos-edu\.web\.app<\/string>/);
  for (const file of ["hosting/.well-known/apple-app-site-association", "hosting/apple-app-site-association"]) {
    const aasa = JSON.parse(read(file));
    assert.deepEqual(aasa.webcredentials?.apps, ["55V8UB9X3H.com.dralfailakawi.academicos"], file);
  }
  const pbx = read("apple/ios/App/App.xcodeproj/project.pbxproj");
  assert.ok(!/CURRENT_PROJECT_VERSION = 9;/.test(pbx), "build number bumped from 9");
  assert.ok(pbx.includes("IdentitySheet.swift in Sources"));
  assert.ok(pbx.includes("IdentitySheetLogic.swift in Sources"));
});

/* ── قرار المالك: الأزرار تظهر فقط لمزوّدٍ مربوطٍ على هذا الجهاز ───────────────────── */
function memoryStorage() {
  const map = new Map<string, string>();
  return {
    map,
    getItem: (k: string) => map.get(k) ?? null,
    setItem: (k: string, v: string) => void map.set(k, String(v)),
    removeItem: (k: string) => void map.delete(k),
  };
}
const bothOn = { apple: true, google: true };

test("device flag: no flag means no sign-in buttons, even with both providers enabled", () => {
  const storage = memoryStorage();
  assert.deepEqual(readLinkedProviders(storage), []);
  assert.deepEqual(visibleSignInProviders("web", bothOn, readLinkedProviders(storage)), []);
  assert.deepEqual(visibleSignInProviders("ios-sheet", bothOn, readLinkedProviders(storage)), [], "the iPhone sheet follows the same flag");
});

test("device flag: a linked provider shows its button only while the server enables it", () => {
  const storage = memoryStorage();
  rememberLinkedProvider("google", storage);
  assert.deepEqual(visibleSignInProviders("web", bothOn, readLinkedProviders(storage)), ["google"]);
  assert.deepEqual(visibleSignInProviders("ios-sheet", bothOn, readLinkedProviders(storage)), ["google"]);
  assert.deepEqual(visibleSignInProviders("web", { apple: true, google: false }, readLinkedProviders(storage)), []);
  assert.deepEqual(visibleSignInProviders("none", bothOn, readLinkedProviders(storage)), [], "Mac/Android never show them");
  rememberLinkedProvider("apple", storage);
  assert.deepEqual(visibleSignInProviders("web", bothOn, readLinkedProviders(storage)), ["apple", "google"]);
});

test("device flag: unlinking removes the button; an empty links list clears the flag", () => {
  const storage = memoryStorage();
  writeLinkedProviders(["apple", "google"], storage);
  forgetLinkedProvider("apple", storage);
  assert.deepEqual(visibleSignInProviders("web", bothOn, readLinkedProviders(storage)), ["google"]);
  forgetLinkedProvider("google", storage);
  assert.deepEqual(visibleSignInProviders("web", bothOn, readLinkedProviders(storage)), []);
  assert.equal(storage.map.has(LINKED_PROVIDERS_STORAGE_KEY), false, "removed, not left as []");
  writeLinkedProviders(["google"], storage);
  writeLinkedProviders([], storage);
  assert.equal(storage.map.has(LINKED_PROVIDERS_STORAGE_KEY), false);
});

test("device flag holds provider names only, never ids, emails, subjects or tokens", () => {
  const storage = memoryStorage();
  writeLinkedProviders(["google", "user@example.com", "sub-123", { provider: "apple" }, "apple", "google"], storage);
  assert.equal(storage.map.get(LINKED_PROVIDERS_STORAGE_KEY), '["apple","google"]');
  storage.map.set(LINKED_PROVIDERS_STORAGE_KEY, '["google","eyJhbGciOi.x.y","owner@academicos.example"]');
  assert.deepEqual(readLinkedProviders(storage), ["google"]);
  storage.map.set(LINKED_PROVIDERS_STORAGE_KEY, "not json");
  assert.deepEqual(readLinkedProviders(storage), []);
  const component = read("src/components/LinkedSignIn.tsx");
  assert.match(component, /visibleSignInProviders\(surface, enabled, linkedHere\)/, "login buttons use the flag");
  assert.match(component, /writeLinkedProviders\(rows\.map\(\(row\) => row\.provider\)\)/, "links list refreshes the flag with names only");
  assert.match(component, /if \(result\.ok\) forgetLinkedProvider\(provider\)/, "unlink forgets");
});

test("accounts that may not link see no linking UI at all — no card, no rows, no disabled «ربط»", () => {
  const base = { surface: "web" as const, loaded: true, available: true, reason: null, enabled: bothOn, hasNotice: false };
  assert.equal(linkingView(base), "rows", "an ordinary signed-in user can link");
  for (const reason of ["admin-excluded", "mfa-protected", "demo", "inactive", "unavailable"]) {
    assert.equal(linkingView({ ...base, available: false, reason }), "hidden", reason);
    assert.equal(linkingView({ ...base, available: false, reason, hasNotice: true }), "notice-only", `${reason}: one sentence at most`);
  }
  assert.equal(linkingView({ ...base, available: false }), "hidden", "refused without a reason is still hidden");
  assert.equal(linkingView({ ...base, enabled: { apple: false, google: false } }), "hidden", "dark until configured");
  assert.equal(linkingView({ ...base, surface: "none" }), "hidden", "Mac/Android");
  assert.equal(linkingView({ ...base, loaded: false }), "hidden");
  const component = read("src/components/LinkedSignIn.tsx");
  assert.ok(!component.includes("!state.available}"), "link buttons are never rendered disabled for a refused account");
  assert.match(component, /if \(view === "hidden"\) return null;/);
});
