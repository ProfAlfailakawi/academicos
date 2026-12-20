import React, { useEffect, useState } from "react";
import { Link } from "react-router";
import { BookOpenCheck, CalendarClock, CircleHelp, Search } from "lucide-react";
import { api } from "../lib/api";
import { useAuth } from "../contexts/AuthContext";
import { formatDate, useI18n } from "../lib/i18n";
import { PageHeader } from "../components/PageHeader";
import { Card, CardContent } from "../components/ui/card";
import { EmptyState } from "../components/EmptyState";
import { Skeleton } from "../components/ui/Skeleton";

type Overview = Awaited<ReturnType<typeof api.taOverview>>["courses"];

/** شاشة مساعد التدريس: المقررات التي أُسندت إليه وتكليفاتها ومواعيدها، قراءة فقط. */
export function TaHome() {
  const { t, locale } = useI18n();
  const { user } = useAuth();
  const [courses, setCourses] = useState<Overview | null>(null);
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    let live = true;
    api.taOverview().then((r) => live && setCourses(r.courses)).catch(() => { if (live) { setCourses([]); setFailed(true); } });
    return () => { live = false; };
  }, []);
  const name = user?.displayName?.replace(/\s*\([^)]*\)\s*/g, " ").trim() || "";
  return (
    <div className="ta-home duo-book space-y-6">
      <PageHeader eyebrow={t("rolehome.role.teaching_assistant")} title={`${t("rolehome.greeting")} ${name}`} description={t("ta.description")} />
      {courses === null ? (
        <Skeleton shape="panel" />
      ) : courses.length === 0 ? (
        <EmptyState title={failed ? t("ta.error") : t("ta.emptyTitle")} description={t("ta.emptyDescription")} />
      ) : (
        <div className="grid gap-4 md:grid-cols-2">
          {courses.map((c) => (
            <Card key={c.id}>
              <CardContent className="space-y-4">
                <div className="flex items-start gap-3">
                  <span className="h-11 w-11 shrink-0 rounded-2xl tone-tile grid place-items-center"><BookOpenCheck size={19} /></span>
                  <div className="min-w-0">
                    <div className="eyebrow">{c.code}{c.term ? ` · ${c.term}` : ""}</div>
                    <h2 className="section-title mt-1">{c.title}</h2>
                  </div>
                </div>
                {c.assignments.length === 0 ? (
                  <p className="body-copy">{t("ta.noAssignments")}</p>
                ) : (
                  <ul className="space-y-2">
                    {c.assignments.map((a) => (
                      <li key={a.id} className="flex items-center gap-3 rounded-xl border hairline bg-[var(--bg)] p-3">
                        <CalendarClock size={16} className="brand-text shrink-0" />
                        <span className="min-w-0 flex-1 truncate text-sm font-semibold">{a.title}</span>
                        <span className="text-meta muted whitespace-nowrap">{a.deadline ? formatDate(a.deadline, locale, { month: "short", day: "numeric" }) : t("ta.noDeadline")}</span>
                      </li>
                    ))}
                  </ul>
                )}
              </CardContent>
            </Card>
          ))}
        </div>
      )}
      <Card>
        <CardContent className="flex flex-col gap-3 sm:flex-row sm:items-center">
          <p className="body-copy flex-1">{t("ta.gradingNote")}</p>
          <div className="flex flex-wrap gap-2">
            <Link to="/app/search" className="focus-ring inline-flex min-h-11 items-center gap-2 rounded-xl soft-bg px-4 text-sm font-semibold"><Search size={15} />{t("rolehome.mission.search.title")}</Link>
            <Link to="/app/support" className="focus-ring inline-flex min-h-11 items-center gap-2 rounded-xl soft-bg px-4 text-sm font-semibold"><CircleHelp size={15} />{t("rolehome.mission.help.title")}</Link>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
