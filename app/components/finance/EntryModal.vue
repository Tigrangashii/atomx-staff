<script setup lang="ts">
import {
  COST_CATEGORIES,
  CURRENCIES,
  type Currency,
  REVENUE_CATEGORIES,
  STAGES,
} from "~~/shared/utils/finance";
import type { FinanceData, FinanceEntry } from "~/types/finance";

const props = defineProps<{
  data: FinanceData;
  entry: FinanceEntry | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  kind: "cost" as "cost" | "revenue",
  category: "software",
  stage: "accrued",
  amount: undefined as number | undefined,
  currency: "EUR" as Currency,
  entryDate: "",
  dueDate: "",
  paidOn: "",
  projectId: NONE,
  description: "",
  counterparty: "",
  invoiceNumber: "",
  allocations: [] as { projectId: string; percent: number | undefined }[],
  reason: "",
});
const saving = ref(false);
const errorMessage = ref("");
const options = (record: Record<string, string>) =>
  Object.entries(record).map(([value, label]) => ({ value, label }));
const categories = computed(() =>
  options(form.kind === "cost" ? COST_CATEGORIES : REVENUE_CATEGORIES),
);
const stages = options(STAGES).filter((s) => s.value !== "void");
const currencies = CURRENCIES.map((c) => ({ value: c, label: c }));
const projectOptions = computed(() =>
  props.data.projects.map((p) => ({ value: p.id, label: p.name })),
);
const singleProject = computed(() => [
  { value: NONE, label: "Kompania (pa projekt)" },
  ...projectOptions.value,
]);
const needsReason = computed(() =>
  ["invoiced", "paid"].includes(props.entry?.stage || ""),
);
const shared = computed(() => form.kind === "cost" && form.projectId === NONE);

watch(
  () => form.kind,
  () => {
    if (!categories.value.some((c) => c.value === form.category))
      form.category = categories.value[0]!.value;
  },
);
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const e = props.entry;
  Object.assign(form, {
    kind: e?.kind || "cost",
    category: e?.category || "software",
    stage: e?.stage || "accrued",
    amount: e?.amount,
    currency: e?.currency || props.data.reporting,
    entryDate: e?.entry_date || props.data.today,
    dueDate: e?.due_date || "",
    paidOn: e?.paid_on || props.data.today,
    projectId: e?.project_id || NONE,
    description: e?.description || "",
    counterparty: e?.counterparty || "",
    invoiceNumber: e?.invoice_number || "",
    allocations: (e?.allocations || []).map((a) => ({
      projectId: a.project_id,
      percent: a.percent,
    })),
    reason: "",
  });
});

async function save() {
  if (typeof form.amount !== "number") {
    errorMessage.value = "Vendos shumën.";
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  const base = "/api/finance/entries";
  try {
    await $fetch(props.entry ? `${base}/${props.entry.id}` : base, {
      method: props.entry ? "PATCH" : "POST",
      body: {
        ...form,
        stage: props.entry ? undefined : form.stage,
        paidOn: form.stage === "paid" ? form.paidOn : null,
        projectId: form.projectId === NONE ? null : form.projectId,
        allocations: shared.value
          ? form.allocations.filter((a) => a.projectId)
          : [],
        revision: props.entry?.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Transaksioni nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="entry ? 'Edito transaksionin' : 'Transaksion i ri'"
    description="Një transaksion regjistrohet një herë dhe pastaj kalon nëpër faza."
    :ui="{ content: 'sm:max-w-2xl' }"
  >
    <template #body>
      <form class="space-y-4" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField label="Lloji">
            <USelect
              v-model="form.kind"
              :items="[
                { value: 'cost', label: 'Kosto' },
                { value: 'revenue', label: 'Të ardhura' },
              ]"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Kategoria">
            <USelect
              v-model="form.category"
              :items="categories"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Shuma" required>
            <UInput
              v-model.number="form.amount"
              type="number"
              min="0.01"
              step="0.01"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Monedha">
            <USelect
              v-model="form.currency"
              :items="currencies"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Data e transaksionit" required>
            <UInput v-model="form.entryDate" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Afati i pagesës">
            <UInput v-model="form.dueDate" type="date" class="w-full" />
          </UFormField>
          <UFormField v-if="!entry" label="Faza">
            <USelect v-model="form.stage" :items="stages" class="w-full" />
          </UFormField>
          <UFormField v-if="!entry && form.stage === 'paid'" label="Paguar më">
            <UInput v-model="form.paidOn" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Projekti" class="sm:col-span-2">
            <USelect
              v-model="form.projectId"
              :items="singleProject"
              class="w-full"
            />
          </UFormField>
        </div>
        <UFormField label="Përshkrimi" required>
          <UInput v-model="form.description" class="w-full" :maxlength="500" />
        </UFormField>
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField :label="form.kind === 'cost' ? 'Furnitori' : 'Klienti'">
            <UInput
              v-model="form.counterparty"
              class="w-full"
              :maxlength="200"
            />
          </UFormField>
          <UFormField label="Numri i faturës">
            <UInput
              v-model="form.invoiceNumber"
              class="w-full"
              :maxlength="80"
            />
          </UFormField>
        </div>
        <fieldset v-if="shared" class="space-y-2">
          <legend class="text-sm font-medium">
            Ndaje mes projekteve (opsionale)
          </legend>
          <div v-for="(a, i) in form.allocations" :key="i" class="flex gap-2">
            <USelect
              v-model="a.projectId"
              :items="projectOptions"
              placeholder="Projekti"
              class="flex-1"
              aria-label="Projekti"
            />
            <UInput
              v-model.number="a.percent"
              type="number"
              min="0.01"
              max="100"
              step="0.01"
              class="w-28"
              aria-label="Përqindja"
              placeholder="%"
            />
            <UButton
              type="button"
              variant="ghost"
              color="error"
              icon="i-lucide-x"
              aria-label="Hiq ndarjen"
              @click="form.allocations.splice(i, 1)"
            />
          </div>
          <UButton
            type="button"
            size="xs"
            variant="outline"
            label="Shto projekt"
            :disabled="!projectOptions.length"
            @click="
              form.allocations.push({ projectId: '', percent: undefined })
            "
          />
          <p class="text-xs text-muted">Pjesa e pandarë mbetet te kompania.</p>
        </fieldset>
        <UFormField
          v-if="needsReason"
          label="Arsyeja e ndryshimit"
          help="Duhet kur ndryshon shumën, monedhën ose datën e një fature."
        >
          <UInput v-model="form.reason" class="w-full" :maxlength="1000" />
        </UFormField>
        <div class="flex justify-end gap-3">
          <UButton
            color="neutral"
            variant="ghost"
            label="Anulo"
            type="button"
            @click="open = false"
          />
          <UButton type="submit" label="Ruaj" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
