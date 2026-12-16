import { test } from "node:test";
import assert from "node:assert/strict";
import { likePattern, taskNumber } from "../shared/utils/search.ts";

test("wildcards typed by a person are searched literally", () => {
  assert.equal(likePattern("100%"), "%100\\%%");
  assert.equal(likePattern("a_b\\c"), "%a\\_b\\\\c%");
});

test("a task can be found by its number", () => {
  assert.equal(taskNumber("12"), 12);
  assert.equal(taskNumber("#12"), 12);
  assert.equal(taskNumber(" at-12 "), 12);
  assert.equal(taskNumber("12 faza"), null);
  assert.equal(taskNumber("Framic"), null);
});
