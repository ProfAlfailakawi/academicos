import React, { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { NavLink, Outlet, useLocation, useNavigate } from "react-router";
import { publishNativeNav } from "../native/nativeNav";
import { rememberAppDemo } from "../lib/app-demo-memory";
import { buildNativeData, clearNativeData, publishNativeData, registerNativeRequest } from "../native/nativeData";
import { androidLiveAvailable, clearAndroidLiveAndWait, setActiveAndroidLiveUser } from "../native/androidLive";
import { ThemeSwitcher } from "./ThemeSwitcher";
import { onNativePushOpened } from "../lib/native-push";
import {
  Command,
  CreditCard,
  FolderKanban,
  GraduationCap,
  Home,
  Building2,
  Boxes,
  PlugZap,
  UsersRound,
  Headphones,
  Network,
  ArrowRight,
  Archive,
  Award,
  Bell,
  CalendarDays,
  FlaskConical,
  LogOut,
  MailOpen,
  Menu,
  Plus,
  RefreshCw,
  Search,
  ServerCog,
  Settings,
  ShieldCheck,
  Sparkles,
  UserRound,
  X,
} from "lucide-react";
import { cn } from "../lib/utils";
import { useAuth } from "../contexts/AuthContext";
import { api, readDemoRole, DEMO_ROLE_KEY, nativeApiRequest } from "../lib/api";
import { Button } from "./ui/button";
import { predictNext, recordNavigation } from "../lib/predictiveNavigation";
import { formatDateTime, useI18n } from "../lib/i18n";
import { LogoMark, Wordmark } from "./brand/Logo";
import { LanguageSwitcher } from "./LanguageSwitcher";
import { roleTranslationKey } from "../lib/role-labels";
import { useDialogA11y } from "./AppDialog";
import { OfflineBanner } from "./OfflineBanner";
import { isAppleNativeShell } from "../lib/platform";

type NavItem = {
  to: string;
  label: string;
  short: string;
  icon: React.ElementType;
  end?: boolean;
};
const studentNav: NavItem[] = [
  { to: "/app", label: "layout.navHome", short: "layout.navHome", icon: Home, end: true },
  { to: "/app/projects", label: "layout.navProjects", short: "layout.navProjects", icon: FolderKanban },
  { to: "/app/learn", label: "layout.navLearn", short: "layout.navLearnShort", icon: Sparkles },
  { to: "/app/plans", label: "layout.navPlans", short: "layout.navPricing", icon: CreditCard },
];
const sharedUtilityNav: NavItem[] = [
  { to: "/app/notifications", label: "layout.navNotifications", short: "layout.navNotifications", icon: Bell },
  { to: "/app/calendar", label: "layout.navCalendar", short: "layout.navCalendar", icon: CalendarDays },
  { to: "/app/invitations", label: "layout.navInvitations", short: "layout.navInvitationsShort", icon: MailOpen },
  { to: "/app/jobs", label: "layout.navJobs", short: "layout.navJobsShort", icon: ServerCog },
];
const studentUtilityNav: NavItem[] = [
  { to: "/app/skills", label: "layout.navSkills", short: "layout.navSkillsShort", icon: Award },
  { to: "/app/passport", label: "layout.navPassport", short: "layout.navPassportShort", icon: ShieldCheck },
  { to: "/app/archive", label: "layout.navArchive", short: "layout.navArchive", icon: Archive },
];

export function Layout() {
  const { t, locale } = useI18n();
  const appName = String(locale).startsWith("ar") ? "أكاديمك" : "AcademicOS";
  const { user, logout, resendVerification, demo, resetDemo, endDemo } = useAuth();
  /* تبديل الدور داخل البيئة التجريبية. إعادة التحميل مقصودة: الشاشات تُبنى على
     الدور عند الإقلاع، فتبديلٌ في منتصف العمر يترك نصفَ واجهةٍ من دورٍ ونصفَها
     من آخر — وهو ما يراه من يُعرض عليه المنتج. */
  const [demoRole, setDemoRoleState] = React.useState(() => readDemoRole() || "professor");
  const setDemoRole = (role: string) => {
    setDemoRoleState(role);
    try {
      window.sessionStorage.setItem(DEMO_ROLE_KEY, role);
      rememberAppDemo(role);
    } catch {
      /* تخزين محجوب: يبقى الدور الحالي ولا يُكسر شيء. */
    }
    window.location.reload();
  };
  const [menuOpen, setMenuOpen] = useState(false);
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [verificationSent, setVerificationSent] = useState(false);
  const [verificationError, setVerificationError] = useState("");
  const [featureFlags, setFeatureFlags] = useState<Record<string, boolean>>({
    ProfessorOS: true,
  });
  const [serviceNotice, setServiceNotice] = useState<{
    incident?: string;
    maintenance?: boolean;
  }>({});
  const [branding, setBranding] = useState<{
    institutionName?: string;
    logoUrl?: string;
    primaryColor?: string;
    accentColor?: string;
  }>({});
  const location = useLocation();
  const navigate = useNavigate();
  const previousPath = useRef<string | null>(null);
  const menuButtonRef = useRef<HTMLButtonElement>(null);
  const mobileMenuRef = useRef<HTMLElement>(null);
  const paletteRef = useRef<HTMLDivElement>(null);
  useDialogA11y(paletteRef, { open: paletteOpen, onClose: () => setPaletteOpen(false) });
  const menuWasOpen = useRef(false);

  useEffect(() => {
    setMenuOpen(false);
  }, [location.pathname]);
  /* لمسُ تنبيهٍ من iOS يفتح وجهته داخل التطبيق — مسارٌ نسبي من خادمنا وحده. */
  useEffect(() => {
    let stop = () => {};
    void onNativePushOpened((url, actionId) => {
      /* زرّ «كل الإشعارات» في تنبيه النظام يفتح مركز الإشعارات نفسه؛ أي معرّف آخر يتبع رابط التنبيه. */
      if (actionId === "all") { navigate("/app/notifications"); return; }
      if (url.startsWith("/") && !url.startsWith("//")) navigate(url);
    }).then((fn) => {
      stop = fn;
    });
    return () => stop();
  }, [navigate]);
  useEffect(() => {
    if (user) {
      api
        .health()
        .then((h) =>
          setServiceNotice({
            incident: h.incidentBanner,
            maintenance: h.maintenance,
          }),
        )
        .catch((error) => {
          console.error("Failed to load service health", error);
        });
      api
        .featureFlags()
        .then((r) =>
          setFeatureFlags(
            Object.fromEntries(r.flags.map((f) => [f.key, f.enabled])),
          ),
        )
        .catch((error) => {
          console.error("Failed to load feature flags", error);
        });
      api
        .branding()
        .then((r) => setBranding(r.branding))
        .catch(() => setBranding({}));
    }
  }, [user?.id]);
  useEffect(() => {
    const root = document.documentElement;
    const previousTitle = document.title;
    const names = ["--brand", "--accent", "--brand-soft", "--brand-2"];
    const previous = Object.fromEntries(
      names.map((n) => [n, root.style.getPropertyValue(n)]),
    );
    if (branding.primaryColor) {
      root.style.setProperty("--brand", branding.primaryColor);
      root.style.setProperty(
        "--brand-2",
        `color-mix(in srgb, ${branding.primaryColor} 78%, black)`,
      );
      root.style.setProperty(
        "--brand-soft",
        `color-mix(in srgb, ${branding.primaryColor} 16%, var(--panel))`,
      );
    }
    if (branding.accentColor)
      root.style.setProperty("--accent", branding.accentColor);
    document.title = branding.institutionName
      ? `${branding.institutionName} · AcademicOS`
      : "AcademicOS";
    return () => {
      for (const name of names) {
        const value = previous[name];
        value
          ? root.style.setProperty(name, value)
          : root.style.removeProperty(name);
      }
      document.title = previousTitle;
    };
  }, [branding.primaryColor, branding.accentColor, branding.institutionName]);
  useEffect(() => {
    const handler = (event: KeyboardEvent) => {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
        // Inside an Apple app build that has the native assistant, ⌘K belongs to the app (its search is ⌘F there).
        const root = document.documentElement;
        if (root.hasAttribute("data-native-shell") && root.hasAttribute("data-native-assistant")) return;
        event.preventDefault();
        setPaletteOpen((v) => !v);
      }
      if (event.key === "Escape") {
        setPaletteOpen(false);
        setMenuOpen(false);
      }
    };
    const openPalette = () => setPaletteOpen(true);
    window.addEventListener("keydown", handler);
    window.addEventListener("academicos:open-palette", openPalette);
    return () => {
      window.removeEventListener("keydown", handler);
      window.removeEventListener("academicos:open-palette", openPalette);
    };
  }, []);
  useEffect(() => {
    if (!menuOpen) {
      if (menuWasOpen.current) menuButtonRef.current?.focus();
      menuWasOpen.current = false;
      return;
    }
    menuWasOpen.current = true;
    const previousOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    const trapFocus = (event: KeyboardEvent) => {
      if (event.key !== "Tab" || !mobileMenuRef.current) return;
      const focusable = Array.from(
        mobileMenuRef.current.querySelectorAll<HTMLElement>(
          'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])',
        ),
      ).filter((element) => element.offsetParent !== null);
      if (!focusable.length) return;
      const first = focusable[0],
        last = focusable[focusable.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    };
    document.addEventListener("keydown", trapFocus);
    return () => {
      document.body.style.overflow = previousOverflow;
      document.removeEventListener("keydown", trapFocus);
    };
  }, [menuOpen]);

  const studentMode = Boolean(
    user && ["student", "student_group_leader"].includes(user.role),
  );
  const canFaculty = Boolean(
    featureFlags.ProfessorOS !== false &&
    user &&
    [
      "professor",
      "course_coordinator",
      "department_admin",
      "college_admin",
      "university_admin",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  const canUserAdmin = Boolean(
    user &&
    ["university_admin", "admin", "superadmin", "root_owner"].includes(
      user.role,
    ),
  );
  const canTeacherRequests = Boolean(
    user && ["admin", "superadmin", "root_owner"].includes(user.role),
  );
  const canSupport = Boolean(
    user &&
    [
      "support_agent",
      "trust_safety_admin",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  const canControl = Boolean(
    user &&
    [
      "department_admin",
      "college_admin",
      "university_admin",
      "ai_governance_officer",
      "accreditation_officer",
      "national_admin",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  const canCurriculum = Boolean(
    user &&
    [
      "department_admin",
      "college_admin",
      "university_admin",
      "ai_governance_officer",
      "accreditation_officer",
      "national_admin",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  const canPlatform = Boolean(
    user &&
    [
      "university_admin",
      "national_admin",
      "finance_admin",
      "trust_safety_admin",
      "admin",
      "superadmin",
      "root_owner",
    ].includes(user.role),
  );
  const academicWorkMode = studentMode;
  const nav = useMemo(
    () =>
      studentMode
        ? isAppleNativeShell()
          ? // iOS app (App Store 3.1.1): no Plans/Pricing entry; Settings keeps the dock at four items.
            [...studentNav.filter((item) => item.to !== "/app/plans"), { to: "/app/settings", label: "layout.navSettings", short: "layout.navSettings", icon: Settings }]
          : studentNav
        : [
            {
              to: "/app",
              label: "layout.navHome",
              short: "layout.navHome",
              icon: Home,
              end: true,
            },
            ...(canFaculty
              ? [
                  {
                    to: "/app/professor",
                    label: "layout.navProfessor",
                    short: "layout.navCourses",
                    icon: GraduationCap,
                  } as NavItem,
                ]
              : []),
            ...(canControl
              ? [{ to: "/app/control", label: "layout.navControl", short: "layout.navControlShort", icon: Building2 } as NavItem]
              : []),
            ...(canCurriculum
              ? [{ to: "/app/curriculum-twin", label: "layout.navCurriculum", short: "layout.navCurriculumShort", icon: Network } as NavItem]
              : []),
            ...(canPlatform
              ? [
                  { to: "/app/platform", label: "layout.navPlatform", short: "layout.navPlatformShort", icon: Boxes } as NavItem,
                  { to: "/app/integrations", label: "layout.navIntegrations", short: "layout.navIntegrationsShort", icon: PlugZap } as NavItem,
                ]
              : []),
            ...(canUserAdmin
              ? [{ to: "/app/users", label: "layout.navUsers", short: "layout.navUsersShort", icon: UsersRound } as NavItem]
              : []),
            ...(canTeacherRequests
              ? [{ to: "/app/teacher-requests", label: "layout.navTeacherRequests", short: "layout.navTeacherRequestsShort", icon: GraduationCap } as NavItem]
              : []),
            ...(canSupport
              ? [{ to: "/app/support-console", label: "layout.navSupportConsole", short: "layout.navSupportShort", icon: Headphones } as NavItem]
              : []),
            {
              to: "/app/search",
              label: "layout.navSearch",
              short: "layout.navSearchShort",
              icon: Search,
            },
            {
              to: "/app/settings",
              label: "layout.navSettings",
              short: "layout.navSettings",
              icon: Settings,
            },
          ],
    [
      studentMode,
      canFaculty,
      canUserAdmin,
      canTeacherRequests,
      canSupport,
      canControl,
      canCurriculum,
      canPlatform,
    ],
  );
  const utilityNav = useMemo(
    () => [...sharedUtilityNav, ...(studentMode ? studentUtilityNav : [])],
    [studentMode],
  );
  // تطبيق Apple (NativeShell.swift): وجهات الحساب نفسها شريطَ تبويبات أصليًّا وشريطًا جانبيًّا؛ الاختيار ينادي navigate نفسها.
  useEffect(() => {
    const SYM: Record<string, string> = { "/app": "house", "/app/professor": "books.vertical", "/app/projects": "folder", "/app/learn": "sparkles", "/app/plans": "creditcard", "/app/settings": "gearshape", "/app/notifications": "bell", "/app/calendar": "calendar", "/app/invitations": "envelope.open", "/app/jobs": "server.rack", "/app/skills": "rosette", "/app/passport": "checkmark.shield", "/app/archive": "archivebox", "/app/control": "building.2", "/app/curriculum-twin": "point.3.connected.trianglepath.dotted", "/app/platform": "square.stack.3d.up", "/app/integrations": "powerplug", "/app/users": "person.2", "/app/teacher-requests": "graduationcap", "/app/support-console": "headphones", "/app/search": "magnifyingglass", "/app/upload": "plus.circle" };
    const en = String(locale).startsWith("en");
    const main = nav.filter((item) => item.to !== "/app/search");
    const tabs = new Set(main.slice(0, 4).map((item) => item.to));
    const seen = new Set<string>();
    // زرّ «إضافة» المركزي في الشريط السفلي للويب يختفي داخل الغلاف الأصلي؛ فيبقى هدفه (رفع تكليف) وجهةً أصلية للطالب.
    const addTarget: NavItem[] = academicWorkMode ? [{ to: "/app/upload", label: "plans.uploadAssignment", short: "plans.uploadAssignment", icon: Plus }] : [];
    const items = [...main, ...addTarget, ...utilityNav].filter((item) => !seen.has(item.to) && seen.add(item.to)).map((item) => ({
      id: item.to, label: t(item.short), symbol: SYM[item.to] ?? "circle", tab: tabs.has(item.to),
      group: tabs.has(item.to) ? undefined : (main.includes(item) || addTarget.includes(item)) ? (en ? "Workspace" : "مساحة العمل") : (en ? "Tools" : "أدوات"),
    }));
    const active = [...items].sort((a, b) => b.id.length - a.id.length).find((i) => location.pathname === i.id || (i.id !== "/app" && location.pathname.startsWith(i.id + "/")))?.id ?? (location.pathname === "/app" ? "/app" : null);
    publishNativeNav({ items, active, search: true }, {
      open: (id) => navigate(id),
      search: () => setPaletteOpen(true),
      // «الحساب والإعدادات» في «المزيد» والشريط الجانبي: درج الحساب نفسه (المظهر والخروج). signature.css يُظهره على أي عرض داخل الغلاف.
      account: () => setMenuOpen(true),
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [nav, utilityNav, location.pathname, locale, academicWorkMode]);
  useEffect(() => () => publishNativeNav(null), []);
  // الشاشات الأصلية (apple/ios/App/App/Screens): لقطة قراءة صغيرة (الحساب والدور واللغة والمسار) ومنفّذ طلبات يعمل داخل الصفحة بجلستها.
  // لا أثر لها في المتصفح ولا في أندرويد: لا أحد يقرأ هذه المتغيّرات.
  useEffect(() => registerNativeRequest(nativeApiRequest), []);
  useEffect(() => {
    publishNativeData(
      buildNativeData({ accountId: user?.id, role: user?.role, authenticated: Boolean(user), locale: String(locale), path: location.pathname, demo }),
    );
  }, [user?.id, user?.role, locale, location.pathname, demo]);
  useEffect(() => () => clearNativeData(), []);
  useLayoutEffect(() => { setActiveAndroidLiveUser(user?.id && !demo ? user.id : ""); }, [user?.id, demo]);
  // أندرويد: بطاقة الموعد (إشعار بعدّ تنازلي) تتبع لوحة التحكم؛ تُقرأ هنا عند الدخول ثم كل 20 دقيقة والصفحة ظاهرة. لا أثر في المتصفح ولا في iPhone.
  useEffect(() => {
    if (!androidLiveAvailable()) return;
    if (!user?.id || demo) { void clearAndroidLiveAndWait(); return; }
    const refresh = () => { if (document.visibilityState === "visible") api.dashboard(user.id).catch(() => undefined); };
    refresh();
    const timer = window.setInterval(refresh, 20 * 60 * 1000);
    return () => window.clearInterval(timer);
  }, [user?.id, demo]);

  const normalizeSearch = (value: string) =>
    value.trim().toLocaleLowerCase(locale);
  const filtered = useMemo(() => {
    const needle = normalizeSearch(query);
    const matches = (item: NavItem) =>
      !needle ||
      normalizeSearch(t(item.label)).includes(needle) ||
      normalizeSearch(t(item.short)).includes(needle);
    return {
      primary: nav.filter(matches),
      utilities: utilityNav.filter(matches),
    };
  }, [query, nav, utilityNav, t, locale]);
  const predictionStorageKey = `academicos.predictive-nav.v1:${user?.id || user?.role || "anonymous"}`;
  const predictionPool = useMemo(
    () => [
      ...nav.map((item) => ({ to: item.to, label: t(item.label) })),
      ...utilityNav
        .filter((item) => item.to !== "/app/jobs")
        .map((item) => ({ to: item.to, label: t(item.label) })),
      ...(studentMode
        ? [
            { to: "/app/upload?mode=write", label: t("layout.actionWriteProject") },
            { to: "/app/upload?mode=rescue", label: t("layout.actionRescueDraft") },
          ]
        : []),
      { to: "/app/support", label: t("layout.navSupportShort") },
      { to: "/app/settings", label: t("layout.navSettings") },
      // تسميات مُترجمة لمسارات التوقّع المتعلَّمة (بالتوقيع لا بالرابط الكامل).
      { to: "/app/project/:id", label: t("layout.navProjects") },
      { to: "/app/course/:id", label: t("layout.navCoursesShort") },
      { to: "/app/upload", label: t("layout.actionAnalyzeAssignment") },
      { to: "/app/semester", label: t("layout.actionCurrentSemester") },
      { to: "/app/integrations", label: t("layout.navIntegrations") },
    ],
    [nav, utilityNav, studentMode, t],
  );
  const prediction = useMemo(
    () =>
      user
        ? predictNext(
            predictionStorageKey,
            location.pathname,
            user.role,
            predictionPool,
          )
        : null,
    [predictionStorageKey, location.pathname, user?.role, predictionPool],
  );

  useEffect(() => {
    if (!user) return;
    recordNavigation(
      predictionStorageKey,
      previousPath.current,
      location.pathname,
    );
    previousPath.current = location.pathname;
  }, [location.pathname, predictionStorageKey, user?.id]);

  const goToPrediction = () => {
    if (prediction) navigate(prediction.to);
  };
  const primaryWorkTarget = academicWorkMode
    ? "/app/upload"
    : canFaculty
      ? "/app/professor"
      : canControl
        ? "/app/control"
        : canSupport
          ? "/app/support-console"
          : canPlatform
            ? "/app/platform"
            : "/app/search";

  return (
    <div className="app-shell app-surface min-h-screen">
      <a href="#main-content" className="skip-link focus-ring">
        {t("layout.skipToContent")}
      </a>
      <aside aria-label={t("layout.mainMenu")} className="app-sidebar app-sidebar--desktop hidden lg:flex fixed inset-y-0 w-[276px] bg-[var(--panel)] flex-col z-40">
        <SidebarContent
          userName={user?.displayName || "AcademicOS"}
          role={user?.role || "student"}
          nav={nav}
          onLogout={demo ? endDemo : logout}
          logoutLabel={demo ? t("demo.exit") : undefined}
          branding={branding}
          academicWorkMode={academicWorkMode}
        />
      </aside>

      {menuOpen && (
        <div className="native-account-drawer lg:hidden fixed inset-0 z-50">
          <button
            aria-label={t("layout.closeMenu")}
            className="absolute inset-0 bg-black/25 backdrop-blur-[2px]"
            onClick={() => setMenuOpen(false)}
          />
          <aside
            ref={mobileMenuRef}
            role="dialog"
            aria-modal="true"
            aria-label={t("layout.mainMenu")}
            className="app-sidebar app-sidebar--mobile absolute inset-y-0 w-[min(90vw,340px)] bg-[var(--panel)] shadow-2xl"
          >
            <div className="mobile-menu-close absolute top-3">
              <Button
                size="icon"
                variant="ghost"
                aria-label={t("layout.closeMenu")}
                autoFocus
                onClick={() => setMenuOpen(false)}
              >
                <X size={19} />
              </Button>
            </div>
            <SidebarContent
              userName={user?.displayName || "AcademicOS"}
              role={user?.role || "student"}
              nav={nav}
              onLogout={demo ? endDemo : logout}
              logoutLabel={demo ? t("demo.exit") : undefined}
              branding={branding}
              academicWorkMode={academicWorkMode}
              quickSettings={
                /* على الهاتف ينتقل مبدّل المظهر وإعادة تعيين العرض إلى الدرج كي
                   يتّسع الشريط العلوي لأزرارٍ بمقاس اللمس (44px) بلا ازدحام. */
                <div className="drawer-quick sm:hidden mt-3 grid gap-2">
<div className="drawer-theme flex min-h-11 items-center justify-between gap-3 rounded-xl px-3 text-sm muted">
                    <span>{t("settings.appearance")}</span>
                    <ThemeSwitcher compact />
                  </div>
                  <div className="drawer-lang flex min-h-11 items-center justify-between gap-3 rounded-xl px-3 text-sm muted">
                    <span>{t("app.language")}</span>
                    <LanguageSwitcher compact />
                  </div>
                  {demo && (
                    <label className="drawer-role flex min-h-11 items-center justify-between gap-3 rounded-xl px-3 text-sm text-amber-600">
                      <span>{t("demo.role")}</span>
                      <select
                        value={demoRole}
                        onChange={(event) => setDemoRole(event.target.value)}
                        aria-label={t("demo.role")}
                        className="focus-ring h-9 rounded-lg border border-amber-400/40 bg-transparent px-2 text-sm font-bold text-amber-600"
                      >
                        <option value="professor">{t("demo.role.professor")}</option>
                        <option value="student">{t("demo.role.student")}</option>
                        <option value="teaching_assistant">{t("demo.role.teaching_assistant")}</option>
                        <option value="university_admin">{t("demo.role.university_admin")}</option>
                        <option value="support_agent">{t("demo.role.support_agent")}</option>
                  <option value="accreditation_officer">{t("demo.role.accreditation_officer")}</option>
                  <option value="national_admin">{t("demo.role.national_admin")}</option>
                  <option value="finance_admin">{t("demo.role.finance_admin")}</option>
                  <option value="employer">{t("demo.role.employer")}</option>
                      </select>
                    </label>
                  )}
                  {demo && (
                    <button type="button" onClick={() => void resetDemo()} className="focus-ring sidebar-nav-link flex min-h-11 items-center gap-3 rounded-xl px-3 text-sm text-amber-600 hover:bg-amber-500/10">
                      <RefreshCw size={17} aria-hidden="true" />
                      {t("demo.reset")}
                    </button>
                  )}
                </div>
              }
            />
          </aside>
        </div>
      )}

      <div
        aria-hidden={menuOpen ? true : undefined}
        className="app-content min-w-0 min-h-screen"
      >
        <header className="app-topbar sticky top-0 z-30 h-[68px] border-b hairline backdrop-blur-xl flex items-center px-4 md:px-7 gap-3">
          <Button
            ref={menuButtonRef}
            size="icon"
            variant="ghost"
            className="lg:hidden"
            onClick={() => setMenuOpen(true)}
            aria-label={t("layout.openMenu")}
          >
            <Menu size={21} />
          </Button>
          {/* الشعار والشعار اللفظي في الشريط الجانبي من 1024px فما فوق؛
              فلا يتكرّران هنا. تبقى الحاضنة لتدفع بقية الأدوات. */}
          <div className="min-w-0 flex-1">
            <LogoMark variant="tile" size={34} className="sm:hidden rounded-xl" />
            <div className="hidden sm:block lg:hidden">
              {/* اسم التطبيق بالعربية في الواجهة العربية (كما في الغلاف الأصلي و<title>)؛ الشعار اللفظي نفسه لا يتغيّر. */}
              <div dir="auto" className="text-xs font-semibold truncate" title={branding.institutionName || appName}>
                {branding.institutionName || appName}
              </div>
              <div className="text-meta muted truncate" title={t("layout.tagline")}>
                {t("layout.tagline")}
              </div>
            </div>
          </div>
          {demo && (
            /* On phones the role pill below is hidden: one small chip says this is a demo and leaves it. */
            <div className="demo-pill demo-chip sm:hidden inline-flex items-center rounded-full border">
              <FlaskConical size={13} aria-hidden="true" />
              <span role="status" title={t("demo.badgeAria")}>{t("demo.badge")}</span>
              <button
                type="button"
                onClick={() => void endDemo()}
                aria-label={t("demo.exit")}
                title={t("demo.exit")}
                className="demo-chip__exit focus-ring grid place-items-center rounded-full"
              >
                <X size={14} aria-hidden="true" />
              </button>
            </div>
          )}
          <button
            onClick={() => setPaletteOpen(true)}
            data-rail-dup="search"
            className="command-trigger focus-ring hidden sm:flex h-10 items-center gap-2 rounded-xl border hairline bg-[var(--panel)] px-3 text-xs muted hover:text-[var(--ink)]"
          >
            <Search size={15} />
            <span>{t("layout.searchAndNavigate")}</span>
            <span className="ms-4 rounded-md border hairline px-1.5 py-0.5 text-meta">
              <Command size={10} className="inline" /> K
            </span>
          </button>
          {prediction && (
            <button
              onClick={goToPrediction}
              title={locale === "ar" ? prediction.reason : prediction.label}
              className="predictive-chip focus-ring hidden 2xl:flex h-10 max-w-[260px] items-center gap-2 rounded-xl px-3 text-start"
            >
              <span className="predictive-chip__spark h-7 w-7 shrink-0 rounded-lg flex items-center justify-center">
                <Sparkles size={14} />
              </span>
              <span className="min-w-0">
                <span className="block text-meta font-bold uppercase tracking-[.12em] muted">
                  {t("layout.predictedNow")}
                </span>
                <span className="block truncate text-xs font-semibold">
                  {prediction.label}
                </span>
              </span>
              <ArrowRight size={14} className="shrink-0 muted directional-icon" />
            </button>
          )}
          {/* أدوات الشريط: «contents» فلا تغيّر شيئًا في أي مقاس، وفي وضع الكتاب
              (الشاشة الداخلية للـDuo) تنتقل كتلةً واحدة إلى الصفحة اليسرى. */}
          <div className="topbar-tools contents">
          <div className="topbar-lang hidden sm:block">
            <LanguageSwitcher compact />
          </div>
          <Button
            size="icon"
            variant="ghost"
            onClick={() => navigate("/app/notifications")}
            data-rail-dup="bell"
            aria-label={t("layout.navNotifications")}
            title={t("layout.navNotifications")}
            className={location.pathname === "/app/notifications" ? "brand-soft-bg brand-text" : undefined}
          >
            <Bell size={18} />
          </Button>
<ThemeSwitcher compact className="topbar-theme" />
          <div className="flex items-center gap-2 ps-2 border-s hairline">
            <div className="hidden md:flex items-center gap-2">
              <div className="h-8 w-8 rounded-full tone-tile">
                <UserRound size={15} />
              </div>
              <div className="max-w-[16rem]">
                <div dir="auto" className="text-xs font-semibold leading-snug break-words" title={user?.displayName || undefined}>
                  {user?.displayName}
                </div>
                <div className="text-meta muted lg:hidden">
                  {t(roleTranslationKey(user?.role))}
                </div>
              </div>
            </div>
            {demo && (
              /* شارةٌ صامتة بلا كلمة: أيقونةٌ تكفي للدلالة، ومعها اختيار الدور.
                 كانت البيئة تفتح على الأستاذ وحده فلا تُرى شاشة الطالب — وهي
                 نصف المنتج وأوّل ما يُسأل عنه. والوصف في title/aria-label
                 فيبلغ قارئ الشاشة ولا يزاحم شريطًا مزدحمًا أصلًا. */
              <div className="demo-pill hidden sm:inline-flex items-center gap-1 rounded-full border border-amber-400/40 bg-amber-500/15 px-1.5 py-0.5 text-amber-500">
                <span
                  role="status"
                  title={t("demo.badgeAria")}
                  aria-label={t("demo.badgeAria")}
                  className="demo-pill__flask grid h-6 w-6 place-items-center"
                >
                  <FlaskConical size={13} aria-hidden="true" />
                </span>
                <select
                  value={demoRole}
                  onChange={(event) => setDemoRole(event.target.value)}
                  title={t("demo.role")}
                  aria-label={t("demo.role")}
                  className="demo-pill__role focus-ring h-6 rounded-full bg-transparent px-1 text-meta font-bold text-amber-500 outline-none"
                >
                  <option value="professor">{t("demo.role.professor")}</option>
                  <option value="student">{t("demo.role.student")}</option>
                  <option value="teaching_assistant">{t("demo.role.teaching_assistant")}</option>
                  <option value="university_admin">{t("demo.role.university_admin")}</option>
                  <option value="support_agent">{t("demo.role.support_agent")}</option>
                  <option value="accreditation_officer">{t("demo.role.accreditation_officer")}</option>
                  <option value="national_admin">{t("demo.role.national_admin")}</option>
                  <option value="finance_admin">{t("demo.role.finance_admin")}</option>
                  <option value="employer">{t("demo.role.employer")}</option>
                </select>
                <button
                  type="button"
                  onClick={() => void resetDemo()}
                  title={t("demo.reset")}
                  aria-label={t("demo.reset")}
                  className="demo-pill__reset focus-ring grid h-10 w-10 shrink-0 place-items-center rounded-full hover:bg-amber-500/25"
                >
                  <RefreshCw size={12} aria-hidden="true" />
                </button>
              </div>
            )}
            <Button
              size="icon"
              variant="ghost"
              onClick={() => (demo ? void endDemo() : logout())}
              title={demo ? t("demo.exit") : t("layout.logout")}
              aria-label={demo ? t("demo.exit") : t("layout.logout")}
              className="topbar-logout lg:hidden text-danger hover:bg-danger/10"
            >
              <LogOut size={18} />
            </Button>
          </div>
          </div>
        </header>

        {user && user.emailVerified === false && (
          <div className="px-4 md:px-7 py-2.5 text-xs border-b border-warning/30 bg-warning/15 text-warning font-medium">
            <div className="mx-auto max-w-[1440px] flex flex-wrap items-center justify-between gap-2">
              <span className="leading-relaxed"><strong className="font-bold">{t("layout.verifyEmailTitle")}</strong> {t("layout.verifyEmailDesc")}</span>
              <button type="button" className="focus-ring tone-solid shrink-0 rounded-lg px-3 py-1 text-xs font-semibold transition-colors shadow-xs" data-tone="warning" onClick={async()=>{
  setVerificationError("");
  try {
    await resendVerification();
    setVerificationSent(true);
  } catch (e) {
    console.error("Failed to resend verification email", e);
    setVerificationSent(false);
    setVerificationError(t("layout.verificationSendFailed"));
  }
}}>
                {verificationSent ? t("layout.verificationSent") : t("layout.resendVerification")}
              </button>
              {verificationError && (
                <span role="alert" className="text-xs text-danger">
                  {verificationError}
                </span>
              )}
            </div>
          </div>
        )}
        {user?.impersonation && (
          <div className="px-4 md:px-7 py-2.5 text-xs border-b border-warning/30 bg-warning/15 text-warning font-medium">
            <div className="mx-auto max-w-[1440px] flex flex-wrap items-center gap-x-2 gap-y-1">
              <span className="font-semibold">
                {t("layout.readOnlySupportSession")}
              </span>
              <span>
                {t("layout.impersonationAudited")}{" "}
                {formatDateTime(user.impersonation.expiresAt, locale, { timeStyle: "short" })}
              </span>
            </div>
          </div>
        )}
        {(serviceNotice.incident || serviceNotice.maintenance) && (
          <div
            className={`px-4 md:px-7 py-2.5 text-xs border-b hairline ${serviceNotice.maintenance ? "bg-warning/15 text-warning font-medium" : "brand-soft-bg"}`}
          >
            <div className="mx-auto max-w-[1440px] flex flex-wrap items-center gap-x-2 gap-y-1">
              <span className="font-semibold">
                {serviceNotice.maintenance
                  ? t("layout.maintenanceMode")
                  : t("layout.serviceAlert")}
              </span>
              <span>
                {serviceNotice.incident || t("layout.writesPaused")}
              </span>
            </div>
          </div>
        )}

        {prediction && (
          <div className="predictive-mobile-wrap 2xl:hidden px-4 md:px-7 pt-2.5">
            <button
              onClick={goToPrediction}
              className="predictive-mobile predictive-mobile--chip focus-ring flex w-fit max-w-full items-center gap-2 rounded-full px-3 py-2 min-h-11 text-start"
            >
              <span className="predictive-chip__spark h-6 w-6 shrink-0 rounded-full flex items-center justify-center">
                <Sparkles size={12} />
              </span>
              <span className="min-w-0 flex-1 flex items-center gap-2">
                <span className="shrink-0 text-meta font-bold uppercase tracking-[.12em] muted">
                  {t("layout.predictedNow")}
                </span>
                {prediction.strength === "strong" && (
                  <span className="prediction-learned shrink-0 rounded-full px-1.5 py-0.5 text-meta font-semibold">
                    {t("layout.learnedFromUsage")}
                  </span>
                )}
                <span className="min-w-0 truncate text-xs font-semibold">
                  {prediction.label}
                </span>
              </span>
              <ArrowRight size={13} className="shrink-0 muted directional-icon" />
            </button>
          </div>
        )}

        <main
          id="main-content"
          tabIndex={-1}
          className="app-main px-4 py-6 md:px-7 md:py-8 lg:px-9 lg:py-10 pb-[calc(8.5rem+env(safe-area-inset-bottom))] lg:pb-12"
        >
          <div className="mx-auto w-full max-w-[1440px]">
            <OfflineBanner />
            <Outlet />
          </div>
        </main>
      </div>

      <nav
        aria-label={t("layout.quickNav")}
        aria-hidden={menuOpen ? true : undefined}
        className="mobile-dock lg:hidden fixed inset-x-0 bottom-0 z-40 border-t hairline backdrop-blur-xl px-2 pt-2"
      >
        <div className="grid grid-cols-5 gap-1">
          {nav.slice(0, 2).map((item) => (
            <MobileNav key={item.to} item={item} />
          ))}
          <NavLink
            to={primaryWorkTarget}
            className="mobile-nav-link mobile-primary-link focus-ring flex flex-col items-center justify-center -mt-5"
          >
            <span className="mobile-add-button h-12 w-12 rounded-2xl brand-bg flex items-center justify-center">
              {academicWorkMode ? <Plus size={22} /> : <LogoMark variant="seal" size={24} inverted />}
            </span>
            <span className="text-meta font-semibold mt-1">
              {academicWorkMode ? t("layout.add") : t("layout.work")}
            </span>
          </NavLink>
          {nav.slice(2, 4).map((item) => (
            <MobileNav key={item.to} item={item} />
          ))}
        </div>
      </nav>

      {paletteOpen && (
        <div
          ref={paletteRef}
          className="fixed inset-0 z-[70] flex items-start justify-center px-4 pt-[12vh]"
          role="dialog"
          aria-modal="true"
          aria-labelledby="command-title"
        >
          <button
            tabIndex={-1}
            className="absolute inset-0 bg-black/25 backdrop-blur-sm"
            aria-label={t("layout.closeSearch")}
            onClick={() => setPaletteOpen(false)}
          />
          <div className="command-palette relative w-full max-w-xl panel rounded-2xl overflow-hidden">
            <div className="flex items-center gap-3 border-b hairline px-4">
              <Search size={18} className="muted" />
              <input
                id="command-title"
                aria-label={t("layout.searchNavAria")}
                autoFocus
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={t("layout.searchPlaceholder")}
                className="h-14 flex-1 bg-transparent outline-none text-sm"
              />
              <kbd className="text-meta muted">ESC</kbd>
            </div>
            <div className="p-2 max-h-80 overflow-auto">
              {prediction && (
                <button
                  onClick={() => {
                    goToPrediction();
                    setPaletteOpen(false);
                  }}
                  className="prediction-palette-item focus-ring w-full flex items-center gap-3 rounded-xl px-3 py-3 text-start"
                >
                  <span className="h-8 w-8 rounded-lg predictive-chip__spark flex items-center justify-center">
                    <Sparkles size={16} />
                  </span>
                  <div className="min-w-0 flex-1">
                    <div className="text-meta font-bold muted">
                      {t("layout.predictedNow")} · {prediction.label}
                    </div>
                    {/* أسباب التنبؤ مكتوبة بالعربية فقط؛ لا تُعرض بلغةٍ أخرى. */}
                    {locale === "ar" && (
                      <div className="text-meta muted truncate">
                        {prediction.reason}
                      </div>
                    )}
                  </div>
                  <ArrowRight size={15} className="muted directional-icon" />
                </button>
              )}
              {academicWorkMode && (
                <button
                  onClick={() => {
                    navigate("/app/upload");
                    setPaletteOpen(false);
                  }}
                  className="focus-ring w-full flex items-center gap-3 rounded-xl px-3 py-3 text-start hover:bg-[var(--panel-2)]"
                >
                  <span className="h-8 w-8 rounded-lg tone-tile">
                    <Sparkles size={16} />
                  </span>
                  <div>
                    <div className="text-sm font-semibold">
                      {t("layout.actionAnalyzeAssignment")}
                    </div>
                    <div className="text-meta muted">
                      {t("ui.universalAssignmentCompiler")}
                    </div>
                  </div>
                </button>
              )}
              {query.trim().length >= 2 && (
                <button
                  onClick={() => {
                    navigate(
                      `/app/search?q=${encodeURIComponent(query.trim())}`,
                    );
                    setPaletteOpen(false);
                  }}
                  className="focus-ring w-full flex items-center gap-3 rounded-xl px-3 py-3 text-start hover:bg-[var(--panel-2)]"
                >
                  <span className="h-8 w-8 rounded-lg soft-bg flex items-center justify-center">
                    <Search size={16} />
                  </span>
                  <div>
                    <div className="text-sm font-semibold">
                      {t("layout.searchFor")} “{query.trim()}”
                    </div>
                    <div className="text-meta muted">
                      {t("layout.searchScope")}
                    </div>
                  </div>
                </button>
              )}
              <div className="eyebrow px-3 pt-4 pb-2">
                {t("layout.navigation")}
              </div>
              {filtered.primary.map((item) => {
                const Icon = item.icon;
                return (
                  <button
                    key={item.to}
                    onClick={() => {
                      navigate(item.to);
                      setPaletteOpen(false);
                    }}
                    className="focus-ring w-full flex items-center gap-3 rounded-xl px-3 py-2.5 text-start hover:bg-[var(--panel-2)]"
                  >
                    <Icon size={16} className="muted" />
                    <span className="text-sm">{t(item.label)}</span>
                  </button>
                );
              })}
              {filtered.utilities.length > 0 && (
                <>
                  <div className="eyebrow px-3 pt-4 pb-2">
                    {t("layout.academicTools")}
                  </div>
                  {filtered.utilities.map((item) => {
                    const Icon = item.icon;
                    return (
                      <button
                        key={item.to}
                        onClick={() => {
                          navigate(item.to);
                          setPaletteOpen(false);
                        }}
                        className="focus-ring w-full flex items-center gap-3 rounded-xl px-3 py-2.5 text-start hover:bg-[var(--panel-2)]"
                      >
                        <span className="h-8 w-8 rounded-lg soft-bg flex items-center justify-center shrink-0">
                          <Icon size={15} className="muted" />
                        </span>
                        <span className="min-w-0">
                          <span className="block text-sm font-semibold">{t(item.label)}</span>
                          <span className="block text-meta muted">{t(item.short)}</span>
                        </span>
                      </button>
                    );
                  })}
                </>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function SidebarContent({
  userName,
  role,
  nav,
  onLogout,
  logoutLabel,
  branding,
  academicWorkMode,
  quickSettings,
}: {
  userName: string;
  role: string;
  nav: NavItem[];
  onLogout: () => Promise<void>;
  logoutLabel?: string;
  quickSettings?: React.ReactNode;
  branding: { institutionName?: string; logoUrl?: string };
  academicWorkMode: boolean;
}) {
  const { t } = useI18n();
  const { user } = useAuth();
  return (
    <div className="h-full flex flex-col p-4 overflow-y-auto overscroll-contain">
      <div className="px-3 pt-3 pb-6">
        <div className="flex items-center gap-3">
          {branding.logoUrl ? (
            <img
              src={branding.logoUrl}
              alt=""
              referrerPolicy="no-referrer"
              className="sidebar-brand-mark h-10 w-10 rounded-xl object-contain border hairline bg-white p-1"
            />
          ) : (
            <LogoMark variant="tile" size={40} className="sidebar-brand-mark rounded-xl" />
          )}
          <div className="rail-label min-w-0">
            <div
              dir="auto"
              title={branding.institutionName || "AcademicOS"}
              className="text-base font-semibold tracking-[-0.02em] truncate"
            >
              {branding.institutionName || <Wordmark size={17} />}
            </div>
            <div className="text-meta muted truncate" title={branding.institutionName ? `AcademicOS · ${t("layout.tagline")}` : t("brand.tagline")}>
              {branding.institutionName
                ? `AcademicOS · ${t("layout.tagline")}`
                : t("brand.tagline")}
            </div>
          </div>
        </div>
      </div>
      <NavLink
        to={academicWorkMode ? "/app/upload" : "/app"}
        className="rail-cta focus-ring brand-bg rounded-xl min-h-11 px-4 flex items-center justify-center gap-2 text-sm font-semibold mb-5"
        title={academicWorkMode ? t("layout.newAssignment") : t("layout.navBriefing")}
        aria-label={academicWorkMode ? t("layout.newAssignment") : t("layout.navBriefing")}
      >
        {academicWorkMode ? <Plus size={17} /> : <Sparkles size={17} />}{" "}
        <span className="rail-label">{academicWorkMode ? t("layout.newAssignment") : t("layout.navBriefing")}</span>
      </NavLink>
      <div className="rail-label eyebrow px-3 mb-2">{t(roleTranslationKey(role))}</div>
      <nav className="space-y-1">
        {nav.map((item) => (
          <DesktopNav key={item.to} item={item} />
        ))}
      </nav>
      <div className="mt-auto pt-5">
        {/* الطالب لا يجد الإعدادات في قائمته الرئيسية فيبقى رابطها هنا له؛
            بقية الأدوار تصلها من «الإعدادات والسياسات» فلا يتكرّر الرابط. */}
        {(academicWorkMode || quickSettings) && (
          <div className="rail-label eyebrow px-3 mb-2">{t("layout.system")}</div>
        )}
        {academicWorkMode && (
          <NavLink
            to="/app/settings"
            title={t("layout.navAccountSettings")}
            aria-label={t("layout.navAccountSettings")}
            className={({ isActive }) =>
              cn(
                "sidebar-nav-link focus-ring flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm",
                isActive
                  ? "brand-soft-bg font-semibold"
                  : "muted hover:bg-[var(--panel-2)] hover:text-[var(--ink)]",
              )
            }
          >
            <Settings size={17} />
            <span className="rail-label">{t("layout.navAccountSettings")}</span>
          </NavLink>
        )}
        {quickSettings}
        <div className="rail-user mt-3 rounded-xl border hairline p-3">
          <div className="flex items-center gap-2">
            <div className="h-8 w-8 rounded-lg soft-bg flex items-center justify-center">
              <UserRound size={15} />
            </div>
            <div className="rail-label min-w-0 flex-1">
              <div dir="auto" className="text-xs font-semibold leading-snug break-words" title={userName}>{userName}</div>
              <div className="text-meta muted">
                {user?.emailVerified === false
                  ? t("layout.verifyEmailTitle")
                  : t("layout.verifiedAccount")}
              </div>
            </div>
          </div>
          <button
            onClick={() => onLogout()}
            title={logoutLabel || t("layout.logout")}
            aria-label={logoutLabel || t("layout.logout")}
            className="rail-logout focus-ring mt-3 w-full rounded-xl py-2 text-xs font-semibold text-danger hover:bg-danger/10 flex items-center justify-center gap-2 border border-danger/45 transition-colors"
          >
            <LogOut size={15} />
            <span className="rail-label">{logoutLabel || t("layout.logout")}</span>
          </button>
        </div>
      </div>
    </div>
  );
}

function DesktopNav({ item }: { item: NavItem }) {
  const { t } = useI18n();
  const Icon = item.icon;
  return (
    <NavLink
      to={item.to}
      end={item.end}
      title={t(item.label)}
      aria-label={t(item.label)}
      className={({ isActive }) =>
        cn(
          "sidebar-nav-link focus-ring flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm transition-colors",
          isActive
            ? "brand-soft-bg font-semibold"
            : "muted hover:bg-[var(--panel-2)] hover:text-[var(--ink)]",
        )
      }
    >
      <Icon size={17} className="shrink-0" />
      <span className="rail-label">{t(item.label)}</span>
    </NavLink>
  );
}

function MobileNav({ item }: { item: NavItem }) {
  const { t } = useI18n();
  const Icon = item.icon;
  return (
    <NavLink
      to={item.to}
      end={item.end}
      className={({ isActive }) =>
        cn(
          "mobile-nav-link focus-ring min-w-0 min-h-12 rounded-xl flex flex-col items-center justify-center gap-0.5 text-meta",
          isActive ? "brand-text font-semibold" : "muted",
        )
      }
    >
      <Icon size={18} className="shrink-0" />
      <span className="mobile-nav-link__label max-w-full truncate px-0.5">{t(item.short)}</span>
    </NavLink>
  );
}
