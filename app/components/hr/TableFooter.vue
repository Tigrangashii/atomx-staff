<script setup lang="ts">
import { TABLE_PAGE_SIZE } from "~~/shared/utils/pagination";
const props = withDefaults(
  defineProps<{
    count?: number;
    total: number;
    printing?: boolean;
    testId?: string;
  }>(),
  { count: 0, printing: true, testId: "hr-table-footer" },
);
const page = defineModel<number>("page", { required: true });
defineEmits<{ print: []; clear: [] }>();
const from = computed(() =>
  props.total ? (page.value - 1) * TABLE_PAGE_SIZE + 1 : 0,
);
const to = computed(() => Math.min(page.value * TABLE_PAGE_SIZE, props.total));
</script>

<template>
  <div :data-testid="testId" class="space-y-3">
    <HrPrintSelection
      v-if="printing"
      :count="count"
      :total="total"
      @clear="$emit('clear')"
      @print="$emit('print')"
    />
    <div class="flex flex-wrap items-center justify-between gap-3">
      <p class="text-xs text-muted" aria-live="polite">
        {{ from }}–{{ to }} nga {{ total }} regjistrime
      </p>
      <div class="flex w-full items-center justify-end sm:w-auto">
        <UPagination
          v-model:page="page"
          :items-per-page="TABLE_PAGE_SIZE"
          :total="total"
          :sibling-count="1"
          size="sm"
          aria-label="Faqet e tabelës"
          :ui="{
            first: 'hidden sm:inline-flex',
            last: 'hidden sm:inline-flex',
          }"
        />
      </div>
    </div>
  </div>
</template>
