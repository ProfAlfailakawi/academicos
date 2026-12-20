import React, { useEffect, useState } from "react";
import {
  Activity,
  AlertTriangle,
  BrainCircuit,
  ChevronDown,
  Building2,
  DollarSign,
  Flag,
  Gauge,
  Route,
  Siren,
  ShieldCheck,
  Fingerprint,
  Users,
} from "lucide-react";
import { api } from "../lib/api";
import type { ControlPlaneData, FeatureFlagRecord, InstitutionCommandCenter, PlatformMetrics } from "../types";
import { useAuth } from "../contexts/AuthContext";
import { PageHeader } from "../components/PageHeader";
import { Card, CardContent } from "../components/ui/card";
import { StatusPill } from "../components/StatusPill";
import { formatDateTime, useI18n } from "../lib/i18n";
import { localizedUiError } from "../lib/ui-error";
import { AcademicLoader } from "../components/ui/AcademicLoader";
import { ArcGauge, TaperFunnel } from "../components/Infographics";

/* تسميات عربية موجودة سلفًا لمفاتيح حالة البنية بدل عرض أسماء المتغيرات. */
// Display-only Arabic labels for raw codes; unknown values fall back to the raw code.
const CODE_AR: Record<string, string> = {
  free_project_preview: "المعاينة المجانية للمشروع", project_preview: "معاينة المشروع", free_viva_session: "جلسة المناقشة المجانية",
  shared_device: "جهاز مشترك", rapid_signup: "تسجيل سريع", new_device: "جهاز جديد", disposable_email: "بريد مؤقت", vpn_detected: "اكتشاف VPN",
  EMAIL_NOT_VERIFIED: "البريد غير موثّق", INSTALL_SIGNAL_MISSING: "إشارة التثبيت مفقودة", DEVICE_SIGNAL_MISSING: "إشارة الجهاز مفقودة",
  EMAIL_ALIAS_REUSE: "إعادة استخدام بريد بديل", MULTI_ACCOUNT_INSTALL: "حسابات متعددة على تثبيت واحد", MULTI_ACCOUNT_DEVICE: "حسابات متعددة على جهاز واحد",
  HIGH_NETWORK_ACCOUNT_VELOCITY: "كثافة حسابات مرتفعة على الشبكة", NETWORK_FREE_BENEFIT_LIMIT: "حد المزايا المجانية على الشبكة",
  production: "الإنتاج", development: "التطوير", staging: "الاختبار", global: "عالمي",
};
const FLAG_DESC_AR: Record<string, string> = {
  VivaStudio: "جلسات محاكي المناقشة ودليل التعلّم",
  ProjectExport: "تصدير المشروع بصيغ JSON وMarkdown وOffice وZIP",
  EvidenceStudio: "صندوق أدلة المشروع والتتبّع",
  ProfessorOS: "سير العمل المؤسسي لبيئة المقرر ومنشئ التكليفات",
  AcademicPassportV2: "مشاركة الجواز الأكاديمي والمهني الموثّق",
  NationalAnalytics: "تحليلات وطنية مجمّعة؛ تُفعَّل فقط للجهات الوطنية المتعاقدة",
  Marketplace: "سوق القوالب والمهارات؛ يتطلب سياسة إشراف وسياسة تجارية",
  VoiceViva: "محوّل المناقشة الصوتية؛ يتطلب بيانات اعتماد مزوّد الكلام",
  EmployerNetwork: "مشاركة شبكة أصحاب العمل والتحديات بموافقة صريحة من المتعلم",
  ProjectCopilot: "هيكل مساعد المشروع بمخرجات مبنية على معايير التقييم والأدلة",
  ProjectCopilotFileSearch: "بحث دلالي خاص في ملفات المشروع والمقرر على مخزن متجهات مستضاف ذاتيًا مع استشهادات",
  ResearchStudioGrounding: "تأريض حقيقي ببحث Google داخل استوديو البحث (أداة أصلية أو بوابة المؤسسة)",
  MultimodalAssignmentCompiler: "محلّل تكليفات متعدد الوسائط مرتبط بسجل المشروع",
  AdaptiveCopilotTutor: "تعليم تكيّفي يوجّه الطالب دون أن ينجز التسليم عنه",
  WorkspaceFunctionCalling: "استدعاء وظائف محكوم بين مساحات عمل المشاريع",
  GeminiLiveViva: "محوّل Gemini Live للمناقشة ودليل التعلّم",
  ExternalCodeExecution: "تنفيذ الشيفرة في بيئة معزولة؛ لا يعمل أبدًا على خادم التطبيق",
  SemanticRAG: "فهرسة دلالية ومزوّد استرجاع معزّز (RAG) ضمن النطاق المؤسسي والمشروع",
};
const codeLabel = (code: string, locale: string) => (locale === "ar" ? CODE_AR[code] || SYSTEM_VALUE_AR[code] || code : code);

