/**
 * Which language the app opens in (src/lib/i18n.tsx). Pure, so it is tested without a browser.
 *
 *  1. A language the person chose with the toggle wins, always.
 *  2. Otherwise the device decides: inside the Apple app the shell hands over the device's own list
 *     (a web view reports the app bundle's language, not the device's); in a browser, navigator.languages.
 *  3. Arabic anywhere in that list means Arabic (an Arabic-speaking device with English first for apps).
 *  4. Then the first supported language in the list; nothing supported → Arabic (owner decision).
 *
 * The detected language is never stored as if chosen, so a device that changes language is followed.
 */
export function pickLocale<C extends string>(opts: {
  supported: readonly C[];
  chosen?: string | null;
  candidates: readonly (string | null | undefined)[];
}): C {
  const { supported, chosen } = opts;
  const has = (c: string): c is C => (supported as readonly string[]).includes(c);
  if (chosen && has(chosen)) return chosen;
  const list = opts.candidates.map((c) => String(c || "").trim().toLowerCase().replace("_", "-")).filter(Boolean);
  if (has("ar") && list.some((c) => c === "ar" || c.startsWith("ar-"))) return "ar" as C;
  for (const c of list) {
    const exact = (supported as readonly string[]).find((code) => c === code || c.startsWith(`${code}-`));
    if (exact) return exact as C;
    if (c.startsWith("zh") && has("zh")) return "zh" as C;
  }
  return (has("ar") ? "ar" : supported[0]) as C;
}
