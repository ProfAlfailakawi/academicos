/**
 * AcademicOS's half of the Home Screen widgets (apple/GlanceKit, ./widget-glance.ts): whose reading a key opens, what it says,
 * and when a phone is told it changed.
 *
 * Read only. The reading holds opaque project ids, the kind of submission, «received» and the recorded moments. Never a
 * title, a course, a person's name, a grade, a score, a price or any text of the work.
 *
 * It costs no new reads of academic records: a reading is made only from what the server has just loaded for this person
 * anyway (the dashboard the app and the page ask for, and the Live Activity wake). What was not loaded is not answered, and
 * the phone keeps what it has with its age. Role-scoped: a student's own projects, or a teacher's assignment deadlines.
 * Administrators get no key.
 *
 * A key dies with the account: every read checks Firebase Auth (cached five minutes) and refuses a deleted or disabled account,
 * another role or tenant, or sessions revoked after the key's sign-in (password change or reset).
 *
 * Deadline pushes reach a phone when a Live Activity wake runs for its owner. Someone with widgets only (no card registration)
 * gets no wake, and booking one would mean new reads: their widgets refresh on the system's own schedule and when the app opens.
 *
 * ACADEMIC_WIDGET_GLANCE=off and ACADEMIC_WIDGET_PUSH=off turn the reading or the pushes off.
 */
import { liveMoment, type LiveProject, type LiveSubmission, type LiveTeaching } from "./academic-live";
import { createGlance, glanceSha as glanceShaOf, validApnsToken, type GlancePushResult, type GlanceRecord, type GlanceStore } from "./widget-glance";

export const WIDGET_COLLECTION = "academicWidgetKeys";
export const STUDENT_ROLES = new Set(["student", "student_group_leader"]);
export const TEACHER_ROLES = new Set(["professor", "course_coordinator"]);
/** A loaded list older than this is no longer offered as current. */
export const LOADED_TTL_MS = 30 * 60 * 1000;
/** A key record, and the list of a person's keys, are read once and then answered from here. */
const RECORD_TTL_MS = 2 * 3600 * 1000;
const NO_KEYS_TTL_MS = 3600 * 1000;
/** A key nobody holds is remembered for a minute, and only so many unknown ones are looked up per window. */
const MISS_TTL_MS = 60_000;
const MISS_WINDOW_MS = 10 * 60 * 1000;
export const MAX_MISSES = 300;
const ACCOUNT_TTL_MS = 5 * 60 * 1000;
const MAX_LOADED = 3000;
const DAY = 86_400_000;

export type Station = { at: number; time: boolean; final: boolean };
export type WidgetReading = {
  english: boolean;
  role: "student" | "teacher";
  projects: Array<{ id: string; kind?: string; received: boolean; stations: Station[] }>;
  teach: Station[];
};

type Loaded = { role?: string; projects?: LiveProject[]; received?: Set<string>; projectsAt?: number; teaching?: LiveTeaching[]; teachingAt?: number };
type Scope = { role: string; tz: number; at: number };
/** What Firebase Auth says now; null when the account no longer exists. Throws when it could not be asked. */
export type WidgetAccount = { disabled: boolean; validAfterMs: number; role: string; tenantId: string } | null;

export const widgetOwner = (tenantId: string, userId: string) => `${tenantId}|${userId}`;

const seconds = (ms: number) => Math.floor(ms / 1000);

