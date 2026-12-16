<script setup lang="ts">
import {
  CURRENCIES,
  formatMoney,
  type Currency,
} from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import {
  applyVariant,
  DEFAULT_VARIANTS,
  EMPTY_ASSUMPTIONS,
  emptyCosts,
  FIELDS,
  HORIZONS,
  parseAssumptions,
  reversePlan,
  SCENARIO_LABELS,
  sensitivity,
  simulate,
  type Assumptions,
  type ScenarioKey,
  type Variants,
} from "~~/shared/utils/simulation";

definePageMeta({ middleware: ["auth", "permissions"] });

type Saved = {
  id: string;
  name: string;
  project_id: string | null;
  currency: Currency;
  horizon: number;
  assumptions: Assumptions;
  variants: Variants;
  revision: number;
};
type Data = {
  scenarios: Saved[];
  projects: { id: string; name: string }[];
  balance: { as_of: string; amount: number; currency: string } | null;
  currency: Currency;
};

const NEW = "__new";
const NONE = "__none";
const data = ref<Data | null>(null);
const loading = ref(true);
const saving = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const selected = ref(NEW);
const form = reactive({
  name: "",
  projectId: NONE,
  currency: "EUR" as Currency,
  horizon: "24",
  assumptions: {} as Record<string, number | undefined>,
  variants: structuredClone(DEFAULT_VARIANTS) as Variants,
});

function fill(s: Saved | null) {
  const a: Assumptions = s?.assumptions || EMPTY_ASSUMPTIONS;
  Object.assign(form, {
    name: s?.name || "",
    projectId: s?.project_id || NONE,
    currency: s?.currency || data.value?.currency || "EUR",
    horizon: String(s?.horizon || 24),
    // A new scenario starts blank so nothing looks like a company figure.
    assumptions: Object.fromEntries(
      FIELDS.map((f) => [f.key, s ? (a[f.key] ?? undefined) : undefined]),
    ),
    variants: structuredClone(toRaw(s?.variants || DEFAULT_VARIANTS)),
  });
}

async function load(select?: string) {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/finance/scenarios")) as unknown as Data;
    selected.value = select || data.value.scenarios[0]?.id || NEW;
    fill(data.value.scenarios.find((s) => s.id === selected.value) || null);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Skenarët nuk u ngarkuan.");
  } finally {
    loading.value = false;
  }
}
onMounted(() => load());
function choose(id: string) {
  selected.value = id;
  fill(data.value?.scenarios.find((s) => s.id === id) || null);
}
const current = computed(
  () => data.value?.scenarios.find((s) => s.id === selected.value) || null,
);

const parsed = computed(() => parseAssumptions(form.assumptions));
const assumptions = computed(() =>
  "value" in parsed.value ? parsed.value.value : null,
);
const horizon = computed(() => Number(form.horizon));
const runs = computed(() => {
  const a = assumptions.value;
  if (!a) return null;
  return {
    conservative: simulate(
      applyVariant(a, form.variants.conservative),
      horizon.value,
    ),
    base: simulate(a, horizon.value),
    optimistic: simulate(
      applyVariant(a, form.variants.optimistic),
      horizon.value,
    ),
  };
});
const KEYS: ScenarioKey[] = ["conservative", "base", "optimistic"];
const levers = computed(() =>
  assumptions.value
    ? sensitivity(assumptions.value, horizon.value).slice(0, 5)
    : [],
);
const target = reactive({
  customers: undefined as number | undefined,
  months: 12,
});
const plan = computed(() =>
  assumptions.value && target.customers && target.months >= 1
    ? reversePlan(
        assumptions.value,
        target.customers,
        Math.min(60, Math.round(target.months)),
      )
    : null,
);
// One row per quarter keeps long horizons readable.
const rows = computed(
  () =>
    runs.value?.base.months.filter(
      (m) => horizon.value <= 12 || m.month % 3 === 0,
    ) || [],
);

const money = (v: number) =>
  formatMoney(Math.round(v * 100) / 100, form.currency);
const whole = (v: number) => Math.round(v).toLocaleString("de-CH");
const monthText = (m: number | null, never: string) =>
  m === null ? never : `muaji ${m}`;
