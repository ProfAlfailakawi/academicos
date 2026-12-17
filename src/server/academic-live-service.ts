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
  LIVE_LINGER_S, LIVE_WINDOW_S, MAX_ACTIVITIES_PER_USER, MAX_START_TOKENS_PER_USER, REGISTRATION_TTL_MS, APPLE_EPOCH_S,
  MOMENT_KINDS, cleanOffset, cleanRegistration, decideLive, isApnsToken, isSafeId, kindOfKey, liveActivityAps, liveMoments, liveState,
  nearAlertDue, nearAlertText, nearLedgerId, nextWakes, pickStart, planLive, sha, stateHash, teachMoments, wakeTaskName,
  type LiveProject, type LiveState, type LiveSubmission, type LiveTeaching, type Moment, type Wake,
} from "./academic-live";
import { calmFromStored, calmRecord, effectiveOff, hasCalmFields, kindOff, parseCalm, soundAllowed, type LiveCalm } from "./academic-live-calm";
import { startOncePerDevice } from "./live-trigger";
import { academicFcmTokenMatches, academicLiveFcmData, validAcademicFcmToken } from "./academic-live-fcm";

export const LIVE_COLLECTIONS = { activities: "academicLiveActivities", startTokens: "academicLiveStartTokens", startRevocations: "academicLiveStartTokenRevocations", starts: "academicLiveStarts", alerts: "academicLiveAlerts" } as const;
/** Two pushes to one card are at least this far apart unless the moment itself moved: a class handing in at once is one update. */
export const MIN_UPDATE_GAP_MS = 60_000;
/** Most instructor assignments whose counts one wake reads (the ones nearest to now). */
export const MAX_COUNTED_ASSIGNMENTS = 3;
const START_TOKEN_TTL_MS = 90 * 24 * 3600 * 1000;
/** Reads one wake may spend: the person's own projects (≤100), project memberships (≤100) and submissions (≤200). */
export const READ_CAP_NOTE = "≤ 400 documents per person per wake, one person at most every 20 s";

