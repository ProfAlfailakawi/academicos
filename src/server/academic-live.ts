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
  /** Only their status is read: «3 of 5 ready». Titles and files never leave the record. */
  deliverables?: Array<{ status?: string }>;
};
export type LiveSubmission = { projectId: string; status?: string; submittedAtMs?: number };

/** The two cards: a student's (or group leader's) deadline, and an instructor's «students' submissions» moment. */
export const MOMENT_KINDS = ["deadline", "teach"] as const;
export type MomentKind = (typeof MOMENT_KINDS)[number];
export const isMomentKind = (value: unknown): value is MomentKind => MOMENT_KINDS.includes(value as MomentKind);
/** An instructor moment's key starts with «t» so it can never equal a student deadline's (digits only). */
export const TEACH_PREFIX = "t";
export const kindOfKey = (key: string): MomentKind => (key.startsWith(TEACH_PREFIX) ? "teach" : "deadline");

export type Moment = {
  /** Opaque key of the moment (its second, «t» first for an instructor's): the phone computes the same one from its own state. */
  key: string;
  dueMs: number;
  hasTime: boolean;
  kind: SubmissionType | null;
  /** The person's submission for this project is in (a returned one does not count). */
  receivedAtMs: number | null;
  projectId: string;
  /** Absent means a student's deadline (every moment before the calm charter). */
  moment?: MomentKind;
  /** Counts only: deliverables ready of all (a deadline) or submissions in of the class (an instructor's). */
  done?: number | null;
  total?: number | null;
};

export const momentKey = (dueMs: number) => String(Math.floor(dueMs / 1000));
export const teachKey = (dueMs: number) => TEACH_PREFIX + momentKey(dueMs);
export const momentKind = (m: Pick<Moment, "moment">): MomentKind => m.moment ?? "deadline";

const READY = new Set(["ready", "completed"]);
/** Deliverables ready of all, or null when the project lists none (nothing to say). */
export function deliverableCounts(project: LiveProject): { done: number; total: number } | null {
  const list = Array.isArray(project?.deliverables) ? project.deliverables.slice(0, 50) : [];
  if (!list.length) return null;
  return { done: list.filter((d) => READY.has(String(d?.status || ""))).length, total: list.length };
}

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
    const counts = deliverableCounts(p);
    const add = (raw: unknown, kindOfIt: SubmissionType | null) => {
      const m = liveMoment(raw, offsetSeconds);
      if (m) out.push({ key: momentKey(m.dueMs), dueMs: m.dueMs, hasTime: m.hasTime, kind: kindOfIt, receivedAtMs: submitted ? at! : null, projectId: id,
        moment: "deadline", done: counts?.done ?? null, total: counts?.total ?? null });
    };
    add(p?.deadlines?.final, kind);
    // A submission answers the final deadline only; the milestones of a submitted project are over with it.
    if (!submitted) for (const ms of (p?.deadlines?.milestones ?? []).slice(0, 20)) add(ms?.date, null);
  }
  return out.sort((a, b) => a.dueMs - b.dueMs).slice(0, MAX_MOMENTS);
}

// MARK: - An instructor's moment

/** What the service reads about one assignment of a course the person owns. No title, no text. */
export type LiveTeaching = {
  assignmentId: string;
  courseId?: string;
  deadline?: string;
  groupMode?: string;
  /** Submissions in (a returned one is not in) and active students of the course: counts only. Null: not read for this one. */
  delivered?: number | null;
  enrolled?: number | null;
};

/**
 * The instructor's moments: an assignment's deadline with «delivered of enrolled». The total is told only for an individual
 * assignment (a group submits once per group, so a class count would be a lie); otherwise only the count in.
 */
export function teachMoments(items: LiveTeaching[], offsetSeconds: number): Moment[] {
  const out: Moment[] = [];
  for (const item of items.slice(0, 200)) {
    const m = liveMoment(item?.deadline, offsetSeconds);
    if (!m || !item?.assignmentId) continue;
    const individual = item.groupMode === "individual";
    const delivered = Number.isFinite(item.delivered as number) ? Math.max(0, Math.trunc(item.delivered as number)) : null;
    const enrolled = Number.isFinite(item.enrolled as number) ? Math.max(0, Math.trunc(item.enrolled as number)) : null;
    out.push({
      key: teachKey(m.dueMs), dueMs: m.dueMs, hasTime: m.hasTime, kind: null, receivedAtMs: null, projectId: String(item.assignmentId),
      moment: "teach", done: delivered, total: individual && enrolled && delivered !== null ? Math.max(enrolled, delivered) : null,
    });
  }
  return out.sort((a, b) => a.dueMs - b.dueMs).slice(0, MAX_MOMENTS);
}

