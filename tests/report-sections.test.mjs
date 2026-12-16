import { test } from "node:test";
import assert from "node:assert/strict";
import { reportSections } from "../shared/utils/report-sections.ts";

test("capital lines become headings and list marks are dropped", () => {
  const r = reportSections(
    "Raporti javor\n\nTË BLLOKUARA (1)\n- Kyçja dështon\n\nPARATË\n1. Rrezik: X\nTë ardhurat: 5 EUR",
  );
  assert.equal(r.title, "Raporti javor");
  assert.deepEqual(r.sections, [
    { heading: "Të bllokuara (1)", lines: ["Kyçja dështon"] },
    { heading: "Paratë", lines: ["Rrezik: X", "Të ardhurat: 5 EUR"] },
  ]);
});

test("lines before the first heading are kept", () => {
  const r = reportSections(
    "Titulli\n\nTë ardhurat: 1.00 EUR\n\nKOSTOT\nAsnjë.",
  );
  assert.equal(r.sections[0].heading, null);
  assert.deepEqual(r.sections[0].lines, ["Të ardhurat: 1.00 EUR"]);
  assert.equal(r.sections[1].heading, "Kostot");
});
