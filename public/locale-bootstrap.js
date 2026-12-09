(function () {
  // Same rule as src/lib/locale-pick.ts (keep the two in step): the toggle's choice wins; otherwise the
  // device's languages (the Apple app hands over the device's own list); Arabic anywhere in that list
  // means Arabic; then the first supported one; nothing supported → Arabic (owner decision).
  try {
    var supported = ["ar", "en", "tr", "zh", "hi", "es", "fr", "ur"];
    var rtl = { ar: true, ur: true };
    var shell = typeof window !== "undefined" ? window.__deviceLanguages : null;
    var candidates = (shell && shell.length) ? shell
      : (navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || ""]);
    function detect() {
      var list = [];
      for (var i = 0; i < candidates.length; i += 1) list.push(String(candidates[i] || "").toLowerCase().replace("_", "-"));
      for (var a = 0; a < list.length; a += 1) if (list[a] === "ar" || list[a].indexOf("ar-") === 0) return "ar";
      for (var k = 0; k < list.length; k += 1) {
        for (var j = 0; j < supported.length; j += 1) {
          if (list[k] === supported[j] || list[k].indexOf(supported[j] + "-") === 0) return supported[j];
        }
        if (list[k].indexOf("zh") === 0) return "zh";
      }
      return "ar";
    }
    // The OLD rule (before v2 it wrote its result to academicos.locale.v1): the browser's list only, first
    // match, zh/ur by prefix, else Arabic. A v1 equal to it was detected, not chosen (locale-pick.ts legacyChoice).
    function oldDetect() {
      var nav = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || ""];
      for (var i = 0; i < nav.length; i += 1) {
        var n = String(nav[i] || "").toLowerCase();
        for (var j = 0; j < supported.length; j += 1) if (n === supported[j] || n.indexOf(supported[j] + "-") === 0) return supported[j];
        if (n.indexOf("zh") === 0) return "zh";
        if (n.indexOf("ur") === 0) return "ur";
      }
      return "ar";
    }
    var detected = detect();
    var chosen = localStorage.getItem("academicos.locale.chosen.v2");
    var legacy = localStorage.getItem("academicos.locale.v1");
    var code = supported.indexOf(chosen) >= 0 ? chosen
      : (supported.indexOf(legacy) >= 0 && legacy !== oldDetect() ? legacy : detected);
    code = code || "ar";
    document.documentElement.lang = code;
    document.documentElement.dir = rtl[code] ? "rtl" : "ltr";
    document.documentElement.dataset.locale = code;
  } catch (_) {
    document.documentElement.lang = "ar";
    document.documentElement.dir = "rtl";
  }
})();
