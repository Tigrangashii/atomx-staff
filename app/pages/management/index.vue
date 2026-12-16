<script setup lang="ts">
import { formatMoney } from "~~/shared/utils/finance";
import {
  HEALTH_NAMES,
  type Health,
  type Priority,
} from "~~/shared/utils/management";
import { formatDateSq, formatPercent } from "~~/shared/utils/okr";

definePageMeta({ middleware: ["auth", "permissions"] });

type Data = {
  today: string;
  reporting: string;
  money: {
    revenue: number | null;
    profit: number | null;
    runway: number | null;
    cash: number | null;
    missingRates: number;
  };
  sales: { mrr: number | null; customers: number | null; openLeads: number };
  goals: {
    id: string;
    title: string;
    owner: string;
    progress: number | null;
    health: string;
  }[];
  portfolio: {
    id: string;
    name: string;
    health: Health;
    reasons: string[];
    revenue: number | null;
    costs: number | null;
    budgetShare: number | null;
    nextMilestone: { title: string; date: string } | null;
  }[];
  approvals: {
    decisions: number;
    measurements: number;
    reviews: number;
    leaves: number;
  };
  risks: { active: number; critical: number };
  priorities: Priority[];
};

const data = ref<Data | null>(null);
const loading = ref(true);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);
async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/management/dashboard")) as unknown as Data;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Paneli nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);

const showAll = ref(false);
const visiblePriorities = computed(() =>
  showAll.value
    ? data.value?.priorities || []
    : (data.value?.priorities || []).slice(0, 5),
);
const money = (v: number | null) =>
  formatMoney(v, data.value?.reporting || "EUR");
