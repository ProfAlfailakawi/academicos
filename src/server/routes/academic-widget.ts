// The Home Screen widgets' routes (apple/GlanceKit). Reading and withdrawing take only the widget's own key and sit before the
// session and App Check gates; getting a key needs the person's session and sits behind them.
import express from "express";
import rateLimit, { ipKeyGenerator } from "express-rate-limit";
import type { Express, Request, RequestHandler, Response } from "express";
import { liveClientKey } from "../live-trigger";
import { glanceBearer, glanceSha } from "../widget-glance";
import type { AcademicWidget } from "../academic-widget";
import type { AuthenticatedRequest } from "./types";

const WINDOW_MS = 10 * 60 * 1000;
const callerKey = (req: Request) => liveClientKey(String(req.socket?.remoteAddress || req.ip || ""), req.headers["x-forwarded-for"], (ip) => ipKeyGenerator(ip));
const small = express.json({ limit: "2kb" });

function run(res: Response, work: () => Promise<{ status: number; body?: object }>) {
  res.setHeader("Cache-Control", "no-store");
  void work()
    .then((a) => (a.body ? res.status(a.status).json(a.body) : res.status(a.status).end()))
    .catch((error) => {
      console.warn("[AcademicWidget] request failed:", error instanceof Error ? error.message : "unknown");
      res.status(503).end();
    });
}

export function registerAcademicWidgetKeyRoutes(app: Express, widget: AcademicWidget) {
  // No per-address limit: behind Hosting many phones share one, and junk from it must not use up theirs. Each key has its own
  // allowance; unknown keys are bounded in the widget itself (short «no such key» memory and a cap on lookups).
  const perKey = rateLimit({
    windowMs: 60 * 60 * 1000, max: 60, standardHeaders: true, legacyHeaders: false,
    keyGenerator: (req) => { const key = glanceBearer(req.headers.authorization); return key ? glanceSha(key) : callerKey(req as Request); },
  });
  const keyed: RequestHandler = (req, res, next) => (glanceBearer(req.headers.authorization) ? next() : void res.status(401).end());
  app.post("/api/widget/snapshot", keyed, perKey, small, (req, res) =>
    run(res, () => widget.snapshot(glanceBearer(req.headers.authorization), { known: req.body?.known, push: req.body?.push, fcm: req.body?.fcm })));
  app.post("/api/widget/revoke", keyed, perKey, small, (req, res) => run(res, () => widget.revoke(glanceBearer(req.headers.authorization))));
}

export function registerAcademicWidgetEnrollRoute(app: Express, widget: AcademicWidget, deps: { authenticate: RequestHandler; isDemo: (req: AuthenticatedRequest) => boolean }) {
  // Counted after the session, per person.
  const perUser = rateLimit({
    windowMs: WINDOW_MS, max: 30, standardHeaders: true, legacyHeaders: false,
    keyGenerator: (req) => (req as AuthenticatedRequest).actor?.userId || callerKey(req as Request),
  });
  app.post("/api/widget/enroll", deps.authenticate, perUser, (req: AuthenticatedRequest, res) => {
    const a = req.actor!;
    // A demo sandbox or an impersonation never gets a key.
    if (deps.isDemo(req) || a.impersonatorId) return void res.status(403).end();
    run(res, () => widget.enroll({ userId: a.userId, tenantId: a.tenantId, role: a.role, authTime: a.authTime }, req.body));
  });
}
