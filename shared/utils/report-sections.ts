/**
 * Splits a plain-text report into its parts so the screen can draw cards.
 * A heading is a line written all in capitals; the first line is the title.
 */
export interface ReportSection {
  /** null for the lines before the first heading. */
  heading: string | null;
  lines: string[];
}

const isHeading = (line: string) =>
  line === line.toLocaleUpperCase("sq-AL") && /\p{Lu}{3}/u.test(line);

export function reportSections(text: string): {
  title: string;
  sections: ReportSection[];
} {
  const [title = "", ...rest] = text.split("\n");
  const sections: ReportSection[] = [];
  let current: ReportSection = { heading: null, lines: [] };
  const keep = () => {
    if (current.heading !== null || current.lines.length)
      sections.push(current);
  };
  for (const line of rest.map((l) => l.trim())) {
    if (!line) continue;
    if (isHeading(line)) {
      keep();
      // "TË BLLOKUARA (1)" reads better as "Të bllokuara (1)".
      const lower = line.toLocaleLowerCase("sq-AL");
      current = {
        heading: lower.charAt(0).toLocaleUpperCase("sq-AL") + lower.slice(1),
        lines: [],
      };
    } else current.lines.push(line.replace(/^(- |\d+\. )/, ""));
  }
  keep();
  return { title, sections };
}
