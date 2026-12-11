/**
 * Pure rules of the deadline Live Activity (the card on the Lock Screen and in the Dynamic Island), shared by the
 * server's dispatcher and its tests. The same moments, window and wording are built on the phone by `AcademicLiveBuild`
 * (apple/ios/App/App/Screens/Logic/AcademicBriefingBuild.swift); `apple/NativeTests/.../academic-live-contract.json` is
 * written from THIS file and decoded by the app's tests, so a field changed on one side only fails one suite.
 *
 * What may reach a Lock Screen: a moment, a count, the kind of submission (assignment, project, defense), «received» and a
 * language flag. Never a project title, a course, a name, a grade or a score. Read only: nothing here writes an academic
 * record.
 */
import { createHash } from "node:crypto";

export const SUBMISSION_TYPES = ["assignment", "project", "defense"] as const;
export type SubmissionType = (typeof SUBMISSION_TYPES)[number];
export const isSubmissionType = (value: unknown): value is SubmissionType => SUBMISSION_TYPES.includes(value as SubmissionType);

/** The card starts this long before the deadline (iOS ends any activity after eight hours, so the window stays inside that). */
export const LIVE_WINDOW_S = 7 * 3600;
/** «And N more this week» counts deadlines this far ahead. */
export const LIVE_LOOKAHEAD_S = 7 * 24 * 3600;
/** «Deadline passed» and «Received» stay this long, then the card goes. */
export const LIVE_LINGER_S = 15 * 60;
/** Seconds between 1970-01-01 and 2001-01-01: ActivityKit decodes a Date as seconds since 2001. */
export const APPLE_EPOCH_S = 978307200;
/** Most moments looked at for one person. */
export const MAX_MOMENTS = 60;
/** An unchanged card with a registered token is never pushed again before this, and a dead token is dropped after it. */
export const REGISTRATION_TTL_MS = 48 * 3600 * 1000;
export const MAX_ACTIVITIES_PER_USER = 6;
export const MAX_START_TOKENS_PER_USER = 5;

// MARK: - Moments

const ZONE = /(Z|[+-]\d{2}:?\d{2})$/i;

/**
 * When a deadline falls. A stated time with a zone is taken as it is; anything else is a date alone and falls at the end of
 * that day in the person's own zone (`offsetSeconds`, east of UTC, as the phone reports it), exactly as the app does.
 */
