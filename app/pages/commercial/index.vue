<script setup lang="ts">
import {
  CHANNELS,
  LEAD_STAGES,
  type LeadStage,
  type SalesMetric,
} from "~~/shared/utils/commercial";
import { formatMoney } from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import type { CommercialData, Lead } from "~/types/commercial";

definePageMeta({ middleware: ["auth"] });

const data = ref<CommercialData | null>(null);
const loading = ref(true);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/commercial")) as unknown as CommercialData;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Shitjet nuk u ngarkuan.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);
async function saved(message: string) {
  successMessage.value = "";
  await load();
  if (!errorMessage.value) successMessage.value = message;
}

type Tab = "pipeline" | "customers" | "campaigns";
const tab = ref<Tab>("pipeline");
const tabs = computed(() => [
  { key: "pipeline" as const, label: "Pipeline" },
  ...(data.value?.canManage
    ? [
        { key: "customers" as const, label: "Klientët" },
        { key: "campaigns" as const, label: "Fushatat" },
      ]
    : []),
]);

const leadOpen = ref(false);
const setupOpen = ref(false);
const selected = ref<Lead | null>(null);
function openLead(lead: Lead | null) {
  selected.value = lead;
  leadOpen.value = true;
}

const columns = computed(() =>
  (Object.entries(LEAD_STAGES) as [LeadStage, string][]).map(
    ([stage, label]) => ({
      stage,
      label,
      leads: (data.value?.leads || []).filter((l) => l.stage === stage),
    }),
  ),
);
const dragged = ref<Lead | null>(null);
const over = ref<LeadStage | null>(null);
async function drop(stage: LeadStage) {
  const lead = dragged.value;
  dragged.value = null;
  over.value = null;
  if (!lead || lead.stage === stage) return;
  // Winning and losing are decisions: confirm them in the lead window.
  if (stage === "won" || stage === "lost") {
    openLead(lead);
    return;
  }
  errorMessage.value = "";
  try {
    await $fetch(`/api/commercial/leads/${lead.id}/stage`, {
      method: "PATCH",
      body: { stage, revision: lead.revision },
    });
    await saved(`"${lead.name}" kaloi te ${LEAD_STAGES[stage]}.`);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u lëviz.");
  }
}

const show = (m: SalesMetric) => {
  if (m.value === null) return "e panjohur";
  if (m.unit === "money")
    return formatMoney(m.value, data.value?.reporting || "EUR");
  if (m.unit === "percent") return `${Math.round(m.value * 1000) / 10}%`;
  if (m.unit === "ratio") return `${m.value}×`;
  if (m.unit === "months") return `${m.value} muaj`;
  return String(m.value);
};
const projectName = (id: string | null) =>
  data.value?.projects.find((p) => p.id === id)?.name;
