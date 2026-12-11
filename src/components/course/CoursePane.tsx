import React, { useEffect, useState } from "react";
import { Link } from "react-router";
import { ArrowRight, ClipboardPlus, Link2 } from "lucide-react";
import { api } from "../../lib/api";
import type { CourseAssignmentRecord, CourseRecord } from "../../types";
import { Button } from "../ui/button";
import { AcademicLoader } from "../ui/AcademicLoader";
import { formatDateTime, useI18n } from "../../lib/i18n";
import { localizedUiError } from "../../lib/ui-error";

/** «كتاب مفتوح» (iPhone Duo): تكليفات المقرر المختار بجانب القائمة، بلا مغادرة الصفحة. بيانات الخادم نفسها التي تعرضها صفحة المقرر. */
/** `inline`: تحت بطاقة المقرر نفسها (شاشة ضيقة)، فلا يتكرر اسمه ولا أزرارها. */
export function CoursePane({ course, onStudentLink, inline = false }: { course: CourseRecord; onStudentLink: () => void; inline?: boolean }) {
  const { t, locale } = useI18n();
  const [loaded, setLoaded] = useState<{ id: string; list?: CourseAssignmentRecord[]; error?: string } | null>(null);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    let live = true;
    api.course(course.id)
      .then((r) => { if (live) setLoaded({ id: course.id, list: r.assignments }); })
      .catch((error) => { if (live) setLoaded({ id: course.id, error: localizedUiError(error, t, "prof2.courseError") }); });
    return () => { live = false; };
  }, [course.id, attempt]);
  const current = loaded?.id === course.id ? loaded : null;

  return (
    <section key={course.id} className="course-pane rounded-2xl border hairline bg-[var(--panel)] p-4" aria-label={`${course.code} · ${course.title}`}>
      {!inline && <>
      <div className="eyebrow"><bdi>{course.code}</bdi>{` · L${course.aiPolicy.level} · `}{course.term || t("prof2.termUnknown")}</div>
      <h2 className="section-title mt-1 break-words" dir="auto">{course.title}</h2>
      <p className="text-meta muted leading-6 mt-2" dir="auto">{course.aiPolicy.summary}</p>
      <div className="flex flex-wrap gap-2 mt-3">
        <Button asChild size="sm"><Link to={`/app/course/${course.id}?new=assignment`}><ClipboardPlus size={14} />{t("prof2.newAssignment")}</Link></Button>
        <Button variant="outline" size="sm" onClick={onStudentLink}><Link2 size={14} />{t("prof2.studentLink")}</Button>
        <Button asChild variant="ghost" size="sm"><Link to={`/app/course/${course.id}`}>{t("pw.open")}<ArrowRight size={14} className="directional-icon" /></Link></Button>
      </div>
      </>}
      <div className={inline ? "" : "mt-4 border-t hairline pt-3"} aria-live="polite">
        <h3 className="text-xs font-bold">{t("ui.assignments")}{current?.list ? <span className="mono-number muted ms-2">{current.list.length}</span> : null}</h3>
        {!current ? (
          <div className="py-8 grid place-items-center"><AcademicLoader size={32} label={t("app.loading")} /></div>
        ) : current.error ? (
          <div className="mt-3 text-xs text-danger" role="alert">{current.error} <button type="button" className="focus-ring underline min-h-11 px-2" onClick={() => { setLoaded(null); setAttempt((n) => n + 1); }}>{t("ui.retry")}</button></div>
        ) : current.list!.length ? (
          <ul className="mt-2 space-y-2">
            {current.list!.map((a) => (
              <li key={a.id}>
                <Link to={`/app/course/${course.id}/assignment/${a.id}/submissions`} aria-label={`${a.title} · ${t("course.submissions")}`} className="focus-ring block rounded-xl border hairline p-3 hover:bg-[var(--panel-2)]">
                  <strong className="block text-sm break-words" dir="auto">{a.title}</strong>
                  <span className="flex flex-wrap items-center gap-x-2 gap-y-1 mt-1 text-meta muted">
                    <span className={`rounded-full px-2 py-0.5 font-semibold ${a.status === "published" ? "brand-soft-bg" : "soft-bg"}`}>{t(a.status === "published" ? "course.published" : a.status === "archived" ? "course.archived" : "course.draft")}</span>
                    {a.deadline && <span>{formatDateTime(a.deadline, locale, { dateStyle: "medium" })}</span>}
                    <span className="ms-auto font-semibold brand-text">{t("course.submissions")}</span>
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        ) : (
          <div className="mt-3 rounded-xl border border-dashed hairline p-5 text-center">
            <strong className="block text-sm">{t("course.noAssignmentsYet")}</strong>
            <p className="text-xs muted mt-2 leading-6">{t("course.noAssignmentsHint")}</p>
          </div>
        )}
      </div>
    </section>
  );
}
