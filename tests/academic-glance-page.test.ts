import assert from "node:assert/strict";
import test from "node:test";
import { academicGlanceOwner } from "../src/native/glance";

test("only a real student or teacher session owns a widget key", () => {
  assert.equal(academicGlanceOwner({ id: "u1", role: "student" }, false), "u1|student");
  assert.equal(academicGlanceOwner({ id: "u1", role: "professor" }, false), "u1|professor");
  assert.equal(academicGlanceOwner({ id: "u1", role: "superadmin" }, false), "");
  assert.equal(academicGlanceOwner({ id: "u1", role: "student", impersonation: {} }, false), "");
  assert.equal(academicGlanceOwner({ id: "u1", role: "student" }, true), "");
  assert.equal(academicGlanceOwner(null, false), "");
});
