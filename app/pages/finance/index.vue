<script setup lang="ts">
import {
  budgetUse,
  CATEGORY_LABELS,
  convertCents,
  formatMoney,
  STAGES,
  type Metric,
  type Stage,
} from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import { periodLabel } from "~~/shared/utils/roadmap";
import type { FinanceData, FinanceEntry } from "~/types/finance";

definePageMeta({ middleware: ["auth", "permissions"] });

const data = ref<FinanceData | null>(null);
const loading = ref(true);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const year = ref(String(new Date().getFullYear()));
const years = Array.from({ length: 5 }, (_, i) => {
  const y = String(new Date().getFullYear() + 1 - i);
  return { value: y, label: y };
});

let version = 0;
async function load() {
  const current = ++version;
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    const result = (await $fetch("/api/finance", {
      query: { year: year.value },
    })) as unknown as FinanceData;
    if (current === version) data.value = result;
  } catch (error) {
    if (current === version)
      errorMessage.value = apiErrorMessage(error, "Financat nuk u ngarkuan.");
  } finally {
    if (current === version) loading.value = false;
  }
}
onMounted(load);
watch(year, load);
async function saved(message: string) {
  successMessage.value = "";
  await load();
  if (!errorMessage.value) successMessage.value = message;
}

const entryOpen = ref(false);
const stageOpen = ref(false);
const settingsOpen = ref(false);
const editing = ref<FinanceEntry | null>(null);
function openEntry(entry: FinanceEntry | null) {
  editing.value = entry;
  entryOpen.value = true;
}
const paymentsOpen = ref(false);
function openPayments(entry: FinanceEntry) {
  editing.value = entry;
  paymentsOpen.value = true;
}
const paidSoFar = (e: FinanceEntry) =>
  (e.payments || []).reduce(
    (n, p) => n + Math.round(Number(p.amount) * 100),
    0,
  ) / 100;
// The modal stays open after a payment, so it needs the fresh entry.
async function paymentSaved(message: string) {
  await saved(message);
  editing.value =
    data.value?.entries.find((e) => e.id === editing.value?.id) || null;
}
function openStage(entry: FinanceEntry) {
  editing.value = entry;
  stageOpen.value = true;
}

const ALL = "__all";
const stageFilter = ref(ALL);
const stageOptions = [
  { value: ALL, label: "Të gjitha fazat" },
  ...Object.entries(STAGES).map(([value, label]) => ({ value, label })),
];
const entries = computed(() =>
  (data.value?.entries || []).filter(
    (e) => stageFilter.value === ALL || e.stage === stageFilter.value,
  ),
);
const { page, pageRows } = useHrPagination(entries);

const money = (v: number | null) =>
  formatMoney(v, data.value?.reporting || "EUR");
const show = (m: Metric) => {
  if (m.value === null) return "e panjohur";
  if (m.unit === "percent") return `${Math.round(m.value * 1000) / 10}%`;
  if (m.unit === "months") return `${m.value} muaj`;
  return money(m.value);
};
const projectName = (id: string | null) =>
  id
    ? data.value?.projects.find((p) => p.id === id)?.name || "—"
    : "Kompania (e pandarë)";

const projectRows = computed(() => {
  const d = data.value;
  if (!d) return [];
  const ids = new Set<string | null>([
    ...d.byProject.map((p) => p.projectId),
    ...d.budgets.map((b) => b.project_id),
  ]);
  return [...ids].map((id) => {
    const actual = d.byProject.find((p) => p.projectId === id) || {
      projectId: id,
      revenue: 0,
      costs: 0,
      committed: 0,
      profit: 0,
    };
    const budget = d.budgets.find((b) => b.project_id === id);
    // Budgets in another currency are converted at today's known rate.
    const cents = budget
      ? convertCents(
          budget.amount,
          budget.currency,
          d.reporting,
          d.today,
          d.rates,
        )
      : null;
    return {
      ...actual,
      budget: cents === null ? null : cents / 100,
      use: budgetUse(
        cents === null ? null : cents / 100,
        actual.costs,
        actual.committed,
      ),
    };
  });
});
const activeMonths = computed(
  () =>
    data.value?.months.filter(
      (m) => m.revenue !== 0 || m.costs !== 0 || m.cashFlow !== 0,
    ) || [],
);
// The four numbers a Director asks for first.
const metric = (key: string) =>
  data.value?.metrics.find((m) => m.key === key)?.value ?? null;
