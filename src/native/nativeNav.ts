/**
 * جسر الغلاف الأصلي لتطبيق Apple (apple/ios/App/App/NativeShell.swift).
 *
 * الغلاف لا يقرّر ما يحقّ لأحد فتحه: يعرض فقط الوجهات التي تعلنها الصفحة هنا
 * للحساب الداخل، وحين تُختار يستدعي الدالة نفسها التي يستدعيها زرّها في الموقع.
 * في المتصفح لا أثر لشيء من هذا (لا يقرؤه أحد).
 */
import { isAppleNativeShell } from "../lib/platform";

export type NativeNavItem = {
  id: string;
  label: string;
  /** اسم رمز SF Symbols للتبويب الأصلي. */
  symbol: string;
  badge?: number;
  /** يظهر في شريط تبويبات iPhone (أربعة على الأكثر)، والباقي تحت «المزيد». */
  tab?: boolean;
  /** عنوان القسم في «المزيد» والشريط الجانبي. */
  group?: string;
};
export type NativeNavState = {
  items: NativeNavItem[];
  active?: string | null;
  themePref?: "light" | "dark" | "auto" | null;
  search?: boolean;
};
export type NativeNavActions = { open: (id: string) => void; account?: () => void; search?: () => void };

export type NativeThemePref = "light" | "dark" | "auto";
/** اختيار «المظهر» الحالي. يُرفق بكل نشر كي يتبعه الغلاف حتى في الصفحات العامة. */
let themePref: NativeThemePref = "auto";

/** يُعلم الغلاف الأصلي باختيار المستخدم (تلقائي / نهاري / ليلي). */
export function publishNativeThemePref(pref: NativeThemePref) {
  themePref = pref;
  if (typeof window === "undefined") return;
  const w = window as any;
  w.__nativeNav = { ...(w.__nativeNav ?? { items: [] }), themePref };
  try {
    window.dispatchEvent(new Event("native-nav"));
  } catch {}
}

export function publishNativeNav(state: NativeNavState | null, actions?: NativeNavActions) {
  if (typeof window === "undefined") return;
  const w = window as any;
  const next = state ?? { items: [] };
  w.__nativeNav = { ...next, themePref: next.themePref ?? themePref };
  /* داخل تطبيق iOS يأتي الغلاف الأصلي بعد لحظة من نشر الوجهات: نعلّم الجذر فورًا كي لا يومض شريط الموقع (iPhone Duo). */
  if (isAppleNativeShell()) document.documentElement.toggleAttribute("data-native-pending", next.items.length > 0);
  if (actions) w.__nativeNavActions = actions;
  try {
    window.dispatchEvent(new Event("native-nav"));
  } catch {}
}

/** داخل تطبيق Apple: html[data-native-shell] = "tabs" | "stack" | "split". */
export function isInNativeShell() {
  return typeof document !== "undefined" && document.documentElement.hasAttribute("data-native-shell");
}
