import React, { useEffect, useMemo, useRef, useState } from "react";
import { FoldText } from "../VisualBits";
import { DnaDraw, DnaStepper, type DnaStepState } from "../dna/DnaKit";
import { MiniBar } from "../Infographics";
import { useDnaEstimatedStepStateText, useDnaStepStateText } from "../dna/useDnaStepStateText";
import {
  AlertTriangle,
  ArrowRight,
  BookOpenCheck,
  Check,
  CheckCircle2,
  CreditCard,
  Download,
  Expand,
  FileSearch,
  LockKeyhole,
  MessageSquareText,
  Mic2,
  PanelRightOpen,
  Save,
  ScanSearch,
  ShieldCheck,
  Sparkles,
  WandSparkles,
} from "lucide-react";
import { api } from "../../lib/api";
import { isAppleNativeShell } from "../../lib/platform";
import type {
  ProjectDNA,
  ProjectAccess,
  ProjectDocument,
  ProjectDocumentSection,
  ProjectWriterRequest,
  ProjectXRayReport,
} from "../../types";
import { Button } from "../ui/button";
import { useDialogA11y } from "../AppDialog";
import { cacheDocument, clearDraft, getCachedDocument, getDraft, saveDraft } from "../../lib/offline-store";
import { writeOrQueue } from "../../lib/offline-sync";
import { isNetworkFailure } from "../../lib/api";
import { Card, CardContent } from "../ui/card";
import { useI18n } from "../../lib/i18n";
import { AcademicLoader, InlineLoader } from "../ui/AcademicLoader";
import { localizedUiError } from "../../lib/ui-error";
import { hapticError, hapticSuccess } from "../../lib/nativeHaptics";

type SectionAction =
  | "explain"
  | "simplify"
  | "expand"
  | "shorten"
  | "voice"
  | "academic"
  | "translate"
  | "challenge"
  | "source";

const actionButtons: Array<{
  action: SectionAction;
  labelKey: string;
  icon: React.ElementType;
  apply?: boolean;
}> = [
  { action: "explain", labelKey: "writer.actionExplain", icon: MessageSquareText },
  { action: "simplify", labelKey: "writer.actionSimplify", icon: Sparkles, apply: true },
  { action: "expand", labelKey: "writer.actionExpand", icon: Expand, apply: true },
  { action: "academic", labelKey: "writer.actionAcademic", icon: BookOpenCheck, apply: true },
  { action: "source", labelKey: "writer.actionSources", icon: FileSearch, apply: true },
  { action: "challenge", labelKey: "writer.actionChallenge", icon: ShieldCheck },
];

