import React, {
  createContext,
  useContext,
  useEffect,
  useMemo,
  useState,
} from "react";
import { publishNativeThemePref } from "../native/nativeNav";

/** "system" = تلقائي (يتبع الجهاز)، وهو الافتراضي. "light" = نهاري، "dark" = ليلي. */
export type Theme = "light" | "dark" | "system";
const THEME_KEY = "academicos-theme";
const THEME_COLOR = { light: "#edf0f6", dark: "#0f1220" } as const;

function readTheme(): Theme {
  try {
    const saved = localStorage.getItem(THEME_KEY);
    if (saved === "light" || saved === "dark") return saved;
  } catch {
    /* تخزين محجوب: نتبع الجهاز. */
  }
  return "system";
}

/** يطابق public/theme-bootstrap.js (يُطبَّق قبل أول رسم). */
function applyThemeToDocument(theme: Theme, systemDark: boolean) {
  const root = document.documentElement;
  const dark = theme === "dark" || (theme === "system" && systemDark);
  root.classList.toggle("dark", dark);
  root.style.colorScheme = dark ? "dark" : "only light";
  root.setAttribute("data-theme-pref", theme);
  document.querySelectorAll<HTMLMetaElement>('meta[name="theme-color"]').forEach((meta) => {
    if (theme !== "system") {
      meta.content = dark ? THEME_COLOR.dark : THEME_COLOR.light;
      return;
    }
    const media = meta.getAttribute("media") || "";
    meta.content = media.includes("dark") ? THEME_COLOR.dark : THEME_COLOR.light;
  });
}
type Locale = "ar" | "en";

interface AppPreferences {
  theme: Theme;
  locale: Locale;
  setTheme: (theme: Theme) => void;
  setLocale: (locale: Locale) => void;
  accessibility: {
    highContrast: boolean;
    largeText: boolean;
    reducedMotion: boolean;
    simplified: boolean;
  };
  setAccessibility: (patch: Partial<AppPreferences["accessibility"]>) => void;
}

const Context = createContext<AppPreferences | null>(null);

export function AppPreferencesProvider({
  children,
}: {
  children: React.ReactNode;
}) {
  const [theme, setThemeState] = useState<Theme>(readTheme);
  const [locale, setLocaleState] = useState<Locale>("ar");
  const [accessibility, setAccessibilityState] = useState<
    AppPreferences["accessibility"]
  >(() => {
    try {
      return {
        highContrast: false,
        largeText: false,
        reducedMotion: false,
        simplified: false,
        ...JSON.parse(localStorage.getItem("academicos-accessibility") || "{}"),
      };
    } catch {
      return {
        highContrast: false,
        largeText: false,
        reducedMotion: false,
        simplified: false,
      };
    }
  });
  useEffect(() => {
    localStorage.setItem("academicos-locale", "ar");
  }, []);

  // السمة فقط. اللغة والاتجاه مملوكان لـI18nProvider، ولا يُكتبان هنا
  // كي لا ينقلب اتجاه الواجهة عند تبديل السمة أو تفضيلات الوصول.
  useEffect(() => {
    const media = window.matchMedia("(prefers-color-scheme: dark)");
    const apply = () => applyThemeToDocument(theme, media.matches);
    apply();
    publishNativeThemePref(theme === "system" ? "auto" : theme);
    if (theme !== "system") return;
    media.addEventListener("change", apply);
    return () => media.removeEventListener("change", apply);
  }, [theme]);

  // تبويبٌ آخر غيّر «المظهر»: نتبعه كي لا تختلف النوافذ المفتوحة.
  useEffect(() => {
    const onStorage = (event: StorageEvent) => {
      if (event.key === THEME_KEY) setThemeState(readTheme());
    };
    window.addEventListener("storage", onStorage);
    return () => window.removeEventListener("storage", onStorage);
  }, []);

  useEffect(() => {
    const root = document.documentElement;
    root.classList.toggle("a11y-high-contrast", accessibility.highContrast);
    root.classList.toggle("a11y-large-text", accessibility.largeText);
    root.classList.toggle("a11y-reduced-motion", accessibility.reducedMotion);
    root.classList.toggle("a11y-simplified", accessibility.simplified);
  }, [accessibility]);

  const value = useMemo(
    () => ({
      theme,
      locale,
      setTheme: (next: Theme) => {
        try {
          localStorage.setItem(THEME_KEY, next);
        } catch {
          /* يبقى الاختيار لهذه الجلسة فقط. */
        }
        setThemeState(next);
      },
      setLocale: (next: Locale) => {
        localStorage.setItem("academicos-locale", next);
        setLocaleState(next);
      },
      accessibility,
      setAccessibility: (patch: Partial<AppPreferences["accessibility"]>) =>
        setAccessibilityState((current) => {
          const next = { ...current, ...patch };
          localStorage.setItem(
            "academicos-accessibility",
            JSON.stringify(next),
          );
          return next;
        }),
    }),
    [theme, locale, accessibility],
  );

  return <Context.Provider value={value}>{children}</Context.Provider>;
}

export function useAppPreferences() {
  const ctx = useContext(Context);
  if (!ctx)
    throw new Error(
      "useAppPreferences must be used inside AppPreferencesProvider",
    );
  return ctx;
}
