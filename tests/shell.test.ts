import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import vm from 'node:vm';
import { authDomainFrameSource, buildScriptSrc } from '../src/server/security-controls';

test('production script-src drops unsafe-inline but keeps reCAPTCHA hosts', () => {
  const prod = buildScriptSrc(true, true);
  assert.doesNotMatch(prod, /'unsafe-inline'/);
  assert.match(prod, /'unsafe-eval'/);
  assert.match(prod, /https:\/\/www\.google\.com/);
  assert.match(prod, /https:\/\/www\.gstatic\.com/);
  assert.match(prod, /https:\/\/www\.recaptcha\.net/);
  // Firebase Auth loads its iframe helper from apis.google.com (blocked before: mobile console errors).
  assert.match(prod, /https:\/\/apis\.google\.com/);
  assert.doesNotMatch(buildScriptSrc(true, false), /'unsafe-eval'/);
  // Vite's React refresh preamble is inline in development only.
  assert.match(buildScriptSrc(false, true), /'unsafe-inline'/);
});

test('the Firebase auth iframe host is allowed only when it is a plain hostname', () => {
  assert.equal(authDomainFrameSource('academicos-3991f.firebaseapp.com'), ' https://academicos-3991f.firebaseapp.com');
  assert.equal(authDomainFrameSource(''), '');
  assert.equal(authDomainFrameSource("x.com; script-src *"), '');
  assert.equal(authDomainFrameSource('https://x.com'), '');
});

test('index.html ships no inline scripts and defaults to Arabic RTL', async () => {
  const html = await readFile(new URL('../index.html', import.meta.url), 'utf8');
  assert.match(html, /<html lang="ar" dir="rtl">/);
  const inline = [...html.matchAll(/<script(?![^>]*\bsrc=)[^>]*>/gi)];
  assert.equal(inline.length, 0, 'every <script> in index.html must use src=');
  for (const file of ['locale-bootstrap.js', 'theme-bootstrap.js', 'boot-splash.js']) {
    assert.match(html, new RegExp(`<script src="/${file.replace('.', '\\.')}"></script>`));
  }
  // The splash controller needs #acos-boot to exist when it runs.
  assert.ok(html.indexOf('id="acos-boot"') < html.indexOf('/boot-splash.js'));
});

async function runBootstrap(opts: { saved?: string | null; languages?: string[]; throws?: boolean; store?: Record<string, string>; shell?: string[] }) {
  const source = await readFile(new URL('../public/locale-bootstrap.js', import.meta.url), 'utf8');
  const root: any = { lang: 'ar', dir: 'rtl', dataset: {} };
  const context = {
    document: { documentElement: root },
    navigator: { languages: opts.languages || [], language: (opts.languages || [])[0] },
    localStorage: {
      getItem: (key: string) => {
        if (opts.throws) throw new Error('blocked');
        if (opts.store) return opts.store[key] ?? null;
        return opts.saved ?? null;
      },
    },
    ...(opts.shell ? { window: { __deviceLanguages: opts.shell } } : {}),
  };
  vm.runInNewContext(source, context);
  return root;
}

test('locale bootstrap switches direction per locale with an Arabic fallback', async () => {
  assert.deepEqual(await runBootstrap({ languages: ['en-US'] }).then((r) => [r.lang, r.dir]), ['en', 'ltr']);
  assert.deepEqual(await runBootstrap({ languages: ['fr-FR', 'en'] }).then((r) => [r.lang, r.dir]), ['fr', 'ltr']);
  assert.deepEqual(await runBootstrap({ languages: ['ur-PK'] }).then((r) => [r.lang, r.dir]), ['ur', 'rtl']);
  assert.deepEqual(await runBootstrap({ languages: ['ar-KW', 'en'] }).then((r) => [r.lang, r.dir]), ['ar', 'rtl']);
  assert.deepEqual(await runBootstrap({ languages: ['de-DE'] }).then((r) => [r.lang, r.dir]), ['ar', 'rtl']);
  assert.deepEqual(await runBootstrap({ saved: 'tr', languages: ['ar'] }).then((r) => [r.lang, r.dir]), ['tr', 'ltr']);
  assert.deepEqual(await runBootstrap({ throws: true }).then((r) => [r.lang, r.dir]), ['ar', 'rtl']);
});

test('locale bootstrap: Arabic anywhere in the device list means Arabic (same rule as locale-pick.ts)', async () => {
  assert.deepEqual(await runBootstrap({ languages: ['en-US', 'ar'] }).then((r) => [r.lang, r.dir]), ['ar', 'rtl']);
  assert.deepEqual(await runBootstrap({ languages: ['en-US'] }).then((r) => [r.lang, r.dir]), ['en', 'ltr']);
});

test('locale bootstrap ignores a v1 the old rule wrote by itself (Apple app: «en» on an Arabic device)', async () => {
  const stale = { 'academicos.locale.v1': 'en' };
  assert.deepEqual(await runBootstrap({ store: stale, languages: ['en-US'], shell: ['ar-KW', 'en'] }).then((r) => [r.lang, r.dir]), ['ar', 'rtl']);
  // A v1 the old rule could not have written came from the toggle and is kept.
  assert.deepEqual(await runBootstrap({ store: { 'academicos.locale.v1': 'fr' }, languages: ['en-US'], shell: ['ar-KW'] }).then((r) => r.lang), 'fr');
  // The v2 choice always wins.
  assert.deepEqual(await runBootstrap({ store: { 'academicos.locale.chosen.v2': 'en', 'academicos.locale.v1': 'en' }, languages: ['en-US'], shell: ['ar-KW'] }).then((r) => r.lang), 'en');
});
