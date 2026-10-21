export type HrPrintSection = {
  title: string;
  rows: (string | number | null | undefined)[][];
  headers?: string[];
  layout?: "stacked";
  metadata?: (string | number | null | undefined)[][];
};

function escape(value: unknown) {
  return String(value ?? "—").replace(
    /[&<>"']/g,
    (char) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        char
      ]!,
  );
}

/** A print-only document, independent of the app theme, navigation and browser URL. */
export function buildHrPrintHtml(
  title: string,
  sections: HrPrintSection[],
  logoUrl: string,
  generatedAt = new Date(),
) {
  const isReportDocument = sections.some(
    (section) => section.layout === "stacked",
  );
  const date = generatedAt.toLocaleString("sq-AL", {
    timeZone: "Europe/Budapest",
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
  return `<!doctype html><html lang="sq"><head><meta charset="utf-8"><title>${escape(title)}</title><style>
    @page { size:A4; margin:0; }
    * { box-sizing:border-box; }
    html,body { margin:0; padding:0; background:#fff; color:#172b45; font:10pt/1.5 Arial,Helvetica,sans-serif; -webkit-print-color-adjust:exact; print-color-adjust:exact; }
    .layout { width:100%; border:0; border-collapse:collapse; table-layout:fixed; }
    .layout>thead { display:table-header-group; }
    .layout>tfoot { display:table-footer-group; }
    .layout>thead>tr>td { padding:12mm 16mm 6mm; }
    .layout>tbody>tr>td { padding:0 16mm; vertical-align:top; }
    .layout>tfoot>tr>td { padding:7mm 16mm 12mm; }
    .brand { display:flex; align-items:center; justify-content:space-between; gap:24px; border-bottom:2px solid #1765c1; padding-bottom:12px; }
    .logo { width:104px; height:90px; object-fit:contain; flex-shrink:0; }
    .brand-name { font-size:14pt; font-weight:700; letter-spacing:-.4px; color:#112c50; }
    .company { margin-top:3px; color:#61758c; font-size:8.5pt; }
    .brand-copy { text-align:right; }
    .document-heading { display:flex; justify-content:space-between; align-items:flex-end; gap:20px; padding-top:17px; }
    h1 { margin:0; font-size:20pt; line-height:1.25; letter-spacing:-.5px; color:#112c50; }
    .eyebrow { margin-bottom:5px; font-size:7pt; text-transform:uppercase; letter-spacing:1.4px; color:#1765c1; font-weight:700; }
    .generated { flex-shrink:0; text-align:right; color:#61758c; font-size:8pt; }
    .generated strong { display:block; margin-top:3px; color:#334e68; font-weight:500; }
    section { margin-bottom:22px; }
    h2 { margin:0 0 10px; padding:9px 12px; border-left:3px solid #1765c1; background:#f3f7fc; color:#112c50; font-size:11pt; line-height:1.5; break-after:avoid; overflow-wrap:anywhere; }
    .fields { width:100%; table-layout:fixed; border-spacing:0; border:1px solid #dce5ef; border-radius:6px; }
    .fields th,.fields td { text-align:left; padding:9px 12px; vertical-align:top; white-space:pre-wrap; overflow-wrap:anywhere; border-bottom:1px solid #e5ecf3; }
    .fields tr:last-child>td { border-bottom:0; }
    .fields thead { display:table-header-group; }
    .fields thead th { background:#eaf1fa; color:#334e68; font-size:8pt; font-weight:700; }
    .fields.key-value td:first-child { width:34%; color:#61758c; background:#f9fbfd; font-size:9pt; }
    .fields.key-value td:last-child { color:#172b45; }
    .fields tr { break-inside:avoid; }
    .document-footer { display:flex; justify-content:space-between; gap:12px; padding-top:10px; border-top:1px solid #dce5ef; color:#61758c; font-size:7pt; }
    .compact { font-size:9.5pt; line-height:1.4; }
    .compact .layout>thead>tr>td { padding:8mm 14mm 4mm; }
    .compact .layout>tbody>tr>td { padding:0 14mm; }
    .compact .layout>tfoot>tr>td { padding:4mm 14mm 9mm; }
    .compact .logo { width:84px; height:64px; }
    .compact .brand { padding-bottom:7px; }
    .compact .brand-name { font-size:12pt; }
    .compact .company { font-size:7.5pt; margin-top:1px; }
    .compact .document-heading { padding-top:10px; }
    .compact .eyebrow { display:none; }
    .compact h1 { font-size:17pt; }
    .compact h2 { font-size:10pt; padding:6px 9px; margin-bottom:9px; }
    .report-section + .report-section { break-before:page; }
    .report-meta { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:7px 18px; padding:0 0 9px; margin-bottom:9px; border-bottom:1px solid #dce5ef; break-inside:avoid; }
    .report-meta dt { color:#61758c; font-size:7.5pt; }
    .report-meta dd { margin:2px 0 0; white-space:pre-wrap; overflow-wrap:anywhere; font-size:9pt; }
    .report-question { margin:9px 0 4px; font-size:10pt; font-weight:700; color:#112c50; break-after:avoid; }
    .report-answer { margin:0; white-space:pre-wrap; overflow-wrap:anywhere; orphans:2; widows:2; }
    .report-field { break-inside:auto; }
    .report-field + .report-field { border-top:1px solid #cdd8e5; margin-top:9px; padding-top:1px; }
    @media screen { body { max-width:210mm; margin:auto; } }
  </style></head><body class="${isReportDocument ? "compact" : ""}"><table class="layout" role="presentation"><thead><tr><td>
    <header><div class="brand"><img class="logo" src="${escape(logoUrl)}" alt="AtomX Solutions" /><div class="brand-copy"><div class="brand-name">AtomX Staff</div><div class="company">AtomX Solutions SH.P.K</div><div class="company">Menaxhimi i stafit</div></div></div>
    <div class="document-heading"><div><div class="eyebrow">Dokument nga sistemi</div><h1>${escape(title)}</h1></div>${isReportDocument ? "" : `<div class="generated">Gjeneruar më<strong>${escape(date)}</strong></div>`}</div></header>
  </td></tr></thead><tbody><tr><td>${sections.map((section) => (section.layout === "stacked" ? `<section class="report-section"><h2>${escape(section.title)}</h2>${section.metadata?.length ? `<dl class="report-meta">${section.metadata.map(([label, value]) => `<div><dt>${escape(label)}</dt><dd>${escape(value)}</dd></div>`).join("")}</dl>` : ""}${section.rows.map(([label, ...values]) => `<div class="report-field"><h3 class="report-question">${escape(label)}</h3><p class="report-answer">${values.map(escape).join("\n")}</p></div>`).join("")}</section>` : `<section><h2>${escape(section.title)}</h2><table class="fields${section.headers ? "" : " key-value"}">${section.headers ? `<thead><tr>${section.headers.map((h) => `<th scope="col">${escape(h)}</th>`).join("")}</tr></thead>` : '<colgroup><col style="width:34%"><col></colgroup>'}<tbody>${section.rows.map((row) => `<tr>${row.map((cell) => `<td>${escape(cell)}</td>`).join("")}</tr>`).join("")}</tbody></table></section>`)).join("")}</td></tr></tbody><tfoot><tr><td><footer class="document-footer"><span>Gjeneruar nga AtomX Staff</span><span>Përdorim i brendshëm</span></footer></td></tr></tfoot></table></body></html>`;
}