// MARK: - State

/** The card's content state. Dates are seconds since 2001 (Swift's default `Date` coding); every key is always present. */
export type LiveState = {
  due: number; hasTime: boolean; others: number; arabic: boolean; kind: SubmissionType | null; received: boolean;
  moment: MomentKind; done: number | null; total: number | null;
  /** Other moments waiting behind this card (the «و1 غيرها» chip): counts only. */
  waiting: number;
  /**
   * When the person's own hand-in happened (seconds since 2001, the store's real submission time). Present ONLY on a «received»
   * card whose store record carries a real time; the key is omitted otherwise (never «now», never a guess). The app celebrates
   * «تم التسليم» only from this field, and only while it is fresh. Optional: an older app ignores it, an older server omits it.
   */
  receivedAt?: number;
};

export const appleSeconds = (ms: number) => ms / 1000 - APPLE_EPOCH_S;

export function liveState(moment: Moment, others: number, arabic: boolean, received = false, waiting = 0, receivedAtMs?: number | null): LiveState {
  const state: LiveState = {
    due: appleSeconds(moment.dueMs), hasTime: moment.hasTime, others: Math.max(0, others), arabic, kind: moment.kind, received,
    moment: momentKind(moment), done: moment.done ?? null, total: moment.total ?? null, waiting: Math.max(0, waiting),
  };
  // A real time only: a missing, zero or non-finite store time leaves the key out (no «now» fallback).
  if (received && typeof receivedAtMs === "number" && Number.isFinite(receivedAtMs) && receivedAtMs > 0) state.receivedAt = appleSeconds(receivedAtMs);
  return state;
}

/**
 * The nearest moment still ahead, if any: what a card started now would follow. `kind` limits it to one card kind (a running
 * card follows its own kind); without it every kind counts, soonest first and a student's deadline before an instructor's at
 * the same second.
 */
export function nearestAhead(moments: Moment[], nowMs: number, kind?: MomentKind): { moment: Moment; others: number } | null {
  const ahead = moments.filter((m) => m.receivedAtMs === null && m.dueMs > nowMs && (!kind || momentKind(m) === kind))
    .sort((a, b) => a.dueMs - b.dueMs || (momentKind(a) === "deadline" ? -1 : 1) - (momentKind(b) === "deadline" ? -1 : 1));
  const first = ahead[0];
  if (!first) return null;
  const others = ahead.slice(1).filter((m) => momentKind(m) === momentKind(first) && m.dueMs - nowMs <= LIVE_LOOKAHEAD_S * 1000).length;
  return { moment: first, others };
}

export const inWindow = (moment: Moment, nowMs: number) => moment.dueMs - nowMs <= LIVE_WINDOW_S * 1000;

/** How many moments of the OTHER kinds could be a card right now (inside the window): the chip's number. */
export function waitingBehind(moments: Moment[], kind: MomentKind, nowMs: number, off: readonly MomentKind[] = []): number {
  let n = 0;
  for (const other of MOMENT_KINDS) {
    if (other === kind || off.includes(other)) continue;
    const ahead = nearestAhead(moments, nowMs, other);
    if (ahead && inWindow(ahead.moment, nowMs)) n += 1;
  }
  return n;
}

/**
 * The one moment a card started now would follow, across the kinds the person has not switched off: the earliest ending
 * inside the window (the charter's «what ends soonest»), a student's deadline first on a tie. The chip counts the rest.
 */
export function pickStart(moments: Moment[], nowMs: number, off: readonly MomentKind[] = []): { moment: Moment; others: number; waiting: number } | null {
  const picks = MOMENT_KINDS.filter((k) => !off.includes(k)).map((k) => nearestAhead(moments, nowMs, k))
    .filter((x): x is { moment: Moment; others: number } => !!x && inWindow(x.moment, nowMs))
    .sort((a, b) => a.moment.dueMs - b.moment.dueMs || (momentKind(a.moment) === "deadline" ? -1 : 1) - (momentKind(b.moment) === "deadline" ? -1 : 1));
  const first = picks[0];
  return first ? { ...first, waiting: picks.length - 1 } : null;
}

// MARK: - What to do with one registered card

export type LivePlan = { event: "update" | "end"; state: LiveState; dismissAtS?: number; follows: string };

