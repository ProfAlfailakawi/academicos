import React from "react";
import { Link, Navigate, useLocation } from "react-router";
import {
  ArrowRight, BookOpenCheck, Check, FilePenLine, FileSearch,
  GraduationCap, Languages, MessageCircleQuestion, ScanSearch, ShieldCheck,
  Sparkles, UploadCloud, Users,
} from "lucide-react";
import { Button } from "../components/ui/button";
import { Logo } from "../components/brand/Logo";
import { useHeroEntrance } from "../components/brand/HeroEntrance";
import { Overture, useOverture } from "../components/brand/Overture";
import { JourneyFlow } from "../components/dna/JourneyFlow";
import { DnaDraw } from "../components/dna/DnaKit";
import { LanguageSwitcher } from "../components/LanguageSwitcher";
import { ThemeSwitcher } from "../components/ThemeSwitcher";
import { useAuth } from "../contexts/AuthContext";
import { formatMoney, useI18n } from "../lib/i18n";
import { isAppleNativeShell } from "../lib/platform";

export function PublicHome() {
  const { t, locale } = useI18n();
  const [overtureActive, dismissOverture] = useOverture();
  const heroEntering = useHeroEntrance(!overtureActive);
  const journey = [
    { icon: FilePenLine, title: t("landing.writeTitle"), text: t("landing.writeText"), to: "/login", tone: "mint" },
    { icon: ScanSearch, title: t("landing.rescueTitle"), text: t("landing.rescueText"), to: "/login", tone: "sand" },
    { icon: GraduationCap, title: t("landing.examTitle"), text: t("landing.examText"), to: "/login", tone: "blue" },
  ];
  const projectPrice = formatMoney(6.99, "USD", locale);
  // iOS app (App Store 3.1.1 / 3.1.3(b)): no pricing link or section.
  const appleShell = isAppleNativeShell();
  // The app opens at "/". A signed-in person continues to their own screens, which is also where the
  // destinations are published that a Home Screen quick action waits for. Only on the first entry:
  // going back to this page on purpose stays here.
  const { user, loading } = useAuth();
  const { key } = useLocation();
  if (appleShell && !loading && user && key === "default") return <Navigate to="/app" replace />;
  return (
    <div className="public-shell min-h-screen bg-[var(--bg)] text-[var(--ink)]">
      {overtureActive && <Overture onDone={dismissOverture} />}
      <header className="public-header px-4 md:px-8 max-w-7xl mx-auto flex items-center justify-between gap-3">
        <Link to="/" className="min-h-11 flex items-center gap-3 focus-ring rounded-xl">
          <Logo markSize={40} caption={t("landing.tagline")} />
        </Link>
        <nav className="hidden lg:flex items-center gap-1 text-sm">
          <a href="#how" className="focus-ring rounded-xl px-3 py-2 muted hover:text-[var(--ink)]">{t("landing.navHow")}</a>
          {!appleShell && <a href="#pricing" className="focus-ring rounded-xl px-3 py-2 muted hover:text-[var(--ink)]">{t("landing.navPricing")}</a>}
          <a href="#teacher" className="focus-ring rounded-xl px-3 py-2 muted hover:text-[var(--ink)]">{t("landing.navTeacher")}</a>
        </nav>
        <div className="landing-head-actions flex items-center gap-2"><ThemeSwitcher compact /><LanguageSwitcher compact /><Button variant="ghost" asChild className="hidden sm:inline-flex"><Link to="/login">{t("landing.signIn")}</Link></Button><Button asChild><Link to="/login">{t("landing.tryNow")} <ArrowRight size={16} className="directional-icon" /></Link></Button></div>
      </header>

      <main>
        <section className={`public-student-hero hero-refresh overflow-hidden${heroEntering ? " is-entering" : ""}`}>
          <div className="max-w-7xl mx-auto px-4 md:px-8 pt-8 pb-12 md:pt-16 md:pb-20 grid lg:grid-cols-[1fr_1fr] gap-10 lg:gap-6 items-center">
            <div className="hero-refresh__copy">
              <div className="hero-refresh__eyebrow">{t("landing.globalChip")}</div>
              <h1 className="hero-refresh__title">{t("landing.heroLine1")}<br /><em>{t("landing.heroLine2")}</em></h1>
              <p className="hero-refresh__body">{t("landing.heroBody")}</p>
              <div className="flex flex-wrap gap-3 mt-8"><Button size="lg" asChild className="hero-refresh__primary"><Link to="/login">{t("landing.startProject")} <ArrowRight size={17} className="directional-icon" /></Link></Button><Button size="lg" variant="outline" asChild><a href="#how">{t("landing.seeJourney")}</a></Button></div>
              {!appleShell && <div className="hero-refresh__price"><b>{projectPrice}</b> {t("landing.perProject")}</div>}
              <div className="hero-refresh__proofs grid grid-cols-3 gap-2 mt-7 max-w-xl"><Proof icon={Languages} label={t("landing.proofLanguage")} /><Proof icon={ShieldCheck} label={t("landing.proofSources")} /><Proof icon={Users} label={t("landing.proofPersonal")}/></div>
            </div>
            <figure className="hero-refresh__visual" aria-label={`${t("landing.heroImageAlt")} — ${t("ui.exampleChipHint")}`}>
              <div className="hero-doc" aria-hidden="true">
                <div className="hero-doc__title">{t("landing.flowBuild")} · {t("landing.flowCheck")}</div>
                {[92, 100, 80, 88, 100, 60, 94, 70, 100, 85, 75, 90, 100, 55].map((w, i) => <div key={i} className={`hero-doc__line${i === 2 || i === 7 ? " is-flagged" : ""}${i === 6 || i === 11 ? " is-gap" : ""}`} style={{ width: `${w}%` }} />)}
              </div>
              <div className="hero-xray" aria-hidden="true">
                <div className="hero-xray__head"><span>{t("ui.projectXray")} <span className="example-chip">{t("ui.exampleChip")}</span></span><span className="hero-xray__ready">{t("landing.readyLabel")} 86%</span></div>
                <div className="hero-xray__rings">
                  <HeroRing value={91} label={t("landing.structure")} color="#3d4f9c" />
                  <HeroRing value={78} label={t("landing.sources")} color="#d2553f" />
                  <HeroRing value={88} label={t("landing.coherence")} color="#2f8a5f" />
                </div>
                <div className="hero-xray__finding is-ok"><Check size={14} /> {t("landing.findingGood")}</div>
                <div className="hero-xray__finding is-fix"><FileSearch size={14} /> {t("landing.findingWarn")}</div>
              </div>
              <div className="hero-viva" aria-hidden="true">
                <HeroRing value={7} max={12} display="12" color="#1e2a5a" size={78} />
                <div><strong>{t("landing.flowDefend")} <span className="example-chip">{t("ui.exampleChip")}</span></strong><span>{t("landing.flowDefendText")}</span></div>
              </div>
              <figcaption className="hero-refresh__note">{t("ui.exampleChipHint")}</figcaption>
            </figure>
          </div>
        </section>

        <section id="how" className="max-w-7xl mx-auto px-4 md:px-8 py-10 md:py-24">
          <div className="text-center max-w-2xl mx-auto"><div className="eyebrow brand-text">{t("landing.chooseGoal")}</div><h2 className="text-3xl md:text-5xl font-black tracking-[-.045em] mt-3">{t("landing.threeDoors")}</h2></div>
          <div className="journey-grid mt-6 md:mt-10">{journey.map((item) => <Journey key={item.title} {...item} />)}</div>
          <JourneyFlow className="mt-12" playKey="landing:how" items={[
            { key: "upload", icon: UploadCloud, title: t("landing.flowUpload"), text: t("landing.flowUploadText") },
            { key: "build", icon: FilePenLine, title: t("landing.flowBuild"), text: t("landing.flowBuildText") },
            { key: "check", icon: FileSearch, title: t("landing.flowCheck"), text: t("landing.flowCheckText") },
            { key: "defend", icon: MessageCircleQuestion, title: t("landing.flowDefend"), text: t("landing.flowDefendText") },
          ]} />
        </section>

        <section className="public-xray-section border-y hairline">
          <div className="max-w-7xl mx-auto px-4 md:px-8 py-10 md:py-16 grid lg:grid-cols-2 gap-6 md:gap-10 items-center">
            <div className="xray-visual panel">
              <div className="flex items-center justify-between gap-2 flex-wrap"><span className="eyebrow">{t("ui.projectXray")} <span className="example-chip" title={t("ui.exampleChipHint")}>{t("ui.exampleChip")}</span></span><span className="quality-badge">{t("landing.readyLabel")} 86%</span></div>
              <DnaDraw playKey="landing:xray" className="xray-score-grid mt-7"><Score value="91" label={t("landing.structure")} /><Score value="78" label={t("landing.sources")} /><Score value="88" label={t("landing.coherence")} /></DnaDraw>
              <div className="xray-finding mt-6"><Check size={16} /> {t("landing.findingGood")}</div>
              <div className="xray-finding xray-finding--warn"><FileSearch size={16} /> {t("landing.findingWarn")}</div>
            </div>
            <div>
              <div className="eyebrow brand-text">{t("landing.guardianEyebrow")}</div><h2 className="text-3xl md:text-5xl font-black tracking-[-.045em] mt-3">{t("landing.guardianTitle")}</h2>
              <p className="body-copy text-base mt-5">{t("landing.guardianBody")}</p>
              <ul className="feature-check-list mt-6"><li><ShieldCheck size={18} /> {t("landing.guardianSource")}</li><li><Sparkles size={18} /> {t("landing.guardianAdaptive")}</li><li><BookOpenCheck size={18} /> {t("landing.guardianHistory")}</li></ul>
            </div>
          </div>
        </section>

        {!appleShell && (
        <section id="pricing" className="max-w-7xl mx-auto px-4 md:px-8 py-10 md:py-24">
          <div className="pricing-preview">
            <div><div className="eyebrow">{t("landing.studentPrice")}</div><h2 className="text-3xl md:text-5xl font-black tracking-[-.045em] mt-3">{t("landing.priceHeadline").replace("{price}", projectPrice)}</h2><p className="body-copy mt-4">{t("landing.priceBody")}</p></div>
            <div className="price-orbit"><span className="price-orbit__amount">{projectPrice}</span><span className="price-orbit__currency">{t("landing.perProject")}</span><Button asChild className="mt-5"><Link to="/login">{t("landing.seePlans")}</Link></Button></div>
          </div>
        </section>
        )}

        <section id="teacher" className="teacher-lite-strip surface-deep strip-deep">
          <div className="max-w-7xl mx-auto px-4 md:px-8 py-8 md:py-12 flex flex-col md:flex-row items-center justify-between gap-6">
            <div className="flex items-start gap-4"><span className="h-12 w-12 rounded-2xl bg-white/12 grid place-items-center shrink-0"><GraduationCap size={23} /></span><div><div className="eyebrow text-white/65">{t("pub.faculty.eyebrow")} · {t("landing.optional")}</div><h2 className="text-2xl font-bold mt-1">{t("landing.teacherTitle")}</h2></div></div>
            <Button variant="outline" asChild className="btn-on-deep"><Link to="/login">{t("landing.teacherSignIn")}</Link></Button>
          </div>
        </section>
      </main>

      <footer className="px-4 md:px-8 pt-8 pb-[max(2rem,env(safe-area-inset-bottom))]"><div className="max-w-7xl mx-auto flex flex-col sm:flex-row gap-4 justify-between text-xs muted"><span>AcademicOS — {t("landing.footerTag")}</span><span className="flex flex-wrap gap-x-2"><Link className="min-h-11 min-w-11 px-2 inline-flex items-center justify-center" to="/p/academic-integrity">{t("landing.integrity")}</Link><Link className="min-h-11 min-w-11 px-2 inline-flex items-center justify-center" to="/p/privacy">{t("landing.privacy")}</Link><Link className="min-h-11 min-w-11 px-2 inline-flex items-center justify-center" to="/p/terms">{t("landing.terms")}</Link><Link className="min-h-11 min-w-11 px-2 inline-flex items-center justify-center" to="/p/faq">{t("landing.faq")}</Link></span></div></footer>
    </div>
  );
}