const revenue = computed(() => metric("revenue"));
const profit = computed(() => metric("operating_profit"));
const costs = computed(() =>
  revenue.value === null || profit.value === null
    ? null
    : Math.round((revenue.value - profit.value) * 100) / 100,
);
const runway = computed(() => metric("runway"));
const tiles = computed(() => [
  {
    label: "Hynë",
    value: money(revenue.value),
    hint: `Të ardhurat ${data.value?.year}`,
    icon: "i-lucide-arrow-down-left",
    tone: "bg-success/10 text-success",
  },
  {
    label: "Dolën",
    value: money(costs.value),
    hint: `Kostot ${data.value?.year}`,
    icon: "i-lucide-arrow-up-right",
    tone: "bg-warning/10 text-warning",
  },
  {
    label: (profit.value ?? 0) < 0 ? "Humbja" : "Fitimi",
    value: money(profit.value),
    hint: "Hyrjet minus kostot",
    icon:
      (profit.value ?? 0) < 0
        ? "i-lucide-trending-down"
        : "i-lucide-trending-up",
    tone:
      (profit.value ?? 0) < 0
        ? "bg-error/10 text-error"
        : "bg-success/10 text-success",
  },
  {
    label: "Paraja mjafton për",
    value: runway.value === null ? "e panjohur" : `${runway.value} muaj`,
    hint:
      data.value?.cash === null || data.value?.cash === undefined
        ? "Vendos gjendjen e llogarisë te Të dhënat bazë"
        : `Në llogari: ${money(data.value.cash)}`,
    icon: "i-lucide-hourglass",
    tone: "bg-primary/10 text-primary",
  },
]);

const TABS = [
  { value: "overview", label: "Përmbledhje", icon: "i-lucide-chart-column" },
  { value: "entries", label: "Transaksionet", icon: "i-lucide-list" },
  { value: "metrics", label: "Treguesit", icon: "i-lucide-gauge" },
];
const tab = ref("overview");
const budgetWidth = (share: number | null) =>
  `${Math.min(100, Math.round((share ?? 0) * 100))}%`;

const stageColor: Record<
  Stage,
  "neutral" | "warning" | "primary" | "success" | "error"