export function ProjectWriterStudio({
  project,
  initialRequest,
  onProjectChange,
  onOpenViva,
}: {
  project: ProjectDNA;
  initialRequest?: ProjectWriterRequest;
  onProjectChange?: (project: ProjectDNA) => void;
  onOpenViva?: () => void;
}) {
  const { t, meta } = useI18n();
  const [document, setDocument] = useState<ProjectDocument | null>(null);
  const [access, setAccess] = useState<ProjectAccess | null>(null);
  const [selectedId, setSelectedId] = useState("");
  const [draft, setDraft] = useState("");
  const [busy, setBusy] = useState(false);
  const [actionBusy, setActionBusy] = useState<SectionAction | "save" | "xray" | "feedback" | "export" | "">("");
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [aiReady, setAiReady] = useState<boolean | null>(null);
  const [insight, setInsight] = useState<{ title: string; body: string; points: string[] } | null>(null);
  const [xray, setXray] = useState<ProjectXRayReport | null>(null);
  const [feedback, setFeedback] = useState("");
  const [showFeedback, setShowFeedback] = useState(false);
  const requestedOnce = useRef(false);
  /* المحرر ينمو مع النص بدل كتلة بيضاء فارغة. */
  const canvasRef = useRef<HTMLTextAreaElement | null>(null);
  useEffect(() => {
    const fit = () => {
      const el = canvasRef.current;
      if (!el) return;
      el.style.height = "auto";
      el.style.height = `${el.scrollHeight + 2}px`;
    };
    fit();
    window.addEventListener("resize", fit);
    return () => window.removeEventListener("resize", fit);
  }, [draft]);

  useEffect(() => {
    let active = true;
    api
      .health()
      .then((health) => {
        if (active) setAiReady(health.aiConfigured);
      })
      .catch(() => {
        if (active) setAiReady(null);
      });
    api
      .projectDocument(project.id)
      .then((response) => {
        if (!active) return;
        setAccess(response.access);
        if (response.document) {
          void cacheDocument(project.id, response.document);
          setDocument(response.document);
          setSelectedId(response.document.sections[0]?.id || "");
          return;
        }
        if (initialRequest && !requestedOnce.current) {
          requestedOnce.current = true;
          void generate(initialRequest);
        }
      })
      .catch(async (caught) => {
        if (!active) return;
        // Offline: reopen the last cached document so drafting can continue.
        const cached = isNetworkFailure(caught) ? await getCachedDocument(project.id) : null;
        if (cached && active) {
          setDocument(cached);
          setSelectedId(cached.sections[0]?.id || "");
          setNotice(t("offline.writerCopy"));
        } else if (active) setError(localizedUiError(caught, t, "writer.openError"));
      });
    return () => {
      active = false;
    };
  }, [project.id]);

  const section = useMemo(
    () => document?.sections.find((item) => item.id === selectedId) || document?.sections[0],
    [document, selectedId],
  );
  useEffect(() => {
    const base = section?.content || "";
    setDraft(base);
    if (!section?.artifactId) return;
    let active = true;
    // Restore an unsaved local draft (e.g. typed while offline) for this section.
    void getDraft(project.id, section.artifactId).then((local) => {
      if (active && local && local.content !== base && local.baseContent === base) {
        setDraft(local.content);
        setNotice(t("offline.draftRestored"));
      }
    });
    return () => {
      active = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [section?.id, section?.content]);
  useEffect(() => {
    if (!section?.artifactId) return;
    const timer = window.setTimeout(() => {
      if (draft !== section.content)
        void saveDraft({ projectId: project.id, artifactId: section.artifactId!, content: draft, baseContent: section.content || "" });
    }, 600);
    return () => window.clearTimeout(timer);
  }, [draft, section?.artifactId, section?.content, project.id]);
  useEffect(() => {
    if (document) void cacheDocument(project.id, document);
  }, [document, project.id]);

  async function generate(request: ProjectWriterRequest) {
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const response = await api.generateProjectDocument(project.id, request);
      setDocument(response.document);
      setAccess(response.access);
      setAiReady(response.source === "ai");
      setSelectedId(response.document.sections[0]?.id || "");
      setNotice(
        response.notice ||
          t("writer.builtNotice").replace("{count}", String(response.document.sections.length)).replace("{variation}", response.document.variation.id),
      );
      onProjectChange?.(response.project);
    } catch (caught: any) {
      setError(localizedUiError(caught, t, "writer.buildError"));
    } finally {
      setBusy(false);
    }
  }

  async function saveSection() {
    if (!section?.artifactId || draft === section.content) return;
    setActionBusy("save");
    setError("");
    try {
      const artifactId = section.artifactId;
      const outcome = await writeOrQueue(
        { projectId: project.id, kind: "artifact", label: section.title, method: "PATCH", path: `/api/projects/${encodeURIComponent(project.id)}/artifacts/${encodeURIComponent(artifactId)}`, body: { content: draft } },
        () => api.updateArtifact(project.id, artifactId, { content: draft }),
      );
      hapticSuccess();
      if ("result" in outcome) {
        updateSection(section.id, outcome.result.artifact.content);
        void clearDraft(project.id, artifactId);
        setNotice(t("writer.savedNotice"));
      } else {
        updateSection(section.id, draft);
        void clearDraft(project.id, artifactId);
        setNotice(t("offline.savedQueued"));
      }
    } catch (caught: any) {
      hapticError();
      setError(localizedUiError(caught, t, "writer.saveError"));
    } finally {
      setActionBusy("");
    }
  }

  function updateSection(id: string, content: string) {
    setDocument((current) =>
      current
        ? {
            ...current,
            updatedAt: new Date().toISOString(),
            sections: current.sections.map((item) =>
              item.id === id
                ? {
                    ...item,
                    content,
                    wordCount: content.trim() ? content.trim().split(/\s+/u).length : 0,
                  }
                : item,
            ),
          }
        : current,
    );
  }

  // iOS app (App Store 3.1.1): a locked action never routes toward buying; it shows a neutral notice instead.
  function openPlans() {
    if (isAppleNativeShell()) { setNotice(t("plans.nativeManaged")); return; }
    window.location.assign(`/app/plans?project=${encodeURIComponent(project.id)}`);
  }

  async function runAction(action: SectionAction, apply = false) {
    if (!section?.artifactId) return;
    if (!access?.canWriteFull) {
      openPlans();
      return;
    }
    if (draft !== section.content) await saveSection();
    setActionBusy(action);
    setError("");
    setInsight(null);
    try {
      const response = await api.projectSectionAction(project.id, section.artifactId, {
        action,
        assistanceMode: document?.assistanceMode || "practice",
        instruction:
          action === "translate"
            ? `Translate to ${document?.language || meta.aiName}`
            : undefined,
        apply,
      });
      if (response.applied) {
        updateSection(section.id, response.artifact.content);
        setDraft(response.artifact.content);
        setNotice(t("writer.actionApplied").replace("{action}", t(actionButtons.find((item) => item.action === action)?.labelKey || "writer.actionGeneric")));
      } else {
        setInsight({
          title: action === "challenge" ? t("writer.challengeInsight") : t("writer.explainInsight"),
          body: response.output.summary,
          points: [...response.output.findings, ...response.output.suggestions].slice(0, 8),
        });
      }
    } catch (caught: any) {
      setError(localizedUiError(caught, t, "writer.actionError"));
    } finally {
      setActionBusy("");
    }
  }

  async function runXRay() {
    if (!document) return;
    setActionBusy("xray");
    try {
      if (section && draft !== section.content) await saveSection();
      const fullDraft = document.sections
        .map((item) => (item.id === section?.id ? draft : item.content))
        .join("\n\n");
      const response = await api.projectXRay(project.id, fullDraft);
      setXray(response.report);
    } catch (caught: any) {
      setError(localizedUiError(caught, t, "writer.xrayError"));
    } finally {
      setActionBusy("");
    }
  }

  async function applyFeedback() {
    if (!document || !feedback.trim()) return;
    if (!access?.canWriteFull) {
      openPlans();
      return;
    }
    setActionBusy("feedback");
    try {
      const response = await api.generateProjectDocument(project.id, {
        mode: "revise",
        assistanceMode: document.assistanceMode,
        language: document.language,
        desiredPages: Math.max(3, Math.round(document.sections.reduce((sum, item) => sum + item.wordCount, 0) / 330)),
        academicTone: "clear",
        existingDraft: document.sections.map((item) => item.content).join("\n\n"),
        professorFeedback: feedback,
      });
      setDocument(response.document);
      setAccess(response.access);
      setSelectedId(response.document.sections[0]?.id || "");
      setFeedback("");
      setShowFeedback(false);
      setNotice(t("writer.feedbackApplied"));
      onProjectChange?.(response.project);
    } catch (caught: any) {
      setError(localizedUiError(caught, t, "writer.feedbackError"));
    } finally {
      setActionBusy("");
    }
  }

  async function exportWord() {
    if (!access?.canExport) {
      openPlans();
      return;
    }
    setActionBusy("export");
    try {
      if (section && draft !== section.content) await saveSection();
      await api.exportProject(project.id, "docx");
    } catch (caught: any) {
      setError(localizedUiError(caught, t, "writer.exportError"));
    } finally {
      setActionBusy("");
    }
  }

  async function completePaidProject() {
    if (!document || !access?.unlocked) return;
    await generate({
      mode: "write",
      assistanceMode: document.assistanceMode,
      language: document.language,
      desiredPages: document.targetPages || 12,
      academicTone: "clear",
      topicNotes: t("writer.completeInstruction"),
    });
  }

  if (busy)
    return (
      <GenerationState mode={initialRequest?.mode || "write"} />
    );

  if (!document)
    return (
      <Card className="overflow-hidden">
        <CardContent className="py-12 text-center">
          <span className="h-16 w-16 rounded-[22px] tone-tile mx-auto"><WandSparkles size={26} /></span>
          <h2 className="text-2xl font-semibold mt-5">{t("writer.readyTitle")}</h2>
          <div className="mt-2 max-w-xl mx-auto"><FoldText text={t("writer.readyDesc")} limit={90} className="body-copy" /></div>
          {aiReady === false && (
            <div role="alert" className="mx-auto mt-5 max-w-2xl rounded-2xl border border-warning/30 bg-warning/10 p-4 text-start">
              <div className="flex items-start gap-3">
                <AlertTriangle size={18} className="mt-0.5 shrink-0 text-warning" />
                <div>
                  <h3 className="text-sm font-semibold">{t("writer.aiUnavailableTitle")}</h3>
                  <p className="mt-1 text-xs leading-6 muted">{t("writer.aiUnavailableDesc")}</p>
                </div>
              </div>
            </div>
          )}
          <div className="flex flex-wrap justify-center gap-2 mt-6">
            <Button onClick={() => generate({ mode: "write", assistanceMode: "practice", language: meta.aiName, desiredPages: 12, academicTone: "clear" })}><Sparkles size={16} /> {t("writer.writeDraft")}</Button>
            <Button variant="outline" onClick={() => generate({ mode: "write", assistanceMode: "policy_strict", language: meta.aiName, desiredPages: 12, academicTone: "clear" })}><ShieldCheck size={16} /> {t("writer.strictMode")}</Button>
          </div>
          {error && <p role="alert" className="text-xs text-danger mt-4">{error}</p>}
        </CardContent>
      </Card>
    );

  return (
    <div className="space-y-5">
      <ProjectFlow document={document} progress={project.progress} />
      {(document.generationSource === "safe_scaffold" || (!document.generationSource && aiReady === false)) && (
        <section role="alert" className="rounded-[24px] border border-warning/30 bg-warning/10 p-4 md:p-5">
          <div className="flex items-start gap-3">
            <span className="h-11 w-11 rounded-2xl bg-[var(--panel)] grid place-items-center shrink-0 text-warning"><AlertTriangle size={20} /></span>
            <div>
              <div className="eyebrow">{t("writer.aiUnavailableEyebrow")}</div>
              <h2 className="section-title mt-1">{t("writer.aiUnavailableTitle")}</h2>
              <p className="text-xs leading-6 muted mt-2">{t("writer.scaffoldWarning")}</p>
            </div>
          </div>
        </section>
      )}
      {/* iOS app (App Store 3.1.1): no unlock/upgrade prompt; owners of a plan still see "complete pages". */}
      {document.accessTier === "preview" && (access?.unlocked || !isAppleNativeShell()) && (
        <section className="rounded-[24px] border border-warning/30 bg-warning/10 p-4 md:p-5">
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div className="flex items-start gap-3">
              <span className="h-12 w-12 rounded-2xl bg-[var(--panel)] grid place-items-center shrink-0"><LockKeyhole size={20} /></span>
              <div><div className="eyebrow">{t("writer.previewEyebrow")}</div><h2 className="section-title mt-1">{t("writer.previewTitle")}</h2><div className="mt-2"><FoldText text={t("writer.previewDesc")} limit={90} className="text-xs leading-6 muted" /></div></div>
            </div>
            {access?.unlocked ? <Button onClick={completePaidProject} disabled={busy}><Sparkles size={15} /> {t("writer.completePages").replace("{count}", String(document.targetPages || 12))}</Button> : <Button onClick={() => openPlans()}><CreditCard size={15} /> {t("writer.unlockFull")}</Button>}
          </div>
        </section>
      )}
      {(notice || error) && (
        <div className={`rounded-xl px-4 py-3 text-xs flex items-start gap-2 ${error ? "bg-danger/10 text-danger" : "brand-soft-bg"}`} role={error ? "alert" : "status"}>
          {error ? <AlertTriangle size={15} className="mt-0.5 shrink-0" /> : <CheckCircle2 size={15} className="mt-0.5 shrink-0" />}
          <span>{error || notice}</span>
        </div>
      )}
      <div className="grid 2xl:grid-cols-[280px_minmax(0,1fr)_300px] xl:grid-cols-[250px_minmax(0,1fr)] gap-4 items-start">
        <Card className="xl:sticky xl:top-24">
          <CardContent className="p-3">
            <div className="px-2 py-2 flex items-center justify-between gap-3">
              <div><div className="eyebrow">{t("writer.sections")}</div><div className="text-xs font-semibold mt-1">{document.sections.length} {t("writer.sectionsUnit")}</div></div>
              <span className="rounded-full brand-soft-bg px-2 py-1 text-meta font-semibold">{document.variation.id}</span>
            </div>
            <div className="mt-2 space-y-1">
              {document.sections.map((item, index) => (
                <button key={item.id} type="button" onClick={() => setSelectedId(item.id)} className={`section-nav focus-ring w-full rounded-xl p-3 text-start flex items-start gap-3 ${item.id === section?.id ? "is-selected" : ""}`}>
                  <span className="h-7 w-7 rounded-lg soft-bg grid place-items-center text-meta font-semibold mono-number">{index + 1}</span>
                  <span className="min-w-0 flex-1"><strong className="block text-xs leading-5">{item.title}</strong><span className="block text-meta muted mt-1">{item.wordCount} {t("writer.words")}</span><span className="block mt-1.5"><MiniBar value={item.wordCount} max={Math.max(1, ...document.sections.map((x) => x.wordCount))} tone={item.status === "verified" ? "success" : "brand"} /></span></span>
                  {item.status === "verified" ? <ShieldCheck size={13} className="text-success" /> : <span className="h-2 w-2 rounded-full bg-warning mt-1.5" />}
                </button>
              ))}
            </div>
          </CardContent>
        </Card>

        <div className="space-y-4 min-w-0">
          <Card>
            <CardContent className="p-0">
              <div className="px-4 md:px-5 py-4 border-b hairline flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                <div className="min-w-0"><div className="eyebrow">{t("writer.currentSection")}</div><h2 className="section-title mt-1 truncate">{section?.title}</h2></div>
                <div className="flex items-center gap-2">
                  <span className="text-meta muted">{draft.trim() ? draft.trim().split(/\s+/u).length : 0} {t("writer.words")}</span>
                  <Button size="sm" variant="outline" onClick={saveSection} disabled={actionBusy === "save" || draft === section?.content}>{actionBusy === "save" ? <InlineLoader size={14}/> : <Save size={14} />} {t("writer.save")}</Button>
                </div>
              </div>
              <div className="writer-toolbar px-3 md:px-5 py-3 border-b hairline flex flex-wrap md:flex-nowrap gap-2 md:overflow-x-auto">
                {actionButtons.map(({ action, labelKey, icon: Icon, apply }) => (
                  <button key={action} type="button" onClick={() => runAction(action, apply)} disabled={Boolean(actionBusy)} className="writer-action focus-ring rounded-xl border hairline px-3 py-2 shrink-0 inline-flex items-center gap-2 text-meta font-semibold whitespace-nowrap">
                    {actionBusy === action ? <InlineLoader size={14}/> : !access?.canWriteFull ? <LockKeyhole size={14} /> : <Icon size={14} />}{t(labelKey)}
                  </button>
                ))}
              </div>
              <textarea
                ref={canvasRef}
                value={draft}
                onChange={(event) => setDraft(event.target.value)}
                dir="auto"
                aria-label={t("writer.sectionContentAria").replace("{section}", section?.title || t("writer.projectFallback"))}
                className="writer-canvas w-full min-h-[320px] resize-none overflow-hidden bg-[var(--panel)] p-6 md:p-10 text-[15px] md:text-base leading-[2.15] outline-none"
                spellCheck
              />
              <div className="px-5 py-3 border-t hairline text-meta muted flex flex-wrap justify-between gap-2">
                <span>{t("writer.versionNote")}</span>
                <span>{section?.rubricIds.length ? t("writer.rubricLinked").replace("{count}", String(section.rubricIds.length)) : t("writer.reviewRubric")}</span>
              </div>
            </CardContent>
          </Card>
          {insight && (
            <Card className="writer-insight">
              <CardContent>
                <div className="flex items-start justify-between gap-3"><div><div className="eyebrow">{t("ui.academicosCoach")}</div><h3 className="section-title mt-1">{insight.title}</h3></div><Button variant="ghost" size="sm" onClick={() => setInsight(null)}>{t("writer.close")}</Button></div>
                <p className="body-copy mt-4 whitespace-pre-wrap">{insight.body}</p>
                {insight.points.length > 0 && <div className="grid sm:grid-cols-2 gap-2 mt-4">{insight.points.map((point) => <div key={point} className="rounded-xl bg-[var(--bg)] border hairline p-3 text-xs leading-6">{point}</div>)}</div>}
              </CardContent>
            </Card>
          )}
        </div>

        <aside className="space-y-4 xl:col-span-2 2xl:col-span-1 2xl:sticky 2xl:top-24">
          <QualityCard document={document} />
          <Card>
            <CardContent>
              <div className="flex items-center gap-2"><ScanSearch size={17} className="brand-text" /><h3 className="text-sm font-semibold">{t("ui.projectXray")}</h3></div>
              <div className="mt-2"><FoldText text={t("writer.xrayDesc")} limit={70} className="text-meta leading-5 muted" /></div>
              <Button className="w-full mt-4" variant="outline" onClick={runXRay} disabled={actionBusy === "xray"}>{actionBusy === "xray" ? <InlineLoader size={15}/> : <ScanSearch size={15} />} {t("writer.runXray")}</Button>
            </CardContent>
          </Card>
          <Card>
            <CardContent>
              <div className="flex items-center gap-2"><MessageSquareText size={17} className="brand-text" /><h3 className="text-sm font-semibold">{t("writer.feedbackTitle")}</h3></div>
              {!showFeedback ? <Button className="w-full mt-4" variant="outline" onClick={() => setShowFeedback(true)}>{t("writer.addFeedback")}</Button> : <div className="mt-4"><textarea value={feedback} onChange={(event) => setFeedback(event.target.value)} rows={5} className="field resize-y" placeholder={t("writer.feedbackPh")} /><Button className="w-full mt-2" onClick={applyFeedback} disabled={!feedback.trim() || actionBusy === "feedback"}>{actionBusy === "feedback" ? <InlineLoader size={15}/> : <WandSparkles size={15} />} {t("writer.applyFeedback")}</Button></div>}
            </CardContent>
          </Card>
          <div className="grid grid-cols-2 gap-2">
            <Button variant="outline" onClick={exportWord} disabled={actionBusy === "export"}>{actionBusy === "export" ? <InlineLoader size={15}/> : access?.canExport ? <Download size={15} /> : <LockKeyhole size={15} />} {t("writer.exportWordBtn")}</Button>
            <Button onClick={() => access?.canViva ? onOpenViva?.() : openPlans()}>{access?.canViva ? <Mic2 size={15} /> : <LockKeyhole size={15} />} {t("writer.viva")}</Button>
          </div>
        </aside>
      </div>
      {xray && <XRayPanel report={xray} onClose={() => setXray(null)} onOpenViva={() => access?.canViva ? onOpenViva?.() : openPlans()} />}
    </div>
  );
}

/** Cosmetic pacing of the generation stations (ms). The request has no progress feed, so this is an estimate. */
const GENERATION_STAGE_MS = 9000;

function GenerationState({ mode }: { mode: ProjectWriterRequest["mode"] }) {
  const { t } = useI18n();
  const stateText = useDnaEstimatedStepStateText();
  const labels = mode === "rescue"
    ? [t("writer.stageRead"), t("writer.stageSources"), t("writer.stageStructure"), t("writer.stageExplain")]
    : [t("writer.stageUnderstand"), t("writer.stagePlan"), t("writer.stageWrite"), t("writer.stageViva")];
  // Time-based and capped at the last station: it never reads "all done" before the request returns
  // (this component unmounts when it does), it just keeps pulsing on the final stage.
  const [at, setAt] = React.useState(0);
  React.useEffect(() => {
    const id = setInterval(() => setAt((n) => Math.min(n + 1, labels.length - 1)), GENERATION_STAGE_MS);
    return () => clearInterval(id);
  }, [labels.length]);
  const steps = labels.map((label, index) => ({ key: String(index), label, state: (index < at ? "done" : index === at ? "current" : "pending") as DnaStepState }));
  return <Card className="generation-state overflow-hidden"><CardContent className="py-12 md:py-16 text-center" aria-busy="true"><span className="generation-orb h-20 w-20 rounded-[28px] tone-tile mx-auto"><AcademicLoader size={48} delay={0} label={mode === "rescue" ? t("writer.rebuilding") : t("writer.building")} /></span><h2 className="text-2xl md:text-3xl font-semibold mt-6">{mode === "rescue" ? t("writer.rebuilding") : t("writer.building")}</h2><p className="body-copy mt-2">{t("writer.sharedMemory")}</p><div className="max-w-3xl mx-auto mt-8"><DnaStepper journey estimated size="sm" stateText={stateText} ariaLabel={`${labels.join(" · ")} (${t("writer.stagesEstimate")})`} steps={steps} /></div><p className="text-meta muted mt-4">{t("writer.stagesEstimate")}</p><p className="text-meta muted mt-2">{t("writer.buildingNote")}</p></CardContent></Card>;
}

function ProjectFlow({ document, progress }: { document: ProjectDocument; progress: number }) {
  const { t } = useI18n();
  const stateText = useDnaStepStateText();
  // A step is done only when its data is present AND the project's overall progress
  // (the same value as the header ring) has reached that step's quarter, so the stepper never outruns the ring.
  const steps = [
    { label: t("writer.flowAssignment"), icon: FileSearch, done: true },
    { label: t("writer.flowProject"), icon: BookOpenCheck, done: document.sections.length > 0 },
    { label: t("writer.flowSources"), icon: ShieldCheck, done: document.quality.sourceConfidence >= 60 },
    { label: t("writer.flowViva"), icon: Mic2, done: document.quality.discussability >= 75 },
  ].map((step, index) => ({ ...step, done: step.done && progress >= (index + 1) * 25 }));
  const firstOpen = steps.findIndex((step) => !step.done);
  return <section className="project-flow panel-flat rounded-2xl p-3 md:p-4"><DnaStepper size="sm" reveal playKey={`writer:${document.projectId}`} stateText={stateText} ariaLabel={steps.map((step) => step.label).join(" · ")} steps={steps.map(({ label, icon: Icon, done }, index) => ({ key: String(index), label, icon: done ? undefined : <Icon size={16} />, introIcon: done ? <Icon size={16} /> : undefined, state: done ? "done" : index === firstOpen ? "current" : "pending" }))} /></section>;
}

function QualityCard({ document }: { document: ProjectDocument }) {
  const { t, locale } = useI18n();
  const metrics = [
    [locale === "ar" ? t("landing.elRubric") : "Rubric", document.quality.rubricCoverage],
    [t("writer.metricSources"), document.quality.sourceConfidence],
    [t("writer.metricCoherence"), document.quality.coherence],
    [t("writer.metricViva"), document.quality.discussability],
  ] as const;
  return <Card><CardContent><div className="flex items-center justify-between gap-3"><div><div className="eyebrow">{t("writer.health")}</div><h3 className="text-sm font-semibold mt-1">{t("writer.quickPanel")}</h3></div><PanelRightOpen size={17} className="muted" /></div><DnaDraw playKey={`writer-quality:${document.projectId}`} className="quality-rings grid grid-cols-2 gap-3 mt-5">{metrics.map(([label, value]) => <div key={label} className="quality-ring" style={{ "--score": value } as React.CSSProperties}><div className="quality-ring__dial"><strong>{value}</strong><span>%</span></div><div className="text-meta font-semibold mt-2">{label}</div></div>)}</DnaDraw>{document.integrityWarnings[0] && <div className="rounded-xl bg-warning/10 text-warning p-3 text-meta leading-5 mt-4 flex gap-2"><AlertTriangle size={13} className="shrink-0 mt-0.5" />{document.integrityWarnings[0]}</div>}</CardContent></Card>;
}

const XRAY_SCORE_KEYS: Record<string, string> = { sources: "writer.metricSources", coherence: "writer.metricCoherence", discussability: "writer.metricViva" };
const XRAY_SCORE_AR: Record<string, string> = { structure: "البنية", rubric: "معايير التقييم" };
function XRayPanel({ report, onClose, onOpenViva }: { report: ProjectXRayReport; onClose: () => void; onOpenViva?: () => void }) {
  const { t, locale } = useI18n();
  // Display-only: known score keys get a localized label; unknown keys show raw.
  const scoreLabel = (key: string) => (XRAY_SCORE_KEYS[key] ? t(XRAY_SCORE_KEYS[key]) : locale === "ar" && XRAY_SCORE_AR[key] ? XRAY_SCORE_AR[key] : key);
  const scores = Object.entries(report.scores) as Array<[string, number]>;
  const dialogRef = React.useRef<HTMLElement | null>(null);
  useDialogA11y(dialogRef, { open: true, onClose });
  return <div className="fixed inset-0 z-[90] flex items-end md:items-center justify-center p-0 md:p-4"><button tabIndex={-1} className="absolute inset-0 bg-black/35 backdrop-blur-sm" onClick={onClose} aria-label={t("writer.closeXray")} /><section ref={dialogRef} tabIndex={-1} role="dialog" aria-modal="true" aria-labelledby="xray-title" className="relative panel w-full max-w-5xl max-h-[92vh] overflow-auto rounded-t-[28px] md:rounded-[28px]"><div className="sticky top-0 z-10 bg-[var(--panel)] border-b hairline px-5 py-4 flex items-center justify-between gap-4"><div><div className="eyebrow">{t("ui.projectXray")}</div><h2 id="xray-title" className="section-title mt-1">{t("writer.xrayTitle")}</h2></div><Button variant="ghost" size="sm" onClick={onClose}>{t("writer.close")}</Button></div><div className="p-5 md:p-7"><div className="grid grid-cols-2 md:grid-cols-5 gap-3">{scores.map(([key, value]) => <div key={key} className="rounded-2xl soft-bg p-4 text-center"><div className="text-2xl font-semibold mono-number">{value}%</div><div className="text-meta muted mt-1">{scoreLabel(key)}</div></div>)}</div><div className="grid lg:grid-cols-[1.2fr_.8fr] gap-5 mt-6"><div><h3 className="text-sm font-semibold">{t("writer.xrayFindings")}</h3><div className="space-y-2 mt-3">{report.findings.map((finding) => <div key={finding.id} className="rounded-2xl border hairline p-4 flex gap-3"><span className={`h-9 w-9 rounded-xl grid place-items-center shrink-0 ${finding.severity === "good" ? "brand-soft-bg" : finding.severity === "critical" ? "bg-danger/10 text-danger" : "bg-warning/10 text-warning"}`}>{finding.severity === "good" ? <Check size={16} /> : <AlertTriangle size={16} />}</span><div><strong className="text-xs">{finding.title}</strong><p className="text-meta leading-5 muted mt-1">{finding.detail}</p><p className="text-meta leading-5 mt-2">{finding.action}</p></div></div>)}</div></div><aside><h3 className="text-sm font-semibold">{t("writer.professorQuestions")}</h3><div className="space-y-2 mt-3">{report.professorQuestions.map((question, index) => <div key={question} className="rounded-2xl brand-soft-bg p-4 text-xs leading-6"><span className="font-semibold me-2">{index + 1}.</span>{question}</div>)}</div><Button className="w-full mt-4" onClick={onOpenViva}><Mic2 size={15} /> {t("writer.startViva")}</Button></aside></div></div></section></div>;
}