function Proof({ icon: Icon, label }: { icon: React.ElementType; label: string }) { return <div className="proof-mini"><Icon size={17} /><span>{label}</span></div>; }
function Journey({ icon: Icon, title, text, to, tone }: { icon: React.ElementType; title: string; text: string; to: string; tone: string }) { return <Link to={to} className={`journey-card journey-card--${tone} focus-ring`}><span className="journey-card__icon"><Icon size={32} /></span><div><h3>{title}</h3><p>{text}</p></div><ArrowRight size={20} className="journey-card__arrow directional-icon" /></Link>; }
function Score({ value, label }: { value: string; label: string }) { return <div className="xray-score" style={{ ["--xray-score" as string]: value } as React.CSSProperties}><strong>{value}</strong><span>{label}</span></div>; }

/** Decorative example gauge for the landing preview (illustrative values only). */
function HeroRing({ value, max = 100, label, color, size = 92, display }: { value: number; max?: number; label?: string; color: string; size?: number; display?: string }) {
  const c = size / 2, r = size * 0.36, sweep = 270, a0 = 135;
  const pt = (a: number, rad: number) => [c + rad * Math.cos(a * Math.PI / 180), c + rad * Math.sin(a * Math.PI / 180)];
  const arc = (a1: number, a2: number) => { const [x0, y0] = pt(a1, r), [x1, y1] = pt(a2, r); return `M${x0} ${y0}A${r} ${r} 0 ${a2 - a1 > 180 ? 1 : 0} 1 ${x1} ${y1}`; };
  const end = a0 + sweep * Math.min(value / max, 1);
  const [hx, hy] = pt(end, r);
  const id = `hr-${label ?? "v"}-${value}`.replace(/[^a-z0-9-]/gi, "");
  return (
    <div className="hero-ring">
      <div className="hero-ring__dial" style={{ width: size, height: size }}>
        <svg viewBox={`0 0 ${size} ${size}`} width={size} height={size}>
          <defs><linearGradient id={id} x1="0" x2="1"><stop offset="0" stopColor={color} stopOpacity=".25" /><stop offset="1" stopColor={color} /></linearGradient></defs>
          <path d={arc(a0, a0 + sweep)} fill="none" className="hero-ring__track" strokeWidth={3} strokeLinecap="round" />
          <path d={arc(a0, end)} fill="none" stroke={`url(#${id})`} strokeWidth={3} strokeLinecap="round" />
          {Array.from({ length: 41 }, (_, i) => { const a = a0 + sweep * i / 40, big = i % 10 === 0; const [x0, y0] = pt(a, r + size * .06), [x1, y1] = pt(a, r + size * (big ? .095 : .08)); return <line key={i} x1={x0} y1={y0} x2={x1} y2={y1} className="hero-ring__tick" strokeWidth={big ? 1.6 : .8} opacity={big ? .9 : .55} />; })}
          <circle cx={hx} cy={hy} r={size * .045} fill={color} opacity=".18" /><circle cx={hx} cy={hy} r={size * .02} fill={color} />
        </svg>
        <b>{display ?? value}</b>
      </div>
      {label && <small>{label}</small>}
    </div>
  );
}
