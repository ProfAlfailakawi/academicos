import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { buildNativeData, isNativeApiRequest, registerNativeRequest } from '../src/native/nativeData';

const g = globalThis as { window?: any };

test('native data: a visitor publishes no account, role or demo flag', () => {
  const d = buildNativeData({ accountId: 'u1', role: 'student', authenticated: false, demo: true });
  assert.equal(d.account, null);
  assert.equal(d.role, null);
  assert.equal(d.demo, false);
  assert.equal(d.authenticated, false);
});

test('native data: a signed-in account publishes id, role, language and the path without query or hash', () => {
  const d = buildNativeData({ accountId: 'u1', role: 'professor', authenticated: true, locale: 'en', path: '/app/professor?x=1#y' });
  assert.deepEqual({ a: d.account, r: d.role, l: d.locale, p: d.path, ok: d.authenticated }, { a: 'u1', r: 'professor', l: 'en', p: '/app/professor', ok: true });
});

test('native requests: only the closed list of reads and writes passes', () => {
  assert.equal(isNativeApiRequest('GET', '/api/projects'), true);
  assert.equal(isNativeApiRequest('GET', '/api/notifications?x=1'), true);
  assert.equal(isNativeApiRequest('PATCH', '/api/notifications/abc_1/state'), true);
  // announcements are listed as notifications with an `announcement:` id, and the page can mark them read
  assert.equal(isNativeApiRequest('PATCH', '/api/notifications/announcement:3f2a-9b/read'), true);
  assert.equal(isNativeApiRequest('PATCH', '/api/notifications/other:3f2a/read'), false);
  assert.equal(isNativeApiRequest('PATCH', '/api/notifications/announcement:/read'), false);
  assert.equal(isNativeApiRequest('POST', '/api/courses/c-1/join-codes'), true);
  assert.equal(isNativeApiRequest('POST', '/api/faculty/copilot'), true);
  // not on the list: billing, admin, deletions, other methods, other hosts, traversal
  assert.equal(isNativeApiRequest('GET', '/api/billing/status'), false);
  assert.equal(isNativeApiRequest('POST', '/api/billing/checkout'), false);
  assert.equal(isNativeApiRequest('GET', '/api/admin/users'), false);
  assert.equal(isNativeApiRequest('DELETE', '/api/notifications/abc'), false);
  assert.equal(isNativeApiRequest('POST', '/api/projects'), false);
  assert.equal(isNativeApiRequest('GET', 'https://evil.example/api/projects'), false);
  assert.equal(isNativeApiRequest('GET', '/api/projects/../admin/users'), false);
  assert.equal(isNativeApiRequest('PATCH', '/api/notifications/a b/read'), false);
});

test('native requests: a refused request never reaches the performer', async () => {
  const previous = g.window;
  g.window = {};
  try {
    let called = 0;
    registerNativeRequest(async () => { called++; return { status: 200, type: 'application/json', text: '{}' }; });
    const refused = await g.window.__nativeRequest({ method: 'GET', path: '/api/billing/status' });
    assert.equal(refused.status, 403);
    assert.equal(called, 0);
    const ok = await g.window.__nativeRequest({ method: 'GET', path: '/api/projects' });
    assert.equal(ok.status, 200);
    assert.equal(called, 1);
  } finally {
    if (previous === undefined) delete g.window; else g.window = previous;
  }
});

test('the page publishes native data and the request performer from the layout, and the shell reads it', () => {
  const layout = readFileSync('src/components/Layout.tsx', 'utf8');
  assert.match(layout, /registerNativeRequest\(nativeApiRequest\)/);
  assert.match(layout, /publishNativeData\(/);
  // The page script lives in the shell core shared by iOS and the Mac app (ShellCore.swift).
  const shell = ['apple/ios/App/App/ShellCore.swift', 'apple/ios/App/App/NativeShell.swift']
    .map((f) => readFileSync(f, 'utf8'))
    .join('\n');
  assert.match(shell, /window\.__nativeData/);
  assert.match(shell, /native-data/);
});
