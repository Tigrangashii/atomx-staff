<script setup lang="ts">
import { formatMoney } from "~~/shared/utils/finance";
import { periodLabel } from "~~/shared/utils/roadmap";

/** Revenue and costs side by side for each month that has data. */
const props = defineProps<{
  months: {
    month: string;
    revenue: number | null;
    costs: number | null;
    profit: number | null;
  }[];
  currency: string;
}>();

const money = (v: number | null) => formatMoney(v, props.currency);
const max = computed(() =>
  Math.max(1, ...props.months.flatMap((m) => [m.revenue ?? 0, m.costs ?? 0])),
);
const height = (v: number | null) => `${((v ?? 0) / max.value) * 100}%`;
const short = (key: string) => periodLabel(key).slice(0, 3);
const active = ref<string | null>(null);
const shown = computed(
  () => props.months.find((m) => m.month === active.value) || null,
);
</script>

<template>
  <figure class="finance-chart space-y-3">
    <figcaption class="flex flex-wrap items-center justify-between gap-3">
      <span class="flex gap-4 text-xs text-muted">
        <span class="flex items-center gap-1.5">
          <span class="finance-in size-2.5 rounded-sm" /> Të ardhura
        </span>
        <span class="flex items-center gap-1.5">
          <span class="finance-out size-2.5 rounded-sm" /> Kosto
        </span>
      </span>
      <!-- The value under the pointer or focus, in one fixed place. -->
      <span class="min-h-5 text-xs text-muted" aria-live="polite">
        <template v-if="shown">
          <strong class="text-highlighted">{{
            periodLabel(shown.month)
          }}</strong>
          · hyrje {{ money(shown.revenue) }} · dalje {{ money(shown.costs) }} ·
          fitimi {{ money(shown.profit) }}
        </template>
        <template v-else>Kalo mbi një muaj për shifrat.</template>
      </span>
    </figcaption>

    <div class="relative h-48">
      <span class="absolute -top-1 left-0 text-[10px] text-muted">{{
        money(max)
      }}</span>
      <div class="absolute inset-x-0 top-3 border-t border-default" />
      <div
        class="absolute inset-x-0 bottom-0 top-3 flex gap-2 border-b border-default"
      >
        <button
          v-for="m in months"
          :key="m.month"
          type="button"
          class="flex h-full min-w-0 flex-1 items-end justify-center gap-0.5 rounded-t-md hover:bg-elevated/60 focus-visible:bg-elevated/60"
          :aria-label="`${periodLabel(m.month)}: të ardhura ${money(m.revenue)}, kosto ${money(m.costs)}`"
          @mouseenter="active = m.month"
          @mouseleave="active = null"
          @focus="active = m.month"
          @blur="active = null"
        >
          <span
            class="finance-in w-full max-w-6 rounded-t"
            :style="{ height: height(m.revenue) }"
          />
          <span
            class="finance-out w-full max-w-6 rounded-t"
            :style="{ height: height(m.costs) }"
          />
        </button>
      </div>
    </div>
    <div
      class="flex gap-2 text-center text-[11px] text-muted"
      aria-hidden="true"
    >
      <span v-for="m in months" :key="m.month" class="min-w-0 flex-1">{{
        short(m.month)
      }}</span>
    </div>
  </figure>
</template>

<style scoped>
/* Two categorical hues, checked for colour-blind separation in both modes. */
.finance-in {
  background: #257de0;
}
.finance-out {
  background: #f47230;
}
:global(html.dark .finance-chart .finance-in) {
  background: #338ced;
}
:global(html.dark .finance-chart .finance-out) {
  background: #e76624;
}
</style>