> = {
  planned: "neutral",
  committed: "warning",
  accrued: "primary",
  invoiced: "primary",
  paid: "success",
  void: "error",
};
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Financat"
      description="Sa hyn, sa del dhe sa na mbetet. E sheh vetëm Drejtori."
      icon="i-lucide-wallet"
    >
      <USelect v-model="year" :items="years" class="w-28" aria-label="Viti" />
      <UButton
        to="/finance/simulation"
        variant="outline"
        icon="i-lucide-line-chart"
        label="Simulimi"
      />
      <UButton
        variant="outline"
        icon="i-lucide-settings-2"
        label="Të dhënat bazë"
        :disabled="!data"
        @click="settingsOpen = true"
      />
      <UButton
        icon="i-lucide-plus"
        label="Shto hyrje / kosto"
        :disabled="!data"
        @click="openEntry(null)"
      />
    </HrPageHeader>

    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <UAlert
        v-if="data.missingRates"
        color="warning"
        variant="subtle"
        title="Mungon kursi i këmbimit"
        :description="`${data.missingRates} transaksione nuk mund të konvertohen në ${data.reporting}. Shifrat shfaqen si të panjohura derisa të shtosh kursin te Të dhënat bazë.`"
      />

      <dl class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <div
          v-for="t in tiles"
          :key="t.label"
          class="rounded-2xl border border-default bg-default p-5"
        >
          <dt class="flex items-center gap-3 text-sm text-muted">
            <span
              class="grid size-9 place-items-center rounded-xl"
              :class="t.tone"
            >
              <UIcon :name="t.icon" class="size-5" />
            </span>
            {{ t.label }}
          </dt>
          <dd class="mt-3 text-2xl font-bold tracking-tight text-highlighted">
            {{ t.value }}
          </dd>
          <dd class="mt-1 text-xs text-muted">{{ t.hint }}</dd>
        </div>
      </dl>

      <UTabs v-model="tab" :items="TABS" :content="false" variant="link" />

      <div v-show="tab === 'overview'" class="space-y-5">
        <section class="rounded-2xl border border-default bg-default p-5">
          <h2 class="mb-4 font-semibold text-highlighted">
            Muaj pas muaji, {{ data.year }}
          </h2>
          <p v-if="!activeMonths.length" class="text-sm text-muted">
            Ende pa të dhëna për këtë vit.
          </p>
          <template v-else>
            <FinanceMonthlyChart
              :months="activeMonths"
              :currency="data.reporting"
            />
            <details class="mt-4 text-sm">
              <summary class="cursor-pointer text-muted">
                Shiko si tabelë
              </summary>
              <div class="mt-3 overflow-x-auto">
                <table class="w-full min-w-[34rem]">
                  <thead>
                    <tr
                      class="border-b border-default text-left text-xs text-muted"
                    >
                      <th scope="col" class="py-2">Muaji</th>
                      <th scope="col" class="py-2 text-right">Të ardhura</th>
                      <th scope="col" class="py-2 text-right">Kosto</th>
                      <th scope="col" class="py-2 text-right">Fitimi</th>
                      <th scope="col" class="py-2 text-right">
                        Rrjedha e parasë
                      </th>
                    </tr>
                  </thead>
                  <tbody class="tabular-nums">
                    <tr
                      v-for="m in activeMonths"
                      :key="m.month"
                      class="border-b border-default last:border-0"
                    >
                      <th scope="row" class="py-2 text-left font-normal">
                        {{ periodLabel(m.month) }}
                      </th>
                      <td class="py-2 text-right">{{ money(m.revenue) }}</td>
                      <td class="py-2 text-right">{{ money(m.costs) }}</td>
                      <td class="py-2 text-right">{{ money(m.profit) }}</td>
                      <td class="py-2 text-right">{{ money(m.cashFlow) }}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </details>
          </template>
        </section>

        <section class="space-y-3">
          <h2 class="font-semibold text-highlighted">Sipas projekteve</h2>
          <p v-if="!projectRows.length" class="text-sm text-muted">
            Ende pa të dhëna për këtë vit.
          </p>
          <ul v-else class="grid gap-4 md:grid-cols-2">
            <li
              v-for="p in projectRows"
              :key="p.projectId || 'company'"
              class="space-y-4 rounded-2xl border border-default bg-default p-5"
            >
              <div class="flex items-start justify-between gap-3">
                <h3 class="min-w-0 font-semibold text-highlighted">
                  {{ projectName(p.projectId) }}
                </h3>
                <span class="shrink-0 text-right">
                  <span class="block text-xs text-muted">{{
                    (p.profit ?? 0) < 0 ? "Humbja" : "Fitimi"
                  }}</span>
                  <strong
                    :class="(p.profit ?? 0) < 0 ? 'text-error' : 'text-success'"
                    >{{ money(p.profit) }}</strong
                  >
                </span>
              </div>
              <dl class="grid grid-cols-2 gap-3 text-sm">
                <div>
                  <dt class="text-xs text-muted">Hynë</dt>
                  <dd class="text-highlighted">{{ money(p.revenue) }}</dd>
                </div>
                <div>
                  <dt class="text-xs text-muted">Dolën</dt>
                  <dd class="text-highlighted">{{ money(p.costs) }}</dd>
                </div>
              </dl>
              <div v-if="p.use" class="space-y-1.5">
                <div class="flex justify-between text-xs">
                  <span class="text-muted">Buxheti {{ money(p.budget) }}</span>
                  <span :class="p.use.left < 0 ? 'text-error' : 'text-muted'">
                    {{
                      p.use.share === null
                        ? "—"
                        : `${Math.round(p.use.share * 100)}% e përdorur`
                    }}
                  </span>
                </div>
                <div class="h-2 overflow-hidden rounded-full bg-elevated">
                  <div
                    class="h-full rounded-full"
                    :class="p.use.left < 0 ? 'bg-error' : 'bg-primary'"
                    :style="{ width: budgetWidth(p.use.share) }"
                  />
                </div>
              </div>
              <p v-else class="text-xs text-muted">Pa buxhet të vendosur.</p>
              <p v-if="p.committed" class="text-xs text-muted">
                Edhe {{ money(p.committed) }} janë premtuar për t'u paguar.
              </p>
            </li>
          </ul>
        </section>
      </div>

      <div v-show="tab === 'entries'">
        <UCard class="hr-card">
          <template #header>
            <div class="flex flex-wrap items-center justify-between gap-2">
              <h2 class="font-semibold text-highlighted">Transaksionet</h2>
              <USelect
                v-model="stageFilter"
                :items="stageOptions"
                class="w-48"
                aria-label="Faza"
              />
            </div>
          </template>
          <p v-if="!entries.length" class="text-sm text-muted">
            Ende pa transaksione.
          </p>
          <ul v-else class="divide-y divide-default">
            <li
              v-for="e in pageRows"
              :key="e.id"
              class="flex flex-wrap items-center gap-3 py-3 text-sm"
            >
              <span class="min-w-0 flex-1">
                <span class="font-medium text-highlighted">{{
                  e.description
                }}</span>
                <span class="block text-xs text-muted">
                  {{ formatDateSq(e.entry_date) }} ·
                  {{ CATEGORY_LABELS[e.category] }} ·
                  {{
                    e.allocations.length
                      ? "E ndarë mes projekteve"
                      : projectName(e.project_id)
                  }}
                  <template v-if="e.counterparty">
                    · {{ e.counterparty }}</template
                  >
                  <template v-if="e.invoice_number">
                    · {{ e.invoice_number }}</template
                  >
                </span>
              </span>
              <span
                v-if="e.stage === 'invoiced' && e.payments?.length"
                class="text-xs text-muted"
              >
                paguar {{ formatMoney(paidSoFar(e), e.currency) }}, mbetur
                {{ formatMoney(e.amount - paidSoFar(e), e.currency) }}
              </span>
              <strong
                :class="e.kind === 'revenue' ? 'text-success' : 'text-default'"
              >
                {{ e.kind === "revenue" ? "+" : "−"
                }}{{ formatMoney(e.amount, e.currency) }}
              </strong>
              <UBadge :color="stageColor[e.stage]" variant="subtle">{{
                STAGES[e.stage]
              }}</UBadge>
              <span v-if="e.stage !== 'void'" class="flex gap-1">
                <UButton
                  v-if="e.stage === 'invoiced' || e.payments?.length"
                  size="xs"
                  icon="i-lucide-coins"
                  label="Pagesat"
                  @click="openPayments(e)"
                />
                <UButton
                  size="xs"
                  variant="outline"
                  label="Ndrysho gjendjen"
                  @click="openStage(e)"
                />
                <UButton
                  size="xs"
                  variant="ghost"
                  color="neutral"
                  icon="i-lucide-pencil"
                  aria-label="Edito"
                  @click="openEntry(e)"
                />
              </span>
            </li>
          </ul>
          <HrTableFooter
            v-if="entries.length"
            v-model:page="page"
            :total="entries.length"
            :printing="false"
          />
        </UCard>
      </div>

      <div v-show="tab === 'metrics'">
        <ul class="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          <li
            v-for="m in data.metrics"
            :key="m.key"
            class="rounded-2xl border border-default bg-default p-5"
          >
            <p class="text-sm text-muted">{{ m.label }}</p>
            <p
              class="mt-1 text-xl font-semibold"
              :class="m.value === null ? 'text-muted' : 'text-highlighted'"
            >
              {{ show(m) }}
            </p>
            <p v-if="m.missing" class="mt-1 text-xs text-muted">
              {{ m.missing }}
            </p>
            <details class="mt-2 text-xs text-muted">
              <summary class="cursor-pointer">Si llogaritet</summary>
              <p class="mt-1">{{ m.formula }}</p>
            </details>
          </li>
        </ul>
      </div>

      <FinanceEntryModal
        v-model:open="entryOpen"
        :data="data"
        :entry="editing"
        @saved="saved('Transaksioni u ruajt.')"
      />
      <FinancePaymentsModal
        v-model:open="paymentsOpen"
        :entry="editing"
        :today="data.today"
        @saved="paymentSaved"
      />
      <FinanceStageModal
        v-model:open="stageOpen"
        :entry="editing"
        :today="data.today"
        @saved="saved('Faza u përditësua.')"
      />
      <FinanceSettingsModal
        v-model:open="settingsOpen"
        :data="data"
        @saved="saved"
      />
    </template>
  </section>
</template>
