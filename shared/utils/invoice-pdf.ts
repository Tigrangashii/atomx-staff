import {
  invoiceDate,
  invoiceMoney,
  invoiceTotals,
  lineCents,
  WORDS,
  type InvoiceDocument,
} from "./invoices.ts";

type Rgb = [number, number, number];
const INK: Rgb = [28, 40, 56];
const MUTED: Rgb = [102, 116, 132];
const NAVY: Rgb = [16, 42, 67];
const TEAL: Rgb = [23, 105, 86];
const GREEN: Rgb = [22, 96, 76];
const PANEL: Rgb = [239, 245, 242];
const PANEL_LINE: Rgb = [200, 216, 209];
const RULE: Rgb = [222, 228, 232];

/**
 * The invoice as an A4 PDF, drawn natively (no browser print dialog): header
 * with the invoice box, the two parties, the services table, totals with the
 * green total bar, bank details, notes and signature lines.
 */
export async function createInvoicePdf(inv: InvoiceDocument, logo = "") {
  const [{ jsPDF: JsPDF }, { default: autoTable }] = await Promise.all([
    import("jspdf"),
    import("jspdf-autotable"),
  ]);
  const w = WORDS[inv.language];
  const totals = invoiceTotals(inv.lines, inv.vat_percent, inv.discount_amount);
  const money = (v: number) => invoiceMoney(v, inv.currency, inv.language);
  const doc = new JsPDF({ unit: "mm", format: "a4", compress: true });
  doc.setProperties({
    title: `${w.invoice} ${inv.number ?? ""}`.trim(),
    author: inv.issuer.legal_name || "AtomX",
    creator: "AtomX Staff",
  });
  const L = 15;
  const R = 195;
  const BOTTOM = 276;
  const color = (c: Rgb) => doc.setTextColor(c[0], c[1], c[2]);
  const fill = (c: Rgb) => doc.setFillColor(c[0], c[1], c[2]);
  const stroke = (c: Rgb) => doc.setDrawColor(c[0], c[1], c[2]);
  const text = (
    value: string | string[],
    x: number,
    y: number,
    size: number,
    c: Rgb,
    bold = false,
    align: "left" | "right" = "left",
  ) => {
    doc.setFont("helvetica", bold ? "bold" : "normal");
    doc.setFontSize(size);
    color(c);
    doc.text(value, x, y, { align });
  };
  /** "Label: value" with the label in bold; returns how many lines it used. */
  const pair = (
    label: string,
    value: string,
    x: number,
    y: number,
    width: number,
  ) => {
    doc.setFontSize(8.5);
    doc.setFont("helvetica", "bold");
    const head = `${label}: `;
    const headWidth = doc.getTextWidth(head);
    doc.setFont("helvetica", "normal");
    const rows = doc.splitTextToSize(value, width - headWidth) as string[];
    text(head, x, y, 8.5, INK, true);
    text(rows[0] ?? "", x + headWidth, y, 8.5, INK);
    rows
      .slice(1)
      .forEach((row, i) =>
        text(row, x + headWidth, y + 4.2 * (i + 1), 8.5, INK),
      );
    return rows.length;
  };
  const heading = (value: string, x: number, y: number) =>
    text(value, x, y, 8.5, TEAL, true);
  const ensure = (y: number, needed: number, limit = BOTTOM) => {
    if (y + needed <= limit) return y;
    doc.addPage();
    return 20;
  };

  // The company logo (a PNG data URL). The file has wide empty margins, so only
  // the part with the drawing is shown, cropped with a clipping box.
  if (logo) {
    const box = 28;
    const size = box / 0.62;
    doc.saveGraphicsState();
    doc.rect(L, 4, box, box, null);
    doc.clip();
    doc.discardPath();
    doc.addImage(logo, "PNG", L - 0.19 * size, 4 - 0.184 * size, size, size);
    doc.restoreGraphicsState();
  } else {
    text(inv.issuer.legal_name || "", L, 14, 14, NAVY, true);
  }

  // Title on the left, invoice data box on the right.
  text(w.invoice, L, 45, 28, NAVY, true);
  const boxX = 118;
  const boxW = R - boxX;
  const detailRows: [string, string][] = [
    [w.number, inv.number || "—"],
    [w.issueDate, invoiceDate(inv.issue_date)],
    [w.supplyDate, invoiceDate(inv.supply_date || inv.issue_date)],
    [w.dueDate, invoiceDate(inv.due_date)],
  ];
  fill(PANEL);
  doc.rect(boxX, 5, boxW, 10.5 + detailRows.length * 4.9, "F");
  heading(w.details, boxX + 4, 11.5);
  detailRows.forEach(([label, value], i) =>
    pair(label, value, boxX + 4, 18 + i * 4.9, boxW - 8),
  );

  // Parties.
  let y = 54;
  heading(w.parties, L, y);
  y += 3;
  const colW = (R - L) / 2;
  const issuerRows = (
    [
      [w.issuerTaxId, inv.issuer.tax_id],
      [w.vatId, inv.issuer.vat_id],
      [w.address, (inv.issuer.address || "").replace(/\n+/g, ", ")],
      [
        w.contact,
        [inv.issuer.email, inv.issuer.phone].filter(Boolean).join("  ·  "),
      ],
    ] as [string, string | null][]
  ).filter((r): r is [string, string] => Boolean(r[1]));
  const clientRows = (
    [
      [w.taxId, inv.client_tax_id],
      [w.businessId, inv.client_business_id],
      [w.address, (inv.client_address || "").replace(/\n+/g, ", ")],
      [w.phone, inv.client_phone],
      [w.representative, inv.client_contact],
    ] as [string, string | null][]
  ).filter((r): r is [string, string] => Boolean(r[1]));
  // Measure first so the box fits the longer column.
  const measure = (rows: [string, string][]) => {
    doc.setFontSize(8.5);
    return rows.reduce((n, [label, value]) => {
      doc.setFont("helvetica", "bold");
      const head = doc.getTextWidth(`${label}: `);
      doc.setFont("helvetica", "normal");
      return (
        n + (doc.splitTextToSize(value, colW - 10 - head) as string[]).length
      );
    }, 0);
  };
  const lineCount = Math.max(measure(issuerRows), measure(clientRows));
  const partyH = 19 + lineCount * 4.3;
  fill(PANEL);
  stroke(PANEL_LINE);
  doc.setLineWidth(0.25);
  doc.rect(L, y, R - L, partyH, "FD");
  doc.line(L + colW, y, L + colW, y + partyH);
  const drawParty = (
    title: string,
    name: string,
    rows: [string, string][],
    x: number,
  ) => {
    text(title, x, y + 6, 7.5, TEAL, true);
    text(name, x, y + 11.5, 10.5, INK, true);
    let yy = y + 17;
    for (const [label, value] of rows)
      yy += pair(label, value, x, yy, colW - 10) * 4.2 + 0.1;
  };
  drawParty(w.issuer, inv.issuer.legal_name || "", issuerRows, L + 4);
  drawParty(w.client, inv.client_name, clientRows, L + colW + 4);
  y += partyH + 5;

  // Services.
  heading(w.services, L, y);
  autoTable(doc, {
    startY: y + 3,
    margin: { left: L, right: 210 - R, bottom: 24 },
    head: [
      [w.nr, w.service, w.unit, w.quantity, w.unitPrice, w.vat, w.valueExVat],
    ],
    body: inv.lines.map((line, i) => [
      String(i + 1),
      line.description,
      line.unit || "",
      String(Number(line.quantity)),
      money(Number(line.unit_price)),
      `${Number(inv.vat_percent)}%`,
      money(lineCents(line) / 100),
    ]),
    theme: "plain",
    styles: {
      font: "helvetica",
      fontSize: 8,
      textColor: INK,
      cellPadding: { top: 1.5, bottom: 1.5, left: 2, right: 2 },
      lineColor: RULE,
      lineWidth: { bottom: 0.2 },
    },
    headStyles: {
      fillColor: NAVY,
      textColor: [255, 255, 255],
      fontStyle: "bold",
      fontSize: 8,
      lineWidth: 0,
    },
    columnStyles: {
      0: { cellWidth: 9, halign: "center" },
      1: { cellWidth: "auto" },
      2: { cellWidth: 14, halign: "center" },
      3: { cellWidth: 15, halign: "right" },
      4: { cellWidth: 25, halign: "right" },
      5: { cellWidth: 14, halign: "center" },
      6: { cellWidth: 30, halign: "right" },
    },
    didParseCell: (data) => {
      if (data.section === "head" && [3, 4, 6].includes(data.column.index))
        data.cell.styles.halign = "right";
      if (data.section === "head" && [0, 2, 5].includes(data.column.index))
        data.cell.styles.halign = "center";
      if (data.section === "body" && data.column.index === 6)
        data.cell.styles.fontStyle = "bold";
    },
  });

  // Summary on the left, totals on the right.
  y = (doc as any).lastAutoTable.finalY + 5;
  const totalsRows: [string, string][] = [
    [w.subtotal, money(totals.subtotal)],
    [w.discount, money(totals.discount)],
    [`${w.vat} ${Number(inv.vat_percent)}%`, money(totals.vat)],
  ];
  const summaryRows = inv.summary
    ? (doc.splitTextToSize(inv.summary, 90) as string[])
    : [];
  y = ensure(y, Math.max(40, 12 + summaryRows.length * 4.4));
  if (summaryRows.length) {
    heading(w.summary, L, y);
    summaryRows.forEach((row, i) => text(row, L, y + 6 + i * 4.4, 8.5, INK));
  }
  const tx = 118;
  totalsRows.forEach(([label, value], i) => {
    const ry = y + 1 + i * 5.8;
    text(label, tx, ry, 8.5, INK);
    text(value, R, ry, 8.5, INK, true, "right");
    stroke(RULE);
    doc.setLineWidth(0.2);
    doc.line(tx, ry + 2.2, R, ry + 2.2);
  });
  const barY = y + 1 + totalsRows.length * 5.8 + 1;
  fill(GREEN);
  doc.rect(tx, barY, R - tx, 9, "F");
  text(w.totalDue, tx + 3, barY + 6, 9, [255, 255, 255], true);
  text(
    money(totals.total),
    R - 3,
    barY + 6,
    11,
    [255, 255, 255],
    true,
    "right",
  );
  y = Math.max(barY + 9, y + 6 + summaryRows.length * 4.4) + 5;

  // Payment and bank details.
  y = ensure(y, 40);
  heading(w.payment, L, y);
  autoTable(doc, {
    startY: y + 3,
    margin: { left: L, right: 210 - R, bottom: 24 },
    body: [
      [w.currency, inv.currency, w.method, inv.payment_method || w.transfer],
      [w.bank, inv.issuer.bank_name || "—", w.iban, inv.issuer.iban || "—"],
      [w.bic, inv.issuer.bic || "—", w.reference, inv.number || "—"],
    ],
    theme: "grid",
    styles: {
      font: "helvetica",
      fontSize: 8.5,
      textColor: INK,
      cellPadding: 1.8,
      lineColor: PANEL_LINE,
      lineWidth: 0.2,
    },
    columnStyles: {
      0: { cellWidth: 30, fillColor: PANEL, fontStyle: "bold" },
      1: { cellWidth: 56 },
      2: { cellWidth: 34, fillColor: PANEL, fontStyle: "bold" },
      3: { cellWidth: "auto", fontStyle: "bold" },
    },
  });
  y = (doc as any).lastAutoTable.finalY + 6;

  if (inv.notes) {
    const rows = doc.splitTextToSize(inv.notes, R - L - 22) as string[];
    y = ensure(y, 6 + rows.length * 4.4);
    text(`${w.note}:`, L, y, 8.5, INK, true);
    rows.forEach((row, i) => text(row, L + 18, y + i * 4.4, 8.5, INK));
    y += rows.length * 4.4 + 3;
  }

  // Signatures.
  // The signatures may use the space above the page number.
  y = ensure(y + 6, 20, 285);
  text(w.forIssuer, L, y, 8, INK, true);
  text(w.forClient, L + colW + 4, y, 8, INK, true);
  stroke(INK);
  doc.setLineWidth(0.25);
  doc.line(L, y + 14, L + 60, y + 14);
  doc.line(L + colW + 4, y + 14, L + colW + 64, y + 14);
  text(inv.issuer.legal_name || "", L, y + 18.5, 8, INK);
  text(inv.client_name, L + colW + 4, y + 18.5, 8, INK);

  // Page numbers.
  const pages = doc.getNumberOfPages();
  for (let page = 1; page <= pages; page++) {
    doc.setPage(page);
    text(
      `${w.page} ${page} ${w.of} ${pages}`,
      R,
      290,
      7.5,
      MUTED,
      false,
      "right",
    );
  }
  return doc;
}
