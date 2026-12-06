import React from "react";
import { Moon, Sun, SunMoon } from "lucide-react";
import { useAppPreferences, type Theme } from "../contexts/AppContext";
import { useI18n } from "../lib/i18n";

/** «المظهر»: تلقائي (يتبع الجهاز، الافتراضي) / نهاري / ليلي. يُحفظ في localStorage. */
export const THEME_OPTIONS: ReadonlyArray<{ value: Theme; label: string; Icon: typeof Sun }> = [
  { value: "system", label: "settings.themeSystem", Icon: SunMoon },
  { value: "light", label: "settings.themeLight", Icon: Sun },
  { value: "dark", label: "settings.themeDark", Icon: Moon },
];

export function ThemeSwitcher({ compact = false, className = "" }: { compact?: boolean; className?: string }) {
  const { theme, setTheme } = useAppPreferences();
  const { t, meta } = useI18n();
  const current = THEME_OPTIONS.find((o) => o.value === theme) ?? THEME_OPTIONS[0];
  const Icon = current.Icon;
  const label = t("settings.appearance");
  return (
    <label
      className={`language-switcher theme-switcher ${compact ? "language-switcher--compact" : ""} ${className}`.trim()}
      title={`${label}: ${t(current.label)}`}
    >
      <Icon size={14} aria-hidden="true" />
      <select
        value={theme}
        dir={meta.dir}
        onChange={(event) => setTheme(event.target.value as Theme)}
        aria-label={label}
        data-testid="theme-switcher"
        className="bg-transparent outline-none text-xs font-semibold cursor-pointer min-h-9"
      >
        {THEME_OPTIONS.map((o) => (
          <option key={o.value} value={o.value}>
            {t(o.label)}
          </option>
        ))}
      </select>
    </label>
  );
}
