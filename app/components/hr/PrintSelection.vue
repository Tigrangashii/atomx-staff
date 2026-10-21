<script setup lang="ts">
defineProps<{ count: number; total: number }>();
defineEmits<{ print: []; clear: [] }>();
const { canPrint } = useHrPrint();
</script>

<template>
  <div
    v-if="canPrint"
    class="flex flex-wrap items-center justify-between gap-3 rounded-xl border px-3 py-3 sm:px-4"
    :class="
      count ? 'border-primary/25 bg-primary/5' : 'border-default bg-elevated/30'
    "
  >
    <div class="flex items-center gap-3">
      <span
        class="flex size-9 shrink-0 items-center justify-center rounded-lg border border-default bg-default"
        ><UIcon
          name="i-lucide-list-checks"
          class="size-4"
          :class="count ? 'text-primary' : 'text-muted'"
      /></span>
      <div>
        <p class="text-sm font-medium text-highlighted" aria-live="polite">
          {{ count }} nga {{ total }} të zgjedhura
        </p>
        <p class="text-xs text-muted">
          Shëno rreshtat që dëshiron të printosh.
        </p>
      </div>
    </div>
    <div class="flex w-full flex-wrap items-center gap-2 sm:w-auto">
      <UButton
        v-if="count"
        label="Pastro zgjedhjen"
        color="neutral"
        variant="ghost"
        size="sm"
        class="flex-1 justify-center sm:flex-none"
        @click="$emit('clear')"
      />
      <UButton
        :label="`Print të zgjedhurat (${count})`"
        icon="i-lucide-printer"
        :disabled="!count"
        class="flex-1 justify-center sm:flex-none"
        @click="$emit('print')"
      />
    </div>
  </div>
</template>
