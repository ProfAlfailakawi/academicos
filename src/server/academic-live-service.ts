/**
 * The deadline Live Activity's server side: token registrations, the dispatcher that keeps cards true, and the Cloud Tasks
 * wake-ups that stand in for an always-running process (Cloud Run gives CPU only while a request is open, so nothing here
 * polls; free tier only).
 *
 *   register / start-token   the phone's tokens (activity update token, push-to-start token), one document each
 *   noteProjectChanged       a hook after the stored projects change: books a wake-up for the people it concerns
 *   wake                     what a Cloud Task calls: reads the person's deadlines and pushes what changed
 *
 * Read only with respect to academic records: projects and submissions are read, never written. A card carries a moment, a
 * count, the kind of submission and «received» (see academic-live.ts).
 */
import { randomBytes, timingSafeEqual } from "node:crypto";
import {
  LIVE_LINGER_S, MAX_ACTIVITIES_PER_USER, MAX_START_TOKENS_PER_USER, REGISTRATION_TTL_MS, APPLE_EPOCH_S,
  cleanOffset, cleanRegistration, decideLive, inWindow, isApnsToken, isSafeId, liveActivityAps, liveMoments, liveState, nearestAhead,
  nextWakes, planLive, sha, wakeTaskName,
  type LiveProject, type LiveSubmission, type Moment, type Wake,
} from "./academic-live";
import { startOncePerDevice } from "./live-trigger";

export const LIVE_COLLECTIONS = { activities: "academicLiveActivities", startTokens: "academicLiveStartTokens", starts: "academicLiveStarts" } as const;
const START_TOKEN_TTL_MS = 90 * 24 * 3600 * 1000;
/** Reads one wake may spend: the person's own projects (≤100), project memberships (≤100) and submissions (≤200). */
export const READ_CAP_NOTE = "≤ 400 documents per person per wake, one person at most every 20 s";

export type LiveApnsResult = { ok: boolean; gone: boolean; skipped?: boolean; error?: string };
export type LiveDeps = {
  db: () => any;
  listProjects: (userId: string, tenantId: string) => Promise<LiveProject[]>;
  listSubmissions: (userId: string, tenantId: string) => Promise<LiveSubmission[]>;
  sender: { configured: () => boolean; sendLiveActivity: (token: string, aps: Record<string, unknown>, extra?: { priority?: 5 | 10 }) => Promise<LiveApnsResult> };
  /** Books a Cloud Task; true when it is booked (or already was). Absent: no wake-ups, nothing else changes. */
  book?: (name: string, atMs: number, userId: string) => Promise<boolean>;
  now?: () => number;
  log?: (message: string, detail?: unknown) => void;
};

export class LiveError extends Error {
  constructor(readonly code: "INVALID" | "FORBIDDEN" | "TOO_MANY" | "UNAVAILABLE") { super(code); }
}

const safeEqual = (a: string, b: string) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};

