import type { HrPrintSection } from "./hr-print";

/** Native PDF download: no browser-generated date, URL or localhost footer. */
export async function createHrPdf(
  title: string,
  sections: HrPrintSection[],
  logo: string,
  generatedAt = new Date(),
) {
  const [{ jsPDF: JsPDF }, { default: autoTable }] = await Promise.all([
    import("jspdf"),
    import("jspdf-autotable"),
  ]);
  const doc = new JsPDF({
    orientation: "portrait",
    unit: "mm",
    format: "a4",
    compress: true,
  });
  doc.setProperties({
    title,
    author: "AtomX Solutions SH.P.K",
    creator: "AtomX Staff",
  });
  const date = generatedAt.toLocaleString("sq-AL", {
    timeZone: "Europe/Budapest",
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
  sections.forEach((section, index) => {
    if (index) doc.addPage();
    if (section.layout === "stacked") {
      let y = 0;
      const left = 16,
        width = 178,
        bottom = 273,
        lineHeight = 4.1;
      const header = (newPage = false) => {
        if (newPage) doc.addPage();
        doc.addImage(logo, "PNG", 14, 5, 25, 25, "atomx-brand");
        doc.setFont("helvetica", "bold");
        doc.setFontSize(12);
        doc.setTextColor(17, 44, 80);
        doc.text("AtomX Staff", 194, 14, { align: "right" });
        doc.setFont("helvetica", "normal");
        doc.setFontSize(8);
        doc.setTextColor(97, 117, 140);
        doc.text("AtomX Solutions SH.P.K", 194, 20, { align: "right" });
        doc.setDrawColor(23, 101, 193);
        doc.setLineWidth(0.5);
        doc.line(left, 30, 194, 30);
        doc.setFont("helvetica", "bold");
        doc.setFontSize(17);
        doc.setTextColor(17, 44, 80);
        doc.text(title, left, 39);
        doc.setFont("helvetica", "bold");
        doc.setFontSize(9.5);
        doc.setTextColor(17, 44, 80);
        const heading = doc.splitTextToSize(section.title, 172) as string[];
        const height = heading.length * 4 + 4;
        doc.setFillColor(243, 247, 252);
        doc.rect(left, 45, width, height, "F");
        doc.text(heading, left + 3, 50);
        y = 45 + height + 6;
      };
      header();
      if (section.metadata?.length) {
        const columnWidth = width / 3;
        for (let start = 0; start < section.metadata.length; start += 3) {
          const cells = section.metadata.slice(start, start + 3);
          doc.setFont("helvetica", "normal");
          doc.setFontSize(8.5);
          const values = cells.map(
            ([, value]) =>
              doc.splitTextToSize(
                String(value ?? "—"),
                columnWidth - 6,
              ) as string[],
          );
          const height =
            5 + Math.max(...values.map((lines) => lines.length)) * 3.8 + 3;
          if (y + height > bottom) header(true);
          cells.forEach(([label], column) => {
            const x = left + column * columnWidth;
            doc.setFont("helvetica", "normal");
            doc.setFontSize(7.5);
            doc.setTextColor(97, 117, 140);
            doc.text(String(label ?? ""), x, y);
            doc.setFontSize(8.5);
            doc.setTextColor(23, 43, 69);
            doc.text(values[column]!, x, y + 4);
          });
          y += height;
        }
        doc.setDrawColor(220, 229, 239);
        doc.setLineWidth(0.15);
        doc.line(left, y - 1, 194, y - 1);
        y += 3;
      }
      for (const [
        fieldIndex,
        [question, ...answers],
      ] of section.rows.entries()) {
        doc.setFont("helvetica", "bold");
        doc.setFontSize(10);
        const labels = doc.splitTextToSize(
          String(question ?? ""),
          width,
        ) as string[];
        doc.setFont("helvetica", "normal");
        doc.setFontSize(9.5);
        const lines = doc.splitTextToSize(
          answers.map((value) => String(value ?? "—")).join("\n"),
          width,
        ) as string[];
        // Keep the question with the start of its answer, not the whole long answer.
        if (
          y +
            (fieldIndex ? 3.5 : 0) +
            labels.length * lineHeight +
            Math.min(2, lines.length) * lineHeight >
          bottom
        )
          header(true);
        if (fieldIndex) {
          doc.setDrawColor(205, 216, 229);
          doc.setLineWidth(0.2);
          doc.line(left, y - 1, 194, y - 1);
          y += 3.5;
        }
        doc.setFont("helvetica", "bold");
        doc.setFontSize(10);
        doc.setTextColor(17, 44, 80);
        for (const label of labels) {
          if (y + lineHeight > bottom) header(true);
          doc.text(label, left, y);
          y += lineHeight;
        }
        y += 0.5;
        for (const line of lines) {
          if (y + lineHeight > bottom) header(true);
          doc.setFont("helvetica", "normal");
          doc.setFontSize(9.5);
          doc.setTextColor(23, 43, 69);
          doc.text(line, left, y);
          y += lineHeight;
        }
        y += 3;
      }
      return;
    }
    autoTable(doc, {
      startY: 78,
      margin: { top: 78, bottom: 24, left: 16, right: 16 },
      theme: "grid",
      head: section.headers ? [section.headers] : undefined,
      body: section.rows.map((row) => row.map((cell) => String(cell ?? "—"))),
      styles: {
        font: "helvetica",
        fontSize: 9.5,
        cellPadding: 3.5,
        overflow: "linebreak",
        lineColor: [224, 232, 241],
        lineWidth: 0.15,
        textColor: [23, 43, 69],
      },
      headStyles: {
        fillColor: [234, 241, 250],
        textColor: [51, 78, 104],
        fontStyle: "bold",
      },
      columnStyles: section.headers
        ? {}
        : {
            0: {
              cellWidth: 55,
              textColor: [97, 117, 140],
              fillColor: [249, 251, 253],
            },
            1: { cellWidth: 123 },
          },
      rowPageBreak: "avoid",
      didDrawPage: () => {
        doc.addImage(logo, "PNG", 14, 8, 31, 31, "atomx-brand");
        doc.setFont("helvetica", "bold");
        doc.setTextColor(17, 44, 80);
        doc.setFontSize(15);
        doc.text("AtomX Staff", 194, 18, { align: "right" });
        doc.setFont("helvetica", "normal");
        doc.setTextColor(97, 117, 140);
        doc.setFontSize(9);
        doc.text("AtomX Solutions SH.P.K", 194, 24, { align: "right" });
        doc.text("Menaxhimi i stafit", 194, 29, { align: "right" });
        doc.setDrawColor(23, 101, 193);
        doc.setLineWidth(0.6);
        doc.line(16, 39, 194, 39);
        doc.setFont("helvetica", "bold");
        doc.setFontSize(19);
        doc.setTextColor(17, 44, 80);
        doc.text(title, 16, 49);
        doc.setFont("helvetica", "normal");
        doc.setFontSize(8);
        doc.setTextColor(97, 117, 140);
        doc.text(`Gjeneruar më ${date}`, 16, 56);
        doc.setFillColor(243, 247, 252);
        doc.rect(16, 64, 178, 10, "F");
        doc.setFillColor(23, 101, 193);
        doc.rect(16, 64, 1, 10, "F");
        doc.setFont("helvetica", "bold");
        doc.setFontSize(10);
        doc.setTextColor(17, 44, 80);
        doc.text(doc.splitTextToSize(section.title, 168).slice(0, 2), 20, 68.5);
      },
    });
  });
  for (let page = 1; page <= doc.getNumberOfPages(); page++) {
    doc.setPage(page);
    doc.setDrawColor(220, 229, 239);
    doc.setLineWidth(0.2);
    doc.line(16, 278, 194, 278);
    doc.setFont("helvetica", "normal");
    doc.setFontSize(7.5);
    doc.setTextColor(97, 117, 140);
    doc.text("Gjeneruar nga AtomX Staff | Përdorim i brendshëm", 16, 284);
    doc.text(`Faqe ${page} / ${doc.getNumberOfPages()}`, 194, 284, {
      align: "right",
    });
  }
  return doc;
}

export async function loadHrPdfLogo() {
  const response = await fetch("/images/atomx-logo.png");
  if (!response.ok) throw new Error("Logoja nuk u ngarkua.");
  const blob = await response.blob();
  return await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error("Logoja nuk u lexua."));
    reader.readAsDataURL(blob);
  });
}
