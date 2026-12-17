// بطاقة الموعد الحيّة (Live Activity): تسجيل رموز الجهاز، وإيقاظ الموزّع من Cloud Tasks.
// المنطق في ../academic-live-service؛ هنا المسارات وحدها.
import express from "express";
import rateLimit, { ipKeyGenerator } from "express-rate-limit";
import type { Express, NextFunction, Request, RequestHandler, Response } from "express";
import { OAuth2Client } from "google-auth-library";
import { liveClientKey, liveTriggerAuth, wakeQueue } from "../live-trigger";
import { LiveError, type AcademicLive } from "../academic-live-service";
import type { AuthenticatedRequest } from "./types";

const WINDOW_MS = 10 * 60 * 1000;
const callerKey = (req: Request) => liveClientKey(String(req.socket?.remoteAddress || req.ip || ""), req.headers["x-forwarded-for"], (ip) => ipKeyGenerator(ip));
const limiter = (max: number) => rateLimit({
  windowMs: WINDOW_MS, max, standardHeaders: true, legacyHeaders: false,
  // The unforgeable last public hop only: a caller-written X-Forwarded-For can never mint a fresh bucket.
  keyGenerator: (req) => callerKey(req as Request), message: { ok: false, error: "Too many requests" },
});

const failure = (error: unknown): { status: number; body: Record<string, unknown> } => {
  if (error instanceof LiveError) {
    if (error.code === "INVALID") return { status: 400, body: { ok: false, error: "Invalid registration" } };
    if (error.code === "FORBIDDEN") return { status: 403, body: { ok: false, error: "Not available" } };
    // The person already has every card allowed: asking again cannot succeed, so this is not a 429.
    if (error.code === "TOO_MANY") return { status: 409, body: { ok: false, error: "Too many registrations", code: "LIVE_ACTIVITY_CAP" } };
  }
  return { status: 503, body: { ok: false, error: "Live Activity unavailable" } };
};

const small = express.json({ limit: "8kb" });

type Deps = {
  live: AcademicLive;
  authenticate: RequestHandler;
  /** Demo sessions (a synthetic tenant) never register a device. */
  isDemo: (req: AuthenticatedRequest) => boolean;
  /** The wake-up signer's account and the hosts it may address: env LIVE_TRIGGER_SA / LIVE_EVENTS_HOSTS. */
  env?: () => Record<string, string | undefined>;
  /** Runs after the run's Live Activity pushes (the widgets' refresh), never before them. */
  after?: () => Promise<unknown>;
  verify?: (idToken: string) => Promise<any>;
};

/**
 * Called BEFORE the App Check gate and the global JSON parser (a Cloud Task or a phone with no page open carries no App
 * Check token): the wake-up (OIDC), unregister and remove-start (proof: the token itself), and register with a device key.
 */
