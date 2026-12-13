import React, { useEffect, useMemo, useState } from "react";
import {
  Archive,
  ArrowRight,
  Bell,
  CalendarClock,
  CheckCheck,
  CheckCircle2,
  Clock3,
  Filter,
  Settings2,
  ShieldAlert,
  Sparkles,
} from "lucide-react";
import { Link } from "react-router";
import { api } from "../lib/api";
import type {
  DashboardSummary,
  NotificationPreferences,
  NotificationRecord,
} from "../types";
import { PageHeader } from "../components/PageHeader";
import { Card, CardContent } from "../components/ui/card";
import { Button } from "../components/ui/button";
import { EmptyState } from "../components/EmptyState";
import { NativePushCard } from "../components/NativePushCard";
import { formatDateTime, useI18n } from "../lib/i18n";
import { localizedUiError } from "../lib/ui-error";
import { Skeleton } from "../components/ui/Skeleton";
import { useAuth } from "../contexts/AuthContext";

type Notice = {
  id: string;
  priority: "critical" | "important" | "normal";
  title: string;
  detail: string;
  date?: string;
  read?: boolean;
  persisted?: boolean;
  targetPath?: string;
  requiresAction?: boolean;
};
type View = "attention" | "unread" | "all";
const defaults: NotificationPreferences = {
  inApp: true,
  email: true,
  push: false,
  smsCriticalOnly: false,
  digest: "realtime",
  quietHours: { enabled: true, start: "22:00", end: "07:00" },
  timezone: Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC",
};