/**
 * `followed` is the moment key the card was started for (the phone says it at registration). The card follows the nearest
 * moment of ITS OWN kind like the app's own does, with three exceptions that END it: the person submitted (it says «received»
 * for a while), the moment passed (it says «passed» for a while) and the moment is gone (deleted, completed or moved out of
 * the window: at once). It never swaps to the other kind: the better card, if any, is started on its own (see `pickStart`).
 */
export function planLive(followed: string, moments: Moment[], arabic: boolean, nowMs: number, off: readonly MomentKind[] = []): LivePlan | null {
  const mine = followed ? moments.find((m) => m.key === followed) : undefined;
  const kind: MomentKind = followed ? kindOfKey(followed) : "deadline";
  const nowS = Math.floor(nowMs / 1000);
  const ahead = nearestAhead(moments, nowMs, kind);
  const waiting = waitingBehind(moments, kind, nowMs, off);
  if (mine && mine.receivedAtMs !== null) {
    const until = Math.floor(mine.receivedAtMs / 1000) + LIVE_LINGER_S;
    if (until <= nowS) return { event: "end", state: liveState(mine, 0, arabic, true, 0, mine.receivedAtMs), dismissAtS: nowS, follows: followed };
    return { event: "end", state: liveState(mine, 0, arabic, true, 0, mine.receivedAtMs), dismissAtS: until, follows: followed };
  }
  if (ahead && inWindow(ahead.moment, nowMs)) {
    return { event: "update", state: liveState(ahead.moment, ahead.others, arabic, false, waiting), follows: ahead.moment.key };
  }
  if (mine && mine.dueMs <= nowMs) {
    // The moment passed and nothing nearer replaced it: the card says so for a while, then goes.
    const until = Math.floor(mine.dueMs / 1000) + LIVE_LINGER_S;
    return { event: "end", state: liveState(mine, 0, arabic), dismissAtS: Math.max(nowS, until), follows: followed };
  }
  // Gone: deleted, completed, or moved far away.
  const last = mine ?? moments.find((m) => m.key === followed);
  const base: Moment = last ?? { key: followed, dueMs: nowMs, hasTime: false, kind: null, receivedAtMs: null, projectId: "", moment: kind };
  return { event: "end", state: liveState(base, 0, arabic), dismissAtS: nowS, follows: followed };
}

export type PushRecord = { lastPushHash?: string | null };
export type PushDecision = { priority: 5 | 10; hash: string };

export const stateHash = (event: string, state: LiveState) => createHash("sha256").update(JSON.stringify({ event, state })).digest("hex");

/**
 * Whether to send `plan` now. The card's own timer runs by itself and its stale date is the deadline, so an unchanged state
 * is never repeated. Everything here is priority 5 (silent, may be delayed by the system): priority 10 belongs to the one
 * decisive moment, the «one hour left» alert, which `decideNear` decides separately.
 */
export function decideLive(record: PushRecord, plan: LivePlan, _previousDue: number | null): PushDecision | null {
  const hash = stateHash(plan.event, plan.state);
  if (record.lastPushHash === hash) return null;
  return { priority: 5, hash };
}

// MARK: - The one decisive moment: an hour left on a deadline that has a stated time

export const NEAR_ALERT_S = 3600;
/**
 * The alert says «one hour left», so it may only be sent while that is true: a short band after the hour mark (the near wake
 * lands two seconds past it). A late or lost wake, an app opened in the last hour or alerts switched on late must not make a
 * loud, wrongly worded alert: outside the band there is simply no alert (the card itself still updates).
 */
export const NEAR_ALERT_BAND_S = 300;
export const nearAlertDue = (plan: LivePlan, nowMs: number): boolean => {
  if (plan.event !== "update" || plan.state.moment !== "deadline" || !plan.state.hasTime || plan.state.received) return false;
  const left = plan.state.due + APPLE_EPOCH_S - nowMs / 1000;
  return left <= NEAR_ALERT_S && left > NEAR_ALERT_S - NEAR_ALERT_BAND_S;
};

/** The calm charter's one-time alert ledger id: one per device and moment, whoever re-registers or restarts. */
export const nearLedgerId = (deviceId: string, key: string) => sha(`${deviceId}|${key}|near`);

// MARK: - Words that may reach the screen as a banner (counts and fixed phrases only)

export type LiveAlert = { title: string; body: string; sound?: "default" };

export function nearAlertText(arabic: boolean, sound: boolean): LiveAlert {
  return { title: arabic ? "موعد التسليم قريب" : "Submission due soon", body: arabic ? "بقيت ساعة واحدة" : "One hour left", ...(sound ? { sound: "default" as const } : {}) };
}