export function liveMoment(raw: unknown, offsetSeconds: number): { dueMs: number; hasTime: boolean } | null {
  const s = String(raw ?? "").trim();
  if (s.length < 10) return null;
  if (s.length > 10 && ZONE.test(s)) {
    const at = Date.parse(s);
    if (Number.isFinite(at)) return { dueMs: at, hasTime: true };
  }
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(s);
  if (!m) return null;
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const probe = new Date(Date.UTC(y, mo - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== mo - 1 || probe.getUTCDate() !== d) return null;
  const offset = Number.isFinite(offsetSeconds) ? Math.max(-14 * 3600, Math.min(14 * 3600, Math.trunc(offsetSeconds))) : 0;
  return { dueMs: probe.getTime() - offset * 1000 + 86_400_000 - 1000, hasTime: false };
}

export type LiveProject = {
  id?: string;
  status?: string;
  submissionType?: unknown;
  deadlines?: { final?: string; milestones?: Array<{ id?: string; date?: string }> };
};
export type LiveSubmission = { projectId: string; status?: string; submittedAtMs?: number };

export type Moment = {
  /** Opaque key of the moment (its second): the phone computes the same one from its own state. */
  key: string;
  dueMs: number;
  hasTime: boolean;
  kind: SubmissionType | null;
  /** The person's submission for this project is in (a returned one does not count). */
  receivedAtMs: number | null;
  projectId: string;
};

export const momentKey = (dueMs: number) => String(Math.floor(dueMs / 1000));

/**
 * Every deadline that can still say something, soonest first. A completed project says nothing. A submitted one says
 * «received» for a while. The final deadline carries the project's submission type; a milestone is just a date.
 */
export function liveMoments(projects: LiveProject[], submissions: LiveSubmission[], offsetSeconds: number): Moment[] {
  const received = new Map<string, number>();
  for (const s of submissions) {
    if (!s?.projectId || s.status === "returned") continue;
    received.set(String(s.projectId), Math.max(received.get(String(s.projectId)) ?? 0, Number(s.submittedAtMs) || 0));
  }
  const out: Moment[] = [];
  for (const p of projects.slice(0, 200)) {
    const id = String(p?.id ?? "");
    const at = received.get(id);
    const submitted = at !== undefined;
    if (p?.status === "completed" && !submitted) continue;
    const kind = isSubmissionType(p?.submissionType) ? p.submissionType : null;
    const add = (raw: unknown, kindOfIt: SubmissionType | null) => {
      const m = liveMoment(raw, offsetSeconds);
      if (m) out.push({ key: momentKey(m.dueMs), dueMs: m.dueMs, hasTime: m.hasTime, kind: kindOfIt, receivedAtMs: submitted ? at! : null, projectId: id });
    };
    add(p?.deadlines?.final, kind);
    // A submission answers the final deadline only; the milestones of a submitted project are over with it.
    if (!submitted) for (const ms of (p?.deadlines?.milestones ?? []).slice(0, 20)) add(ms?.date, null);
  }
  return out.sort((a, b) => a.dueMs - b.dueMs).slice(0, MAX_MOMENTS);
}

// MARK: - State

/** The card's content state. Dates are seconds since 2001 (Swift's default `Date` coding); every key is always present. */
export type LiveState = { due: number; hasTime: boolean; others: number; arabic: boolean; kind: SubmissionType | null; received: boolean };

export const appleSeconds = (ms: number) => ms / 1000 - APPLE_EPOCH_S;

export function liveState(moment: Moment, others: number, arabic: boolean, received = false): LiveState {
  return { due: appleSeconds(moment.dueMs), hasTime: moment.hasTime, others: Math.max(0, others), arabic, kind: moment.kind, received };
}

/** The nearest deadline still ahead, if it falls inside the window: what a card started now would follow. */
export function nearestAhead(moments: Moment[], nowMs: number): { moment: Moment; others: number } | null {
  const ahead = moments.filter((m) => m.receivedAtMs === null && m.dueMs > nowMs);
  const first = ahead[0];
  if (!first) return null;
  const others = ahead.slice(1).filter((m) => m.dueMs - nowMs <= LIVE_LOOKAHEAD_S * 1000).length;
  return { moment: first, others };
}

export const inWindow = (moment: Moment, nowMs: number) => moment.dueMs - nowMs <= LIVE_WINDOW_S * 1000;

// MARK: - What to do with one registered card

export type LivePlan = { event: "update" | "end"; state: LiveState; dismissAtS?: number; follows: string };

/**
 * `followed` is the moment key the card was started for (the phone says it at registration). The card follows the nearest
 * deadline like the app's own does, with three exceptions that END it: the person submitted (it says «received» for a
 * while), the deadline passed (it says «passed» for a while) and the deadline is gone (deleted, completed or moved out of
 * the window: at once).
 */
export function planLive(followed: string, moments: Moment[], arabic: boolean, nowMs: number): LivePlan | null {
  const mine = followed ? moments.find((m) => m.key === followed) : undefined;
  const nowS = Math.floor(nowMs / 1000);
  const ahead = nearestAhead(moments, nowMs);
  if (mine && mine.receivedAtMs !== null) {
    const until = Math.floor(mine.receivedAtMs / 1000) + LIVE_LINGER_S;
    if (until <= nowS) return { event: "end", state: liveState(mine, 0, arabic, true), dismissAtS: nowS, follows: followed };
    return { event: "end", state: liveState(mine, 0, arabic, true), dismissAtS: until, follows: followed };
  }
  if (ahead && inWindow(ahead.moment, nowMs)) {
    return { event: "update", state: liveState(ahead.moment, ahead.others, arabic), follows: ahead.moment.key };
  }
  if (mine && mine.dueMs <= nowMs) {
    // The deadline passed and nothing nearer replaced it: the card says so for a while, then goes.
    const until = Math.floor(mine.dueMs / 1000) + LIVE_LINGER_S;
    return { event: "end", state: liveState(mine, 0, arabic), dismissAtS: Math.max(nowS, until), follows: followed };
  }
  // Gone: deleted, completed, or moved far away.
  const last = mine ?? moments.find((m) => m.key === followed);
  const base = last ?? { key: followed, dueMs: nowMs, hasTime: false, kind: null, receivedAtMs: null, projectId: "" };
  return { event: "end", state: liveState(base, 0, arabic), dismissAtS: nowS, follows: followed };
}

export type PushRecord = { lastPushHash?: string | null };
export type PushDecision = { priority: 5 | 10; hash: string };

export const stateHash = (event: string, state: LiveState) => createHash("sha256").update(JSON.stringify({ event, state })).digest("hex");

/**
 * Whether to send `plan` now. The card's own timer runs by itself and its stale date is the deadline, so an unchanged state
 * is never repeated. A changed deadline, a received submission or an end goes at priority 10; a changed «N more» at 5.
 */
export function decideLive(record: PushRecord, plan: LivePlan, previousDue: number | null): PushDecision | null {
  const hash = stateHash(plan.event, plan.state);
  if (record.lastPushHash === hash) return null;
  const important = plan.event === "end" || previousDue === null || previousDue !== plan.state.due || plan.state.received;
  return { priority: important ? 10 : 5, hash };
}

/** The `aps` dictionary of one Live Activity push (Apple: «Starting and updating Live Activities with push notifications»). */
export function liveActivityAps(
  event: "start" | "update" | "end",
  state: LiveState,
  options: { now?: number; dismissAtS?: number; pushToken?: boolean } = {},
): Record<string, unknown> {
  const timestamp = Math.floor((options.now ?? Date.now()) / 1000);
  const aps: Record<string, unknown> = { timestamp, event, "content-state": state };
  if (event === "end") {
    aps["dismissal-date"] = options.dismissAtS ?? timestamp;
  } else {
    // The card is «stale» at the deadline itself; before that it never needs refreshing, the timer is the system's own.
    aps["stale-date"] = Math.max(timestamp + 1, Math.floor(state.due + APPLE_EPOCH_S));
    aps["relevance-score"] = 80;
  }
  if (event === "start") {
    aps["attributes-type"] = "AcademicLiveAttributes";
    aps.attributes = {};
    // iOS 18+: the system then hands the app an update token for the card it started.
    if (options.pushToken !== false) aps["input-push-token"] = 1;
    // No alert: nothing is said aloud, and the card itself is the signal.
  }
  return aps;
}

// MARK: - Wake-ups

export type Wake = { at: number; kind: "start" | "end" | "check" };

/** The slot a heartbeat lands on: a wake booked twice in the same slot is one task. */
export const HEARTBEAT_SLOT_MS = 5 * 60 * 1000;
export const HEARTBEAT_EVERY_MS = 15 * 60 * 1000;
/** Cloud Tasks books at most 30 days ahead. */
export const MAX_BOOK_AHEAD_MS = 29 * 24 * 3600 * 1000;

/**
 * The moments the server must look again without any write: when the nearest deadline enters the window (for people with a
 * start token), when it falls (to end a card), and about every 15 minutes while a card is up (a deadline deleted outside
 * this server cannot be seen any other way).
 */
export function nextWakes(moments: Moment[], opts: { hasStartToken: boolean; hasActivity: boolean }, nowMs: number): Wake[] {
  const wakes: Wake[] = [];
  const ahead = nearestAhead(moments, nowMs);
  if (ahead && opts.hasStartToken && !inWindow(ahead.moment, nowMs)) wakes.push({ at: ahead.moment.dueMs - LIVE_WINDOW_S * 1000 + 2000, kind: "start" });
  if (opts.hasActivity) {
    if (ahead) wakes.push({ at: ahead.moment.dueMs + 2000, kind: "end" });
    wakes.push({ at: (Math.floor((nowMs + HEARTBEAT_EVERY_MS) / HEARTBEAT_SLOT_MS) + 1) * HEARTBEAT_SLOT_MS, kind: "check" });
  }
  return wakes
    .filter((w) => w.at > nowMs && w.at - nowMs <= MAX_BOOK_AHEAD_MS)
    .map((w) => ({ ...w, at: Math.ceil(w.at / 1000) * 1000 }));
}

export const sha = (value: string) => createHash("sha256").update(value).digest("hex");

/** A Cloud Tasks name: letters, digits, hyphen and underscore only; the person is a hash, never an id or an email. */
export const wakeTaskName = (userId: string, wake: Wake) => `acad-live-${sha(userId).slice(0, 24)}-${wake.kind}-${Math.floor(wake.at / 1000)}`;

// MARK: - Tokens and registrations

export const APNS_HEX = /^[0-9a-fA-F]{64,200}$/;
export const isApnsToken = (value: unknown): value is string => typeof value === "string" && APNS_HEX.test(value);
const SAFE_ID = /^[A-Za-z0-9._:-]{8,120}$/;
export const isSafeId = (value: unknown): value is string => typeof value === "string" && SAFE_ID.test(value);

export type RegisterInput = { activityId: unknown; token: unknown; deviceId: unknown; arabic?: unknown; due?: unknown; tzOffset?: unknown };

/** Cleans a registration body; null when it cannot be one. */
export function cleanRegistration(input: RegisterInput) {
  if (!isSafeId(input.activityId) || !isApnsToken(input.token) || !isSafeId(input.deviceId)) return null;
  const due = String(input.due ?? "");
  return {
    activityId: input.activityId,
    token: input.token.toLowerCase(),
    deviceId: input.deviceId,
    arabic: !(input.arabic === false || input.arabic === "false"),
    followed: /^\d{9,11}$/.test(due) ? due : "",
    tzOffset: cleanOffset(input.tzOffset),
  };
}

export const cleanOffset = (value: unknown): number => {
  const n = Number(value);
  return Number.isFinite(n) ? Math.max(-14 * 3600, Math.min(14 * 3600, Math.trunc(n))) : 0;
};
