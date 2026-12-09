import React, { useEffect, useState } from "react";
import {
  ArrowLeft,
  CheckCircle2,
  ClipboardCheck,
  Clock3,
  RotateCcw,
  Send,
  ShieldCheck,
  Inbox,
  Lock,
  PenLine,
} from "lucide-react";
import { DnaRing, DnaStepper, type DnaStepState } from "../components/dna/DnaKit";
import { useDnaStepStateText } from "../components/dna/useDnaStepStateText";
import { Link, useParams } from "react-router";
import { api } from "../lib/api";
import type {
  CourseAssignmentRecord,
  CourseRecord,
  CourseSubmissionRecord,
} from "../types";
import { Button } from "../components/ui/button";
import { Card, CardContent } from "../components/ui/card";
import { formatDateTime, useI18n } from "../lib/i18n";
import { InlineLoader, AcademicLoader } from "../components/ui/AcademicLoader";
import { hapticError, hapticSuccess } from "../lib/nativeHaptics";

type GradeDraft = {
  rubricGrades: Array<{
    rubricId: string;
    awardedPoints: number;
    feedback: string;
  }>;
  feedback: string;
  returnedReason: string;
};
export function AssignmentSubmissions() {
  const { t, locale } = useI18n();
  const { courseId = "", assignmentId = "" } = useParams();
  const [course, setCourse] = useState<CourseRecord | null>(null),
    [assignment, setAssignment] = useState<CourseAssignmentRecord | null>(null),
    [submissions, setSubmissions] = useState<CourseSubmissionRecord[]>([]),
    [selected, setSelected] = useState(""),
    [draft, setDraft] = useState<GradeDraft | null>(null),
    [loading, setLoading] = useState(true),
    [busy, setBusy] = useState(""),
    [error, setError] = useState("");
  function load() {
    setLoading(true);
    api
      .assignmentSubmissions(courseId, assignmentId)
      .then((r) => {
        setCourse(r.course);
        setAssignment(r.assignment);
        setSubmissions(r.submissions);
        if (r.submissions[0]) open(r.submissions[0], r.assignment);
      })
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false));
  }
  useEffect(load, [courseId, assignmentId]);
  function open(item: CourseSubmissionRecord, a = assignment) {
    setSelected(item.id);
    setDraft({
      rubricGrades: (a?.rubric || []).map((row) => {
        const old = item.rubricGrades.find((x) => x.rubricId === row.id);
        return {
          rubricId: row.id,
          awardedPoints: old?.awardedPoints || 0,
          feedback: old?.feedback || "",
        };
      }),
      feedback: item.feedback || "",
      returnedReason: item.returnedReason || "",
    });
  }
  async function save(status: "returned" | "grading" | "graded" | "released") {
    if (!draft || !assignment) return;
    setBusy(status);
    setError("");
    try {
      const result = await api.gradeSubmission(
        courseId,
        assignmentId,
        selected,
        {
          status,
          rubricGrades: status === "returned" ? undefined : draft.rubricGrades,
          feedback: draft.feedback,
          returnedReason: draft.returnedReason,
        },
      );
      setSubmissions((v) =>
        v.map((x) => (x.id === result.submission.id ? result.submission : x)),
      );
      hapticSuccess();
      open(result.submission, assignment);
    } catch (e: any) {
      hapticError();
      setError(e.message);
    } finally {
      setBusy("");
    }
  }
  if (loading)
    return (
      <div className="min-h-64 grid place-items-center">
        <AcademicLoader size={40} label={t("app.loading")}/>
      </div>
    );
  if (!course || !assignment)
    return (
      <Card>
        <CardContent>
          <h1 className="section-title">{t("subm.cannotOpen")}</h1>
          <p className="body-copy mt-2">{error || t("subm.assignmentNotFound")}</p>
        </CardContent>
      </Card>
    );
  const current = submissions.find((x) => x.id === selected),
    releasedCount = submissions.filter((x) => x.status === "released").length,
    pending = submissions.filter(
      (x) => !["released", "returned"].includes(x.status),
    ).length,
    immutable = current?.status === "released";
  return (
    <div className="duo-book space-y-5" data-motion="off">
      <header className="panel-flat rounded-2xl p-5 md:p-6">
        <Link
          to={`/app/course/${course.id}`}
          className="focus-ring inline-flex items-center gap-2 text-xs muted"
        >
          <ArrowLeft size={15} className="directional-icon" />
          {course.code}
        </Link>
        <div className="eyebrow brand-text mt-4">{t("ui.submissionGradingDesk")}</div>
        <h1 className="text-3xl font-semibold tracking-[-.04em] mt-1">
          {assignment.title}
        </h1>
        <p className="body-copy mt-2">
          {t("subm.headerDesc")}
        </p>
        <div className="grid grid-cols-3 gap-3 mt-5">
          <Mini label={t("subm.miniSubmissions")} value={submissions.length} />
          <Mini label={t("subm.miniPending")} value={pending} />
          <Mini label={t("subm.miniReleased")} value={releasedCount} />
        </div>
      </header>
      {error && (
        <div
          role="alert"
          className="rounded-xl bg-danger/8 border border-danger/20 p-3 text-sm text-danger"
        >
          {error}
        </div>
      )}
      <div className="duo-unwrap grid xl:grid-cols-[360px_1fr] gap-5 items-start">
        <Card>
          <CardContent>
            <div className="flex items-center gap-2">
              <ClipboardCheck size={17} className="brand-text" />
              <h2 className="section-title">{t("subm.receiveQueue")}</h2>
            </div>
            <div className="mt-4 space-y-2">
              {submissions.map((item) => (
                <button
                  key={item.id}
                  onClick={() => open(item)}
                  className={`focus-ring w-full text-start rounded-xl border p-3 ${selected === item.id ? "border-[var(--brand)] brand-soft-bg" : "hairline bg-[var(--bg)]"}`}
                >
                  <div className="flex items-center justify-between gap-3">
                    <span className="min-w-0 text-sm font-semibold [overflow-wrap:anywhere]">
                      {item.studentName}
                    </span>
                    <Status status={item.status} />
                  </div>
                  <div className="text-meta muted mt-2">
                    {t("subm.attempt")} {item.attempt} ·{" "}
                    {formatDateTime(item.submittedAt, locale)}
                  </div>
                  <div
                    dir="ltr"
                    className="text-meta font-mono muted mt-1 truncate keep-truncate"
                  >
                    {item.receiptHash}
                  </div>
                </button>
              ))}
              {!submissions.length && (
                <div className="py-12 text-center">
                  <Clock3 size={22} className="mx-auto muted" />
                  <p className="body-copy mt-3">{t("subm.noSubmissions")}</p>
                </div>
              )}
            </div>
          </CardContent>
        </Card>
        <Card className="duo-aside">
          <CardContent>
            {current && draft ? (
              <>
                <div className="flex flex-col md:flex-row md:items-start justify-between gap-4">
                  <div>
                    <div className="eyebrow">{t("ui.gradeWithEvidence")}</div>
                    <h2 className="section-title mt-1">
                      {current.studentName}
                    </h2>
                    <p className="text-meta muted mt-2">
                      {t("ui.revision")} {current.projectRevision} · {t("ui.audit")}{" "}
                      {current.audit.score ?? 0}% · {t("ui.evidence")}{" "}
                      {current.audit.evidenceCoverage ?? 0}%
                    </p>
                  </div>
                  {current.totalScore === undefined ? (
                    <div className="rounded-xl bg-[var(--panel-2)] muted px-3 py-2 text-xs font-semibold">
                      {t("subm.gradeNotLocked")}
                    </div>
                  ) : (
                    <DnaRing
                      value={current.totalScore}
                      max={current.maxScore}
                      size={64}
                      stroke={5}
                      label={
                        `${current.totalScore}/${current.maxScore}`.length > 7 ? (
                          <span className="mono-number text-xs font-bold leading-tight" dir="ltr">{current.totalScore}<br />{`/${current.maxScore}`}</span>
                        ) : (
                          <span className="mono-number text-xs font-bold" dir="ltr">{`${current.totalScore}/${current.maxScore}`}</span>
                        )
                      }
                      ariaLabel={`${current.totalScore}/${current.maxScore}`}
                    />
                  )}
                </div>
                <GradingSteps id={current.id} status={current.status} />
                {immutable && (
                  <div
                    role="status"
                    className="mt-4 rounded-xl brand-soft-bg p-3 text-xs font-semibold"
                  >
                    {t("subm.releasedLocked")}
                  </div>
                )}
                <div className="mt-5 space-y-3">
                  {assignment.rubric.map((row, index) => (
                    <section
                      key={row.id}
                      className="rounded-2xl border hairline p-4"
                    >
                      <div className="grid md:grid-cols-[1fr_120px] gap-4">
                        <div>
                          <h3 className="text-sm font-semibold">{row.title}</h3>
                          <p className="text-xs muted leading-6 mt-1">
                            {row.description || t("subm.noDescription")}
                          </p>
                        </div>
                        <label className="block">
                          <span className="text-meta muted">
                            {t("subm.scoreOf")} {row.weighting}
                          </span>
                          <input
                            disabled={immutable}
                            aria-label={`${t("subm.scoreAria")} ${row.title}`}
                            type="number"
                            min="0"
                            max={row.weighting}
                            step="0.25"
                            className="field mt-1"
                            value={
                              draft.rubricGrades[index]?.awardedPoints ?? 0
                            }
                            onChange={(e) =>
                              setDraft({
                                ...draft,
                                rubricGrades: draft.rubricGrades.map((x, i) =>
                                  i === index
                                    ? {
                                        ...x,
                                        awardedPoints: Number(e.target.value),
                                      }
                                    : x,
                                ),
                              })
                            }
                          />
                        </label>
                      </div>
                      <label className="block mt-3">
                        <span className="text-meta muted">
                          {t("subm.criterionFeedback")}
                        </span>
                        <textarea
                          disabled={immutable}
                          className="field mt-1 min-h-20"
                          value={draft.rubricGrades[index]?.feedback || ""}
                          onChange={(e) =>
                            setDraft({
                              ...draft,
                              rubricGrades: draft.rubricGrades.map((x, i) =>
                                i === index
                                  ? { ...x, feedback: e.target.value }
                                  : x,
                              ),
                            })
                          }
                        />
                      </label>
                    </section>
                  ))}
                </div>
                <label className="block mt-4">
                  <span className="text-meta font-semibold muted">
                    {t("subm.generalFeedback")}
                  </span>
                  <textarea
                    disabled={immutable}
                    className="field mt-1 min-h-24"
                    value={draft.feedback}
                    onChange={(e) =>
                      setDraft({ ...draft, feedback: e.target.value })
                    }
                  />
                </label>
                <label className="block mt-3">
                  <span className="text-meta font-semibold muted">
                    {t("subm.returnReason")}
                  </span>
                  <textarea
                    disabled={immutable}
                    className="field mt-1 min-h-20"
                    value={draft.returnedReason}
                    onChange={(e) =>
                      setDraft({ ...draft, returnedReason: e.target.value })
                    }
                  />
                </label>
                <div className="mt-5 flex flex-wrap gap-2">
                  <Button
                    variant="outline"
                    onClick={() => save("returned")}
                    disabled={
                      immutable || Boolean(busy) || !draft.returnedReason.trim()
                    }
                  >
                    {busy === "returned" ? (
                      <InlineLoader size={15}/>
                    ) : (
                      <RotateCcw size={15} />
                    )}
                    {t("subm.returnToStudent")}
                  </Button>
                  <Button
                    variant="outline"
                    onClick={() => save("grading")}
                    disabled={immutable || Boolean(busy)}
                  >
                    {busy === "grading" ? (
                      <InlineLoader size={15}/>
                    ) : (
                      <ShieldCheck size={15} />
                    )}
                    {t("subm.saveAsGrading")}
                  </Button>
                  <Button
                    variant="outline"
                    onClick={() => save("graded")}
                    disabled={immutable || Boolean(busy)}
                  >
                    {busy === "graded" ? (
                      <InlineLoader size={15}/>
                    ) : (
                      <CheckCircle2 size={15} />
                    )}
                    {t("subm.internalClose")}
                  </Button>
                  <Button
                    onClick={() => save("released")}
                    disabled={immutable || Boolean(busy)}
                  >
                    {busy === "released" ? (
                      <InlineLoader size={15}/>
                    ) : (
                      <Send size={15} />
                    )}
                    {t("subm.releaseGrade")}
                  </Button>
                </div>
              </>
            ) : (
              <div className="min-h-80 grid place-items-center text-center">
                <div>
                  <ClipboardCheck size={26} className="mx-auto muted" />
                  <h2 className="section-title mt-4">{t("subm.selectSubmission")}</h2>
                  <p className="body-copy mt-2">
                    {t("subm.selectHint")}
                  </p>
                </div>
              </div>
            )}
          </CardContent>
        </Card>
      </div>
    </div>
  );
}
function Status({ status }: { status: CourseSubmissionRecord["status"] }) {
  const { t } = useI18n();
  const labels = {
    submitted: t("subm.statusSubmitted"),
    returned: t("subm.statusReturned"),
    grading: t("subm.statusGrading"),
    graded: t("subm.statusGraded"),
    released: t("subm.statusReleased"),
  };
  return (
    <span className="subm-status inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-full bg-[var(--panel-2)] px-2 py-1 text-meta font-semibold" data-status={status}>
      <span className="subm-status__dot" aria-hidden="true" />
      {labels[status]}
    </span>
  );
}
function GradingSteps({ id, status }: { id: string; status: CourseSubmissionRecord["status"] }) {
  const { t } = useI18n();
  const stateText = useDnaStepStateText();
  const order = ["submitted", "grading", "graded", "released"] as const;
  const at = status === "returned" ? 1 : order.indexOf(status);
  const steps = [
    { key: "submitted", label: t("subm.statusSubmitted"), icon: <Inbox size={15} /> },
    { key: "grading", label: status === "returned" ? t("subm.statusReturned") : t("subm.statusGrading"), icon: status === "returned" ? <RotateCcw size={15} /> : <PenLine size={15} /> },
    { key: "graded", label: t("subm.statusGraded"), icon: <Lock size={15} /> },
    { key: "released", label: t("subm.statusReleased"), icon: <Send size={15} /> },
  ].map((step, index) => ({
    ...step,
    icon: index < at || (status === "released" && index === at) ? undefined : step.icon,
    introIcon: step.icon,
    state: (status === "returned" && index === 1
      ? "returned"
      : index < at || (status === "released" && index === at)
        ? "done"
        : index === at
          ? "current"
          : "pending") as DnaStepState,
  }));
  return <DnaStepper className="mt-4" size="sm" reveal playKey={`grading:${id}`} stateText={stateText} steps={steps} ariaLabel={steps.map((step) => step.label).join(" · ")} />;
}
function Mini({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-xl bg-[var(--bg)] border hairline p-3">
      <div className="text-meta muted">{label}</div>
      <div className="text-xl font-semibold mt-1 mono-number">{value}</div>
    </div>
  );
}