/** A start's banner is silent: the card itself is the message. */
export function startAlertText(kind: MomentKind, arabic: boolean): LiveAlert {
  return kind === "teach"
    ? { title: arabic ? "موعد تسليم طلابك" : "Your students' deadline", body: arabic ? "تابع عدد التسليمات" : "Follow the submissions" }
    : { title: arabic ? "موعد تسليم قريب" : "A deadline is coming", body: arabic ? "بدأ العدّ التنازلي" : "The countdown has started" };
}

/** The `aps` dictionary of one Live Activity push (Apple: «Starting and updating Live Activities with push notifications»). */
export function liveActivityAps(
  event: "start" | "update" | "end",
  state: LiveState,
  options: { now?: number; dismissAtS?: number; pushToken?: boolean; alert?: LiveAlert } = {},
): Record<string, unknown> {
  const timestamp = Math.floor((options.now ?? Date.now()) / 1000);
  const aps: Record<string, unknown> = { timestamp, event, "content-state": state };
  if (event === "end") {
    aps["dismissal-date"] = options.dismissAtS ?? timestamp;
  } else {
    // The card is «stale» at the moment itself; before that it never needs refreshing, the timer is the system's own.
    aps["stale-date"] = Math.max(timestamp + 1, Math.floor(state.due + APPLE_EPOCH_S));
    aps["relevance-score"] = 80;
  }
  if (event === "start") {
    aps["attributes-type"] = "AcademicLiveAttributes";
    // An instructor's card says so in its attributes: the phone keys its one card per kind by it. A student's is unchanged ({}).
    aps.attributes = state.moment === "teach" ? { kind: "teach" } : {};
    // iOS 18+: the system then hands the app an update token for the card it started.
    if (options.pushToken !== false) aps["input-push-token"] = 1;
  }
  // A start always carries an `alert` (silent unless the caller says otherwise); an update or end carries one only at the decisive moment.
  const alert = options.alert ?? (event === "start" ? startAlertText(state.moment, state.arabic) : undefined);
  if (alert) aps.alert = alert;
  return aps;
}

// MARK: - Wakes

export type Wake = { at: number; kind: "start" | "end" | "check" | "near" };

/** The slot a heartbeat lands on: a wake booked twice in the same slot is one task. */
export const HEARTBEAT_SLOT_MS = 5 * 60 * 1000;
export const HEARTBEAT_EVERY_MS = 15 * 60 * 1000;
/** Cloud Tasks books at most 30 days ahead. */
export const MAX_BOOK_AHEAD_MS = 29 * 24 * 3600 * 1000;

/**
 * The moments the server must look again without any write: when the nearest moment of each kind enters the window (for
 * people with a start token), the hour-left alert of a deadline with a stated time, when it falls (to end a card), and about
 * every 15 minutes while a card is up (a deadline deleted outside this server cannot be seen any other way).
 */
export function nextWakes(moments: Moment[], opts: { hasStartToken: boolean; hasActivity: boolean; off?: readonly MomentKind[] }, nowMs: number): Wake[] {
  const wakes: Wake[] = [];
  for (const kind of MOMENT_KINDS) {
    // A kind switched off needs no wake: it never becomes a card.
    if (opts.off?.includes(kind)) continue;
    const ahead = nearestAhead(moments, nowMs, kind);
    if (!ahead) continue;
    if (opts.hasStartToken && !inWindow(ahead.moment, nowMs)) wakes.push({ at: ahead.moment.dueMs - LIVE_WINDOW_S * 1000 + 2000, kind: "start" });
    if (opts.hasActivity || opts.hasStartToken) {
      if (kind === "deadline" && ahead.moment.hasTime) wakes.push({ at: ahead.moment.dueMs - NEAR_ALERT_S * 1000 + 2000, kind: "near" });
    }
    if (opts.hasActivity) wakes.push({ at: ahead.moment.dueMs + 2000, kind: "end" });
  }
  if (opts.hasActivity) wakes.push({ at: (Math.floor((nowMs + HEARTBEAT_EVERY_MS) / HEARTBEAT_SLOT_MS) + 1) * HEARTBEAT_SLOT_MS, kind: "check" });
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
    followed: /^t?\d{9,11}$/.test(due) ? due : "",
    tzOffset: cleanOffset(input.tzOffset),
  };
}

export const cleanOffset = (value: unknown): number => {
  const n = Number(value);
  return Number.isFinite(n) ? Math.max(-14 * 3600, Math.min(14 * 3600, Math.trunc(n))) : 0;
};