export function Notifications() {
  const { t, locale } = useI18n();
  const { user } = useAuth();
  const [data, setData] = useState<DashboardSummary | null>(null),
    [persisted, setPersisted] = useState<NotificationRecord[]>([]),
    [prefs, setPrefs] = useState<NotificationPreferences>(defaults),
    [loading, setLoading] = useState(true),
    [view, setView] = useState<View>("attention"),
    [busy, setBusy] = useState(""),
    [error, setError] = useState("");
  const load = async () => {
    setLoading(true);
    setError("");
    try {
      const [d, n, p] = await Promise.all([
        api.dashboard(user?.id),
        api.notifications(),
        api.notificationPreferences(),
      ]);
      setData(d.summary);
      setPersisted(n.notifications);
      setPrefs(p.preferences);
    } catch (e) {
      console.error(e);
      setError(localizedUiError(e, t));
    } finally {
      setLoading(false);
    }
  };
  useEffect(() => {
    load();
  }, []);
  const notices = useMemo<Notice[]>(() => {
    const now = Date.now();
    const out: Notice[] = persisted.map((n) => ({
      id: n.id,
      priority: n.priority,
      title: n.title,
      detail: n.body,
      date: n.createdAt,
      read: Boolean(n.readAt),
      persisted: true,
      targetPath: n.targetPath,
      requiresAction: n.requiresAction,
    }));
    if (data) {
      for (const risk of data.risks)
        out.push({
          id: `risk-${risk.projectId}-${risk.message}`,
          priority: "important",
          title: risk.projectTitle,
          detail: risk.message,
          targetPath: `/app/project/${risk.projectId}`,
          requiresAction: true,
        });
      for (const item of data.upcoming) {
        const delta = new Date(item.date).getTime() - now,
          days = Math.ceil(delta / 86400000);
        out.push({
          id: `deadline-${item.id}`,
          priority: days <= 2 ? "critical" : days <= 7 ? "important" : "normal",
          title: item.title,
          detail:
            days <= 0
              ? t("notif.dueTodayOrLate")
              : `${days} ${t("notif.daysRemaining")}`,
          date: item.date,
          targetPath: item.projectId
            ? `/app/project/${item.projectId}`
            : undefined,
          requiresAction: days <= 7,
        });
      }
    }
    const rank = { critical: 0, important: 1, normal: 2 };
    return out.sort(
      (a, b) =>
        rank[a.priority] - rank[b.priority] ||
        (b.date || "").localeCompare(a.date || ""),
    );
  }, [data, persisted]);
  const visible = notices.filter((n) =>
      view === "all"
        ? true
        : view === "unread"
          ? !n.read
          : n.priority !== "normal" || n.requiresAction,
    ),
    unread = notices.filter((n) => !n.read).length,
    attention = notices.filter(
      (n) => n.priority !== "normal" || n.requiresAction,
    ).length;
  async function state(n: Notice, action: "read" | "snooze" | "archive") {
    if (!n.persisted) return;
    setBusy(`${n.id}:${action}`);
    try {
      if (action === "read") await api.readNotification(n.id);
      else
        await api.updateNotificationState(
          n.id,
          action === "archive"
            ? { archive: true }
            : {
                snoozedUntil: new Date(Date.now() + 24 * 3600000).toISOString(),
              },
        );
      setPersisted((v) =>
        action === "archive" || action === "snooze"
          ? v.filter((x) => x.id !== n.id)
          : v.map((x) =>
              x.id === n.id ? { ...x, readAt: new Date().toISOString() } : x,
            ),
      );
    } catch (e) {
      console.error(e);
      setError(localizedUiError(e, t));
    } finally {
      setBusy("");
    }
  }
  async function readAll() {
    setBusy("all");
    try {
      await api.readAllNotifications();
      setPersisted((v) =>
        v.map((x) => ({ ...x, readAt: x.readAt || new Date().toISOString() })),
      );
    } catch (e) {
      console.error(e);
      setError(localizedUiError(e, t));
    } finally {
      setBusy("");
    }
  }
  async function savePrefs(patch: Partial<NotificationPreferences>) {
    const optimistic = {
      ...prefs,
      ...patch,
      quietHours: { ...prefs.quietHours, ...(patch.quietHours || {}) },
    };
    setPrefs(optimistic);
    try {
      const r = await api.updateNotificationPreferences(patch);
      setPrefs(r.preferences);
    } catch {
      setPrefs(prefs);
    }
  }
  return (
    <div className="duo-book notif-book space-y-7">
      <PageHeader
        eyebrow={t("notif.eyebrow")}
        title={t("notif.title")}
        description={t("notif.description")}
        action={
          <Button
            variant="outline"
            onClick={readAll}
            disabled={!unread || busy === "all"}
          >
            <CheckCheck size={16} />
            {t("notif.readAll")}
          </Button>
        }
      />
      <Card>
        <CardContent className="notif-rings grid grid-cols-3 gap-2 text-center">
          {[
            [ShieldAlert, t("notif.needsDecision"), attention, "critical"],
            [Bell, t("notif.unread"), unread, "brand"],
            [
              CheckCircle2,
              t("notif.calmNow"),
              Math.max(0, notices.length - attention),
              "ok",
            ],
          ].map(([I, label, value, tone]: any) => {
            const total = Math.max(1, notices.length),
              frac = Math.min(1, value / total),
              R = 19,
              C = 2 * Math.PI * R;
            return (
              <div key={label} className="flex flex-col items-center gap-1.5">
                <span
                  className={`relative h-12 w-12 grid place-items-center ${tone === "critical" ? "text-danger" : tone === "ok" ? "text-success" : "brand-text"}`}
                >
                  <svg
                    viewBox="0 0 48 48"
                    className="absolute inset-0 -rotate-90"
                    aria-hidden="true"
                  >
                    <circle
                      cx="24"
                      cy="24"
                      r={R}
                      fill="none"
                      stroke="currentColor"
                      strokeOpacity=".16"
                      strokeWidth="3"
                    />
                    <circle
                      cx="24"
                      cy="24"
                      r={R}
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="3"
                      strokeLinecap={frac > 0 ? "round" : "butt"}
                      strokeDasharray={`${C * frac} ${C}`}
                    />
                  </svg>
                  <span className="relative text-base font-semibold text-[var(--ink)]">
                    {value}
                  </span>
                </span>
                <span className="text-xs muted flex items-center gap-1">
                  <I size={13} aria-hidden="true" />
                  {label}
                </span>
              </div>
            );
          })}
        </CardContent>
      </Card>
      <div className="duo-unwrap grid xl:grid-cols-[1fr_310px] gap-5">
        <section>
          <div
            className="flex items-center gap-2 mb-3"
            aria-label={t("notif.filterAria")}
          >
            {(
              [
                {
                  id: "attention",
                  label: t("notif.tabDecisions"),
                  count: attention,
                },
                { id: "unread", label: t("notif.tabUnread"), count: unread },
                { id: "all", label: t("notif.tabAll"), count: notices.length },
              ] as const
            ).map((x) => (
              <button
                key={x.id}
                onClick={() => setView(x.id)}
                aria-pressed={view === x.id}
                className={`focus-ring min-h-11 min-w-0 flex-1 sm:flex-none justify-center whitespace-nowrap rounded-xl px-1.5 sm:px-3.5 text-xs font-semibold border hairline inline-flex items-center gap-1.5 sm:gap-2 ${view === x.id ? "brand-soft-bg brand-text" : ""}`}
              >
                <span className="hidden sm:inline-flex">
                  {x.id === "attention" ? (
                    <Sparkles size={14} />
                  ) : (
                    <Filter size={14} />
                  )}
                </span>
                {x.label}
                <span className="rounded-full soft-bg px-1.5 sm:px-2 py-0.5">
                  {x.count}
                </span>
              </button>
            ))}
          </div>
          {loading ? (
            <div className="grid gap-3">
              {[1, 2, 3].map((x) => (
                <Skeleton key={x} shape="card" />
              ))}
            </div>
          ) : error ? (
            <div
              role="alert"
              className="panel-flat rounded-2xl p-6 text-center"
            >
              <p className="body-copy text-danger">{error}</p>
              <Button variant="outline" className="mt-3" onClick={load}>
                {t("ui.retry")}
              </Button>
            </div>
          ) : visible.length ? (
            <div className="grid gap-3">
              {visible.map((n) => (
                <Card key={n.id} className={n.read ? "opacity-70" : ""}>
                  <CardContent className="flex flex-row gap-3 sm:gap-4">
                    <span
                      className={`h-11 w-11 rounded-xl grid place-items-center shrink-0 ${n.priority === "critical" ? "bg-danger/10 text-danger" : n.priority === "important" ? "bg-warning/10 text-warning" : "brand-soft-bg brand-text"}`}
                    >
                      {n.priority === "critical" ? (
                        <ShieldAlert size={18} />
                      ) : n.date ? (
                        <CalendarClock size={18} />
                      ) : (
                        <Bell size={18} />
                      )}
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <h2 className="text-sm font-semibold">{n.title}</h2>
                        <span className="eyebrow">
                          {n.priority === "critical"
                            ? t("notif.critical")
                            : n.priority === "important"
                              ? t("notif.important")
                              : t("notif.normal")}
                        </span>
                        {n.read && (
                          <span className="text-meta muted">
                            {t("notif.read")}
                          </span>
                        )}
                      </div>
                      <p className="body-copy mt-1">{n.detail}</p>
                      {n.date && (
                        <time
                          className="text-meta muted mt-2 block"
                          dateTime={n.date}
                        >
                          {formatDateTime(n.date, locale, {
                            dateStyle: "medium",
                            timeStyle: "short",
                          })}
                        </time>
                      )}
                      <div className="flex flex-wrap gap-2 mt-3">
                        {n.targetPath && (
                          <Link
                            to={n.targetPath}
                            className="focus-ring min-h-11 rounded-xl brand-soft-bg brand-text px-3 inline-flex items-center gap-2 text-xs font-semibold"
                          >
                            {t("notif.openAction")}
                            <ArrowRight
                              size={14}
                              className="directional-icon"
                            />
                          </Link>
                        )}
                        {n.persisted && !n.read && (
                          <button
                            disabled={busy.startsWith(n.id)}
                            onClick={() => state(n, "read")}
                            className="focus-ring min-h-11 rounded-xl border hairline px-3 text-xs font-semibold"
                          >
                            <CheckCheck size={14} className="inline me-1" />
                            {t("notif.markRead")}
                          </button>
                        )}
                        {n.persisted && (
                          <button
                            disabled={busy.startsWith(n.id)}
                            onClick={() => state(n, "snooze")}
                            className="focus-ring min-h-11 rounded-xl border hairline px-3 text-xs font-semibold"
                          >
                            <Clock3 size={14} className="inline me-1" />
                            {t("notif.tomorrow")}
                          </button>
                        )}
                        {n.persisted && (
                          <button
                            disabled={busy.startsWith(n.id)}
                            onClick={() => state(n, "archive")}
                            aria-label={`${t("notif.archive")} ${n.title}`}
                            className="focus-ring min-h-11 min-w-11 rounded-xl border hairline px-3 text-xs"
                          >
                            <Archive size={14} />
                          </button>
                        )}
                      </div>
                    </div>
                  </CardContent>
                </Card>
              ))}
            </div>
          ) : (
            <EmptyState scene="notifications"
              icon={CheckCircle2}
              title={t("notif.emptyTitle")}
              description={t("notif.emptyDesc")}
            />
          )}
        </section>
        <aside className="duo-aside">
          <NativePushCard onEnabled={() => setPrefs((p) => ({ ...p, push: true }))} />
          <Card>
            <CardContent>
              <details className="notif-prefs">
                <summary className="focus-ring flex min-h-11 cursor-pointer items-center gap-2">
                  <Settings2 size={17} className="brand-text" />
                  <h2 className="section-title">{t("notif.rhythmTitle")}</h2>
                </summary>
                <p className="body-copy mt-2">{t("notif.rhythmDesc")}</p>
                <div className="mt-5 space-y-3">
                  {(
                    [
                      ["email", t("notif.channelEmail")],
                      ["push", t("notif.channelPush")],
                      ["smsCriticalOnly", t("notif.channelSmsCritical")],
                    ] as const
                  ).map(([key, label]) => (
                    <label
                      key={key}
                      className="min-h-11 flex items-center justify-between gap-3 rounded-xl border hairline px-3 text-xs font-semibold"
                    >
                      <span>{label}</span>
                      <input
                        type="checkbox"
                        checked={Boolean(prefs[key])}
                        onChange={(e) => savePrefs({ [key]: e.target.checked })}
                        className="h-5 w-5 accent-[var(--brand)]"
                      />
                    </label>
                  ))}
                  <label className="block">
                    <span className="text-xs font-semibold">
                      {t("notif.digest")}
                    </span>
                    <select
                      className="field mt-1.5"
                      value={prefs.digest}
                      onChange={(e) =>
                        savePrefs({
                          digest: e.target
                            .value as NotificationPreferences["digest"],
                        })
                      }
                    >
                      <option value="realtime">
                        {t("notif.digestRealtime")}
                      </option>
                      <option value="daily">{t("notif.digestDaily")}</option>
                      <option value="weekly">{t("notif.digestWeekly")}</option>
                    </select>
                  </label>
                  <label className="min-h-11 flex items-center justify-between gap-3 rounded-xl border hairline px-3 text-xs font-semibold">
                    <span>
                      {t("notif.quietHours")} {prefs.quietHours.start}–
                      {prefs.quietHours.end}
                    </span>
                    <input
                      type="checkbox"
                      checked={prefs.quietHours.enabled}
                      onChange={(e) =>
                        savePrefs({
                          quietHours: {
                            ...prefs.quietHours,
                            enabled: e.target.checked,
                          },
                        })
                      }
                      className="h-5 w-5 accent-[var(--brand)]"
                    />
                  </label>
                </div>
              </details>
            </CardContent>
          </Card>
        </aside>
      </div>
    </div>
  );
}