/* أسماء عربية لمفاتيح الميزات والحالة بدل عرض أسماء المتغيرات الإنجليزية للإداري. */
const FLAG_NAME_AR: Record<string, string> = {
  VivaStudio: "استوديو المناقشة", ProjectExport: "تصدير المشروع", EvidenceStudio: "استوديو الأدلة",
  ProfessorOS: "نظام الأستاذ", AcademicPassportV2: "الجواز الأكاديمي", NationalAnalytics: "التحليلات الوطنية",
  Marketplace: "سوق القوالب", VoiceViva: "المناقشة الصوتية", EmployerNetwork: "شبكة أصحاب العمل",
  ProjectCopilot: "مساعد المشروع", ProjectCopilotFileSearch: "بحث ملفات المشروع", ResearchStudioGrounding: "تأريض البحث",
  MultimodalAssignmentCompiler: "محلّل التكليفات", AdaptiveCopilotTutor: "المعلّم التكيّفي", WorkspaceFunctionCalling: "استدعاء الوظائف",
  GeminiLiveViva: "المناقشة الحيّة", ExternalCodeExecution: "تنفيذ الشيفرة المعزول", SemanticRAG: "الاسترجاع الدلالي",
};
const SYSTEM_VALUE_AR: Record<string, string> = { demo: "بيئة تجريبية", production: "الإنتاج" };
const SYSTEM_KEY_LABELS: Record<string, string> = {
  aiConfigured: "ui.aiGateway",
  storageConfigured: "ui.storage",
  billingConfigured: "settings.paymentGateway",
  dataRegion: "ui.dataRegion",
  maintenance: "layout.maintenanceMode",
};

