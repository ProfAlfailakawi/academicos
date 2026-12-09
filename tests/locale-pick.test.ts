import { test } from "node:test";
import assert from "node:assert/strict";
import { legacyChoice, oldDetectedLocale, pickLocale } from "../src/lib/locale-pick";

const supported = ["ar", "en", "tr", "zh", "hi", "es", "fr", "ur"] as const;

test("the toggle's choice wins over the device", () => {
  assert.equal(pickLocale({ supported, chosen: "en", candidates: ["ar-KW"] }), "en");
  assert.equal(pickLocale({ supported, chosen: "xx", candidates: ["fr-FR"] }), "fr");
});

test("Arabic anywhere in the device list means Arabic", () => {
  assert.equal(pickLocale({ supported, candidates: ["en-US", "ar-KW"] }), "ar");
  assert.equal(pickLocale({ supported, candidates: ["ar"] }), "ar");
});

test("otherwise the first supported device language, then Arabic", () => {
  assert.equal(pickLocale({ supported, candidates: ["en-US"] }), "en");
  assert.equal(pickLocale({ supported, candidates: ["de-DE", "tr-TR"] }), "tr");
  assert.equal(pickLocale({ supported, candidates: ["zh-Hant-TW"] }), "zh");
  assert.equal(pickLocale({ supported, candidates: ["de-DE"] }), "ar");
  assert.equal(pickLocale({ supported, candidates: [] }), "ar");
  assert.equal(pickLocale({ supported, candidates: ["en_GB"] }), "en");
});

test("an old auto-written v1 is ignored; only a v1 the old rule could not have written is a choice", () => {
  // Inside the Apple app the web view reported the bundle's language: the old rule wrote «en» on an Arabic device.
  assert.equal(oldDetectedLocale(supported, ["en-US"]), "en");
  assert.equal(legacyChoice(supported, "en", ["en-US"]), null);
  // So that install now follows the device (Arabic), not the stale «en».
  assert.equal(pickLocale({ supported, chosen: legacyChoice(supported, "en", ["en-US"]), candidates: ["ar-KW", "en"] }), "ar");
  // A v1 that differs from the old rule's answer came from the toggle: kept.
  assert.equal(legacyChoice(supported, "fr", ["en-US"]), "fr");
  assert.equal(legacyChoice(supported, "en", ["ar-KW"]), "en");
  assert.equal(legacyChoice(supported, "xx", ["en-US"]), null);
  assert.equal(legacyChoice(supported, null, ["en-US"]), null);
});