const groups = [...new Set(FIELDS.map((f) => f.group))];

async function save() {
  if ("error" in parsed.value) {
    errorMessage.value = "";
    errorMessage.value = parsed.value.error;
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  successMessage.value = "";
  try {
    const result = (await $fetch("/api/finance/scenarios", {
      method: "POST",
      body: {
        id: current.value?.id,
        revision: current.value?.revision,
        name: form.name,
        projectId: form.projectId === NONE ? null : form.projectId,
        currency: form.currency,
        horizon: horizon.value,
        assumptions: parsed.value.value,
        variants: form.variants,
      },
    })) as { id: string };
    await load(result.id);
    successMessage.value = "Skenari u ruajt.";
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Skenari nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
async function archive() {
  if (!current.value) return;
  saving.value = true;
  try {
    await $fetch(`/api/finance/scenarios/${current.value.id}`, {
      method: "DELETE",
    });
    await load();
    successMessage.value = "Skenari u arkivua.";
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Skenari nuk u arkivua.");
  } finally {
    saving.value = false;
  }
}
const variantFields = [
  { key: "newPerMonth", label: "Klientë të rinj ×" },
  { key: "churn", label: "Largimi ×" },
  { key: "price", label: "Çmimi ×" },
  { key: "cac", label: "CAC ×" },
] as const;
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Simulimi i rritjes"
      description="Parashikim nga supozimet e tua. Këto nuk janë rezultate reale; realiteti është te Financat."
      icon="i-lucide-line-chart"
    >
      <UButton
        to="/finance"
        variant="outline"
        icon="i-lucide-arrow-left"
        label="Financat"
      />
    </HrPageHeader>

    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load()" />
      </div>
    </UCard>
    <template v-else>
      <div
        class="hr-filter-panel flex flex-wrap items-end gap-3 border border-default bg-default p-3 sm:p-4"
      >
        <UFormField label="Skenari">
          <USelect
            :model-value="selected"
            :items="[
              { value: NEW, label: '+ Skenar i ri' },
              ...data.scenarios.map((s) => ({ value: s.id, label: s.name })),
            ]"
            class="w-60"
            @update:model-value="(v) => choose(String(v))"
          />
        </UFormField>
        <UFormField label="Emri">
          <UInput v-model="form.name" class="w-60" :maxlength="120" />
        </UFormField>
        <UFormField label="Produkti">
          <USelect
            v-model="form.projectId"
            :items="[
              { value: NONE, label: 'Kompania' },
              ...data.projects.map((p) => ({ value: p.id, label: p.name })),
            ]"
            class="w-44"
          />
        </UFormField>
        <UFormField label="Monedha">
          <USelect
            v-model="form.currency"
            :items="CURRENCIES.map((c) => ({ value: c, label: c }))"
            class="w-24"
          />
        </UFormField>
        <UFormField label="Horizonti">
          <USelect
            v-model="form.horizon"
            :items="
              HORIZONS.map((h) => ({ value: String(h), label: `${h} muaj` }))
            "
            class="w-32"
          />
        </UFormField>
        <UButton
          icon="i-lucide-save"
          label="Ruaj skenarin"
          :loading="saving"
          :disabled="form.name.trim().length < 2"
          @click="save"
        />
        <UButton
          v-if="current"
          color="error"
          variant="ghost"
          label="Arkivo"
          :disabled="saving"
          @click="archive"
        />
      </div>

      <UCard class="hr-card">
        <template #header>
          <h2 class="font-semibold text-highlighted">
            Supozimet (skenari bazë)
          </h2>
        </template>
        <div class="space-y-5">
          <fieldset v-for="g in groups" :key="g">
            <legend class="mb-2 text-xs font-medium uppercase text-muted">
              {{ g }}
            </legend>
            <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              <UFormField
                v-for="f in FIELDS.filter((x) => x.group === g)"
                :key="f.key"
                :label="f.label"
                :required="f.required"
                :help="f.hint"
              >
                <UInput
                  v-model.number="form.assumptions[f.key]"
                  type="number"
                  min="0"
                  step="any"
                  class="w-full"
                />
              </UFormField>
            </div>
          </fieldset>
          <p v-if="data.balance" class="text-xs text-muted">
            Realiteti: gjendja bankare
            {{
              formatMoney(Number(data.balance.amount), data.balance.currency)
            }}
            më {{ formatDateSq(data.balance.as_of) }}.
          </p>
          <details class="text-sm">
            <summary class="cursor-pointer text-muted">
              Si ndryshojnë skenarët konservativ dhe optimist
            </summary>
            <div
              v-for="key in ['conservative', 'optimistic'] as const"
              :key="key"
              class="mt-2 flex flex-wrap items-end gap-3"
            >
              <span class="w-28 font-medium">{{ SCENARIO_LABELS[key] }}</span>
              <UFormField
                v-for="v in variantFields"
                :key="v.key"
                :label="v.label"
              >
                <UInput
                  v-model.number="form.variants[key][v.key]"
                  type="number"
                  min="0"
                  max="10"
                  step="0.05"
                  class="w-24"
                />
              </UFormField>
            </div>
          </details>
        </div>
      </UCard>

      <UCard v-if="!runs" class="hr-card">
        <HrEmptyState
          icon="i-lucide-line-chart"
          title="Plotëso supozimet"
          :description="'error' in parsed ? parsed.error : ''"
        />
      </UCard>
      <template v-else>
        <UAlert
          v-if="assumptions && emptyCosts(assumptions).length"
          color="warning"
          variant="subtle"
          title="Disa kosto janë zero"
          :description="`Rezultati del më i mirë se realiteti nëse këto mungojnë: ${emptyCosts(assumptions).join(', ')}.`"
        />

        <UCard class="hr-card" :ui="{ body: 'p-0 sm:p-0' }">
          <template #header>
            <h2 class="font-semibold text-highlighted">
              Pas {{ horizon }} muajve
            </h2>
          </template>
          <div class="overflow-x-auto">
            <table class="w-full min-w-[40rem] text-sm">
              <thead>
                <tr class="border-b border-default text-xs text-muted">
                  <th scope="col" class="p-3 text-left">Treguesi</th>
                  <th
                    v-for="k in KEYS"
                    :key="k"
                    scope="col"
                    class="p-3 text-right"
                  >
                    {{ SCENARIO_LABELS[k] }}
                  </th>
                </tr>
              </thead>
              <tbody
                class="[&_td]:p-3 [&_td]:text-right [&_th]:p-3 [&_th]:text-left [&_th]:font-normal [&_tr]:border-b [&_tr]:border-default"
              >
                <tr>
                  <th scope="row">Klientë aktivë</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ whole(runs[k].summary.customers) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Të ardhura mujore</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ money(runs[k].summary.monthlyRevenue) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">ARR</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ money(runs[k].summary.arr) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Fitimi total</th>
                  <td
                    v-for="k in KEYS"
                    :key="k"
                    :class="{ 'text-error': runs[k].summary.totalProfit < 0 }"
                  >
                    {{ money(runs[k].summary.totalProfit) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Break-even</th>
                  <td v-for="k in KEYS" :key="k">
                    {{
                      monthText(runs[k].summary.breakEvenMonth, "nuk arrihet")
                    }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Paraja mbaron</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ monthText(runs[k].summary.cashOutMonth, "nuk mbaron") }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Kapital që duhet</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ money(runs[k].summary.capitalNeeded) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Paraja në fund</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ money(runs[k].summary.endCash) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Punonjës të nevojshëm</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ whole(runs[k].summary.employees) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">Shpenzim për marketing</th>
                  <td v-for="k in KEYS" :key="k">
                    {{ money(runs[k].summary.marketing) }}
                  </td>
                </tr>
                <tr>
                  <th scope="row">I qëndrueshëm?</th>
                  <td
                    v-for="k in KEYS"
                    :key="k"
                    :class="
                      runs[k].summary.sustainable
                        ? 'text-success'
                        : 'text-error'
                    "
                  >
                    {{ runs[k].summary.sustainable ? "Po" : "Jo" }}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </UCard>

        <div class="grid gap-4 lg:grid-cols-2">
          <UCard class="hr-card">
            <template #header>
              <h2 class="font-semibold text-highlighted">
                Çfarë ndikon më shumë
              </h2>
              <p class="text-xs text-muted">
                Ndryshimi i fitimit total kur një supozim lëviz ±10%.
              </p>
            </template>
            <ol class="space-y-2 text-sm">
              <li
                v-for="l in levers"
                :key="l.key"
                class="flex justify-between gap-3"
              >
                <span>{{ l.label }}</span>
                <strong>{{ money(l.swing) }}</strong>
              </li>
            </ol>
          </UCard>

          <UCard class="hr-card">
            <template #header>
              <h2 class="font-semibold text-highlighted">
                Planifikim i kundërt
              </h2>
              <p class="text-xs text-muted">
                Çfarë duhet për të arritur një numër klientësh.
              </p>
            </template>
            <div class="flex flex-wrap gap-3">
              <UFormField label="Synimi (klientë)">
                <UInput
                  v-model.number="target.customers"
                  type="number"
                  min="1"
                  class="w-36"
                />
              </UFormField>
              <UFormField label="Brenda sa muajve">
                <UInput
                  v-model.number="target.months"
                  type="number"
                  min="1"
                  max="60"
                  class="w-32"
                />
              </UFormField>
            </div>
            <dl v-if="plan" class="mt-3 grid grid-cols-2 gap-3 text-sm">
              <div>
                <dt class="text-xs text-muted">Klientë të rinj në muaj</dt>
                <dd class="font-semibold">{{ Math.ceil(plan.newPerMonth) }}</dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Buxheti i marketingut</dt>
                <dd class="font-semibold">
                  {{ money(plan.marketingBudget) }}
                </dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Punonjës në fund</dt>
                <dd class="font-semibold">{{ whole(plan.employees) }}</dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Infrastruktura në muaj</dt>
                <dd class="font-semibold">{{ money(plan.monthlyInfra) }}</dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Kostot totale</dt>
                <dd class="font-semibold">{{ money(plan.totalCosts) }}</dd>
              </div>
              <div>
                <dt class="text-xs text-muted">Kapital që duhet</dt>
                <dd class="font-semibold">{{ money(plan.capitalNeeded) }}</dd>
              </div>
            </dl>
            <p
              v-for="p in plan?.problems || []"
              :key="p"
              class="mt-2 text-sm text-error"
            >
              {{ p }}
            </p>
          </UCard>
        </div>

        <UCard class="hr-card" :ui="{ body: 'p-0 sm:p-0' }">
          <template #header>
            <h2 class="font-semibold text-highlighted">
              Skenari bazë {{ horizon > 12 ? "(çdo tre muaj)" : "(çdo muaj)" }}
            </h2>
          </template>
          <div class="overflow-x-auto">
            <table class="w-full min-w-[40rem] text-sm">
              <thead>
                <tr class="border-b border-default text-xs text-muted">
                  <th scope="col" class="p-3 text-left">Muaji</th>
                  <th scope="col" class="p-3 text-right">Klientë</th>
                  <th scope="col" class="p-3 text-right">Të ardhura</th>
                  <th scope="col" class="p-3 text-right">Kosto</th>
                  <th scope="col" class="p-3 text-right">Fitimi</th>
                  <th scope="col" class="p-3 text-right">Paraja</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="m in rows"
                  :key="m.month"
                  class="border-b border-default last:border-0"
                >
                  <th scope="row" class="p-3 text-left font-normal">
                    {{ m.month }}
                  </th>
                  <td class="p-3 text-right">{{ whole(m.customers) }}</td>
                  <td class="p-3 text-right">{{ money(m.revenue) }}</td>
                  <td class="p-3 text-right">{{ money(m.costs) }}</td>
                  <td
                    class="p-3 text-right"
                    :class="{ 'text-error': m.profit < 0 }"
                  >
                    {{ money(m.profit) }}
                  </td>
                  <td
                    class="p-3 text-right"
                    :class="{ 'text-error': m.cash < 0 }"
                  >
                    {{ money(m.cash) }}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </UCard>
      </template>
    </template>
  </section>
</template>
