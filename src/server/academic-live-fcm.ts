import { timingSafeEqual } from "node:crypto";
import type { LiveState } from "./academic-live";

export type AcademicLiveFcmAction = "start" | "update" | "end";
export type AcademicLiveFcmData = Record<string, string>;
type Messaging = { send: (message: any) => Promise<string> };

const MOMENTS = new Set(["deadline", "teach"]);
const KINDS = new Set(["assignment", "project", "defense"]);
const bounded = (v: unknown, max: number) => String(Math.max(0, Math.min(max, Math.floor(Number(v) || 0))));

export function validAcademicFcmToken(value: unknown): value is string {
  return typeof value === "string" && value.length >= 80 && value.length <= 4096 && /^[A-Za-z0-9_:-]+$/.test(value);
}

/** Privacy allowlist for the wire payload: numeric due/counts and fixed enums only. */
export function academicLiveFcmData(action: AcademicLiveFcmAction, state: LiveState, key: unknown, deviceKeyHash: unknown, expiresAtMs: number, issuedAtMs: number): AcademicLiveFcmData | null {
  const liveKey = String(key || ""), binding = String(deviceKeyHash || "");
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(liveKey) || !/^[a-f0-9]{64}$/.test(binding)
      || !MOMENTS.has(state.moment) || !Number.isFinite(expiresAtMs) || !Number.isFinite(issuedAtMs) || issuedAtMs <= 0) return null;
  const data: AcademicLiveFcmData = {
    liveVersion: "1", liveAction: action, liveKind: "academic", liveKey, liveDeviceKeyHash: binding,
    liveMoment: state.moment, liveDueAt: String(Math.floor((state.due + 978307200) * 1000)),
    liveExpiresAt: String(Math.floor(expiresAtMs)), liveRevisionAt: String(Math.floor(issuedAtMs)), liveReceived: state.received ? "1" : "0",
    liveOthers: bounded(state.others, 1000), liveWaiting: bounded(state.waiting, 1000), liveArabic: state.arabic ? "1" : "0",
    liveDone: state.done === null ? "" : bounded(state.done, 100000), liveTotal: state.total === null ? "" : bounded(state.total, 100000),
    liveType: state.kind && KINDS.has(state.kind) ? state.kind : "",
  };
  return data;
}

export function academicFcmTokenMatches(stored: unknown, supplied: unknown): boolean {
  if (!validAcademicFcmToken(stored) || !validAcademicFcmToken(supplied)) return false;
  const a = Buffer.from(stored), b = Buffer.from(supplied);
  return a.length === b.length && timingSafeEqual(a, b);
}

export function createAcademicLiveFcmSender(options: { enabled: () => boolean; messaging: () => Messaging | null }) {
  return {
    configured: () => options.enabled() && Boolean(options.messaging()),
    async send(token: string, data: AcademicLiveFcmData, highPriority = true) {
      if (!options.enabled()) return { ok: false, skipped: true, reason: "FCM_DISABLED" };
      if (!validAcademicFcmToken(token)) return { ok: false, gone: true, reason: "FCM_TOKEN_INVALID" };
      const messaging = options.messaging();
      if (!messaging) return { ok: false, skipped: true, reason: "FCM_NOT_CONFIGURED" };
      try {
        await messaging.send({ token, data, android: { priority: highPriority ? "high" : "normal", ttl: 15 * 60 * 1000, collapseKey: "academic-live" } });
        return { ok: true };
      } catch (error: any) {
        const reason = String(error?.code || "FCM_SEND_FAILED");
        return { ok: false, gone: reason === "messaging/registration-token-not-registered" || reason === "messaging/invalid-registration-token", reason };
      }
    },
  };
}
