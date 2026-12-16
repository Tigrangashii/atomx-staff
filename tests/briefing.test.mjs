import { test } from "node:test";
import assert from "node:assert/strict";
import { briefing } from "../shared/utils/briefing.ts";

test("briefing says unknown instead of zero", () => {
  const text = briefing({
    today: "2026-12-10",
    reporting: "EUR",
    money: { revenue: null, profit: null, runway: null },
    sales: { mrr: null, customers: null, openLeads: 0 },
    portfolio: [{ name: "X", health: "good", reasons: [] }],
    goals: [],
    priorities: [],
  });
  assert.match(text, /e panjohur/);
  assert.match(text, /Asgjë urgjente/);
  assert.match(text, /X: Në rregull/);
});
