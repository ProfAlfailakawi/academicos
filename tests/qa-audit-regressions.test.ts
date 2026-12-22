import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { buildProjectDNA } from '../src/server/project-engine';
import { isUnsafeDocId } from '../src/server/doc-id';
import { verifyLemonSqueezyWebhook } from '../src/server/billing';
import { CONTROL_ROLES, CURRICULUM_ROLES } from '../src/lib/control-roles';
import { PLATFORM_CAPABILITIES } from '../src/server/capability-registry';
import { platformFieldLabel } from '../src/lib/platform-locale';
import { kuwaitToday } from '../src/lib/utils';

const base = {
  title: 'Linked', course: 'T', projectType: 'Report', academicDomain: 'General', complexity: 'low' as const,
  collaborationMode: 'individual' as const, requiredActions: ['WRITE'], requiredSkills: [], learningOutcomes: [],
  deliverables: [{ title: 'Report', format: 'PDF' }], requirements: [], rubric: [], riskFlags: [],
};

test('a project compiled for a published course assignment keeps its authoritative link', () => {
  // Regression: normalizePolicy dropped provenance/courseId/assignmentId, so the
  // submission route answered PROJECT_ASSIGNMENT_MISMATCH for every student.
  const project = buildProjectDNA({
    ...base,
    aiPolicy: { level: 2, summary: 'Planning only', provenance: 'published_assignment', courseId: 'c1', assignmentId: 'a1', needsConfirmation: false },
  }, { userId: 'u', tenantId: 't' });
  assert.equal(project.aiPolicy.provenance, 'published_assignment');
  assert.equal(project.aiPolicy.courseId, 'c1');
  assert.equal(project.aiPolicy.assignmentId, 'a1');
});

test('unknown provenance values and unlinked policies stay unlinked', () => {
  const bogus = buildProjectDNA({ ...base, aiPolicy: { level: 2, summary: 'x', provenance: 'admin' as any } }, { userId: 'u', tenantId: 't' });
  assert.equal(bogus.aiPolicy.provenance, undefined);
  const plain = buildProjectDNA({ ...base, aiPolicy: { level: 2, summary: 'x' } }, { userId: 'u', tenantId: 't' });
  assert.equal(plain.aiPolicy.courseId, undefined);
  assert.equal(plain.aiPolicy.assignmentId, undefined);
});

test('ids that Firestore cannot store are rejected before they reach the SDK', () => {
  for (const bad of ['a/b', '</script>', '.', '..', '__x__', 'a\u0000b', 'x'.repeat(701)])
    assert.equal(isUnsafeDocId(bad), true, JSON.stringify(bad));
  for (const ok of ['seed-course-0001-1', 'a665a506-27da-435f-a8bf-bd78f485d0bc', 'assign__student', 'user@example.com'])
    assert.equal(isUnsafeDocId(ok), false, ok);
});

test('Lemon Squeezy webhook without a signature is 401, not "not configured"', () => {
  const saved = process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
  process.env.LEMONSQUEEZY_WEBHOOK_SECRET = 'qa-secret';
  try {
    assert.throws(() => verifyLemonSqueezyWebhook(Buffer.from('{}'), ''), (e: any) => e.status === 401 && e.code === 'LEMONSQUEEZY_SIGNATURE_INVALID');
    const raw = Buffer.from(JSON.stringify({ meta: { custom_data: {} }, data: { id: '1', attributes: { status: 'paid' } } }));
    const sig = createHmac('sha256', 'qa-secret').update(raw).digest('hex');
    assert.equal(verifyLemonSqueezyWebhook(raw, sig).provider, 'lemonsqueezy');
  } finally {
    if (saved === undefined) delete process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
    else process.env.LEMONSQUEEZY_WEBHOOK_SECRET = saved;
  }
  process.env.LEMONSQUEEZY_WEBHOOK_SECRET = '';
  try {
    assert.throws(() => verifyLemonSqueezyWebhook(Buffer.from('{}'), 'x'), (e: any) => e.status === 503);
  } finally {
    if (saved === undefined) delete process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
    else process.env.LEMONSQUEEZY_WEBHOOK_SECRET = saved;
  }
});

test('native compiler never uses an uploaded file marker as the project title', async () => {
  const { compileAssignmentNative } = await import('../src/server/native-compiler');
  const parsed = compileAssignmentNative({ text: '--- brief.txt ---\nاكتب تقريرا عن الذكاء الاصطناعي.\nالتسليم 2026-12-20', timezone: 'UTC' });
  assert.ok(!/^---/.test(parsed.title || ''), parsed.title);
  assert.match(parsed.title || '', /تقريرا/);
});

const read = (path: string) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const serverSource = read('server.ts');

/** أدوار requireRoles لمسارٍ واحد كما هي مكتوبة في الخادم. */
function rolesOf(route: string) {
  const at = serverSource.indexOf(`"${route}",\n    authenticate,`);
  assert.ok(at > 0, route);
  const guard = serverSource.slice(at, at + 1500).match(/requireRoles\(([^)]*)\)/);
  assert.ok(guard, `${route} has a role guard`);
  return new Set([...guard[1].matchAll(/"([a-z_]+)"/g)].map((m) => m[1]));
}