export function ControlPlane() {
  const { t, locale } = useI18n();
  const { user } = useAuth();
  const [data, setData] = useState<ControlPlaneData | null>(null);
  const [error, setError] = useState("");
  const [flags, setFlags] = useState<FeatureFlagRecord[]>([]);
  const [flagBusy, setFlagBusy] = useState("");
  const [command, setCommand] = useState<InstitutionCommandCenter | null>(null);
  const [product, setProduct] = useState<PlatformMetrics | null>(null);
  const [fairUse, setFairUse] = useState<{ eventsReviewed:number; deniedBenefits:number; stepUpSignals:number; suspiciousDevices:number; recent:Array<{createdAt:string; benefit:string; score:number; reasonCodes:string[]}> } | null>(null);
  useEffect(() => {
    api
      .controlPlane()
      .then((r) => setData(r.control))
      .catch((e) => setError(localizedUiError(e, t, "ui.loadError")));
    api
      .featureFlags()
      .then((r) => setFlags(r.flags))
      .catch((e) => {
        console.error("Failed to load feature flags", e);
        setError((current) => current || localizedUiError(e, t, "ui.loadError"));
      });
    api.institutionCommandCenter()
      .then((r) => setCommand(r.command))
      .catch((e) => {
        console.error("Failed to load institution command center", e);
        setError((current) => current || localizedUiError(e, t, "ui.loadError"));
      });

    api.productMetrics()
      .then((r) => setProduct(r.metrics))
      .catch((e) => {
        console.error("Failed to load product metrics", e);
        setError((current) => current || localizedUiError(e, t, "ui.loadError"));
      });

    // The endpoint is limited to these roles; asking as e.g. a department admin
    // only produced a 403 and a spurious "could not load" banner.
    if (!user || !["trust_safety_admin", "university_admin", "admin", "superadmin", "root_owner"].includes(user.role)) return;
    api.fairUseMetrics()
      .then((r) => setFairUse(r.fairUse))
      .catch((e) => {
        console.error("Failed to load fair-use metrics", e);
        setError((current) => current || localizedUiError(e, t, "ui.loadError"));
      });
  }, []);
  const canFlags = Boolean(
    user &&
    [
      "university_admin",
      "ai_governance_officer",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  async function toggleFlag(flag: FeatureFlagRecord) {
    if (!canFlags || flagBusy) return;
    setFlagBusy(flag.key);
    try {
      const r = await api.updateFeatureFlag(flag.key, !flag.enabled);
      setFlags((v) => v.map((x) => (x.key === flag.key ? r.flag : x)));
    } catch (e: any) {
      setError(localizedUiError(e, t, "ui.loadError"));
    } finally {
      setFlagBusy("");
    }
  }
  if (error)
    return (
      <div className="panel rounded-2xl p-6">
        <AlertTriangle className="brand-text" />
        <h1 className="section-title mt-4">{t('ctrl.errTitle')}</h1>
        <p className="body-copy mt-2">{error}</p>
      </div>
    );
  if (!data)
    return (
      <div className="min-h-64 grid place-items-center">
        <AcademicLoader size={40} label={t("app.loading")}/>
      </div>
    );
  const m = data.metrics;
  return (
    <div className="space-y-7">
      <PageHeader
        eyebrow={t("ui.institutionControlPlane")}
        title={t('ctrl.title')}
        description={t('ctrl.desc')}
      />
      <div className="odd-fill metric-tile-host grid grid-cols-2 xl:grid-cols-7 gap-3">
        <Metric icon={Users} label={t('ctrl.metric.users')} value={m.users} />
        <Metric icon={Building2} label={t('ctrl.metric.projects')} value={m.projects} />
        <Metric icon={Activity} label={t('ctrl.metric.active')} value={m.activeProjects} />
        <Metric icon={AlertTriangle} label={t('ctrl.metric.dueSoon')} value={m.dueSoon} />
        <Metric
          icon={BrainCircuit}
          label={t('ctrl.metric.aiCost')}
          value={`$${m.aiCostUsd.toFixed(2)}`}
        />
        <Metric
          icon={ShieldCheck}
          label={t('ctrl.metric.openIncidents')}
          value={m.openIncidents}
        />
        <Metric icon={Users} label={t('ctrl.metric.supportBacklog')} value={m.supportBacklog} />
      </div>
      {product && (
        <section className="grid xl:grid-cols-[1.15fr_.85fr] gap-5">
          <Card>
            <CardContent>
              <div className="flex items-center gap-3"><span className="h-11 w-11 rounded-2xl tone-tile"><Route size={18} /></span><div><div className="eyebrow">{t("ui.productFunnel")}</div><h2 className="section-title mt-1">{t("control.funnelTitle")}</h2></div></div>
              <div className="mt-5">
                <TaperFunnel
                  playKey="cp-funnel"
                  stages={[
                    { label: t("ui.activation"), value: product.activation },
                    { label: t("control.firstAssignment"), value: product.firstAssignmentSuccess },
                    { label: t("control.secondProject"), value: product.secondProjectRetention },
                    { label: t("control.paidConversion"), value: product.paidConversion },
                  ].map((st) => ({ label: st.label, pct: Math.max(0, Math.min(100, (Number(st.value) || 0) * 100)) }))}
                />
              </div>
              <div className="grid grid-cols-3 gap-2 mt-3"><Twin label={t("control.projectCompletion")} value={`${Math.round(product.projectCompletion * 100)}%`} /><Twin label={t("control.auditUsage")} value={`${Math.round(product.submissionAuditUsage * 100)}%`} /><Twin label={t("control.vivaUsage")} value={`${Math.round(product.vivaUsage * 100)}%`} /></div>
              <p className="text-[11px] muted leading-5 mt-3">{t("control.funnelNote")}</p>
            </CardContent>
          </Card>
          <Card>
            <CardContent>
              <div className="flex items-center gap-3"><span className="h-11 w-11 rounded-2xl tone-tile"><Gauge size={18} /></span><div><div className="eyebrow">{t("ui.aiCostQualityGate")}</div><h2 className="section-title mt-1">{t("control.aiHealthTitle")}</h2></div></div>
              {(() => { const failureRate = product.ai.runs ? (product.ai.failures / product.ai.runs) * 100 : 0; const costPerRun = product.ai.runs ? product.ai.costUsd / product.ai.runs : 0; const gate = failureRate >= 5 ? "critical" : failureRate >= 2 ? "attention" : "healthy"; return <><div className="grid grid-cols-3 gap-2 mt-5"><Twin label={t("ui.aiRuns")} value={product.ai.runs} /><Twin label={t("ui.cost")} value={`$${product.ai.costUsd.toFixed(2)}`} /><Twin label={t("ui.costPerRun")} value={`$${costPerRun.toFixed(3)}`} /></div><div className="mt-4"><ArcGauge playKey="cp-gauge" value={failureRate} max={10} zones={[{ to: 2, tone: "success" }, { to: 5, tone: "warning" }, { to: 10, tone: "danger" }]} label={`${t("ui.failures")} ${failureRate.toFixed(1)}%`}><div className="text-xl font-semibold mono-number">{failureRate.toFixed(1)}%</div><div className="text-[11px] muted">{t("ui.failures")}</div></ArcGauge></div><div className={`mt-4 rounded-xl p-4 ${gate === "healthy" ? "brand-soft-bg" : gate === "critical" ? "bg-danger/10 text-danger" : "bg-warning/10 text-warning"}`}><div className="flex items-center justify-between gap-3"><strong className="text-xs">{t("control.reliabilityGate")}</strong><span className="text-xs font-bold mono-number">{failureRate.toFixed(1)}% {t("ui.failures")}</span></div><p className="text-[11px] leading-5 mt-2">{gate === "healthy" ? t("control.aiHealthy") : gate === "critical" ? t("control.aiCritical") : t("control.aiAttention")}</p></div></>; })()}
              <div className="mt-4 flex items-center gap-2 text-[11px] muted"><DollarSign size={13} /> {t("control.costCaveat")}</div>
            </CardContent>
          </Card>
        </section>
      )}
      {fairUse && (
        <Card>
          <CardContent>
            <div className="flex flex-col lg:flex-row lg:items-start justify-between gap-5">
              <div className="flex items-start gap-3">
                <span className="h-11 w-11 rounded-2xl tone-tile shrink-0"><Fingerprint size={19} /></span>
                <div><div className="eyebrow">{t("ui.fairUseShield")}</div><h2 className="section-title mt-1">{t("control.fairUseTitle")}</h2><p className="body-copy mt-2 max-w-3xl">{t("control.fairUseDesc")}</p></div>
              </div>
              <span className="tone-chip" data-tone="brand">{t("control.noMac")}</span>
            </div>
            <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-5">
              <Twin label={t("control.fairUseReviewed")} value={fairUse.eventsReviewed} />
              <Twin label={t("control.fairUseDenied")} value={fairUse.deniedBenefits} />
              <Twin label={t("control.fairUseStepUp")} value={fairUse.stepUpSignals} />
              <Twin label={t("control.fairUseDevices")} value={fairUse.suspiciousDevices} />
            </div>
            {fairUse.recent.length > 0 && <div className="mt-5 grid lg:grid-cols-2 gap-2">{fairUse.recent.slice(0,6).map((item,idx)=><div key={`${item.createdAt}_${idx}`} className="rounded-xl border hairline bg-[var(--bg)] p-3"><div className="flex items-center justify-between gap-3"><span className="text-xs font-semibold">{codeLabel(item.benefit, locale)}</span><span className="text-xs font-bold mono-number">{t("ui.risk")} {item.score}</span></div><div className="text-[11px] muted mt-1">{item.reasonCodes.map((c) => codeLabel(c, locale)).join(" · ")}</div></div>)}</div>}
          </CardContent>
        </Card>
      )}
      {command && (
        <section className="panel-flat rounded-2xl p-5 md:p-6">
          <div className="flex flex-col lg:flex-row lg:items-start justify-between gap-5">
            <div><div className="eyebrow">{t("ui.institutionDecisionRoom")}</div><h2 className="section-title mt-1">{t('ctrl.twinTitle')}</h2><p className="body-copy mt-2">{t('ctrl.twinDesc')}</p></div>
            <span className="tone-chip" data-tone={command.posture === "healthy" ? "success" : command.posture === "critical" ? "danger" : "warning"}>{command.posture === "healthy" ? t('ctrl.posture.healthy') : command.posture === "critical" ? t('ctrl.posture.critical') : t('ctrl.posture.attention')}</span>
          </div>
          <div className="grid grid-cols-3 md:grid-cols-6 gap-2 mt-5"><Twin label={t('ctrl.twin.projects')} value={command.twin.projects}/><Twin label={t('ctrl.twin.courses')} value={command.twin.courses}/><Twin label={t('ctrl.twin.assignments')} value={command.twin.assignments}/><Twin label={t('ctrl.twin.coverage')} value={`${command.twin.outcomeCoverage}%`}/><Twin label={t('ctrl.twin.submissions')} value={command.twin.submissions}/><Twin label={t('ctrl.twin.released')} value={command.twin.released}/></div>
          <div className="grid lg:grid-cols-2 gap-4 mt-5"><div className="space-y-2">{command.decisions.slice(0,5).map(d=><div key={d.id} className="rounded-xl border hairline p-3 bg-[var(--bg)]"><div className="flex items-center justify-between gap-3"><span className="text-xs font-semibold">{d.title}</span><span className="text-sm font-semibold mono-number">{d.metric}</span></div><p className="text-[11px] muted leading-5 mt-1">{d.detail} {d.recommendation}</p></div>)}{!command.decisions.length&&<div className="rounded-xl brand-soft-bg p-4 text-sm font-semibold">{t('ctrl.noDecisions')}</div>}</div><div className="grid sm:grid-cols-2 gap-2 sm:[&>*:last-child:nth-child(odd)]:col-span-2">{command.operations.map(op=><div key={op.key} className="rounded-xl border hairline p-3 bg-[var(--bg)]"><div className="flex items-center justify-between gap-2"><span className="text-xs font-semibold">{op.label}</span><span className={`h-2.5 w-2.5 rounded-full ${op.state === "ready" ? "bg-success" : op.state === "attention" ? "bg-warning" : "bg-danger"}`}/></div><div className="text-[11px] muted leading-4 mt-2">{op.detail}</div></div>)}</div></div>
        </section>
      )}
      <div className="grid gap-5">
        <Card>
          <CardContent>
            <details className="calendar-month">
            <summary className="focus-ring flex min-h-11 cursor-pointer items-center gap-3">
              <div className="min-w-0 flex-1">
                <div className="eyebrow">{t("ui.operationalView")}</div>
                <h2 className="section-title mt-1">
                  {t('ctrl.projectsInTenant')}
                </h2>
              </div>
              <span className="rounded-full soft-bg px-2.5 py-0.5 text-[11px] font-semibold mono-number">{data.projects.length}</span>
              <ChevronDown size={16} className="calendar-month__chev muted shrink-0" aria-hidden="true" />
            </summary>
            <div className="mt-2">
              <span className="text-[11px] muted">
                {t('ctrl.noFileContent')}
              </span>
            </div>
            <div className="mt-5 overflow-x-auto">
              <table className="mobile-cards mobile-cards--duo w-full min-w-[720px] xl:min-w-0 text-sm">
                <thead>
                  <tr className="text-[11px] muted border-b hairline">
                    <th className="text-start py-3 font-medium">{t('ctrl.col.project')}</th>
                    <th className="text-start font-medium">{t('ctrl.col.course')}</th>
                    <th className="text-start font-medium">{t('ctrl.col.status')}</th>
                    <th className="text-start font-medium">{t('ctrl.col.progress')}</th>
                    <th className="text-start font-medium">{t('ctrl.col.risks')}</th>
                    <th className="text-start font-medium">{t("ui.aiPolicy")}</th>
                  </tr>
                </thead>
                <tbody>
                  {data.projects.map((p) => (
                    <tr key={p.id} className="border-b hairline last:border-0">
                      <td className="py-4 font-semibold">
                        {p.title}
                        <div className="text-[11px] muted font-normal mt-1">
                          {formatDateTime(p.updatedAt, locale)}
                        </div>
                      </td>
                      <td data-label={t('ctrl.col.course')} className="col-span-2">{p.course}</td>
                      <td data-label={t('ctrl.col.status')}>
                        <StatusPill status={p.status} />
                      </td>
                      <td data-label={t('ctrl.col.progress')}>
                        <div className="flex items-center gap-2">
                          <div className="w-20 h-1.5 rounded-full bg-[var(--line)] overflow-hidden">
                            <div className="h-full rounded-full bg-[var(--brand)]" style={{ width: `${p.progress}%` }}
                            />
                          </div>
                          <span className="text-xs mono-number whitespace-nowrap">{p.progress}%</span>
                        </div>
                      </td>
                      <td data-label={t('ctrl.col.risks')}>{p.riskCount}</td>
                      <td data-label={t("ui.aiPolicy")}>L{p.aiPolicyLevel}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {!data.projects.length && (
                <p className="body-copy py-8">
                  {t('ctrl.noProjects')}
                </p>
              )}
            </div>
            </details>
          </CardContent>
        </Card>
        <div className="control-ops-grid grid gap-5 lg:grid-cols-[minmax(0,.85fr)_minmax(0,1.6fr)] lg:items-start">
          <Card>
            <CardContent>
              <div className="eyebrow">{t("ui.systemTruth")}</div>
              <h2 className="section-title mt-1">{t('ctrl.systemState')}</h2>
              <div className="mt-4 space-y-2">
                {Object.entries(data.system).map(([k, v]) => (
                  <div
                    key={k}
                    className="flex items-center justify-between rounded-xl bg-[var(--bg)] border hairline p-3"
                  >
                    <span className="text-xs font-semibold">{SYSTEM_KEY_LABELS[k] ? t(SYSTEM_KEY_LABELS[k]) : k === "firebase" ? "Firestore" : k === "mode" && locale === "ar" ? "وضع التشغيل" : k}</span>
                    <span className="text-[11px] muted max-w-40 truncate inline-flex items-center gap-1.5" title={typeof v === "boolean" ? (k === "maintenance" ? t(v ? "settings.on" : "settings.off") : t(v ? "ui.configured" : "ui.notConfigured")) : codeLabel(String(v), locale)}>
                      {typeof v === "boolean" && <span aria-hidden="true" className={`h-1.5 w-1.5 rounded-full ${(k === "maintenance" ? !v : v) ? "bg-success" : "bg-warning"}`} />}
                      {typeof v === "boolean"
                        ? k === "maintenance"
                          ? t(v ? "settings.on" : "settings.off")
                          : t(v ? "ui.configured" : "ui.notConfigured")
                        : codeLabel(String(v), locale)}
                    </span>
                  </div>
                ))}
              </div>
            </CardContent>
          </Card>
          <Card className="lg:col-start-2 lg:row-start-1 lg:row-span-2">
            <CardContent>
              <div className="flex items-center gap-2">
                <Flag size={16} className="brand-text" />
                <div>
                  <div className="eyebrow">{t("ui.emergencyControlsFlags")}</div>
                  <h2 className="section-title mt-1 flex items-center gap-2"><Siren size={15} /> {t("control.emergencyControls")}</h2>
                </div>
              </div>
              <p className="body-copy mt-2">
                {t('ctrl.flagsNote')}
              </p>
              <div className="mt-4 grid gap-2 md:grid-cols-2">
                {flags.map((f) => (
                  <div
                    key={f.key}
                    className="rounded-xl bg-[var(--bg)] border hairline p-3 flex flex-col justify-center"
                  >
                    <div className="flex items-center justify-between gap-3">
                      <div>
                        <div className="text-xs font-semibold">{locale === "ar" ? FLAG_NAME_AR[f.key] || f.key : f.key}</div>
                        <div className="text-[11px] muted mt-1 leading-4">
                          {locale === "ar" ? FLAG_DESC_AR[f.key] || f.description : f.description}
                        </div>
                      </div>
                      <button
                        disabled={!canFlags || Boolean(flagBusy)}
                        onClick={() => toggleFlag(f)}
                        aria-label={t('ctrl.toggleFlag').replace('{key}', f.key)}
                        className="focus-ring grid h-11 w-14 shrink-0 place-items-center rounded-full disabled:cursor-not-allowed"
                      >
                        <span aria-hidden="true" className={`relative block h-6 w-11 rounded-full border hairline transition-colors ${f.enabled ? "brand-bg" : "soft-bg"}`}>
                          <span
                            className={`absolute top-[3px] h-4 w-4 rounded-full bg-white shadow-sm transition-all ${f.enabled ? "end-6" : "end-1"}`}
                          />
                        </span>
                      </button>
                    </div>
                  </div>
                ))}
                {!flags.length && (
                  <p className="body-copy">{t('ctrl.noFlags')}</p>
                )}
              </div>
              {!canFlags && (
                <div className="text-[11px] muted mt-3">
                  {t('ctrl.viewOnlyRole')}
                </div>
              )}
            </CardContent>
          </Card>
          <Card className="lg:col-start-1 lg:row-start-2">
            <CardContent>
              <div className="eyebrow">{t("ui.auditTrail")}</div>
              <h2 className="section-title mt-1">{t('ctrl.recentOps')}</h2>
              <div className="mt-4 space-y-3 max-h-[420px] overflow-auto" tabIndex={0}>
                {data.audit.slice(0, 20).map((a) => (
                  <div
                    key={a.id}
                    className="border-b hairline pb-3 last:border-0"
                  >
                    <div className="text-xs font-semibold">{a.action}</div>
                    <div className="text-[11px] muted mt-1">
                      {a.target} ·{" "}
                      {formatDateTime(a.timestamp, locale)}
                    </div>
                  </div>
                ))}
                {!data.audit.length && (
                  <p className="body-copy">{t('ctrl.noAudit')}</p>
                )}
              </div>
            </CardContent>
          </Card>
        </div>
      </div>
    </div>
  );
}
function Metric({ icon: Icon, label, value }: any) {
  return (
    <div className="panel metric-tile rounded-2xl p-4">
      <span className="metric-tile__icon" aria-hidden="true">
        <Icon size={16} />
      </span>
      <div className="metric-tile__value">{value}</div>
      <span className="text-[11px] muted leading-4">{label}</span>
    </div>
  );
}
function Twin({label,value}:{label:string;value:string|number}){return <div className="rounded-xl bg-[var(--bg)] border hairline p-2.5 min-[360px]:p-3 text-center min-w-0"><div className="text-base min-[360px]:text-lg font-semibold mono-number whitespace-nowrap">{value}</div><div className="text-[11px] muted mt-1">{label}</div></div>}
