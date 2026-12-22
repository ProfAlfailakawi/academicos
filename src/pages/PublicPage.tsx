import { PublicHeader } from "../components/PublicHeader";
import React, { useEffect, useState } from "react";
import { Link, Navigate, useParams } from "react-router";
import { ArrowRight, CheckCircle2, ShieldCheck } from "lucide-react";
import { Button } from "../components/ui/button";
import { api } from "../lib/api";
import { formatMoney, useI18n } from "../lib/i18n";
import { isAppleNativeShell } from "../lib/platform";

type PageContent = {
  eyebrow: string;
  title: string;
  intro: string;
  points: string[];
  note?: string;
};
// القيم أدناه مفاتيح تدويل ثابتة (namespace: pub.) تُترجم عند العرض عبر t().
const pages: Record<string, PageContent> = {
  students: {
    eyebrow: "pub.students.eyebrow",
    title: "pub.students.title",
    intro: "pub.students.intro",
    points: [
      "pub.students.point1",
      "pub.students.point2",
      "pub.students.point3",
      "pub.students.point4",
    ],
  },
  faculty: {
    eyebrow: "pub.faculty.eyebrow",
    title: "pub.faculty.title",
    intro: "pub.faculty.intro",
    points: [
      "pub.faculty.point1",
      "pub.faculty.point2",
      "pub.faculty.point3",
      "pub.faculty.point4",
    ],
  },
  universities: {
    eyebrow: "pub.universities.eyebrow",
    title: "pub.universities.title",
    intro: "pub.universities.intro",
    points: [
      "pub.universities.point1",
      "pub.universities.point2",
      "pub.universities.point3",
      "pub.universities.point4",
    ],
  },
  governments: {
    eyebrow: "pub.governments.eyebrow",
    title: "pub.governments.title",
    intro: "pub.governments.intro",
    points: [
      "pub.governments.point1",
      "pub.governments.point2",
      "pub.governments.point3",
      "pub.governments.point4",
    ],
    note: "pub.governments.note",
  },
  employers: {
    eyebrow: "pub.employers.eyebrow",
    title: "pub.employers.title",
    intro: "pub.employers.intro",
    points: [
      "pub.employers.point1",
      "pub.employers.point2",
      "pub.employers.point3",
      "pub.employers.point4",
    ],
    note: "pub.employers.note",
  },
  pricing: {
    eyebrow: "pub.pricing.eyebrow",
    title: "pub.pricing.title",
    intro: "pub.pricing.intro",
    points: [
      "pub.pricing.point1",
      "pub.pricing.point2",
      "pub.pricing.point3",
      "pub.pricing.point4",
    ],
    note: "pub.pricing.note",
  },
  security: {
    eyebrow: "pub.security.eyebrow",
    title: "pub.security.title",
    intro: "pub.security.intro",
    points: [
      "pub.security.point1",
      "pub.security.point2",
      "pub.security.point3",
      "pub.security.point4",
    ],
  },
  "academic-integrity": {
    eyebrow: "pub.academicIntegrity.eyebrow",
    title: "pub.academicIntegrity.title",
    intro: "pub.academicIntegrity.intro",
    points: [
      "pub.academicIntegrity.point1",
      "pub.academicIntegrity.point2",
      "pub.academicIntegrity.point3",
      "pub.academicIntegrity.point4",
    ],
  },
  about: {
    eyebrow: "pub.about.eyebrow",
    title: "pub.about.title",
    intro: "pub.about.intro",
    points: [
      "pub.about.point1",
      "pub.about.point2",
      "pub.about.point3",
      "pub.about.point4",
    ],
  },
  contact: {
    eyebrow: "pub.contact.eyebrow",
    title: "pub.contact.title",
    intro: "pub.contact.intro",
    points: [
      "pub.contact.point1",
      "pub.contact.point2",
      "pub.contact.point3",
      "pub.contact.point4",
    ],
  },
  faq: {
    eyebrow: "pub.faq.eyebrow",
    title: "pub.faq.title",
    intro: "pub.faq.intro",
    points: [
      "pub.faq.point1",
      "pub.faq.point2",
      "pub.faq.point3",
      "pub.faq.point4",
    ],
  },
  terms: {
    eyebrow: "pub.terms.eyebrow",
    title: "pub.terms.title",
    intro: "pub.terms.intro",
    points: [
      "pub.terms.point1",
      "pub.terms.point2",
      "pub.terms.point3",
      "pub.terms.point4",
    ],
    note: "pub.terms.note",
  },
  privacy: {
    eyebrow: "pub.privacy.eyebrow",
    title: "pub.privacy.title",
    intro: "pub.privacy.intro",
    points: [
      "pub.privacy.point1",
      "pub.privacy.point2",
      "pub.privacy.point3",
      "pub.privacy.point4",
    ],
    note: "pub.privacy.note",
  },
  "acceptable-use": {
    eyebrow: "pub.acceptableUse.eyebrow",
    title: "pub.acceptableUse.title",
    intro: "pub.acceptableUse.intro",
    points: [
      "pub.acceptableUse.point1",
      "pub.acceptableUse.point2",
      "pub.acceptableUse.point3",
      "pub.acceptableUse.point4",
    ],
    note: "pub.acceptableUse.note",
  },
  "ai-policy": {
    eyebrow: "pub.aiPolicy.eyebrow",
    title: "pub.aiPolicy.title",
    intro: "pub.aiPolicy.intro",
    points: [
      "pub.aiPolicy.point1",
      "pub.aiPolicy.point2",
      "pub.aiPolicy.point3",
      "pub.aiPolicy.point4",
    ],
  },
  accessibility: {
    eyebrow: "pub.accessibility.eyebrow",
    title: "pub.accessibility.title",
    intro: "pub.accessibility.intro",
    points: [
      "pub.accessibility.point1",
      "pub.accessibility.point2",
      "pub.accessibility.point3",
      "pub.accessibility.point4",
    ],
    note: "pub.accessibility.note",
  },
};

