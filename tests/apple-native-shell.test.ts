import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isAppleNativeShell } from '../src/lib/platform';
import { ApiError } from '../src/lib/api';
import { localizedUiError } from '../src/lib/ui-error';

const g = globalThis as { window?: unknown };
function withWindow(win: unknown, run: () => void) {
  const previous = g.window;
  g.window = win;
  try { run(); } finally { if (previous === undefined) delete g.window; else g.window = previous; }
}
const cap = (native: boolean, platform: string) => ({ Capacitor: { isNativePlatform: () => native, getPlatform: () => platform } });

test('isAppleNativeShell is true only for native Capacitor on iOS', () => {
  assert.equal(isAppleNativeShell(), false); // no window (SSR/tests)
  withWindow({}, () => assert.equal(isAppleNativeShell(), false)); // normal website
  withWindow(cap(true, 'ios'), () => assert.equal(isAppleNativeShell(), true));
  withWindow(cap(true, 'android'), () => assert.equal(isAppleNativeShell(), false));
  withWindow(cap(false, 'web'), () => assert.equal(isAppleNativeShell(), false));
  withWindow({ Capacitor: {} }, () => assert.equal(isAppleNativeShell(), false));
});

test('plan-required errors do not point to the Plans page inside the iOS app', () => {
  const t = (key: string) => key;
  const err = new ApiError('x', 402, 'WRITER_PLAN_REQUIRED');
  assert.equal(localizedUiError(err, t), 'ui.error.planRequired');
  withWindow(cap(true, 'ios'), () => assert.equal(localizedUiError(err, t), 'ui.error.planRequiredNative'));
});

test('purchase surfaces are gated on isAppleNativeShell', () => {
  const read = (path: string) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
  assert.match(read('src/pages/Plans.tsx'), /if \(isAppleNativeShell\(\)\) \{[\s\S]*plans\.nativeManaged/);
  assert.match(read('src/pages/PublicHome.tsx'), /\{!appleShell && \(\s*<section id="pricing"/);
  assert.match(read('src/components/Layout.tsx'), /isAppleNativeShell\(\)[\s\S]*item\.to !== "\/app\/plans"/);
  assert.match(read('src/pages/Settings.tsx'), /!isAppleNativeShell\(\) && \(\s*<Card/);
  assert.match(read('src/pages/PublicPage.tsx'), /slug === "pricing" && isAppleNativeShell\(\)/);
  // terms line about per-project payment is dropped inside the app
  assert.match(read('src/pages/PublicPage.tsx'), /pub\.terms\.point3" && isAppleNativeShell\(\)/);
  // the Settings billing tab is renamed to service status inside the app
  assert.match(read('src/pages/Settings.tsx'), /key === "billing" && isAppleNativeShell\(\) \? "settings\.servicesStatus"/);
  // locked writer actions show a neutral notice instead of navigating to /app/plans
  const writer = read('src/components/project/ProjectWriterStudio.tsx');
  assert.match(writer, /function openPlans\(\) \{\s*if \(isAppleNativeShell\(\)\) \{ setNotice\(t\("plans\.nativeManaged"\)\); return; \}/);
  assert.equal((writer.match(/window\.location\.assign\(`\/app\/plans/g) || []).length, 1); // only the helper navigates, and only outside the iOS shell
});

test('native shell: account action, upload destination and split-view CSS cover every role', () => {
  const read = (path: string) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
  const layout = read('src/components/Layout.tsx');
  assert.match(layout, /account: \(\) => setMenuOpen\(true\)/);
  assert.match(layout, /academicWorkMode \? \[\{ to: "\/app\/upload"/);
  assert.match(layout, /native-account-drawer/);
  const css = read('src/design/signature.css');
  assert.match(css, /data-native-shell="split"\][^{]*\.app-sidebar--desktop\{display:none!important\}/);
  assert.match(css, /\.native-account-drawer\{display:block!important\}/);
});

test('iPhone Duo in the app: the page chrome steps aside, and «المقررات» is not the home page', () => {
  const read = (path: string) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
  const css = read('src/design/signature.css');
  assert.match(css, /\[data-device="duo"\] body:not\(#x\) \.app-shell :is\(\.app-topbar,\.mobile-dock,\.app-sidebar--desktop\)/);
  // The account drawer becomes the only home of theme, language and the demo role.
  assert.match(css, /\.native-account-drawer \.drawer-quick\{display:grid!important\}/);
  assert.match(read('src/App.tsx'), /<ProfessorOS view="courses" \/>/);
  assert.doesNotMatch(read('apple/ios/App/App/NativeShell.swift'), /SidebarButton \{/);
});

test('a cold launch of the app continues a signed-in person to /app, where quick actions can open', () => {
  const home = readFileSync(new URL('../src/pages/PublicHome.tsx', import.meta.url), 'utf8');
  assert.match(home, /if \(appleShell && !loading && user && key === "default"\) return <Navigate to="\/app" replace \/>;/);
});
