// Applies the saved appearance before first paint (no white flash).
// Default is "system" (تلقائي): follow the device via prefers-color-scheme.
// The user can pin "light" (نهاري) or "dark" (ليلي) from «المظهر»; the choice
// lives in localStorage under "academicos-theme". "auto" is accepted as an alias.
// Kept as an external file so the CSP can drop 'unsafe-inline' from script-src.
// Keep in sync with applyThemeToDocument() in src/contexts/AppContext.tsx.
(function () {
  try {
    var root = document.documentElement;
    var pref = "system";
    try {
      var saved = localStorage.getItem("academicos-theme");
      if (saved === "light" || saved === "dark") pref = saved;
    } catch (e) {}
    var dark =
      pref === "dark" ||
      (pref === "system" &&
        !!window.matchMedia &&
        window.matchMedia("(prefers-color-scheme: dark)").matches);
    root.classList.toggle("dark", dark);
    // "only" stops Safari's Adaptive Dark Mode from recolouring «نهاري» on a dark device.
    root.style.colorScheme = dark ? "dark" : "only light";
    root.setAttribute("data-theme-pref", pref);
    // An explicit choice overrides the media-queried theme-color pair in index.html.
    if (pref !== "system") {
      var metas = document.querySelectorAll('meta[name="theme-color"]');
      for (var i = 0; i < metas.length; i++)
        metas[i].setAttribute("content", dark ? "#0f1220" : "#edf0f6");
    }
  } catch (e) {}
})();
