/** Turns what a person typed into safe search input. */

/** The text inside an ILIKE pattern, with wildcards made literal. */
export function likePattern(q: string): string {
  return `%${q.replace(/[\\%_]/g, "\\$&")}%`;
}

/** "12", "#12" and "AT-12" all mean task number 12. */
export function taskNumber(q: string): number | null {
  const match = q.trim().match(/^(?:#|at-)?(\d{1,9})$/i);
  return match ? Number(match[1]) : null;
}
