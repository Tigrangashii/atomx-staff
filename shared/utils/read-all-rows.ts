// Keep complete datasets for local filters, totals, exports and ten-row tables.
// The caller supplies a stable order and the same authorization filters per page.
export async function readAllRows<T>(
  readPage: (
    from: number,
    to: number,
  ) => PromiseLike<{
    data: T[] | null;
    error: unknown;
  }>,
): Promise<T[]> {
  const rows: T[] = [];
  while (true) {
    const { data, error } = await readPage(rows.length, rows.length + 499);
    if (error) throw error;
    rows.push(...(data || []));
    if (!data || data.length < 500) return rows;
  }
}