export function registerAcademicLiveOpenRoutes(app: Express, deps: Deps) {
  const env = deps.env ?? (() => process.env);
  const verifier = deps.verify ? { verifyIdToken: async ({ idToken }: { idToken: string }) => ({ getPayload: () => deps.verify!(idToken) }) } : new OAuth2Client();
  // Applied to refused calls only: callers behind Hosting share an edge address, and a verified wake-up must never be counted.
  const refusedLimiter = limiter(60);
  const wakeAuth = liveTriggerAuth({
    serviceAccount: () => String(env().LIVE_TRIGGER_SA || ""),
    audienceHosts: () => String(env().LIVE_EVENTS_HOSTS || ""),
    verify: async (idToken) => (await (verifier as any).verifyIdToken({ idToken })).getPayload(),
    refused: (req, res, status) => refusedLimiter(req, res, () => res.status(status).end()),
  });

  const queue = wakeQueue({
    run: (userId) => deps.live.reconcileUser(userId),
    overflow: async (ids) => { for (const id of ids) await deps.live.bookWake(id, { at: Math.ceil((Date.now() + 60_000) / 1000) * 1000, kind: "check" }); },
  });

  // A Cloud Task posts {userId}. Only the run's owner stays on the line (Cloud Run has CPU while a request is open); a
  // call that finds a run in progress leaves its user for that run and answers at once.
  // A ceiling far above Cloud Tasks' own dispatch rate (the queue allows 1 per second): it bounds a flood, never the tasks.
  const wakeCeiling = rateLimit({ windowMs: 60_000, max: 300, standardHeaders: true, legacyHeaders: false, keyGenerator: (req) => callerKey(req as Request) });
  app.post("/api/academic-live/wake", wakeCeiling, wakeAuth, small, async (req, res) => {
    const userId = typeof req.body?.userId === "string" && req.body.userId.length <= 128 ? req.body.userId : "";
    if (!userId) return void res.status(204).end();
    try {
      await queue.wake([userId]);
      // Bounded, and after the cards: widget work never delays a Live Activity.
      if (deps.after) await Promise.race([deps.after().catch((error) => console.warn("[AcademicLive] after-wake work failed:", error)), new Promise((done) => setTimeout(done, 5000).unref())]);
      res.status(204).end();
    } catch (error) {
      console.warn("[AcademicLive] wake failed:", error);
      res.status(503).end(); // Cloud Tasks delivers again
    }
  });

  const open = limiter(1200);
  app.post("/api/academic-live/unregister", open, small, async (req, res) => {
    try {
      await deps.live.unregisterActivity({ activityId: req.body?.activityId, token: req.body?.token });
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });
  app.post("/api/academic-live/start-token/remove", open, small, async (req, res) => {
    try {
      await deps.live.removeStartToken({ deviceId: req.body?.deviceId, registrationId: req.body?.registrationId, token: req.body?.token, fcmToken: req.body?.fcmToken });
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });

  // The person's card choices (a kind off, quiet hours, the alert switch) from a phone whose page is not open: same proof.
  app.post("/api/academic-live/settings-device", open, small, async (req, res) => {
    try {
      const who = await deps.live.authorizeDevice(req.body?.deviceId, req.body?.deviceKey);
      if (!who) return void res.status(401).json({ ok: false, error: "Unknown device" });
      await deps.live.saveSettings(who, req.body);
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });

  // An activity token from a phone whose page is not open (a card the server started): proved by the device key.
  app.post("/api/academic-live/register-device", open, small, async (req, res) => {
    try {
      const who = await deps.live.authorizeDevice(req.body?.deviceId, req.body?.deviceKey);
      if (!who) return void res.status(401).json({ ok: false, error: "Unknown device" });
      await deps.live.registerActivity(who, req.body);
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });
}

/** After the gates, with the page's own session (a Firebase ID token). */
export function registerAcademicLiveSessionRoutes(app: Express, deps: Deps) {
  const guard = (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
    if (deps.isDemo(req)) return void res.status(403).json({ ok: false, error: "Not available in the demo" });
    next();
  };
  const limit = limiter(600);
  app.post("/api/academic-live/register", limit, deps.authenticate, guard as RequestHandler, async (req: AuthenticatedRequest, res) => {
    try {
      const a = req.actor!;
      await deps.live.registerActivity({ userId: a.userId, tenantId: a.tenantId }, req.body);
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });
  app.post("/api/academic-live/settings", limit, deps.authenticate, guard as RequestHandler, async (req: AuthenticatedRequest, res) => {
    try {
      const a = req.actor!;
      await deps.live.saveSettings({ userId: a.userId, tenantId: a.tenantId }, req.body);
      res.json({ ok: true });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });
  app.post("/api/academic-live/start-token", limit, deps.authenticate, guard as RequestHandler, async (req: AuthenticatedRequest, res) => {
    try {
      const a = req.actor!;
      const key = await deps.live.registerStartToken({ userId: a.userId, tenantId: a.tenantId }, req.body);
      res.json({ ok: true, ...key });
    } catch (error) {
      const f = failure(error);
      res.status(f.status).json(f.body);
    }
  });
}