test('the institution summary is offered only to roles every one of its reads accepts', () => {
  const reads = ['/api/control-plane', '/api/analytics/product', '/api/institution/command-center'].map(rolesOf);
  for (const role of CONTROL_ROLES) for (const allowed of reads) assert.ok(allowed.has(role), role);
  assert.equal(CONTROL_ROLES.has('accreditation_officer'), false);
  assert.deepEqual([...CURRICULUM_ROLES].sort(), [...rolesOf('/api/intelligence/curriculum-twin')].sort());
  // القائمة واحدة: المسار والقائمة الجانبية والاقتراح تقرؤها من مكانها.
  for (const file of ['src/App.tsx', 'src/components/Layout.tsx', 'src/lib/predictiveNavigation.ts']) {
    const source = read(file);
    assert.match(source, /control-roles/, file);
    assert.doesNotMatch(source, /const CONTROL_ROLES = new Set/, file);
  }
  const missions = read('src/pages/RoleHome.tsx');
  for (const [, role, list] of missions.matchAll(/(\w+):\[((?:M\.\w+,?)+)\]/g))
  {
    if (list.split(',').includes('M.control')) assert.ok(CONTROL_ROLES.has(role), role);
    if (list.split(',').includes('M.curriculum')) assert.ok(CURRICULUM_ROLES.has(role), role);
  }
});

test('finance and employer home screens read only what the server already lets them read', () => {
  const body = serverSource.slice(serverSource.indexOf('function canReadPlatformResource('), serverSource.indexOf('function canWritePlatformResource('));
  const finance = serverSource.match(/const FINANCE_RESOURCES = new Set<PlatformResourceKey>\(\[([^\]]*)\]/)![1];
  const employer = body.match(/role === "employer"\)\s*return \[([^\]]*)\]/)![1];
  const brief = read('src/pages/RoleBrief.tsx');
  const shown = (role: string) => [...brief.match(new RegExp(`${role}: \\[([^\\]]*)\\]`))![1].matchAll(/"(\w+)"/g)].map((m) => m[1]);
  assert.ok(shown('finance_admin').length > 0 && shown('employer').length > 0);
  for (const key of shown('finance_admin')) assert.ok(finance.includes(`"${key}"`), key);
  for (const key of shown('employer')) assert.ok(employer.includes(`"${key}"`), key);
  // تعذّر القراءة لا يُعرض على أنه «لا سجلات».
  assert.match(brief, /rows \? "plat\.noRecords" : "rb\.loadFailed"/);
});

test('compiling a project counts toward the same demo cap as the other assisted routes', () => {
  const source = serverSource.match(/const DEMO_AI_PATTERN = \/(.+)\/;/)![1];
  const pattern = new RegExp(source);
  assert.ok(serverSource.includes('"/api/projects/compile"'));
  assert.equal(pattern.test('/api/projects/compile'), true);
  assert.equal(pattern.test('/api/projects/p1/writer'), true);
  assert.equal(pattern.test('/api/projects'), false);
  assert.equal(pattern.test('/api/projects/p1/submissions'), false);
});

test('a paid plan is not offered as payable while the server says billing is off', () => {
  assert.match(read('src/pages/Plans.tsx'), /const payOff = paid && configured === false/);
  assert.match(read('src/pages/PublicPage.tsx'), /payOff && p\.amount > 0/);
  // نصّ المستخدم لا يشرح إعدادات الإنتاج.
  const line = read('src/lib/i18n-messages.ts').split('\n').find((l) => l.includes('"plans.notConfigured"'))!;
  assert.doesNotMatch(line, /مفاتيح|credentials/);
});

test('the calendar\'s today is the day in Kuwait, also between midnight and three', () => {
  assert.equal(kuwaitToday(new Date('2026-12-21T21:30:00Z')), '2026-12-22');
  assert.equal(kuwaitToday(new Date('2026-12-21T20:59:00Z')), '2026-12-21');
  assert.equal(kuwaitToday(new Date('2026-12-22T09:00:00Z')), '2026-12-22');
  assert.doesNotMatch(read('src/pages/Calendar.tsx'), /new Date\(\)\.toISOString\(\)/);
});

test('the platform centre names every record field in Arabic, and shows no resource key as a heading', () => {
  const fields = new Set([...PLATFORM_CAPABILITIES.flatMap((c) => c.suggestedFields), 'description', 'owner', 'credits', 'college']);
  for (const field of fields) assert.match(platformFieldLabel(field, 'ar'), /[\u0600-\u06FF]/, field);
  const page = read('src/pages/PlatformHub.tsx');
  assert.doesNotMatch(page, />\{meta\.key\}</);
  assert.doesNotMatch(page, />\{k\}</);
});

test('every destination in the bottom bar keeps its visible name, not only the open one', () => {
  assert.doesNotMatch(read('src/styles/apple-calm.css'), /mobile-nav-link:not\(\[aria-current="page"\]\) :is\(\.mobile-nav-link__label/);
});
