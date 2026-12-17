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
 * ACADEMIC_WIDGET_GLANCE=off and ACADEMIC_WIDGET_PUSH=off turn the reading or the pushes off.
 */
import { liveMoment, type LiveProject, type LiveSubmission, type LiveTeaching } from "./academic-live";
import { createGlance, glanceSha as glanceShaOf, type GlancePushResult, type GlanceRecord, type GlanceStore } from "./widget-glance";

export const WIDGET_COLLECTION = "academicWidgetKeys";
export const STUDENT_ROLES = new Set(["student", "student_group_leader"]);
export const TEACHER_ROLES = new Set(["professor", "course_coordinator"]);
/** A loaded list older than this is no longer offered as current. */
export const LOADED_TTL_MS = 30 * 60 * 1000;
const HOLDERS_TTL_MS = 30 * 60 * 1000;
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
type Scope = { role: string; tz: number };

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
    return typeof s?.role === "string" ? { role: s.role, tz: Number(s.tz) || 0 } : null;
  } catch { return null; }
};

export function createAcademicWidget(deps: {
  store: GlanceStore;
  /** Every key record (ids are hashes of keys). Asked at most once per half hour and only when a change must be told. */
  all(): Promise<Array<{ id: string; record: GlanceRecord }>>;
  send(kind: "widgets" | "background", token: string): Promise<GlancePushResult>;
  now?: () => number;
  env?: () => Record<string, string | undefined>;
  log?: (message: string, detail?: unknown) => void;
}) {
  const now = deps.now ?? Date.now;
  const env = deps.env ?? (() => process.env);
  const log = deps.log ?? (() => undefined);
  const loaded = new Map<string, Loaded>();
  const dirty = new Set<string>();

  /** Key holders this instance knows: a key is read once, then answered from here and kept in step with every write. */
  const records = new Map<string, GlanceRecord>();
  let indexAt = 0;
  async function index() {
    if (indexAt && now() - indexAt <= HOLDERS_TTL_MS) return;
    const rows = await deps.all();
    records.clear();
    for (const row of rows) records.set(row.id, row.record);
    indexAt = now();
  }
  const recordAt = new Map<string, number>();
  const store: GlanceStore = {
    ...deps.store,
    // Another instance may have withdrawn the key: a remembered record is trusted for five minutes.
    get: async (id) => {
      const known = records.get(id);
      if (known && now() - (recordAt.get(id) ?? 0) < 5 * 60 * 1000) return known;
      const value = await deps.store.get(id);
      if (value) { records.set(id, value); recordAt.set(id, now()); } else records.delete(id);
      return value;
    },
    set: async (id, value) => { await deps.store.set(id, value); records.set(id, value); recordAt.set(id, now()); },
    patch: async (id, value) => { await deps.store.patch(id, value); const k = records.get(id); if (k) records.set(id, { ...k, ...value }); },
    remove: async (id) => { await deps.store.remove(id); records.delete(id); },
  };

  function reading(record: Pick<GlanceRecord, "owner" | "language" | "scope">): WidgetReading | null | "refused" {
    const scope = scopeOf(record);
    if (!scope) return "refused";
    const teacher = TEACHER_ROLES.has(scope.role);
    if (!teacher && !STUDENT_ROLES.has(scope.role)) return "refused";
    const have = loaded.get(record.owner);
    if (have?.role && have.role !== scope.role) return "refused";
    const at = teacher ? have?.teachingAt : have?.projectsAt;
    if (!have || !at || now() - at > LOADED_TTL_MS) throw new NotLoaded();
    const out: WidgetReading = {
      english: record.language === "en",
      role: teacher ? "teacher" : "student",
      projects: teacher ? [] : studentReading(have.projects ?? [], have.received ?? new Set(), scope.tz, now()),
      teach: teacher ? teacherReading(have.teaching ?? [], scope.tz, now()) : [],
    };
    return out;
  }

  const switches = { readingOn: () => env().ACADEMIC_WIDGET_GLANCE !== "off", pushOn: () => env().ACADEMIC_WIDGET_PUSH !== "off" };
  const read = async (record: GlanceRecord) => reading(record);
  const glance = createGlance({ store, send: deps.send, read, now, perOwner: 5, ...switches });
  const notifier = createGlance({
    store: { ...store, byOwner: async (owner) => [...records].filter(([, r]) => r.owner === owner).map(([id, record]) => ({ id, record })) },
    send: deps.send, read, now, ...switches,
  });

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
    /** Tells the phones of everyone noted since the last time, if their reading differs. A push that did not go is not recorded. */
    async flush() {
      const owners = [...dirty];
      dirty.clear();
      if (!owners.length || !switches.readingOn() || !switches.pushOn()) return;
      await index();
      const holders = new Set([...records.values()].map((r) => r.owner));
      for (const owner of owners) {
        if (!holders.has(owner)) continue;
        try { await notifier.changed(owner); } catch (error) {
          if (!(error instanceof NotLoaded)) { dirty.add(owner); log("widget push not delivered", error); }
        }
      }
    },
    /** The session has already proved who this is; role and tenant come from the verified token, never from the body. */
    async enroll(actor: { userId: string; tenantId: string; role: string }, body: any) {
      if (!STUDENT_ROLES.has(actor.role) && !TEACHER_ROLES.has(actor.role)) return { status: 403 };
      const owner = widgetOwner(actor.tenantId, actor.userId);
      const have = loaded.get(owner);
      if (have) have.role = actor.role;
      const tz = Math.max(-14 * 3600, Math.min(14 * 3600, Math.trunc(Number(body?.tzOffset) || 0)));
      return glance.enroll({ key: body?.key, owner, language: body?.language, deviceId: body?.deviceId, device: body?.device, scope: JSON.stringify({ role: actor.role, tz }) });
    },
    async snapshot(key: string, input: { known?: unknown; push?: unknown }) {
      try { return await glance.snapshot(key, input); } catch (error) {
        if (error instanceof NotLoaded) return { status: 503 };
        throw error;
      }
    },
    /** A key nobody holds costs one read and never a write. */
    async revoke(key: string) {
      return /^[a-f0-9]{64}$/.test(key) && (await store.get(glanceShaOf(key))) ? glance.revoke(key) : { status: 200, body: { ok: true } };
    },
    revokeUser: (tenantId: string, userId: string) => glance.revokeOwner(widgetOwner(tenantId, userId)),
    reading,
  };
}
export type AcademicWidget = ReturnType<typeof createAcademicWidget>;