export function createAcademicLive(deps: LiveDeps) {
  const now = deps.now ?? Date.now;
  const log = deps.log ?? (() => undefined);
  const col = (name: string) => deps.db().collection(name);
  const started = new Set<string>();
  const booked = new Set<string>();

  async function bookWake(userId: string, wake: Wake) {
    if (!deps.book) return;
    const name = wakeTaskName(userId, wake);
    if (booked.has(name)) return;
    try {
      if (await deps.book(name, wake.at, userId)) {
        if (booked.size > 5000) booked.clear();
        booked.add(name);
      }
    } catch (error) { log("wake not booked", error); }
  }

  // MARK: registrations

  async function registerActivity(auth: { userId: string; tenantId: string }, body: any) {
    const clean = cleanRegistration(body ?? {});
    if (!clean) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.activities).doc(sha(clean.activityId));
    const mine = await col(LIVE_COLLECTIONS.activities).where("userId", "==", auth.userId).limit(MAX_ACTIVITIES_PER_USER + 1).get();
    if (mine.docs.filter((d: any) => d.id !== ref.id).length >= MAX_ACTIVITIES_PER_USER) throw new LiveError("TOO_MANY");
    const at = now();
    const existing = await ref.get();
    if (existing.exists && existing.data()?.userId !== auth.userId) throw new LiveError("FORBIDDEN");
    await ref.set({
      activityId: clean.activityId, token: clean.token, userId: auth.userId, tenantId: auth.tenantId, deviceId: clean.deviceId,
      arabic: clean.arabic, followed: clean.followed, tzOffset: clean.tzOffset, active: true,
      // The phone's own card already shows this deadline: the first push is only a refresh, not a change.
      lastDue: clean.followed ? Number(clean.followed) - APPLE_EPOCH_S : null,
      createdAt: existing.exists ? existing.data()?.createdAt ?? at : at, updatedAt: at,
    }, { merge: true });
    // One start per device and deadline: the card the phone made must not be started a second time by the server.
    if (clean.followed) await col(LIVE_COLLECTIONS.starts).doc(sha(`${clean.deviceId}|${clean.followed}`)).set({ at, by: "register" }, { merge: true });
    await bookHeartbeat(auth.userId, clean.followed, at);
  }

  /** Registering a card books its own wake-ups: the end at the deadline, and a check every 15 minutes while it is up. */
  async function bookHeartbeat(userId: string, followed: string, at: number) {
    const due = followed ? (Number(followed) + 2) * 1000 : 0;
    const wakes = nextWakes(due ? [{ key: followed, dueMs: Number(followed) * 1000, hasTime: true, kind: null, receivedAtMs: null, projectId: "" }] : [], { hasStartToken: false, hasActivity: true }, at);
    for (const wake of wakes) await bookWake(userId, wake);
  }

  async function unregisterActivity(input: { activityId: unknown; token: unknown }) {
    if (!isSafeId(input.activityId) || !isApnsToken(input.token)) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.activities).doc(sha(input.activityId));
    const snap = await ref.get();
    // Knowing the card's own push token is the proof: nobody else has it. Unknown or mismatched: nothing is said.
    if (snap.exists && safeEqual(String(snap.data()?.token || ""), input.token.toLowerCase())) await ref.delete();
  }

  /** Returns a device key the first time (and when it was lost), so later registrations need no page. */
  async function registerStartToken(auth: { userId: string; tenantId: string }, body: any): Promise<{ deviceKey?: string }> {
    if (!isApnsToken(body?.token) || !isSafeId(body?.deviceId)) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.startTokens).doc(sha(body.deviceId));
    const mine = await col(LIVE_COLLECTIONS.startTokens).where("userId", "==", auth.userId).limit(MAX_START_TOKENS_PER_USER + 1).get();
    if (mine.docs.filter((d: any) => d.id !== ref.id).length >= MAX_START_TOKENS_PER_USER) throw new LiveError("TOO_MANY");
    const existing = await ref.get();
    const current = existing.exists ? existing.data() : null;
    // The same install under another account replaces the earlier registration, but only by someone who holds the earlier
    // registration's own push token or device key: a stranger who knows a device id cannot overwrite it.
    if (current && current.userId !== auth.userId) {
      const sameKey = typeof body.deviceKey === "string" && current.keyHash && safeEqual(String(current.keyHash), sha(body.deviceKey));
      if (!sameKey && !safeEqual(String(current.token || ""), String(body.token).toLowerCase())) throw new LiveError("FORBIDDEN");
    }
    const presented = typeof body.deviceKey === "string" ? body.deviceKey : "";
    const keepKey = current && current.userId === auth.userId && presented && current.keyHash && safeEqual(String(current.keyHash), sha(presented));
    const deviceKey = keepKey ? undefined : randomBytes(24).toString("hex");
    const at = now();
    await ref.set({
      token: String(body.token).toLowerCase(), userId: auth.userId, tenantId: auth.tenantId, deviceId: body.deviceId,
      arabic: !(body.arabic === false || body.arabic === "false"), tzOffset: cleanOffset(body.tzOffset),
      keyHash: deviceKey ? sha(deviceKey) : current!.keyHash, updatedAt: at,
    });
    // A card the phone already shows must not be started again by the server.
    if (/^\d{9,11}$/.test(String(body.due ?? ""))) await col(LIVE_COLLECTIONS.starts).doc(sha(`${body.deviceId}|${body.due}`)).set({ at, by: "start-token" }, { merge: true });
    // Look at this person soon: a deadline already inside the window starts now, a later one books its own wake-up.
    await bookWake(auth.userId, { at: Math.ceil((at + 8000) / 1000) * 1000, kind: "check" });
    return deviceKey ? { deviceKey } : {};
  }

  async function removeStartToken(input: { deviceId: unknown; token: unknown }) {
    if (!isSafeId(input.deviceId) || !isApnsToken(input.token)) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.startTokens).doc(sha(input.deviceId));
    const snap = await ref.get();
    if (snap.exists && safeEqual(String(snap.data()?.token || ""), input.token.toLowerCase())) await ref.delete();
  }

  /** A phone that has no page open proves itself with the key it was given when it registered its start token. */
  async function authorizeDevice(deviceId: unknown, deviceKey: unknown): Promise<{ userId: string; tenantId: string } | null> {
    if (!isSafeId(deviceId) || typeof deviceKey !== "string" || deviceKey.length < 32 || deviceKey.length > 128) return null;
    const snap = await col(LIVE_COLLECTIONS.startTokens).doc(sha(deviceId)).get();
    const data = snap.exists ? snap.data() : null;
    if (!data?.keyHash || !safeEqual(String(data.keyHash), sha(deviceKey))) return null;
    return { userId: String(data.userId), tenantId: String(data.tenantId) };
  }

  // MARK: who is registered

  async function registrationsFor(userId: string) {
    const [acts, tokens] = await Promise.all([
      col(LIVE_COLLECTIONS.activities).where("userId", "==", userId).limit(MAX_ACTIVITIES_PER_USER + 2).get(),
      col(LIVE_COLLECTIONS.startTokens).where("userId", "==", userId).limit(MAX_START_TOKENS_PER_USER + 2).get(),
    ]);
    return { activities: acts.docs as any[], startTokens: tokens.docs as any[] };
  }

  /** A project or a submission changed: the people it concerns are looked at soon, if they have a card or a start token. */
  async function noteProjectChanged(change: { userIds: string[] }) {
    if (!deps.book || !deps.sender.configured()) return;
    for (const userId of [...new Set(change.userIds.filter(Boolean))].slice(0, 25)) {
      const reg = await registrationsFor(userId);
      if (!reg.activities.length && !reg.startTokens.length) continue;
      // A burst of edits falls into one ten-second slot, so it is one task.
      await bookWake(userId, { at: (Math.floor(now() / 10_000) + 1) * 10_000, kind: "check" });
    }
  }

  // MARK: dispatcher

  async function claim(ref: any, hash: string): Promise<boolean> {
    return deps.db().runTransaction(async (tx: any) => {
      const snap = await tx.get(ref);
      if (!snap.exists) return false;
      const value = snap.data() || {};
      // One send at a time per card, even when two wakes overlap.
      if (value.pendingPushHash && Number(value.pendingPushUntil || 0) > now()) return false;
      tx.set(ref, { pendingPushHash: hash, pendingPushUntil: now() + 60_000 }, { merge: true });
      return true;
    });
  }

  async function settle(ref: any, hash: string, patch: Record<string, unknown>) {
    await deps.db().runTransaction(async (tx: any) => {
      const snap = await tx.get(ref);
      if (!snap.exists || snap.data()?.pendingPushHash !== hash) return;
      tx.set(ref, { ...patch, pendingPushHash: null, pendingPushUntil: 0 }, { merge: true });
    });
  }

  async function pushToCard(doc: any, moments: Moment[]) {
    const record = doc.data() || {};
    if (!record.active) return;
    if (now() - Number(record.updatedAt || 0) > REGISTRATION_TTL_MS) { await doc.ref.delete(); return; }
    const plan = planLive(String(record.followed || ""), moments, record.arabic !== false, now());
    if (!plan) return;
    const decision = decideLive({ lastPushHash: record.lastPushHash }, plan, typeof record.lastDue === "number" ? record.lastDue : null);
    // Already told the same thing; an end that was told is over for good.
    if (!decision) { if (plan.event === "end") await doc.ref.delete(); return; }
    if (!(await claim(doc.ref, decision.hash))) return;
    const result = await deps.sender.sendLiveActivity(String(record.token || ""), liveActivityAps(plan.event, plan.state, { now: now(), dismissAtS: plan.dismissAtS }), { priority: decision.priority });
    if (result.gone || (result.ok && plan.event === "end")) { await doc.ref.delete(); return; }
    if (result.ok) await settle(doc.ref, decision.hash, { lastPushHash: decision.hash, lastPushAt: now(), lastDue: plan.state.due, followed: plan.follows, updatedAt: now() });
    else {
      await settle(doc.ref, decision.hash, { lastPushHash: null });
      if (!result.skipped) log("Live Activity update failed", result.error);
    }
  }

  async function startOnDevices(userId: string, startDocs: any[], activityDocs: any[], momentsFor: (offset: number) => Moment[]) {
    const withCard = new Set(activityDocs.filter((d) => d.data()?.active).map((d) => String(d.data()?.deviceId || "")));
    for (const doc of startDocs) {
      const device = doc.data() || {};
      if (!device.token || withCard.has(String(device.deviceId))) continue;
      if (now() - Number(device.updatedAt || 0) > START_TOKEN_TTL_MS) { await doc.ref.delete(); continue; }
      const ahead = nearestAhead(momentsFor(cleanOffset(device.tzOffset)), now());
      if (!ahead || !inWindow(ahead.moment, now())) continue;
      const ledgerRef = col(LIVE_COLLECTIONS.starts).doc(sha(`${device.deviceId}|${ahead.moment.key}`));
      const ledger = {
        id: ledgerRef.id,
        // Transaction rather than create(): the one write that must fail when another instance got there first.
        create: (data: Record<string, unknown>) => deps.db().runTransaction(async (tx: any) => {
          if ((await tx.get(ledgerRef)).exists) throw Object.assign(new Error("exists"), { code: 6 });
          tx.set(ledgerRef, data);
        }),
        delete: () => ledgerRef.delete(),
      };
      const state = liveState(ahead.moment, ahead.others, device.arabic !== false);
      const result = await startOncePerDevice(ledger, started, { at: now(), by: "server" }, async () => {
        const sent = await deps.sender.sendLiveActivity(String(device.token), liveActivityAps("start", state, { now: now() }), { priority: 10 });
        if (sent.gone) await doc.ref.delete();
        if (!sent.ok && !sent.skipped && !sent.gone) log("Live Activity start failed", sent.error);
        return { sent: sent.ok };
      });
      void result;
    }
  }

  /** What a wake does for one person. Never throws for a person with nothing registered. */
  async function reconcileUser(userId: string) {
    if (!deps.sender.configured()) return;
    const reg = await registrationsFor(userId);
    if (!reg.activities.length && !reg.startTokens.length) return;
    const tenantId = String((reg.activities[0] ?? reg.startTokens[0]).data()?.tenantId || "");
    if (!tenantId) return;
    const [projects, submissions] = await Promise.all([deps.listProjects(userId, tenantId), deps.listSubmissions(userId, tenantId)]);
    const cache = new Map<number, Moment[]>();
    const momentsFor = (offset: number) => {
      let found = cache.get(offset);
      if (!found) cache.set(offset, (found = liveMoments(projects, submissions, offset)));
      return found;
    };
    for (const doc of reg.activities) await pushToCard(doc, momentsFor(cleanOffset(doc.data()?.tzOffset)));
    await startOnDevices(userId, reg.startTokens, reg.activities, momentsFor);
    const after = await registrationsFor(userId);
    const wakes = nextWakes(momentsFor(cleanOffset((after.startTokens[0] ?? after.activities[0])?.data()?.tzOffset)), {
      hasStartToken: after.startTokens.length > 0, hasActivity: after.activities.some((d: any) => d.data()?.active),
    }, now());
    for (const wake of wakes) await bookWake(userId, wake);
  }

  /** The moment after which a started card is certainly gone (lingering «passed» card included). */
  const lingerSeconds = LIVE_LINGER_S;

  return {
    registerActivity, unregisterActivity, registerStartToken, removeStartToken, authorizeDevice,
    noteProjectChanged, reconcileUser, registrationsFor, bookWake, lingerSeconds,
  };
}

export type AcademicLive = ReturnType<typeof createAcademicLive>;
