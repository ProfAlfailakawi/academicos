import test from 'node:test';
import assert from 'node:assert/strict';
import { sendConfiguredEmail } from '../src/server/notifications';

const input = { to: 'a@example.com', subject: 'S', text: 'T', tenantId: 't1', notificationId: 'n1' };
const reset = () => { for (const k of ['EMAIL_PROVIDER', 'EMAIL_DELIVERY_ENDPOINT', 'EMAIL_API_KEY', 'EMAIL_FROM']) delete process.env[k]; };

test('email: not configured reports honestly and sends nothing', async () => {
  reset();
  let called = false;
  const r = await sendConfiguredEmail(input, (async () => { called = true; return new Response('{}'); }) as typeof fetch);
  assert.equal(r.sent, false); assert.equal(called, false);
});

test('email: resend provider posts the Resend shape with sender and idempotency key', async () => {
  reset();
  Object.assign(process.env, { EMAIL_PROVIDER: 'resend', EMAIL_DELIVERY_ENDPOINT: 'https://api.resend.com/emails', EMAIL_API_KEY: 'k', EMAIL_FROM: 'AcademicOS <academicos@skygateeducation.com>' });
  let seen: { url: string; init: RequestInit } | undefined;
  const r = await sendConfiguredEmail(input, (async (url: string, init: RequestInit) => { seen = { url, init }; return new Response('{"id":"x"}'); }) as unknown as typeof fetch);
  assert.equal(r.sent, true);
  assert.equal(seen!.url, 'https://api.resend.com/emails');
  const body = JSON.parse(String(seen!.init.body));
  assert.deepEqual(body, { from: 'AcademicOS <academicos@skygateeducation.com>', to: ['a@example.com'], reply_to: 'info@skygateeducation.com', subject: 'S', text: 'T' });
  assert.equal((seen!.init.headers as Record<string, string>)['idempotency-key'], 'academicos-n1');
  reset();
});

test('email: resend without EMAIL_FROM refuses to send', async () => {
  reset();
  Object.assign(process.env, { EMAIL_PROVIDER: 'resend', EMAIL_DELIVERY_ENDPOINT: 'https://api.resend.com/emails', EMAIL_API_KEY: 'k' });
  const r = await sendConfiguredEmail(input, (async () => { throw new Error('should not send'); }) as unknown as typeof fetch);
  assert.equal(r.sent, false);
  reset();
});