export type LiveApnsResult = { ok: boolean; gone: boolean; skipped?: boolean; error?: string };
export type LiveDeps = {
  db: () => any;
  listProjects: (userId: string, tenantId: string) => Promise<LiveProject[]>;
  listSubmissions: (userId: string, tenantId: string) => Promise<LiveSubmission[]>;
  /** The published assignments (deadline and group mode only) of the courses the person owns. Absent: no instructor card. */
  listTeaching?: (userId: string, tenantId: string) => Promise<LiveTeaching[]>;
  /** Submissions in and active students for ONE assignment: two counts, no records. Null: not available. */
  countTeaching?: (assignment: LiveTeaching, tenantId: string) => Promise<{ delivered: number; enrolled: number } | null>;
  /** Told what a wake has just loaded (the widgets' reading is made from it, ./academic-widget). */
  loaded?: (data: { userId: string; tenantId: string; projects: LiveProject[]; submissions: LiveSubmission[]; teaching?: LiveTeaching[] }) => void;
  sender: { configured: () => boolean; sendLiveActivity: (token: string, aps: Record<string, unknown>, extra?: { priority?: 5 | 10 }) => Promise<LiveApnsResult> };
  /** Android data-only sender. Production stays off unless ACADEMIC_ANDROID_LIVE_FCM=1. */
  fcm?: { configured: () => boolean; send: (token: string, data: Record<string, string>, highPriority?: boolean) => Promise<{ ok: boolean; gone?: boolean; skipped?: boolean; reason?: string }> };
  /** Keeps the person's quiet hours and alert switch on the push record of the phone that named its APNs token (ordinary notifications follow them). */
  setPushCalm?: (owner: { userId: string; tenantId: string }, token: string, calm: Record<string, unknown>) => Promise<boolean>;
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

  /** The stored form of the person's choices on one registration; an app that sends none leaves the stored ones alone. */
  const calmPatch = (body: any): Record<string, unknown> => (hasCalmFields(body) ? { calm: calmRecord(parseCalm(body)) } : {});

  const followedSeconds = (followed: string) => Number(followed.replace(/^t/, ""));

  async function registerActivity(auth: { userId: string; tenantId: string }, body: any) {
    const clean = cleanRegistration(body ?? {});
    if (!clean) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.activities).doc(sha(clean.activityId));
    const mine = await col(LIVE_COLLECTIONS.activities).where("userId", "==", auth.userId).limit(MAX_ACTIVITIES_PER_USER + 1).get();
    if (mine.docs.filter((d: any) => d.id !== ref.id).length >= MAX_ACTIVITIES_PER_USER) throw new LiveError("TOO_MANY");
    const at = now();
    const existing = await ref.get();
    if (existing.exists && existing.data()?.userId !== auth.userId) throw new LiveError("FORBIDDEN");
    // The device's own standing choices (its start-token record) apply to a card whose registration says nothing about them.
    const inherited = hasCalmFields(body) ? {} : await deviceCalm(auth.userId, clean.deviceId);
    await ref.set({
      activityId: clean.activityId, token: clean.token, userId: auth.userId, tenantId: auth.tenantId, deviceId: clean.deviceId,
      arabic: clean.arabic, followed: clean.followed, tzOffset: clean.tzOffset, active: true,
      // The phone's own card already shows this moment: the first push is only a refresh, not a change.
      lastDue: clean.followed ? followedSeconds(clean.followed) - APPLE_EPOCH_S : null,
      createdAt: existing.exists ? existing.data()?.createdAt ?? at : at, updatedAt: at,
      ...calmPatch(body), ...(inherited.calm && !existing.exists ? { calm: inherited.calm } : {}),
    }, { merge: true });
    // One start per device and moment: the card the phone made must not be started a second time by the server.
    if (clean.followed) await col(LIVE_COLLECTIONS.starts).doc(sha(`${clean.deviceId}|${clean.followed}`)).set({ at, by: "register" }, { merge: true });
    await bookHeartbeat(auth.userId, clean.followed, at);
  }

  async function deviceCalm(userId: string, deviceId: string): Promise<{ calm?: LiveCalm }> {
    const snap = await col(LIVE_COLLECTIONS.startTokens).doc(sha(deviceId)).get();
    const data = snap.exists ? snap.data() : null;
    const calm = data && data.userId === userId ? calmFromStored(data.calm) : undefined;
    return calm ? { calm } : {};
  }

  /** Registering a card books its own wake-ups: the end at the moment, and a check every 15 minutes while it is up. */
  async function bookHeartbeat(userId: string, followed: string, at: number) {
    const due = followed ? (followedSeconds(followed) + 2) * 1000 : 0;
    const probe: Moment[] = due ? [{ key: followed, dueMs: followedSeconds(followed) * 1000, hasTime: true, kind: null, receivedAtMs: null, projectId: "", moment: kindOfKey(followed) }] : [];
    const wakes = nextWakes(probe, { hasStartToken: false, hasActivity: true }, at);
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
    const hasApns = isApnsToken(body?.token);
    const hasFcm = validAcademicFcmToken(body?.fcmToken);
    if ((!hasApns && !hasFcm) || !isSafeId(body?.deviceId)) throw new LiveError("INVALID");
    const registrationId = String(body?.registrationId || "");
    if (hasFcm && !/^[a-f0-9]{32}$/.test(registrationId)) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.startTokens).doc(sha(body.deviceId));
    const mine = await col(LIVE_COLLECTIONS.startTokens).where("userId", "==", auth.userId).limit(MAX_START_TOKENS_PER_USER + 1).get();
    if (mine.docs.filter((d: any) => d.id !== ref.id).length >= MAX_START_TOKENS_PER_USER) throw new LiveError("TOO_MANY");
    const at = now();
    const revokedRef = hasFcm ? col(LIVE_COLLECTIONS.startRevocations).doc(sha(`${body.deviceId}|${registrationId}`)) : null;
    let deviceKey: string | undefined;
    // The registration and its sign-out tombstone share a transaction. If sign-out wins the race, the stale request sees
    // the tombstone; if registration wins, sign-out removes it and writes the tombstone atomically.
    await deps.db().runTransaction(async (tx: any) => {
      const revoked = revokedRef ? await tx.get(revokedRef) : null;
      if (revoked?.exists) throw new LiveError("FORBIDDEN");
      const existing = await tx.get(ref);
      const current = existing.exists ? existing.data() : null;
      // The same install under another account replaces the earlier registration only with proof of that install.
      if (current && current.userId !== auth.userId) {
        const sameKey = typeof body.deviceKey === "string" && current.keyHash && safeEqual(String(current.keyHash), sha(body.deviceKey));
        if (!sameKey && !safeEqual(String(current.token || ""), String(body.token).toLowerCase())
            && !academicFcmTokenMatches(current.fcmToken, body.fcmToken)) throw new LiveError("FORBIDDEN");
      }
      const presented = typeof body.deviceKey === "string" ? body.deviceKey : "";
      const keepKey = current && current.userId === auth.userId && presented && current.keyHash && safeEqual(String(current.keyHash), sha(presented));
      deviceKey = keepKey ? undefined : randomBytes(24).toString("hex");
      tx.set(ref, {
        token: hasApns ? String(body.token).toLowerCase() : null,
        fcmToken: hasFcm ? String(body.fcmToken) : current?.fcmToken ?? null,
        registrationId: hasFcm ? registrationId : current?.registrationId ?? null,
        platform: hasFcm ? "android" : "ios", userId: auth.userId, tenantId: auth.tenantId, deviceId: body.deviceId,
        arabic: !(body.arabic === false || body.arabic === "false"), tzOffset: cleanOffset(body.tzOffset),
        keyHash: deviceKey ? sha(deviceKey) : current!.keyHash, updatedAt: at,
        // Choices the person made on this phone (cards off, quiet hours, the alert switch); an older app sends none and keeps the stored ones.
        ...(hasCalmFields(body) ? { calm: calmRecord(parseCalm(body)) } : current && current.userId === auth.userId && current.calm ? { calm: current.calm } : {}),
      });
    });
    // A card the phone already shows must not be started again by the server.
    if (/^t?\d{9,11}$/.test(String(body.due ?? ""))) await col(LIVE_COLLECTIONS.starts).doc(sha(`${body.deviceId}|${body.due}`)).set({ at, by: "start-token" }, { merge: true });
    // Look at this person soon: a deadline already inside the window starts now, a later one books its own wake-up.
    await bookWake(auth.userId, { at: Math.ceil((at + 8000) / 1000) * 1000, kind: "check" });
    return deviceKey ? { deviceKey } : {};
  }

  async function removeStartToken(input: { deviceId: unknown; registrationId?: unknown; token?: unknown; fcmToken?: unknown }) {
    const apns = isApnsToken(input.token), fcm = validAcademicFcmToken(input.fcmToken);
    if (!isSafeId(input.deviceId) || (!apns && !fcm)) throw new LiveError("INVALID");
    const registrationId = String(input.registrationId || "");
    if (fcm && !/^[a-f0-9]{32}$/.test(registrationId)) throw new LiveError("INVALID");
    const ref = col(LIVE_COLLECTIONS.startTokens).doc(sha(input.deviceId));
    if (fcm) {
      const revokedRef = col(LIVE_COLLECTIONS.startRevocations).doc(sha(`${input.deviceId}|${registrationId}`));
      await deps.db().runTransaction(async (tx: any) => {
        const [snap, revoked] = await Promise.all([tx.get(ref), tx.get(revokedRef)]);
        const data = snap.exists ? snap.data() || {} : {};
        if (snap.exists && data.registrationId === registrationId && academicFcmTokenMatches(data.fcmToken, input.fcmToken)) tx.delete(ref);
        else if (snap.exists && data.fcmToken && !academicFcmTokenMatches(data.fcmToken, input.fcmToken)) return;
        if (!revoked.exists) tx.set(revokedRef, { registrationId, deviceIdHash: sha(String(input.deviceId)), revokedAt: now() });
      });
      return;
    }
    const snap = await ref.get();
    if (!snap.exists) return;
    const data = snap.data() || {};
    if (apns && safeEqual(String(data.token || ""), String(input.token).toLowerCase())) {
      if (data.fcmToken) await ref.set({ token: null }, { merge: true }); else await ref.delete();
    }
  }

  /**
   * The person changed a choice on the phone (a card kind off or stopped, quiet hours, the alert switch). Stored on the device's
   * start-token record and on its running cards, so the very next push honours it, and the person is looked at soon (a kind
   * switched off ends its card). All three fields are always sent, so a choice taken back clears the stored one.
   */
  async function saveSettings(auth: { userId: string; tenantId: string }, body: any): Promise<void> {
    if (!isSafeId(body?.deviceId) || !hasCalmFields(body)) throw new LiveError("INVALID");
    const calm = calmRecord(parseCalm(body));
    const tokenRef = col(LIVE_COLLECTIONS.startTokens).doc(sha(body.deviceId));
    const snap = await tokenRef.get();
    if (snap.exists && snap.data()?.userId !== auth.userId) throw new LiveError("FORBIDDEN");
    if (snap.exists) await tokenRef.set({ calm, updatedAt: now() }, { merge: true });
    const cards = await col(LIVE_COLLECTIONS.activities).where("userId", "==", auth.userId).limit(MAX_ACTIVITIES_PER_USER + 1).get();
    for (const doc of cards.docs) if (doc.data()?.deviceId === body.deviceId) await doc.ref.set({ calm }, { merge: true });
    if (typeof body.apns === "string" && deps.setPushCalm) await deps.setPushCalm(auth, body.apns.toLowerCase(), calm).catch(() => false);
    await bookWake(auth.userId, { at: Math.ceil((now() + 8000) / 1000) * 1000, kind: "check" });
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
    if (!deps.book || (!deps.sender.configured() && !deps.fcm?.configured())) return;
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

  /** One entry per (device, moment, purpose), created with a transaction so two instances cannot both say it. */
  async function claimOnce(id: string, entry: Record<string, unknown>): Promise<(() => Promise<unknown>) | null> {
    const ref = col(LIVE_COLLECTIONS.alerts).doc(id);
    try {
      await deps.db().runTransaction(async (tx: any) => {
        if ((await tx.get(ref)).exists) throw Object.assign(new Error("exists"), { code: 6 });
        tx.set(ref, entry);
      });
    } catch (error: any) {
      if (error?.code === 6) return null;
      throw error;
    }
    return () => ref.delete();
  }

  /** Returns when the next look should happen if this push was held back, so the held change is not lost. */
  async function pushToCard(doc: any, moments: Moment[]): Promise<{ retryAt?: number } | void> {
    const record = doc.data() || {};
    if (!record.active) return;
    if (now() - Number(record.updatedAt || 0) > REGISTRATION_TTL_MS) { await doc.ref.delete(); return; }
    const calm = calmFromStored(record.calm);
    const plan = planLive(String(record.followed || ""), moments, record.arabic !== false, now(), effectiveOff(record));
    if (!plan) return;
    // The person switched this kind of card off (or answered «stop»): it ends now and its registration goes.
    if (kindOff(calm, kindOfKey(String(record.followed || "")))) {
      const gone = await deps.sender.sendLiveActivity(String(record.token || ""), liveActivityAps("end", plan.state, { now: now(), dismissAtS: Math.floor(now() / 1000) }), { priority: 5 });
      if (gone.ok || gone.gone) await doc.ref.delete();
      else if (!gone.skipped) log("Live Activity end (switched off) failed", gone.error);
      return;
    }
    const plain = decideLive({ lastPushHash: record.lastPushHash }, plan, typeof record.lastDue === "number" ? record.lastDue : null);
    // The one decisive moment: an hour left on a deadline with a stated time. Told once per device and moment, even if the
    // card is registered again or the app restarts, and never when the person switched alerts off (the card still updates).
    let release: (() => Promise<unknown>) | null = null;
    let alert: ReturnType<typeof nearAlertText> | undefined;
    if (calm?.alerts !== false && nearAlertDue(plan, now())) {
      release = await claimOnce(nearLedgerId(String(record.deviceId || record.activityId || ""), plan.follows), { at: now(), by: "near" });
      if (release) alert = nearAlertText(record.arabic !== false, soundAllowed(calm, now()));
    }
    // Already told the same thing; an end that was told is over for good.
    if (!plain && !alert) { if (plan.event === "end") await doc.ref.delete(); return; }
    const hash = (plain?.hash ?? stateHash(plan.event, plan.state)) + (alert ? "|near" : "");
    // A count that changed a moment after the last push waits: a class handing in at once is one update, not forty.
    if (!alert && plan.event === "update" && typeof record.lastDue === "number" && record.lastDue === plan.state.due
      && now() - Number(record.lastPushAt || 0) < MIN_UPDATE_GAP_MS) return { retryAt: Number(record.lastPushAt || 0) + MIN_UPDATE_GAP_MS + 5000 };
    if (!(await claim(doc.ref, hash))) { if (release) await release(); return; }
    const result = await deps.sender.sendLiveActivity(String(record.token || ""), liveActivityAps(plan.event, plan.state, { now: now(), dismissAtS: plan.dismissAtS, alert }), { priority: alert ? 10 : 5 });
    if (!result.ok && release) await release();   // nothing was said: the one-time entry is free again
    if (result.gone || (result.ok && plan.event === "end")) { await doc.ref.delete(); return; }
    if (result.ok) await settle(doc.ref, hash, { lastPushHash: stateHash(plan.event, plan.state), lastPushAt: now(), lastDue: plan.state.due, followed: plan.follows, updatedAt: now() });
    else {
      await settle(doc.ref, hash, { lastPushHash: null });
      if (!result.skipped) log("Live Activity update failed", result.error);
    }
  }

  async function startOnDevices(userId: string, startDocs: any[], activityDocs: any[], momentsFor: (offset: number) => Moment[]) {
    const withCard = new Set(activityDocs.filter((d) => d.data()?.active).map((d) => String(d.data()?.deviceId || "")));
    for (const doc of startDocs) {
      const device = doc.data() || {};
      if ((!device.token && !(device.fcmToken && deps.fcm?.configured())) || withCard.has(String(device.deviceId))) continue;
      if (now() - Number(device.updatedAt || 0) > START_TOKEN_TTL_MS) { await doc.ref.delete(); continue; }
      // The best card for this phone: the soonest ending, across the kinds the person has not switched off.
      const calm = calmFromStored(device.calm);
      const deviceMoments = momentsFor(cleanOffset(device.tzOffset));
      const pick = pickStart(deviceMoments, now(), effectiveOff(device));
      if (device.fcmToken && deps.fcm?.configured()) {
        const currentKey = String(device.androidKey || "");
        if (!pick && currentKey) {
          const previous = device.androidState as LiveState | undefined;
          const handedIn = deviceMoments.find((m) => m.key === currentKey && typeof m.receivedAtMs === "number" && m.receivedAtMs > 0);
          if (handedIn && now() < handedIn.receivedAtMs! + LIVE_LINGER_S * 1000) {
            const receivedState = liveState(handedIn, 0, device.arabic !== false, true, 0, handedIn.receivedAtMs);
            const data = academicLiveFcmData("end", receivedState, currentKey, device.androidKeyHash || "", handedIn.receivedAtMs! + LIVE_LINGER_S * 1000, now());
            if (data) {
              const sent = await deps.fcm.send(String(device.fcmToken), data, true);
              if (sent.gone) await doc.ref.set({ fcmToken: null, androidKey: null, androidKeyHash: null, androidState: null }, { merge: true });
              else if (sent.ok) await doc.ref.set({ androidKey: null, androidState: null, androidKeyHash: null, androidAt: now() }, { merge: true });
              else if (!sent.skipped) log("Android FCM received failed", sent.reason);
            }
            continue;
          }
          // Older server records may not carry the exact state needed for a privacy-safe end. Let the client's real timeout
          // finish that legacy card; never invent a due timestamp for a push.
          if (!previous) { await doc.ref.set({ androidKey: null, androidStateHash: null }, { merge: true }); continue; }
          const endedState = previous;
          const data = academicLiveFcmData("end", endedState, currentKey, device.androidKeyHash || "", Number(endedState.due) * 1000 + APPLE_EPOCH_S * 1000 + LIVE_LINGER_S * 1000, now());
          if (data) {
            const sent = await deps.fcm.send(String(device.fcmToken), data, true);
            if (sent.gone) await doc.ref.set({ fcmToken: null, androidKey: null, androidKeyHash: null, androidState: null }, { merge: true });
            else if (sent.ok) await doc.ref.set({ androidKey: null, androidState: null, androidKeyHash: null, androidAt: now() }, { merge: true });
            else if (!sent.skipped) log("Android FCM end failed", sent.reason);
          }
          continue;
        }
        if (!pick) continue;
        const state = liveState(pick.moment, pick.others, device.arabic !== false, false, pick.waiting);
        const action = currentKey === pick.moment.key ? "update" : "start";
        const fcmKeyHash = String(device.keyHash || "");
        const data = academicLiveFcmData(action, state, pick.moment.key, fcmKeyHash, pick.moment.dueMs + LIVE_LINGER_S * 1000, now());
        if (!data) continue;
        const hash = stateHash("update", state);
        if (device.androidKey === pick.moment.key && device.androidStateHash === hash) continue;
        let sent;
        if (action === "start") {
          const ledgerRef = col(LIVE_COLLECTIONS.starts).doc(sha(`${device.deviceId}|${pick.moment.key}`));
          sent = await startOncePerDevice({
            id: ledgerRef.id,
            create: (entry) => deps.db().runTransaction(async (tx: any) => {
              if ((await tx.get(ledgerRef)).exists) throw Object.assign(new Error("exists"), { code: 6 });
              tx.set(ledgerRef, entry);
            }),
            delete: () => ledgerRef.delete(),
          }, started, { at: now(), by: "android-fcm" }, async () => {
            const result = await deps.fcm!.send(String(device.fcmToken), data, true);
            return { ...result, sent: result.ok };
          });
        } else sent = await deps.fcm.send(String(device.fcmToken), data, true);
        if (!sent) continue; // A duplicate worker already owns or completed this start.
        if (sent.gone) { await doc.ref.set({ fcmToken: null, androidKey: null, androidKeyHash: null, androidState: null }, { merge: true }); continue; }
        if (!sent.ok) { if (!sent.skipped) log("Android FCM start/update failed", sent.reason); continue; }
        await doc.ref.set({ androidKey: pick.moment.key, androidKeyHash: fcmKeyHash, androidState: state,
          androidStateHash: hash, androidAt: now(), updatedAt: now() }, { merge: true });
        continue;
      }
      if (!pick || !device.token) continue;
      const ledgerRef = col(LIVE_COLLECTIONS.starts).doc(sha(`${device.deviceId}|${pick.moment.key}`));
      const ledger = {
        id: ledgerRef.id,
        // Transaction rather than create(): the one write that must fail when another instance got there first.
        create: (data: Record<string, unknown>) => deps.db().runTransaction(async (tx: any) => {
          if ((await tx.get(ledgerRef)).exists) throw Object.assign(new Error("exists"), { code: 6 });
          tx.set(ledgerRef, data);
        }),
        delete: () => ledgerRef.delete(),
      };
      const state = liveState(pick.moment, pick.others, device.arabic !== false, false, pick.waiting);
      const result = await startOncePerDevice(ledger, started, { at: now(), by: "server" }, async () => {
        // A start is not the decisive moment: priority 5, and its `alert` (always present) makes no sound.
        const sent = await deps.sender.sendLiveActivity(String(device.token), liveActivityAps("start", state, { now: now() }), { priority: 5 });
        if (sent.gone) await doc.ref.delete();
        if (!sent.ok && !sent.skipped && !sent.gone) log("Live Activity start failed", sent.error);
        return { sent: sent.ok };
      });
      void result;
    }
  }

  /** The moments of one person for a given zone: their deadlines, and an instructor's assignments with counts where they matter. */
  async function momentsOf(userId: string, tenantId: string, offsets: number[]): Promise<(offset: number) => Moment[]> {
    const [projects, submissions] = await Promise.all([deps.listProjects(userId, tenantId), deps.listSubmissions(userId, tenantId)]);
    let teaching: LiveTeaching[] = [];
    let teachingRead = !!deps.listTeaching;
    if (deps.listTeaching) {
      teaching = await deps.listTeaching(userId, tenantId).catch((error) => { log("teaching not read", error); teachingRead = false; return [] as LiveTeaching[]; });
      // Counts are read only for the few assignments that can be a card now: inside the window or just past it.
      const counted = new Map<string, LiveTeaching>();
      if (deps.countTeaching && teaching.length) {
        const candidates = new Map<string, number>();
        for (const offset of offsets) {
          for (const m of teachMoments(teaching, offset)) {
            if (m.dueMs - now() <= LIVE_WINDOW_S * 1000 && m.dueMs - now() >= -(LIVE_LINGER_S + 60) * 1000 && !candidates.has(m.projectId)) candidates.set(m.projectId, m.dueMs);
          }
        }
        // The few counted are the ones that can be the card: the nearest still ahead first, then the most recently passed.
        const wanted = [...candidates.entries()]
          .sort(([, a], [, b]) => (a > now() ? 0 : 1) - (b > now() ? 0 : 1) || (a > now() ? a - b : b - a))
          .map(([id]) => id);
        for (const id of wanted.slice(0, MAX_COUNTED_ASSIGNMENTS)) {
          const item = teaching.find((t) => t.assignmentId === id)!;
          const found = await deps.countTeaching(item, tenantId).catch(() => null);
          counted.set(id, { ...item, delivered: found?.delivered ?? null, enrolled: found?.enrolled ?? null });
        }
      }
      teaching = teaching.map((t) => counted.get(t.assignmentId) ?? t);
    }
    // The widgets' reading is made from exactly this load; a failed teaching read is not offered as «no deadlines».
    try { deps.loaded?.({ userId, tenantId, projects, submissions, ...(teachingRead ? { teaching } : {}) }); } catch (error) { log("widget note failed", error); }
    const cache = new Map<number, Moment[]>();
    return (offset: number) => {
      let found = cache.get(offset);
      if (!found) cache.set(offset, (found = [...liveMoments(projects, submissions, offset), ...teachMoments(teaching, offset)].sort((a, b) => a.dueMs - b.dueMs)));
      return found;
    };
  }

  /** What a wake does for one person. Never throws for a person with nothing registered. */
  async function reconcileUser(userId: string) {
    if (!deps.sender.configured() && !deps.fcm?.configured()) return;
    const reg = await registrationsFor(userId);
    if (!reg.activities.length && !reg.startTokens.length) return;
    const tenantId = String((reg.activities[0] ?? reg.startTokens[0]).data()?.tenantId || "");
    if (!tenantId) return;
    const offsetOf = (d: any) => cleanOffset(d.data()?.tzOffset);
    const momentsFor = await momentsOf(userId, tenantId, [...new Set([...reg.activities, ...reg.startTokens].map(offsetOf))]);
    let retryAt = 0;
    for (const doc of reg.activities) {
      const held = await pushToCard(doc, momentsFor(offsetOf(doc)));
      if (held && held.retryAt) retryAt = retryAt ? Math.min(retryAt, held.retryAt) : held.retryAt;
    }
    // Look again at who is registered: a card that just ended (its registration is gone) must not count as «has a card», or the
    // other kind of moment would wait for a wake nobody booked.
    const between = await registrationsFor(userId);
    const hadCard = reg.activities.some((d: any) => d.data()?.active);
    await startOnDevices(userId, between.startTokens, between.activities, momentsFor);
    const after = await registrationsFor(userId);
    const docs = [...after.startTokens, ...after.activities];
    // A kind is skipped only when every registered device has it switched off.
    const off = MOMENT_KINDS.filter((k) => docs.length > 0 && docs.every((d: any) => effectiveOff(d.data()).includes(k)));
    const wakes = nextWakes(momentsFor(cleanOffset((after.startTokens[0] ?? after.activities[0])?.data()?.tzOffset)), {
      hasStartToken: after.startTokens.length > 0, hasActivity: after.activities.some((d: any) => d.data()?.active), off,
    }, now());
    for (const wake of wakes) await bookWake(userId, wake);
    // The last card went and a phone that can be started again remains: one more look soon, in case a start was refused.
    if (hadCard && !after.activities.some((d: any) => d.data()?.active) && after.startTokens.length) await bookWake(userId, { at: Math.ceil((now() + 60_000) / 1000) * 1000, kind: "check" });
    if (retryAt) await bookWake(userId, { at: Math.ceil(retryAt / 1000) * 1000, kind: "check" });
  }

  /** The moment after which a started card is certainly gone (lingering «passed» card included). */
  const lingerSeconds = LIVE_LINGER_S;

  return {
    registerActivity, unregisterActivity, registerStartToken, removeStartToken, saveSettings, authorizeDevice,
    noteProjectChanged, reconcileUser, registrationsFor, bookWake, lingerSeconds,
  };
}

export type AcademicLive = ReturnType<typeof createAcademicLive>;
