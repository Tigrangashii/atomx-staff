<script setup lang="ts">
import type { ContractSummary } from "~~/shared/utils/contract";
import { formatMoney, STAGES, type Currency } from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";

export type ContractData = {
  visible: boolean;
  today: string;
  contract: {
    client_name: string;
    contract_value: number;
    currency: Currency;
    signed_on: string | null;
    scope: string | null;
    estimated_hours: number | null;
    estimated_cost: number | null;
    warranty_until: string | null;
    maintenance_terms: string | null;
    revision: number;
  } | null;
  changes: {
    id: string;
    title: string;
    description: string | null;
    amount: number;
    extra_hours: number | null;
    status: "proposed" | "approved" | "rejected";
    client_approver: string | null;
    decided_on: string | null;
    decision_note: string | null;
    revision: number;
  }[];
  invoices: {
    id: string;
    description: string;
    invoice_number: string | null;
    stage: keyof typeof STAGES;
    amount: number;
    currency: Currency;
    entry_date: string;
    paid_on: string | null;
  }[];
  summary: ContractSummary | null;
};

const props = defineProps<{ projectId: string }>();
const data = ref<ContractData | null>(null);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const contractOpen = ref(false);
const changeOpen = ref(false);
const deciding = ref<ContractData["changes"][number] | null>(null);

async function load() {
  errorMessage.value = "";
  try {
    data.value = (await $fetch(
      `/api/projects/${props.projectId}/contract`,
    )) as unknown as ContractData;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Kontrata nuk u ngarkua.");
  }
}
onMounted(load);
async function saved(message: string) {
  successMessage.value = "";
  await load();
  successMessage.value = message;
}
function openChange(change: ContractData["changes"][number] | null) {
  deciding.value = change;
  changeOpen.value = true;
}

const money = (v: number | null) =>
  formatMoney(v, data.value?.contract?.currency || "EUR");
const hours = (v: number | null) => (v === null ? "e panjohur" : `${v} h`);
const figures = computed(() => {
  const s = data.value?.summary;
  if (!s) return [];
  return [
    {
      label: "Kontraktuar",
      value: money(s.contracted),
      hint: s.approvedChanges
        ? `përfshin ${money(s.approvedChanges)} ndryshime`
        : "vlera e kontratës",
    },
    {
      label: "Faturuar",
      value: money(s.invoiced),
      hint: `për t'u faturuar: ${money(s.toInvoice)}`,
    },
    {
      label: "Arkëtuar",
      value: money(s.collected),
      hint: `pa u paguar: ${money(s.outstanding)}`,
    },
    {
      label: "Fitimi deri tani",
      value: money(s.profitToDate),
      hint: `kosto reale: ${money(s.actualCosts)}`,
    },
  ];
});
const overHours = computed(() => {
  const s = data.value?.summary;
  return (
    s?.estimatedHours != null &&
    s.actualHours != null &&
    s.actualHours > s.estimatedHours
  );
});
const statusLabel = {
  proposed: "Pret klientin",
  approved: "Aprovuar",
  rejected: "Refuzuar",
};
const statusColor = {
  proposed: "warning",
  approved: "success",
  rejected: "neutral",
} as const;
</script>

