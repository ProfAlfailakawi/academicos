import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

/* «المظهر»: تلقائي (يتبع الجهاز) هو الافتراضي، ونهاري/ليلي اختيارٌ صريح يُحفظ.
   public/theme-bootstrap.js يطبّقه قبل أول رسم فلا يظهر وميض. */
const SCRIPT = readFileSync(new URL('../public/theme-bootstrap.js', import.meta.url), 'utf8');
const read = (p: string) => readFileSync(new URL(`../${p}`, import.meta.url), 'utf8');

function boot(opts: { saved?: string | null; deviceDark: boolean; storageThrows?: boolean }) {
  const classes = new Set<string>();
  const attrs: Record<string, string> = {};
  const style: Record<string, string> = {};
  const metas = [
    { media: '(prefers-color-scheme: light)', content: '#edf0f6', setAttribute(k: string, v: string) { (this as any)[k] = v; } },
    { media: '(prefers-color-scheme: dark)', content: '#0f1220', setAttribute(k: string, v: string) { (this as any)[k] = v; } },
  ];
  const root = {
    classList: { toggle: (c: string, on: boolean) => (on ? classes.add(c) : classes.delete(c)) },
    style,
    setAttribute: (k: string, v: string) => { attrs[k] = v; },
  };
  vm.runInNewContext(SCRIPT, {
    document: { documentElement: root, querySelectorAll: () => metas },
    window: { matchMedia: (q: string) => ({ matches: q.includes('dark') && opts.deviceDark }) },
    localStorage: { getItem: (k: string) => { if (opts.storageThrows) throw new Error('blocked'); return k === 'academicos-theme' ? opts.saved ?? null : null; } },
  });
  return { dark: classes.has('dark'), scheme: style.colorScheme, pref: attrs['data-theme-pref'], metas: metas.map((m) => m.content) };
}

test('a fresh visitor follows the device: dark device → dark site, light device → light site', () => {
  assert.deepEqual(boot({ deviceDark: true }), { dark: true, scheme: 'dark', pref: 'system', metas: ['#edf0f6', '#0f1220'] });
  assert.deepEqual(boot({ deviceDark: false }), { dark: false, scheme: 'only light', pref: 'system', metas: ['#edf0f6', '#0f1220'] });
});

test('"system" and the "auto" alias follow the device; unknown values fall back to auto', () => {
  for (const saved of ['system', 'auto', 'bogus', '']) {
    assert.equal(boot({ saved, deviceDark: true }).dark, true, saved);
    assert.equal(boot({ saved, deviceDark: false }).dark, false, saved);
  }
});

test('an explicit نهاري / ليلي choice wins over the device and pins theme-color', () => {
  assert.deepEqual(boot({ saved: 'light', deviceDark: true }), { dark: false, scheme: 'only light', pref: 'light', metas: ['#edf0f6', '#edf0f6'] });
  assert.deepEqual(boot({ saved: 'dark', deviceDark: false }), { dark: true, scheme: 'dark', pref: 'dark', metas: ['#0f1220', '#0f1220'] });
});

test('blocked storage still follows the device', () => {
  assert.equal(boot({ storageThrows: true, deviceDark: true }).dark, true);
});

test('the app defaults to auto, offers تلقائي / نهاري / ليلي under «المظهر», and tells the native shell', () => {
  const ctx = read('src/contexts/AppContext.tsx');
  assert.match(ctx, /return "system";/);
  assert.doesNotMatch(ctx, /\|\| "light"/);
  assert.match(ctx, /publishNativeThemePref\(theme === "system" \? "auto" : theme\)/);
  const i18n = read('src/lib/i18n-messages.ts');
  assert.match(i18n, /"settings\.appearance": \{ ar:"المظهر"/);
  assert.match(i18n, /"settings\.themeSystem": \{ ar:"تلقائي"/);
  assert.match(i18n, /"settings\.themeLight": \{ ar:"نهاري"/);
  assert.match(i18n, /"settings\.themeDark": \{ ar:"ليلي"/);
  const sw = read('src/components/ThemeSwitcher.tsx');
  assert.match(sw, /aria-label=\{label\}/);
  for (const page of ['src/components/PublicHeader.tsx', 'src/pages/PublicHome.tsx', 'src/pages/Login.tsx', 'src/components/Layout.tsx']) {
    assert.match(read(page), /<ThemeSwitcher /, page);
  }
  const html = read('index.html');
  assert.match(html, /<meta name="color-scheme" content="light dark"/);
  assert.match(html, /name="theme-color" media="\(prefers-color-scheme: dark\)"/);
});

test('every native publish carries the current themePref (public pages too)', async () => {
  const nav = await import('../src/native/nativeNav');
  const w: any = { dispatchEvent() {} };
  (globalThis as any).window = w;
  try {
    nav.publishNativeThemePref('dark');
    assert.equal(w.__nativeNav.themePref, 'dark');
    nav.publishNativeNav({ items: [{ id: '/app', label: 'x', symbol: 'house' }] });
    assert.equal(w.__nativeNav.themePref, 'dark');
    nav.publishNativeNav(null);
    assert.equal(w.__nativeNav.themePref, 'dark');
    nav.publishNativeThemePref('auto');
    assert.equal(w.__nativeNav.themePref, 'auto');
    assert.equal(w.__nativeNav.items.length, 0);
  } finally {
    delete (globalThis as any).window;
  }
});
