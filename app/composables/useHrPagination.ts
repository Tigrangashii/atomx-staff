import type { ComputedRef, Ref } from "vue";
import { TABLE_PAGE_SIZE } from "~~/shared/utils/pagination";

export function useHrPagination<T>(rows: Ref<T[]> | ComputedRef<T[]>) {
  const page = ref(1);
  const pageCount = computed(() =>
    Math.max(1, Math.ceil(rows.value.length / TABLE_PAGE_SIZE)),
  );
  const pageRows = computed(() =>
    rows.value.slice(
      (page.value - 1) * TABLE_PAGE_SIZE,
      page.value * TABLE_PAGE_SIZE,
    ),
  );
  watch(rows, () => {
    page.value = 1;
  });
  watch(pageCount, (count) => {
    page.value = Math.min(page.value, count);
  });
  return { page, pageRows };
}