const PRICING_CARDS = [
  { id: "preview", amount: 0, pages: 3, popular: false },
  { id: "project", amount: 6.99, pages: 20, popular: true },
  { id: "project_viva", amount: 8.99, pages: 25, popular: false },
  { id: "group", amount: 12.99, pages: 35, popular: false },
];

function PricingCards() {
  const { t, locale } = useI18n();
  // زرّ باقةٍ مدفوعة لا يُعرض حين يقول الخادم إن الدفع غير مفعّل؛ وإن تعذّرت القراءة بقي كما هو.
  const [payOff, setPayOff] = useState(false);
  useEffect(() => {
    let live = true;
    api.health().then((h) => live && setPayOff(h.billing?.configured === false)).catch(() => {});
    return () => { live = false; };
  }, []);
  return (
    <>
    {payOff && <p role="status" className="rounded-2xl brand-soft-bg p-4 text-sm text-center mt-10">{t("plans.notConfigured")}</p>}
    <div className={`grid gap-4 sm:grid-cols-2 lg:grid-cols-4 ${payOff ? "mt-4" : "mt-10"}`} role="list">
      {PRICING_CARDS.map((p) => (
        <div key={p.id} role="listitem" className={`panel-flat rounded-3xl p-6 flex flex-col gap-4 ${p.popular ? "ring-2 ring-[var(--brand)]" : ""}`}>
          <div className="flex items-center justify-between gap-2">
            <h2 className="text-base font-semibold">{t(`plans.plan.${p.id}.name`)}</h2>
            {p.popular && <span className="text-[11px] brand-text font-semibold">{t("plans.popular")}</span>}
          </div>
          <div>
            <div className="text-4xl font-semibold tracking-tight" dir="ltr">{formatMoney(p.amount, "USD", locale)}</div>
            <div className="text-xs muted mt-1">{t("pub.pricing.pagesUpTo").replace("{n}", String(p.pages))}</div>
          </div>
          <p className="text-sm leading-6 muted flex-1">{t(`plans.plan.${p.id}.description`)}</p>
          {payOff && p.amount > 0 ? (
            <Button disabled variant="outline">{t("plans.unavailable")}</Button>
          ) : (
            <Button asChild variant={p.popular ? "default" : "outline"}>
              <Link to="/app/plans">{p.amount === 0 ? t("plans.startPreview") : t("plans.choose")}</Link>
            </Button>
          )}
        </div>
      ))}
    </div>
    </>
  );
}