/** The same rules as apple/ios/App/Shared/AcademicGlanceBuild (the phone's own copy of the reading). */
export function studentReading(projects: LiveProject[], received: Set<string>, tz: number, nowMs: number): WidgetReading["projects"] {
  const out: WidgetReading["projects"] = [];
  for (const p of projects) {
    const id = String(p?.id ?? "");
    const done = received.has(id);
    if (!id || (p.status === "completed" && !done)) continue;
    const stations: Station[] = [];
    const add = (raw: unknown, final: boolean) => {
      const m = liveMoment(raw, tz);
      if (m) stations.push({ at: seconds(m.dueMs), time: m.hasTime, final });
    };
    for (const ms of (p.deadlines?.milestones ?? []).slice(0, 20)) add(ms?.date, false);
    add(p.deadlines?.final, true);
    stations.sort((a, b) => a.at - b.at || Number(a.final) - Number(b.final));
    // Over for a month: nothing left to say.
    if (!stations.length || stations[stations.length - 1].at < seconds(nowMs - 30 * DAY)) continue;
    const kind = ["assignment", "project", "defense"].includes(String(p.submissionType)) ? String(p.submissionType) : undefined;
    out.push({ id, ...(kind ? { kind } : {}), received: done, stations: stations.slice(-12) });
  }
  const last = (s: Station[]) => s[s.length - 1].at;
  return out.sort((a, b) => last(a.stations) - last(b.stations) || (a.id < b.id ? -1 : 1)).slice(0, 8);
}

export function teacherReading(teaching: LiveTeaching[], tz: number, nowMs: number): Station[] {
  return teaching
    .map((t) => liveMoment(t?.deadline, tz))
    .filter((m): m is NonNullable<typeof m> => !!m && m.dueMs - nowMs >= -3_600_000 && m.dueMs - nowMs <= 7 * DAY)
    .map((m) => ({ at: seconds(m.dueMs), time: m.hasTime, final: true }))
    .sort((a, b) => a.at - b.at)
    .slice(0, 6);
}

export class NotLoaded extends Error { constructor() { super("WIDGET_NOT_LOADED"); } }

const scopeOf = (record: Pick<GlanceRecord, "scope">): Scope | null => {
  try {
    const s = JSON.parse(String(record.scope)) as Scope;
    return typeof s?.role === "string" ? { role: s.role, tz: Number(s.tz) || 0, at: Number(s.at) || 0 } : null;
  } catch { return null; }
};