const marketName = (id: string | null) =>
  data.value?.markets.find((m) => m.id === id)?.name;
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Shitjet"
      :description="
        data?.canManage === false
          ? 'Kontaktet që të janë caktuar.'
          : 'Nga interesimi i parë deri te klienti që paguan.'
      "
      icon="i-lucide-handshake"
    >
      <template v-if="data?.canManage">
        <UButton
          variant="outline"
          icon="i-lucide-settings-2"
          label="Tregje dhe fushata"
          @click="setupOpen = true"
        />
        <UButton
          icon="i-lucide-plus"
          label="Kontakt i ri"
          @click="openLead(null)"
        />
      </template>
    </HrPageHeader>

    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <dl
        v-if="data.metrics.length"
        class="grid grid-cols-2 gap-3 lg:grid-cols-6"
      >
        <div
          v-for="m in data.metrics"
          :key="m.key"
          class="rounded-xl border border-default bg-default p-3"
          :title="m.formula"
        >
          <dt class="text-xs text-muted">{{ m.label }}</dt>
          <dd
            class="mt-1 text-lg font-semibold"
            :class="m.value === null ? 'text-muted' : 'text-highlighted'"
          >
            {{ show(m) }}
          </dd>
          <dd v-if="m.missing" class="text-xs text-muted">{{ m.missing }}</dd>
        </div>
      </dl>

      <div class="flex flex-wrap items-center justify-between gap-3">
        <div
          class="flex gap-1 rounded-lg bg-elevated p-1"
          role="group"
          aria-label="Pamja"
        >
          <button
            v-for="t in tabs"
            :key="t.key"
            type="button"
            class="rounded-md px-3 py-1.5 text-sm font-medium"
            :class="
              tab === t.key
                ? 'bg-default text-highlighted shadow-sm'
                : 'text-muted hover:text-default'
            "
            :aria-pressed="tab === t.key"
            @click="tab = t.key"
          >
            {{ t.label }}
          </button>
        </div>
        <p class="text-sm text-muted">
          {{ data.pipeline.open }} të hapura
          <template v-if="data.pipeline.winRate !== null">
            · fitohen {{ Math.round(data.pipeline.winRate * 100) }}%
          </template>
        </p>
      </div>

      <template v-if="tab === 'pipeline'">
        <UCard v-if="!data.leads.length" class="hr-card">
          <HrEmptyState
            icon="i-lucide-handshake"
            title="Ende pa kontakte"
            :description="
              data.canManage
                ? 'Shto kontaktin e parë me butonin lart.'
                : 'Kontaktet që të caktohen shfaqen këtu.'
            "
          />
        </UCard>
        <div
          v-else
          class="grid auto-cols-[minmax(11rem,1fr)] grid-flow-col gap-3 overflow-x-auto pb-2"
        >
          <section
            v-for="column in columns"
            :key="column.stage"
            class="flex min-h-48 flex-col rounded-lg border border-transparent bg-elevated/50 p-2"
            :class="{ 'border-primary! bg-primary/10': over === column.stage }"
            :aria-label="column.label"
            @dragover.prevent="over = column.stage"
            @dragleave.self="over = null"
            @drop.prevent="drop(column.stage)"
          >
            <h2 class="mb-2 flex justify-between px-1 text-xs font-semibold">
              <span>{{ column.label }}</span>
              <span class="text-muted">{{ column.leads.length }}</span>
            </h2>
            <ul class="space-y-2">
              <li v-for="l in column.leads" :key="l.id">
                <div
                  class="space-y-1 rounded-md border border-default bg-default p-3 text-sm"
                  :class="
                    l.stage === 'won'
                      ? ''
                      : 'cursor-grab active:cursor-grabbing'
                  "
                  :draggable="l.stage !== 'won'"
                  @dragstart="
                    dragged = l;
                    $event.dataTransfer?.setData('text/plain', l.id);
                  "
                  @dragend="
                    dragged = null;
                    over = null;
                  "
                >
                  <div class="flex items-start justify-between gap-2">
                    <p class="min-w-0 font-medium text-highlighted">
                      {{ l.name }}
                    </p>
                    <UButton
                      class="-mr-1.5 -mt-1.5 shrink-0"
                      size="xs"
                      color="neutral"
                      variant="ghost"
                      icon="i-lucide-arrow-up-right"
                      :aria-label="`Hap detajet: ${l.name}`"
                      title="Hap detajet"
                      draggable="false"
                      @click="openLead(l)"
                    />
                  </div>
                  <p class="text-xs text-muted">
                    {{
                      [projectName(l.project_id), marketName(l.market_id)]
                        .filter(Boolean)
                        .join(" · ")
                    }}
                  </p>
                  <p v-if="l.value_monthly !== null" class="text-xs">
                    {{ formatMoney(l.value_monthly, l.currency) }}/muaj
                  </p>
                  <p
                    v-if="
                      l.next_step && l.stage !== 'won' && l.stage !== 'lost'
                    "
                    class="text-xs"
                    :class="
                      l.next_step_on && l.next_step_on < data.today
                        ? 'text-error'
                        : 'text-muted'
                    "
                  >
                    {{ l.next_step }}
                    <template v-if="l.next_step_on">
                      · {{ formatDateSq(l.next_step_on) }}</template
                    >
                  </p>
                  <p v-if="l.owner_id" class="text-xs text-muted">
                    {{ data.people[l.owner_id] }}
                  </p>
                </div>
              </li>
            </ul>
          </section>
        </div>
      </template>

      <CommercialCustomers
        v-else-if="tab === 'customers'"
        :data="data"
        @saved="saved"
      />

      <UCard v-else class="hr-card" :ui="{ body: 'p-0 sm:p-0' }">
        <p v-if="!data.campaigns.length" class="p-4 text-sm text-muted">
          Ende pa fushata.
        </p>
        <div v-else class="overflow-x-auto">
          <table class="w-full min-w-[40rem] text-sm">
            <thead>
              <tr class="border-b border-default text-left text-xs text-muted">
                <th scope="col" class="p-3">Fushata</th>
                <th scope="col" class="p-3 text-right">Shpenzimi</th>
                <th scope="col" class="p-3 text-right">Kontakte</th>
                <th scope="col" class="p-3 text-right">Klientë</th>
                <th scope="col" class="p-3 text-right">Kosto për klient</th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="c in data.campaigns"
                :key="c.id"
                class="border-b border-default last:border-0"
              >
                <th scope="row" class="p-3 text-left font-medium">
                  {{ c.name }}
                  <span class="block text-xs font-normal text-muted">
                    {{ CHANNELS[c.channel] }} ·
                    {{ formatDateSq(c.starts_on) }}
                  </span>
                </th>
                <td class="p-3 text-right">
                  {{ formatMoney(c.spend, c.currency) }}
                </td>
                <td class="p-3 text-right">{{ c.leads }}</td>
                <td class="p-3 text-right">{{ c.customers }}</td>
                <td class="p-3 text-right">
                  {{ formatMoney(c.costPerCustomer, c.currency) }}
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </UCard>

      <CommercialLeadModal
        v-model:open="leadOpen"
        :data="data"
        :lead="selected"
        @saved="saved"
      />
      <CommercialSetupModal
        v-if="data.canManage"
        v-model:open="setupOpen"
        :data="data"
        @saved="saved"
      />
    </template>
  </section>
</template>