export function PublicPage() {
  const { t } = useI18n();
  const { slug = "about" } = useParams();
  const pageTitle = t((pages[slug] || pages.about).eyebrow);
  useEffect(() => {
    const previous = document.title;
    document.title = `${pageTitle} · AcademicOS`;
    return () => { document.title = previous; };
  }, [pageTitle]);
  if (["universities", "governments", "employers"].includes(slug))
    return <Navigate to="/" replace />;
  // iOS app (App Store 3.1.1 / 3.1.3(b)): the pricing page is not shown there.
  if (slug === "pricing" && isAppleNativeShell()) return <Navigate to="/" replace />;
  const c = pages[slug] || pages.about;
  return (
    <div className="duo-doc min-h-screen bg-[var(--bg)]">
      <div className="px-4 md:px-8 pt-3">
        <PublicHeader
          className="max-w-7xl"
          aside={
            <>
              <Button variant="ghost" asChild className="hidden sm:inline-flex">
                <Link to="/">{t("pub.nav.home")}</Link>
              </Button>
              <Button asChild>
                <Link to="/app">
                  {t("pub.nav.open")} <ArrowRight size={15} className="directional-icon" />
                </Link>
              </Button>
            </>
          }
        />
      </div>
      <main className="border-y hairline paper-grid">
        <div className="max-w-5xl mx-auto px-4 md:px-8 py-20 md:py-28">
          <div className="eyebrow brand-text">{t(c.eyebrow)}</div>
          <h1 className="text-3xl md:text-5xl font-semibold tracking-[-.04em] leading-[1.15] mt-4 max-w-4xl text-balance">
            {t(c.title)}
          </h1>
          <p className="text-base md:text-lg leading-8 muted mt-6 max-w-3xl">
            {t(c.intro)}
          </p>
          {slug === "pricing" ? <PricingCards /> : <div className="grid md:grid-cols-2 gap-3 mt-10">
            {c.points.filter((x) => !(x === "pub.terms.point3" && isAppleNativeShell())).map((x) => (
              <div key={x} className="panel-flat rounded-2xl p-5 flex gap-3">
                <CheckCircle2
                  size={18}
                  className="brand-text shrink-0 mt-0.5"
                />
                <span className="text-sm leading-6">{t(x)}</span>
              </div>
            ))}
          </div>}
          {slug === "security" && (
            <div className="mt-6 flex flex-wrap gap-2">
              <Button asChild variant="outline">
                <Link to="/security-report">{t("pub.security.reportingBtn")}</Link>
              </Button>
              <Button asChild variant="ghost">
                <Link to="/status">{t("pub.security.statusBtn")}</Link>
              </Button>
            </div>
          )}
          {c.note && (
            <div className="mt-6 rounded-2xl border hairline bg-[var(--panel)] p-5 flex gap-3">
              <ShieldCheck size={18} className="brand-text shrink-0" />
              <p className="body-copy">{t(c.note)}</p>
            </div>
          )}
        </div>
      </main>
      <footer className="px-4 md:px-8 py-8">
        <div className="max-w-5xl mx-auto text-xs muted">
          {t("pub.footer.tagline")}
        </div>
      </footer>
    </div>
  );
}