export function createAcademicWidget(deps: {
  store: GlanceStore;
  /** Firebase Auth's record of one person (not a database read). */
  account(userId: string): Promise<WidgetAccount>;
  send(kind: "widgets" | "background", token: string): Promise<GlancePushResult>;
  /** Android widgets' refresh. Without it they follow the phone's own schedule. */
  sendFcm?(token: string): Promise<GlancePushResult>;
  now?: () => number;
  env?: () => Record<string, string | undefined>;
  log?: (message: string, detail?: unknown) => void;
}) {
  const now = deps.now ?? Date.now;
  const env = deps.env ?? (() => process.env);
  const log = deps.log ?? (() => undefined);
  const loaded = new Map<string, Loaded>();
  const dirty = new Set<string>();

  const records = new Map<string, { at: number; value: GlanceRecord }>();
  const holders = new Map<string, { at: number; ids: string[] }>();
  const misses = new Map<string, number>();
  let missWindow = { at: 0, count: 0 };
  const keep = <V>(map: Map<string, V>, key: string, value: V) => {
    if (!map.has(key) && map.size >= MAX_LOADED) map.delete(map.keys().next().value!);
    map.set(key, value);
  };
  /** True when this instance can answer for the key without reading. */
  const knownKey = (id: string) => now() - (records.get(id)?.at ?? -Infinity) < RECORD_TTL_MS || now() - (misses.get(id) ?? -Infinity) < MISS_TTL_MS;
  const flooded = (id: string) => !knownKey(id) && now() - missWindow.at < MISS_WINDOW_MS && missWindow.count >= MAX_MISSES;

  const store: GlanceStore = {
    get: async (id) => {
      const known = records.get(id);
      if (known && now() - known.at < RECORD_TTL_MS) return known.value;
      if (now() - (misses.get(id) ?? -Infinity) < MISS_TTL_MS) return null;
      const value = await deps.store.get(id);
      if (value) keep(records, id, { at: now(), value });
      else {
        records.delete(id);
        keep(misses, id, now());
        if (now() - missWindow.at >= MISS_WINDOW_MS) missWindow = { at: now(), count: 0 };
        missWindow.count += 1;
      }
      return value;
    },
    set: async (id, value) => { await deps.store.set(id, value); misses.delete(id); holders.delete(value.owner); keep(records, id, { at: now(), value }); },
    patch: async (id, value) => { await deps.store.patch(id, value); const k = records.get(id); if (k) records.set(id, { at: k.at, value: { ...k.value, ...value } }); },
    remove: async (id) => { await deps.store.remove(id); records.delete(id); keep(misses, id, now()); },
    byOwner: async (owner) => {
      const have = holders.get(owner);
      if (have && now() - have.at < (have.ids.length ? RECORD_TTL_MS : NO_KEYS_TTL_MS))
        return have.ids.flatMap((id) => { const k = records.get(id); return k ? [{ id, record: k.value }] : []; });
      const rows = await deps.store.byOwner(owner);
      for (const row of rows) keep(records, row.id, { at: now(), value: row.record });
      keep(holders, owner, { at: now(), ids: rows.map((r) => r.id) });
      return rows;
    },
  };

  const accounts = new Map<string, { at: number; value: WidgetAccount }>();
  async function account(userId: string, fresh = false) {
    const have = accounts.get(userId);
    if (!fresh && have && now() - have.at < ACCOUNT_TTL_MS) return have.value;
    const value = await deps.account(userId);
    keep(accounts, userId, { at: now(), value });
    return value;
  }
  const allows = (a: WidgetAccount, tenantId: string, scope: Scope) =>
    !!a && !a.disabled && a.tenantId === tenantId && a.role === scope.role && a.validAfterMs <= scope.at;

  async function reading(record: Pick<GlanceRecord, "owner" | "language" | "scope">): Promise<WidgetReading | "refused"> {
    const scope = scopeOf(record);
    if (!scope) return "refused";
    const teacher = TEACHER_ROLES.has(scope.role);
    if (!teacher && !STUDENT_ROLES.has(scope.role)) return "refused";
    const split = record.owner.indexOf("|");
    if (!allows(await account(record.owner.slice(split + 1)), record.owner.slice(0, split), scope)) return "refused";
    const have = loaded.get(record.owner);
    if (have?.role && have.role !== scope.role) return "refused";
    const at = teacher ? have?.teachingAt : have?.projectsAt;
    if (!have || !at || now() - at > LOADED_TTL_MS) throw new NotLoaded();
    return {
      english: record.language === "en",
      role: teacher ? "teacher" : "student",
      projects: teacher ? [] : studentReading(have.projects ?? [], have.received ?? new Set(), scope.tz, now()),
      teach: teacher ? teacherReading(have.teaching ?? [], scope.tz, now()) : [],
    };
  }

  const switches = { readingOn: () => env().ACADEMIC_WIDGET_GLANCE !== "off", pushOn: () => env().ACADEMIC_WIDGET_PUSH !== "off" };
  const glance = createGlance({ store, send: deps.send, sendFcm: deps.sendFcm, read: reading, now, perOwner: 5, ...switches });

  /** Withdraws every key of one person. `tell`: their phones are asked to read now, find the key gone and clear what they show. */
  async function revokeUser(tenantId: string, userId: string, { tell = false } = {}) {
    const owner = widgetOwner(tenantId, userId);
    accounts.delete(userId);
    holders.delete(owner);
    const mine = await store.byOwner(owner);
    await Promise.all(mine.map((entry) => store.remove(entry.id)));
    holders.delete(owner);
    if (!tell || !switches.pushOn()) return;
    await Promise.all(mine.map(async ({ record }) => {
      if (record.push || record.device) await deps.send(record.push ? "widgets" : "background", String(record.push || record.device)).catch(() => undefined);
      else if (record.fcm) await deps.sendFcm?.(record.fcm).catch(() => undefined);
    }));
  }

  return {
    /** What the server has just loaded for one person. No read of its own, and nothing here may fail the caller. */
    note(input: { userId: string; tenantId: string; role?: string; projects?: LiveProject[]; submissions?: LiveSubmission[]; handedIn?: Set<string>; teaching?: LiveTeaching[] }) {
      const owner = widgetOwner(input.tenantId, input.userId);
      const entry: Loaded = { ...loaded.get(owner) };
      if (input.role) entry.role = input.role;
      if (input.projects && (input.submissions || input.handedIn)) {
        entry.projects = input.projects;
        entry.received = input.handedIn ?? new Set(input.submissions!.filter((s) => s.status !== "returned").map((s) => s.projectId));
        entry.projectsAt = now();
      }
      if (input.teaching) { entry.teaching = input.teaching; entry.teachingAt = now(); }
      if (!loaded.has(owner) && loaded.size >= MAX_LOADED) loaded.delete(loaded.keys().next().value!);
      loaded.set(owner, entry);
      dirty.add(owner);
    },
    /** Something was written: what was loaded before is no longer current. */
    changedElsewhere(userIds: string[]) {
      for (const [owner, entry] of loaded) if (userIds.includes(owner.slice(owner.indexOf("|") + 1))) { entry.projectsAt = 0; entry.teachingAt = 0; }
    },
    /** Someone was taken off a project: the old list must not stay on their widgets, whichever instance they ask. */
    async removedFromProject(tenantId: string, userId: string, projectId: string) {
      const have = loaded.get(widgetOwner(tenantId, userId));
      if (have?.projects) have.projects = have.projects.filter((p) => p.id !== projectId);
      await revokeUser(tenantId, userId, { tell: true });
    },
    /** Tells the phones of everyone noted since the last time, if their reading differs. A push that did not go is not recorded.
     *  Only that person's keys are asked for, and «none» is remembered. */
    async flush() {
      const owners = [...dirty];
      dirty.clear();
      if (!switches.readingOn() || !switches.pushOn()) return;
      for (const owner of owners) {
        try { await glance.changed(owner); } catch (error) {
          if (!(error instanceof NotLoaded)) { dirty.add(owner); log("widget push not delivered", error); }
        }
      }
    },
    /** The session has already proved who this is; role, tenant and sign-in time come from the verified token, never from the body. */
    async enroll(actor: { userId: string; tenantId: string; role: string; authTime?: number }, body: any) {
      if (!STUDENT_ROLES.has(actor.role) && !TEACHER_ROLES.has(actor.role)) return { status: 403 };
      const owner = widgetOwner(actor.tenantId, actor.userId);
      const tz = Math.max(-14 * 3600, Math.min(14 * 3600, Math.trunc(Number(body?.tzOffset) || 0)));
      const scope = { role: actor.role, tz, at: actor.authTime ? actor.authTime * 1000 : now() };
      // A token from before a password change or a disable gets no key.
      if (!allows(await account(actor.userId, true), actor.tenantId, scope)) return { status: 403 };
      const have = loaded.get(owner);
      if (have) have.role = actor.role;
      const scopeText = JSON.stringify(scope);
      const language = body?.language === "en" ? "en" : "ar";
      const device = String(body?.device ?? "").toLowerCase();
      const known = /^[a-f0-9]{64}$/.test(String(body?.key)) ? await store.get(glanceShaOf(String(body.key))) : null;
      // Nothing new and seen today: nothing is written.
      if (switches.readingOn() && known && known.owner === owner && known.scope === scopeText && known.language === language &&
        known.deviceId === String(body?.deviceId ?? "").trim() && String(known.device ?? "") === (validApnsToken(device) ? device : "") &&
        now() - known.updatedAt < DAY) return { status: 200, body: { ok: true } };
      return glance.enroll({ key: body?.key, owner, language, deviceId: body?.deviceId, device: body?.device, scope: scopeText });
    },
    async snapshot(key: string, input: { known?: unknown; push?: unknown; fcm?: unknown }) {
      if (flooded(glanceShaOf(key))) return { status: 503 };
      try { return await glance.snapshot(key, input); } catch (error) {
        if (error instanceof NotLoaded) return { status: 503 };
        throw error;
      }
    },
    /** A key nobody holds costs one read at most and never a write. */
    async revoke(key: string) {
      if (!/^[a-f0-9]{64}$/.test(key)) return { status: 200, body: { ok: true } };
      if (flooded(glanceShaOf(key))) return { status: 503 };
      return (await store.get(glanceShaOf(key))) ? glance.revoke(key) : { status: 200, body: { ok: true } };
    },
    revokeUser,
    reading,
  };
}
export type AcademicWidget = ReturnType<typeof createAcademicWidget>;