<template>
  <UCard v-if="data?.visible" class="hr-card">
    <template #header>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 class="font-semibold text-highlighted">Kontrata dhe pagesat</h2>
          <p class="text-xs text-muted">E sheh vetëm Drejtori.</p>
        </div>
        <UButton
          size="sm"
          :variant="data.contract ? 'outline' : 'solid'"
          icon="i-lucide-file-signature"
          :label="data.contract ? 'Edito kontratën' : 'Regjistro kontratën'"
          @click="contractOpen = true"
        />
      </div>
    </template>

    <p v-if="!data.contract" class="text-sm text-muted">
      Ende pa kontratë. Regjistroje për të parë sa është faturuar, sa është
      paguar dhe sa fiton projekti.
    </p>
    <div v-else class="space-y-5 text-sm">
      <p class="text-highlighted">
        <strong>{{ data.contract.client_name }}</strong>
        <span class="text-muted">
          · nënshkruar {{ formatDateSq(data.contract.signed_on) }} · garancia
          deri {{ formatDateSq(data.contract.warranty_until) }}
        </span>
        <UBadge
          v-if="
            data.contract.warranty_until &&
            data.contract.warranty_until < data.today
          "
          class="ml-2"
          color="neutral"
          variant="subtle"
          >Garancia ka skaduar</UBadge
        >
      </p>

      <dl class="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div
          v-for="f in figures"
          :key="f.label"
          class="rounded-lg border border-default p-3"
        >
          <dt class="text-xs text-muted">{{ f.label }}</dt>
          <dd class="mt-1 text-lg font-semibold text-highlighted">
            {{ f.value }}
          </dd>
          <dd class="text-xs text-muted">{{ f.hint }}</dd>
        </div>
      </dl>
      <p v-if="data.summary?.missingRates" class="text-warning">
        Mungon kursi i këmbimit për {{ data.summary.missingRates }} regjistrime.
        Shtoje te Financat.
      </p>
      <p>
        Orët: {{ hours(data.summary!.actualHours) }} reale nga
        {{ hours(data.summary!.estimatedHours) }} të vlerësuara
        <UBadge v-if="overHours" class="ml-1" color="error" variant="subtle"
          >Mbi vlerësimin</UBadge
        >
        · Fitimi i pritur: {{ money(data.summary!.expectedProfit) }}
      </p>

      <details v-if="data.contract.scope || data.contract.maintenance_terms">
        <summary class="cursor-pointer text-muted">
          Fushëveprimi dhe mirëmbajtja
        </summary>
        <p class="mt-2 whitespace-pre-wrap">{{ data.contract.scope }}</p>
        <p class="mt-2 whitespace-pre-wrap">
          {{ data.contract.maintenance_terms }}
        </p>
      </details>

      <section class="space-y-2">
        <div class="flex items-center justify-between gap-2">
          <h3 class="font-semibold text-highlighted">Kërkesat për ndryshim</h3>
          <UButton
            size="xs"
            variant="outline"
            icon="i-lucide-plus"
            label="Kërkesë e re"
            @click="openChange(null)"
          />
        </div>
        <p v-if="!data.changes.length" class="text-muted">Asnjë kërkesë.</p>
        <ul v-else class="divide-y divide-default">
          <li
            v-for="c in data.changes"
            :key="c.id"
            class="flex flex-wrap items-center gap-2 py-2"
          >
            <div class="min-w-0 flex-1">
              <p class="text-highlighted">{{ c.title }}</p>
              <p class="text-xs text-muted">
                {{ money(c.amount)
                }}<span v-if="c.extra_hours"> · {{ c.extra_hours }} h</span>
                <span v-if="c.status === 'approved'">
                  · aprovoi {{ c.client_approver }},
                  {{ formatDateSq(c.decided_on) }}</span
                >
                <span v-else-if="c.decision_note">
                  · {{ c.decision_note }}</span
                >
              </p>
            </div>
            <UBadge variant="subtle" :color="statusColor[c.status]">{{
              statusLabel[c.status]
            }}</UBadge>
            <UButton
              v-if="c.status === 'proposed'"
              size="xs"
              label="Përgjigjja e klientit"
              @click="openChange(c)"
            />
          </li>
        </ul>
      </section>

      <section class="space-y-2">
        <div class="flex items-center justify-between gap-2">
          <h3 class="font-semibold text-highlighted">Faturat</h3>
          <UButton
            size="xs"
            variant="outline"
            icon="i-lucide-wallet"
            label="Menaxho te Financat"
            to="/finance"
          />
        </div>
        <p v-if="!data.invoices.length" class="text-muted">
          Asnjë e ardhur e regjistruar për këtë projekt.
        </p>
        <ul v-else class="divide-y divide-default">
          <li
            v-for="i in data.invoices"
            :key="i.id"
            class="flex flex-wrap items-center gap-2 py-2"
          >
            <span class="min-w-0 flex-1 truncate">
              {{ i.invoice_number ? `${i.invoice_number} · ` : ""
              }}{{ i.description }}
            </span>
            <span class="text-xs text-muted">{{
              formatDateSq(i.entry_date)
            }}</span>
            <UBadge
              variant="subtle"
              :color="i.stage === 'paid' ? 'success' : 'neutral'"
              >{{ STAGES[i.stage] }}</UBadge
            >
            <strong class="text-highlighted">{{
              formatMoney(i.amount, i.currency)
            }}</strong>
          </li>
        </ul>
      </section>
    </div>

    <ProjectsContractModal
      v-model:open="contractOpen"
      :project-id="projectId"
      :contract="data.contract"
      @saved="saved('Kontrata u ruajt.')"
    />
    <ProjectsChangeModal
      v-if="data.contract"
      v-model:open="changeOpen"
      :project-id="projectId"
      :currency="data.contract.currency"
      :today="data.today"
      :change="deciding"
      @saved="saved"
    />
  </UCard>
</template>
