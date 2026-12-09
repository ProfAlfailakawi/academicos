import { test } from "node:test";
import assert from "node:assert/strict";
import { pickLocale } from "../src/lib/locale-pick";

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
