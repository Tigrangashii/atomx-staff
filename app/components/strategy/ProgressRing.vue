<script setup lang="ts">
import { formatPercent } from "~~/shared/utils/okr";

/** A circle that fills with progress; empty when the value is unknown. */
const props = defineProps<{ value: number | null; label: string }>();
const LENGTH = 2 * Math.PI * 42;
const offset = computed(
  () => LENGTH * (1 - Math.min(Math.max(props.value ?? 0, 0), 1)),
);
</script>

<template>
  <div
    class="relative size-24 shrink-0"
    role="progressbar"
    :aria-valuenow="value === null ? undefined : Math.round(value * 100)"
    aria-valuemin="0"
    aria-valuemax="100"
    :aria-label="label"
  >
    <svg viewBox="0 0 100 100" class="size-full -rotate-90" aria-hidden="true">
      <circle
        cx="50"
        cy="50"
        r="42"
        fill="none"
        stroke="currentColor"
        stroke-width="9"
        class="text-primary/15"
      />
      <circle
        v-if="value"
        cx="50"
        cy="50"
        r="42"
        fill="none"
        stroke="currentColor"
        stroke-width="9"
        stroke-linecap="round"
        :stroke-dasharray="LENGTH"
        :stroke-dashoffset="offset"
        class="text-primary transition-[stroke-dashoffset] duration-700 motion-reduce:transition-none"
      />
    </svg>
    <span
      class="absolute inset-0 grid place-items-center text-lg font-bold text-highlighted"
      >{{ formatPercent(value) }}</span
    >
  </div>
</template>
