/**
 * The person's own choices about the Lock Screen cards (the calm charter's control centre), as the server needs them:
 * which card kinds are switched off, whether the one alert may speak, and quiet hours. Pure; the phone sends them with its
 * registrations and on every change (`quiet` «start-end» in minutes since local midnight or «off», `tz` in minutes east of
 * UTC, `alerts` «1»/«0», `off` a comma list of card kinds). Nothing here is a name, a place or a record.
 */
import { MOMENT_KINDS, isMomentKind, type MomentKind } from "./academic-live";

export type LiveCalm = {
  /** Quiet hours in minutes since local midnight (the window may wrap past midnight) and the phone's offset in minutes. */
  quiet?: { start: number; end: number; offset: number };
  /** false: the person turned the card alert off. */
  alerts?: boolean;
  /** Card kinds the person switched off or stopped. Never empty when present. */
  off?: MomentKind[];
};

/** True when the body carries any of the calm fields (an older app sends none, and must leave the stored choices alone). */
export const hasCalmFields = (body: Record<string, unknown> | null | undefined): boolean =>
  !!body && ["quiet", "tz", "alerts", "off"].some((key) => body[key] !== undefined);

/**
 * Anything that does not fit is ignored, which means «no choice»: never a crash, never a silenced alert by accident.
 * `quiet` empty or «off» clears the window.
 */
export function parseCalm(body: Record<string, unknown> | null | undefined): LiveCalm {
  const out: LiveCalm = {};
  if (!body) return out;
  const quiet = typeof body.quiet === "string" ? /^(\d{1,4})-(\d{1,4})$/.exec(body.quiet) : null;
  // null, '' and a missing value are no offset (Number() would turn them into 0, which is a real zone).
  const offset = (typeof body.tz === "string" && body.tz.trim() !== "") || typeof body.tz === "number" ? Number(body.tz) : NaN;
  if (quiet && Number(quiet[1]) < 1440 && Number(quiet[2]) < 1440 && Number(quiet[1]) !== Number(quiet[2])
    && Number.isInteger(offset) && Math.abs(offset) <= 14 * 60) out.quiet = { start: Number(quiet[1]), end: Number(quiet[2]), offset };
  if (body.alerts === "0" || body.alerts === false || body.alerts === 0) out.alerts = false;
  const off = typeof body.off === "string" ? body.off.split(",").map((x) => x.trim()).filter(isMomentKind) : [];
  const unique = MOMENT_KINDS.filter((kind) => off.includes(kind));
  if (unique.length) out.off = [...unique];
  return out;
}

/** A stored value read back: only what parses. */
export const calmFromStored = (value: unknown): LiveCalm | undefined => {
  if (!value || typeof value !== "object") return undefined;
  const v = value as any;
  const out: LiveCalm = {};
  const q = v.quiet;
  if (q && Number.isInteger(q.start) && Number.isInteger(q.end) && Number.isInteger(q.offset) && q.start >= 0 && q.start < 1440 && q.end >= 0 && q.end < 1440 && q.start !== q.end && Math.abs(q.offset) <= 840) out.quiet = { start: q.start, end: q.end, offset: q.offset };
  if (v.alerts === false) out.alerts = false;
  if (Array.isArray(v.off)) { const off = MOMENT_KINDS.filter((k) => v.off.includes(k)); if (off.length) out.off = [...off]; }
  return out.quiet || out.alerts === false || out.off ? out : undefined;
};

/** True inside the person's quiet hours (their local clock, from the offset they sent). */
export function inQuietHours(calm: LiveCalm | undefined, nowMs: number): boolean {
  const q = calm?.quiet;
  if (!q) return false;
  const minute = (((Math.floor(nowMs / 60_000) + q.offset) % 1440) + 1440) % 1440;
  return q.start < q.end ? minute >= q.start && minute < q.end : minute >= q.start || minute < q.end;
}

/** Sound at the decisive moment: not in quiet hours, and not switched off. (Words still light the card; only the sound goes.) */
export const soundAllowed = (calm: LiveCalm | undefined, nowMs: number) => calm?.alerts !== false && !inQuietHours(calm, nowMs);

/** True when the person switched this kind of card off or answered «stop» for it. */
export const kindOff = (calm: LiveCalm | undefined, kind: MomentKind) => !!calm?.off?.includes(kind);

/**
 * The stored shape: every key always present, so a merge-set replaces a choice the person took back instead of leaving the old
 * value behind (a Firestore merge keeps keys the new map does not mention).
 */
export const calmRecord = (calm: LiveCalm) => ({ quiet: calm.quiet ?? null, alerts: calm.alerts === false ? false : true, off: calm.off ?? [] });

/**
 * The kinds that must not become a card for this record (a start-token or card document). A record written by a build that
 * knows the instructor card carries `calm` (every such registration sends the calm keys); one without it is an older build whose
 * widget would draw an instructor's card as a countless student-style one, so the instructor kind is treated as off for it.
 */
export const effectiveOff = (record: any): MomentKind[] => {
  const known = !!record?.calm && typeof record.calm === "object";
  return known ? [...(calmFromStored(record.calm)?.off ?? [])] : ["teach"];
};
