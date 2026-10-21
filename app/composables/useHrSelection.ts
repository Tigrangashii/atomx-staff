import type { ComputedRef, Ref } from "vue";

/** Keep selection across pages, but discard records excluded by the filters. */
export function useHrSelection<T extends { id: string }>(
  rows: Ref<T[]> | ComputedRef<T[]>,
  pageRows: Ref<T[]> | ComputedRef<T[]> = rows,
) {
  const selectedIds = ref<string[]>([]);
  const selectedRows = computed(() =>
    rows.value.filter((row) => selectedIds.value.includes(row.id)),
  );
  const allSelected = computed(
    () =>
      pageRows.value.length > 0 &&
      pageRows.value.every((row) => selectedIds.value.includes(row.id)),
  );
  const partiallySelected = computed(
    () =>
      pageRows.value.some((row) => selectedIds.value.includes(row.id)) &&
      !allSelected.value,
  );
  function toggle(id: string, checked: boolean) {
    selectedIds.value = checked
      ? [...new Set([...selectedIds.value, id])]
      : selectedIds.value.filter((value) => value !== id);
  }
  function toggleAll(checked: boolean) {
    const ids = pageRows.value.map((row) => row.id);
    selectedIds.value = checked
      ? [...new Set([...selectedIds.value, ...ids])]
      : selectedIds.value.filter((id) => !ids.includes(id));
  }
  function clearSelection() {
    selectedIds.value = [];
  }
  watch(
    () => rows.value.map((row) => row.id),
    (ids) => {
      selectedIds.value = selectedIds.value.filter((id) => ids.includes(id));
    },
  );
  return {
    selectedIds,
    selectedRows,
    allSelected,
    partiallySelected,
    toggle,
    toggleAll,
    clearSelection,
  };
}
