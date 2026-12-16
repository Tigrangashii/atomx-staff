import { test } from "node:test";
import assert from "node:assert/strict";
import {
  attachmentType,
  cleanFileName,
  formatBytes,
} from "../shared/utils/attachments.ts";

test("only listed file types are accepted", () => {
  assert.equal(attachmentType("Raporti.PDF"), "application/pdf");
  assert.equal(attachmentType("foto.jpeg"), "image/jpeg");
  for (const name of ["a.html", "a.svg", "a.exe", "pdf", "a.pdf.js"])
    assert.equal(attachmentType(name), null);
});

test("file names lose folders and control characters", () => {
  assert.equal(cleanFileName("..\\..\\etc/oferta.pdf"), "oferta.pdf");
  assert.equal(cleanFileName("a\u0000b\n.txt"), "ab.txt");
  const long = cleanFileName(`${"x".repeat(300)}.docx`);
  assert.ok(long.length <= 200 && long.endsWith(".docx"));
});

test("sizes are readable", () => {
  assert.equal(formatBytes(10), "1 KB");
  assert.equal(formatBytes(2.5 * 1024 * 1024), "2.5 MB");
});
