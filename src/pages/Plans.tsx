import React, { useEffect, useMemo, useState } from "react";
import { Link, useSearchParams } from "react-router";
import { ArrowRight, BookOpenCheck, Check, CreditCard, LockKeyhole, ShieldCheck, Sparkles, Users } from "lucide-react";
import { api } from "../lib/api";
import type { ProjectAccess, ProjectDNA } from "../types";
import { Button } from "../components/ui/button";
import { formatMoney, useI18n } from "../lib/i18n";
import { InlineLoader } from "../components/ui/AcademicLoader";
import { localizedUiError } from "../lib/ui-error";
import { isAppleNativeShell } from "../lib/platform";

const FALLBACK = [
  { id: "preview", amountUsd: 0, pages: 3, projects: 1 },
  { id: "project", amountUsd: 6.99, pages: 20, projects: 1 },
  { id: "project_viva", amountUsd: 8.99, pages: 25, projects: 1 },
  { id: "group", amountUsd: 12.99, pages: 35, projects: 1 },
];
const ICONS: Record<string, React.ElementType> = { preview: Sparkles, project: CreditCard, project_viva: ShieldCheck, group: Users };

export function Plans() {
  const { t, locale } = useI18n();
  const [params, setParams] = useSearchParams();
  const [projects, setProjects] = useState<ProjectDNA[]>([]);
  const [selectedId, setSelectedId] = useState(params.get("project") || "");
  const [access, setAccess] = useState<ProjectAccess | null>(null);
  // null = لم تُقرأ حالة الدفع بعد؛ false = الدفع غير مفعّل فعلاً على الخادم.
  const [configured, setConfigured] = useState<boolean | null>(null);
  const [provider, setProvider] = useState("disabled");
  const [plans, setPlans] = useState(FALLBACK);
  const [currency, setCurrency] = useState("USD");
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState("");
  const [message, setMessage] = useState("");

  useEffect(() => {
    Promise.all([api.billingStatus(), api.projects()])
      .then(([status, projectResult]) => {
        setConfigured(status.billing.configured);
        setProvider(status.billing.provider);
        setCurrency(status.billing.currency || "USD");
        if (status.billing.plans?.length) setPlans(status.billing.plans.map((plan) => ({ id: plan.id, amountUsd: plan.amountUsd, pages: plan.pages, projects: plan.projects })));
        setProjects(projectResult.projects);
        setSelectedId((current) => projectResult.projects.some((project) => project.id === current) ? current : projectResult.projects[0]?.id || "");
      })
      .catch((error) => {
        console.error("Failed to load billing plans", error);
        setMessage(localizedUiError(error, t, "plans.loadError"));
      })
      .finally(() => setLoading(false));
  }, [t]);

  useEffect(() => {
    if (!selectedId) { setAccess(null); return; }
    setParams((current) => { const next = new URLSearchParams(current); next.set("project", selectedId); return next; }, { replace: true });
    api.projectAccess(selectedId).then((result) => setAccess(result.access)).catch(() => setAccess(null));
  }, [selectedId, setParams]);

  useEffect(() => {
    if (params.get("billing") === "cancelled") { setMessage(t("plans.cancelled")); return; }
    if (params.get("billing") !== "success" || !selectedId) return;
    let active = true, attempts = 0;
    setMessage(t("plans.confirming"));
    const verify = async () => {
      attempts += 1;
      try {
        const result = await api.projectAccess(selectedId);
        if (!active) return;
        setAccess(result.access);
        if (result.access.unlocked) { setMessage(t("plans.confirmed")); return; }
      } catch {}
      if (active && attempts < 12) window.setTimeout(verify, 1500);
      else if (active) setMessage(t("plans.bankPending"));
    };
    void verify();
    return () => { active = false; };
  }, [params, selectedId, t]);

  const selected = useMemo(() => projects.find((project) => project.id === selectedId), [projects, selectedId]);

  async function checkout(planId: "project" | "project_viva" | "group") {
    if (!selected) { setMessage(t("plans.selectProjectFirst")); return; }
    if (selected.collaborationMode === "group" && planId !== "group") { setMessage(t("plans.groupRequired")); return; }
    if (!configured) { setMessage(t(configured === false ? "plans.notConfigured" : "plans.loadError")); return; }
    setBusy(planId); setMessage("");
    try { const result = await api.createCheckout(planId, selected.id); window.location.assign(result.url); }
    catch (error: any) {
      console.error("Failed to create checkout", error);
      setMessage(localizedUiError(error, t, "plans.checkoutError"));
      setBusy("");
    }
  }

  // iOS app (App Store 3.1.1 / 3.1.3(b)): show the current plan status only — no prices, purchase buttons or links.
  if (isAppleNativeShell()) {
    const planName = access?.unlocked && access.planId ? t(`plans.plan.${access.planId}.name`) : t("plans.plan.preview.name");
    return <div className="mx-auto max-w-3xl space-y-6">
      <header className="text-center">
        <h1 className="text-3xl md:text-4xl font-black tracking-[-.05em]">{t("layout.navPlans")}</h1>
        <p className="body-copy mt-3">{t("plans.nativeManaged")}</p>
      </header>
      <section className="panel-flat rounded-[24px] p-4 md:p-5">
        <div className="grid md:grid-cols-[auto_minmax(0,1fr)_auto] gap-3 items-center">
          <span className="h-12 w-12 rounded-2xl tone-tile"><BookOpenCheck size={20} /></span>
          <label className="min-w-0"><span className="eyebrow">{t("plans.nativeProjectLabel")}</span>{loading ? <span className="field mt-2 flex items-center gap-2"><InlineLoader size={15}/> {t("plans.loadingProjects")}</span> : projects.length ? <select className="field mt-2" value={selectedId} onChange={(event) => setSelectedId(event.target.value)}>{projects.map((project) => <option key={project.id} value={project.id}>{project.title} · {project.course}</option>)}</select> : <p className="text-xs muted mt-2">{t("plans.noProject")}</p>}</label>
          {access?.unlocked && selected ? <Button asChild><Link to={`/app/project/${selected.id}`}>{t("plans.openProject")} <ArrowRight size={15} className="directional-icon" /></Link></Button> : null}
        </div>
        {selected && <div className="mt-3 flex flex-wrap gap-2 text-meta"><span className="rounded-full soft-bg px-3 py-1.5">{planName}</span>{access?.unlocked && <span className="rounded-full px-3 py-1.5 brand-soft-bg">{t("plans.active")}</span>}</div>}
      </section>
    </div>;
  }

  return <div className="mx-auto max-w-6xl space-y-8">
    <header className="text-center max-w-3xl mx-auto">
      <div className="student-proof-chip"><CreditCard size={14} /> {t("plans.chip")}</div>
      <h1 className="text-3xl md:text-5xl font-black tracking-[-.05em] mt-5">{t("plans.title")}</h1>
      <p className="body-copy mt-3">{t("plans.subtitle")}</p>
    </header>

    <section className="panel-flat rounded-[24px] p-4 md:p-5">
      <div className="grid md:grid-cols-[auto_minmax(0,1fr)_auto] gap-3 items-center">
        <span className="h-12 w-12 rounded-2xl tone-tile"><BookOpenCheck size={20} /></span>
        <label className="min-w-0"><span className="eyebrow">{t("plans.projectLabel")}</span>{loading ? <span className="field mt-2 flex items-center gap-2"><InlineLoader size={15}/> {t("plans.loadingProjects")}</span> : projects.length ? <select className="field mt-2" value={selectedId} onChange={(event) => setSelectedId(event.target.value)}>{projects.map((project) => <option key={project.id} value={project.id}>{project.title} · {project.course}</option>)}</select> : <p className="text-xs muted mt-2">{t("plans.noProject")}</p>}</label>
        {!projects.length && !loading ? <Button asChild><Link to="/app/upload">{t("plans.uploadAssignment")} <ArrowRight size={15} className="directional-icon" /></Link></Button> : access?.unlocked && selected ? <Button asChild><Link to={`/app/project/${selected.id}`}>{t("plans.openProject")} <ArrowRight size={15} className="directional-icon" /></Link></Button> : null}
      </div>
      {selected && <div className="mt-3 flex flex-wrap gap-2 text-meta"><span className="rounded-full soft-bg px-3 py-1.5">{selected.collaborationMode === "group" ? t("plans.groupProject") : t("plans.individualProject")}</span><span className={`rounded-full px-3 py-1.5 ${access?.unlocked ? "brand-soft-bg" : "bg-warning/10 text-warning"}`}>{access?.unlocked ? t("plans.unlocked") : t("plans.freePreview")}</span></div>}
    </section>

    {(message || configured === false) && <div role="status" className="rounded-2xl brand-soft-bg p-4 text-sm text-center">{message || t("plans.notConfigured")}</div>}

    <div className="plan-grid">
      {plans.map((plan) => {
        const Icon = ICONS[plan.id] || Sparkles;
        const paid = plan.id !== "preview";
        const popular = plan.id === "project";
        const groupMismatch = Boolean(selected?.collaborationMode === "group" && paid && plan.id !== "group");
        const payOff = paid && configured === false && !(access?.unlocked && access.planId === plan.id);
        const key = `plans.plan.${plan.id}`;
        return <article key={plan.id} className={`plan-card ${popular ? "is-popular" : ""} ${groupMismatch ? "opacity-80" : ""}`}>
          {popular && <span className="plan-card__popular">{t("plans.popular")}</span>}
          <span className="plan-card__icon"><Icon size={22} /></span>
          <h2>{t(`${key}.name`)}</h2>
          <div className="plan-price"><strong><bdi dir={locale === "ar" ? "rtl" : "ltr"}>{formatMoney(plan.amountUsd, currency, locale)}</bdi></strong></div>
          <p>{t(`${key}.description`)}</p>
          <Button className="w-full mt-auto" variant={paid ? "default" : "outline"} disabled={busy === plan.id || groupMismatch || payOff || (paid && access?.unlocked && access.planId === plan.id)} onClick={() => paid ? checkout(plan.id as "project" | "project_viva" | "group") : selected ? window.location.assign(`/app/project/${selected.id}`) : window.location.assign("/app/upload")}>{busy === plan.id ? <InlineLoader size={15}/> : access?.unlocked && access.planId === plan.id ? <Check size={15} /> : paid ? <LockKeyhole size={15} /> : <Sparkles size={15} />}{access?.unlocked && access.planId === plan.id ? t("plans.active") : groupMismatch ? t("plans.individualOnly") : payOff ? t("plans.unavailable") : paid ? t("plans.choose") : t("plans.startPreview")}</Button>
        </article>;
      })}
    </div>

    <section className="panel-flat rounded-[24px] p-4 md:p-5">
      <div className="overflow-x-auto">
        <table className="w-full text-sm sm:min-w-[520px] table-fixed sm:table-auto">
          <thead>
            <tr className="text-meta muted border-b hairline">
              <th scope="col" className="text-start py-3 font-semibold w-[31%] sm:w-auto"><span className="sr-only">{t("plans.title")}</span></th>
              {plans.map((plan) => <th key={plan.id} scope="col" className="py-3 px-1 font-semibold text-center align-bottom leading-snug">{t(`plans.plan.${plan.id}.name`)}</th>)}
            </tr>
          </thead>
          <tbody>
            <tr className="border-b hairline">
              <th scope="row" className="text-start py-3 font-semibold">{t("upload2.pages")}</th>
              {plans.map((plan) => <td key={plan.id} className="py-3 text-center mono-number"><bdi dir="ltr">{plan.pages}</bdi></td>)}
            </tr>
            {([["pw.tabWriter", "full_writer"], ["pw.tabViva", "viva"], ["pw.tabTeam", "collaboration"]] as const).map(([label, feature]) => (
              <tr key={feature} className="border-b hairline last:border-0">
                <th scope="row" className="text-start py-3 font-semibold">{t(label)}</th>
                {plans.map((plan) => {
                  const on = plan.id !== "preview" && (feature === "full_writer" || (feature === "viva" ? plan.id === "project_viva" || plan.id === "group" : plan.id === "group"));
                  return <td key={plan.id} className="py-3 text-center">{on ? <><span aria-hidden="true" className="inline-grid h-6 w-6 place-items-center rounded-full brand-soft-bg brand-text align-middle"><Check size={14} /></span><span className="sr-only">✓</span></> : <span className="muted" aria-label="—">—</span>}</td>;
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <ul className="mt-4 grid sm:grid-cols-3 gap-2 text-meta muted">
        <li className="flex gap-2"><Check size={14} className="shrink-0 brand-text" /> {t("plans.featureNoRenewal")}</li>
        <li className="flex gap-2"><Check size={14} className="shrink-0 brand-text" /> {t("plans.featureEvidence")}</li>
        <li className="flex gap-2"><Check size={14} className="shrink-0 brand-text" /> {t("plans.featureLanguages")}</li>
      </ul>
    </section>

    <div className="rounded-2xl border hairline p-4 flex flex-col sm:flex-row items-center justify-between gap-3 text-xs">{configured ? <span><strong>{t("plans.connection")}</strong> {`${t("plans.connectedVia")} ${provider}`}</span> : <span aria-hidden="true" />}<span className="muted">{t("plans.serverPriceNote")}</span></div>
  </div>;
}