const cards = computed(() => {
  const d = data.value;
  if (!d) return [];
  return [
    {
      label: "Të ardhurat këtë vit",
      value: money(d.money.revenue),
      sub: `Fitimi: ${money(d.money.profit)}`,
      to: "/finance",
    },
    {
      label: "Paraja mjafton për",
      value: d.money.runway === null ? "e panjohur" : `${d.money.runway} muaj`,
      sub: `Në llogari: ${money(d.money.cash)}`,
      to: "/finance",
    },
    {
      label: "Abonime në muaj (MRR)",
      value: money(d.sales.mrr),
      sub: `${d.sales.customers ?? 0} klientë · ${d.sales.openLeads} në pritje`,
      to: "/commercial",
    },
    {
      label: "Rreziqe aktive",
      value: String(d.risks.active),
      sub: d.risks.critical ? `${d.risks.critical} kritike` : "Asnjë kritik",
      to: "/risks",
    },
  ];
});
const healthStyle: Record<Health, { dot: string; text: string }> = {
  good: { dot: "bg-success", text: "text-success" },
  attention: { dot: "bg-warning", text: "text-warning" },
  risk: { dot: "bg-error", text: "text-error" },
};
const goalColor = (health: string) =>
  health === "off_track"
    ? "bg-error"
    : health === "at_risk"
      ? "bg-warning"
      : "bg-primary";
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Menaxhimi"
      description="Gjendja e kompanisë në një ekran. Kliko çdo gjë për detajet."
      icon="i-lucide-gauge-circle"
    />

    <USkeleton v-if="loading" class="h-96 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <NuxtLink
          v-for="c in cards"
          :key="c.label"
          :to="c.to"
          class="rounded-xl border border-default bg-default p-4 hover:border-primary"
        >
          <p class="text-xs text-muted">{{ c.label }}</p>
          <p class="mt-1 text-xl font-semibold text-highlighted">
            {{ c.value }}
          </p>
          <p class="mt-1 text-xs text-muted">{{ c.sub }}</p>
        </NuxtLink>
      </div>

      <section
        class="overflow-hidden rounded-xl border border-warning/40 bg-default"
        aria-labelledby="priorities-title"
      >
        <h2
          id="priorities-title"
          class="border-b border-default bg-warning/10 px-4 py-3 text-sm font-semibold text-highlighted"
        >
          Çfarë kërkon vëmendjen tënde ({{ data.priorities.length }})
        </h2>
        <p v-if="!data.priorities.length" class="p-4 text-sm text-muted">
          Asgjë urgjente.
        </p>
        <ol v-else class="divide-y divide-default">
          <li v-for="(p, i) in visiblePriorities" :key="p.title">
            <NuxtLink
              :to="p.to"
              class="flex items-center gap-3 px-4 py-3 hover:bg-elevated/60"
            >
              <span
                class="grid size-6 shrink-0 place-items-center rounded-full bg-elevated text-xs font-semibold"
                >{{ i + 1 }}</span
              >
              <span class="min-w-0 flex-1">
                <span class="block text-sm font-medium text-highlighted">{{
                  p.title
                }}</span>
                <span class="block truncate text-xs text-muted">{{
                  p.detail
                }}</span>
              </span>
              <UIcon name="i-lucide-chevron-right" class="size-4 text-dimmed" />
            </NuxtLink>
          </li>
        </ol>
        <button
          v-if="data.priorities.length > 5"
          type="button"
          class="w-full border-t border-default py-2 text-xs text-primary"
          @click="showAll = !showAll"
        >
          {{
            showAll
              ? "Shfaq vetëm 5"
              : `Shfaq edhe ${data.priorities.length - 5} të tjera`
          }}
        </button>
      </section>

      <div class="grid items-start gap-4 lg:grid-cols-2">
        <section class="rounded-xl border border-default bg-default p-4">
          <h2 class="text-sm font-semibold text-highlighted">Projektet</h2>
          <ul class="mt-3 space-y-3">
            <li v-for="p in data.portfolio" :key="p.id">
              <NuxtLink
                :to="`/projects/${p.id}`"
                class="block rounded-lg p-2 hover:bg-elevated/60"
              >
                <span class="flex items-center justify-between gap-2">
                  <span class="flex items-center gap-2">
                    <span
                      class="size-2.5 rounded-full"
                      :class="healthStyle[p.health].dot"
                    />
                    <span class="text-sm font-medium text-highlighted">{{
                      p.name
                    }}</span>
                  </span>
                  <span class="text-xs" :class="healthStyle[p.health].text">{{
                    HEALTH_NAMES[p.health]
                  }}</span>
                </span>
                <span v-if="p.reasons.length" class="mt-1 block text-xs">
                  {{ p.reasons.join(" · ") }}
                </span>
                <span class="mt-1 block text-xs text-muted">
                  <template v-if="p.revenue !== null">
                    Hyrje {{ money(p.revenue) }} · Kosto {{ money(p.costs) }}
                  </template>
                  <template v-else>Pa të dhëna financiare</template>
                  <template v-if="p.nextMilestone">
                    · Radhës: {{ p.nextMilestone.title }},
                    {{ formatDateSq(p.nextMilestone.date) }}
                  </template>
                </span>
              </NuxtLink>
            </li>
          </ul>
        </section>

        <section class="rounded-xl border border-default bg-default p-4">
          <h2 class="text-sm font-semibold text-highlighted">Objektivat</h2>
          <p v-if="!data.goals.length" class="mt-3 text-sm text-muted">
            Ende pa objektiva aktive.
          </p>
          <ul v-else class="mt-3 space-y-4">
            <li v-for="g in data.goals" :key="g.id">
              <NuxtLink to="/strategy" class="block">
                <span class="flex justify-between gap-3 text-sm">
                  <span class="text-highlighted">{{ g.title }}</span>
                  <span class="shrink-0 font-semibold">{{
                    formatPercent(g.progress)
                  }}</span>
                </span>
                <span
                  class="mt-1.5 block h-2 overflow-hidden rounded-full bg-elevated"
                >
                  <span
                    class="block h-full rounded-full"
                    :class="goalColor(g.health)"
                    :style="{ width: `${(g.progress ?? 0) * 100}%` }"
                  />
                </span>
                <span class="mt-1 block text-xs text-muted">{{ g.owner }}</span>
              </NuxtLink>
            </li>
          </ul>
        </section>
      </div>
    </template>
  </section>
</template>
