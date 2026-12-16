<script setup lang="ts">
import { CURRENCIES } from "~~/shared/utils/finance";
import {
  addDays,
  invoiceMoney,
  invoiceTotals,
  LANGUAGES,
  type InvoiceLanguage,
} from "~~/shared/utils/invoices";
import type { InvoiceRow, InvoicesData } from "~/types/invoices";

/** A draft invoice: project, client, lines, VAT. Numbering happens on issue. */
const props = defineProps<{
  data: InvoicesData;
  invoice: InvoiceRow | null;
}>();
const emit = defineEmits<{
  saved: [message: string];
  preview: [form: Record<string, unknown>];
}>();
const open = defineModel<boolean>("open", { default: false });

const blank = () => ({
  description: "",
  unit: "",
  quantity: "1",
  unitPrice: "",
});
const form = reactive({
  projectId: "",
  clientName: "",
  clientAddress: "",
  clientTaxId: "",
  clientBusinessId: "",
  clientPhone: "",
  clientContact: "",
  language: "sq" as InvoiceLanguage,
  currency: "EUR" as string,
  issueDate: "",
  supplyDate: "",
  dueDate: "",
  vatPercent: "0",
  discount: "0",
  paymentMethod: "",
  summary: "",
  notes: "",
  lines: [blank()],
});
const saving = ref(false);
const errorMessage = ref("");

const projectOptions = computed(() =>
  props.data.projects.map((p) => ({ value: p.id, label: p.name })),
);
const languageOptions = Object.entries(LANGUAGES).map(([value, label]) => ({
  value,
  label,
}));
const currencyOptions = CURRENCIES.map((c) => ({
  value: c as string,
  label: c as string,
}));
const project = computed(() =>
  props.data.projects.find((p) => p.id === form.projectId),
);

const numeric = computed(() =>
  form.lines.map((l) => ({
    quantity: Number(l.quantity) || 0,
    unit_price: Number(l.unitPrice) || 0,
  })),
);
const totals = computed(() =>
  invoiceTotals(
    numeric.value,
    Number(form.vatPercent) || 0,
    Number(form.discount) || 0,
  ),
);
const money = (v: number) => invoiceMoney(v, form.currency);
const lineTotal = (i: number) => invoiceTotals([numeric.value[i]!], 0).net;

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const i = props.invoice;
  Object.assign(form, {
    projectId: i?.project_id || "",
    clientName: i?.client_name || "",
    clientAddress: i?.client_address || "",
    clientTaxId: i?.client_tax_id || "",
    clientBusinessId: i?.client_business_id || "",
    clientPhone: i?.client_phone || "",
    clientContact: i?.client_contact || "",
    language: i?.language || "sq",
    currency: i?.currency || "EUR",
    issueDate: i?.issue_date || props.data.today,
    supplyDate: i?.supply_date || "",
    dueDate: i?.due_date || addDays(props.data.today, 30),
    vatPercent: String(i?.vat_percent ?? 0),
    discount: String(i?.discount_amount ?? 0),
    paymentMethod: i?.payment_method || "",
    summary: i?.summary || "",
    notes: i?.notes || "",
    lines: i
      ? i.lines.map((l) => ({
          description: l.description,
          unit: l.unit || "",
          quantity: String(l.quantity),
          unitPrice: String(l.unit_price),
        }))
      : [blank()],
  });
});

// A new invoice starts from the project: its client and currency, and what the
// last invoice for the same project already said about the client.
watch(
  () => form.projectId,
  (id, before) => {
    if (!open.value || props.invoice || !id || id === before) return;
    const p = props.data.projects.find((x) => x.id === id);
    const last = props.data.invoices.find(
      (x) => x.project_id === id && x.status !== "cancelled",
    );
    Object.assign(form, {
      clientName: last?.client_name || p?.clientName || "",
      clientAddress: last?.client_address || "",
      clientTaxId: last?.client_tax_id || "",
      clientBusinessId: last?.client_business_id || "",
      clientPhone: last?.client_phone || "",
      clientContact: last?.client_contact || "",
      currency: last?.currency || p?.currency || "EUR",
      language: last?.language || "sq",
      vatPercent: String(last?.vat_percent ?? 0),
    });
    if (form.lines.length === 1 && !form.lines[0]!.description)
      form.lines[0]!.description = p?.name || "";
  },
);

const canSave = computed(
  () =>
    form.projectId &&
    form.clientName.trim().length >= 2 &&
    form.dueDate >= form.issueDate &&
    Number(form.discount) >= 0 &&
    Number(form.discount) <= totals.value.subtotal &&
    form.lines.length > 0 &&
    form.lines.every(
      (l) =>
        l.description.trim().length >= 2 &&
        Number(l.quantity) > 0 &&
        l.unitPrice !== "" &&
        Number(l.unitPrice) >= 0,
    ) &&
    totals.value.total > 0,
);

async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/invoices", {
      method: "POST",
      body: {
        id: props.invoice?.id,
        revision: props.invoice?.revision,
        ...form,
        vatPercent: Number(form.vatPercent) || 0,
        discount: Number(form.discount) || 0,
        supplyDate: form.supplyDate || null,
        lines: form.lines.map((l) => ({
          description: l.description,
          unit: l.unit,
          quantity: Number(l.quantity),
          unitPrice: Number(l.unitPrice),
        })),
      },
    });
    open.value = false;
    emit("saved", "Drafti u ruajt. Kur të jetë gati, kliko Lësho.");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Drafti nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="invoice ? 'Edito draftin' : 'Faturë e re'"
    description="Drafti nuk ka numër. Numri jepet kur e lëshon."
    :ui="{ content: 'sm:max-w-3xl' }"
  >
    <template #body>
      <form class="space-y-5" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />

        <UFormField label="Projekti" required>
          <USelect
            v-model="form.projectId"
            :items="projectOptions"
            placeholder="Zgjidh projektin"
            class="w-full"
          />
          <template v-if="project?.contractValue !== null && project" #hint>
            Kontrata
            {{ invoiceMoney(project.contractValue!, project.currency) }} · e
            faturuar {{ invoiceMoney(project.invoiced, project.currency) }}
          </template>
        </UFormField>

        <div class="grid gap-3 sm:grid-cols-2">
          <UFormField label="Klienti" required>
            <UInput v-model="form.clientName" class="w-full" :maxlength="200" />
          </UFormField>
          <UFormField label="Nr. fiskal i klientit">
            <UInput v-model="form.clientTaxId" class="w-full" :maxlength="80" />
          </UFormField>
          <UFormField class="sm:col-span-2" label="Adresa e klientit">
            <UTextarea
              v-model="form.clientAddress"
              :rows="2"
              class="w-full"
              :maxlength="500"
            />
          </UFormField>
          <UFormField label="Nr. i biznesit">
            <UInput
              v-model="form.clientBusinessId"
              class="w-full"
              :maxlength="80"
            />
          </UFormField>
          <UFormField label="Telefoni">
            <UInput v-model="form.clientPhone" class="w-full" :maxlength="60" />
          </UFormField>
          <UFormField class="sm:col-span-2" label="Përfaqësuesi i klientit">
            <UInput
              v-model="form.clientContact"
              class="w-full"
              :maxlength="200"
            />
          </UFormField>
        </div>

        <div class="grid gap-3 sm:grid-cols-3">
          <UFormField label="Gjuha e faturës">
            <USelect
              v-model="form.language"
              :items="languageOptions"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Monedha">
            <USelect
              v-model="form.currency"
              :items="currencyOptions"
              class="w-full"
            />
          </UFormField>
          <UFormField label="TVSH (%)">
            <UInput
              v-model="form.vatPercent"
              type="number"
              min="0"
              max="100"
              step="0.1"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Data e faturës" required>
            <UInput v-model="form.issueDate" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Data e furnizimit">
            <UInput v-model="form.supplyDate" type="date" class="w-full" />
            <template #hint>Bosh = data e faturës</template>
          </UFormField>
          <UFormField label="Afati i pagesës" required>
            <UInput v-model="form.dueDate" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Zbritje (shuma)">
            <UInput
              v-model="form.discount"
              type="number"
              min="0"
              step="0.01"
              class="w-full"
            />
          </UFormField>
          <UFormField class="sm:col-span-2" label="Mënyra e pagesës">
            <UInput
              v-model="form.paymentMethod"
              class="w-full"
              :maxlength="80"
              placeholder="Transfer bankar"
            />
          </UFormField>
        </div>

        <div class="space-y-2">
          <p class="text-sm font-medium text-highlighted">Rreshtat</p>
          <div
            v-for="(line, i) in form.lines"
            :key="i"
            class="grid items-end gap-2 sm:grid-cols-[1fr_4.5rem_5.5rem_7.5rem_7rem_auto]"
          >
            <UFormField :label="i === 0 ? 'Përshkrimi' : undefined">
              <UInput
                v-model="line.description"
                class="w-full"
                :maxlength="400"
                placeholder="p.sh. Zhvillim i modulit të raporteve"
              />
            </UFormField>
            <UFormField :label="i === 0 ? 'Nj.' : undefined">
              <UInput
                v-model="line.unit"
                class="w-full"
                :maxlength="20"
                placeholder="orë"
              />
            </UFormField>
            <UFormField :label="i === 0 ? 'Sasia' : undefined">
              <UInput
                v-model="line.quantity"
                type="number"
                min="0"
                step="0.001"
                class="w-full"
              />
            </UFormField>
            <UFormField :label="i === 0 ? 'Çmimi' : undefined">
              <UInput
                v-model="line.unitPrice"
                type="number"
                min="0"
                step="0.01"
                class="w-full"
              />
            </UFormField>
            <p
              class="pb-2 text-right text-sm tabular-nums text-muted sm:self-end"
            >
              {{ money(lineTotal(i)) }}
            </p>
            <UButton
              type="button"
              color="neutral"
              variant="ghost"
              icon="i-lucide-trash-2"
              aria-label="Hiq rreshtin"
              :disabled="form.lines.length === 1"
              @click="form.lines.splice(i, 1)"
            />
          </div>
          <UButton
            type="button"
            size="sm"
            variant="ghost"
            icon="i-lucide-plus"
            label="Shto rresht"
            :disabled="form.lines.length >= 40"
            @click="form.lines.push(blank())"
          />
        </div>

        <dl
          class="ml-auto grid w-full max-w-xs grid-cols-[1fr_auto] gap-x-6 gap-y-1 text-sm"
        >
          <dt class="text-muted">Nëntotali pa TVSH</dt>
          <dd class="text-right tabular-nums">{{ money(totals.subtotal) }}</dd>
          <template v-if="totals.discount > 0">
            <dt class="text-muted">Zbritje</dt>
            <dd class="text-right tabular-nums">
              −{{ money(totals.discount) }}
            </dd>
          </template>
          <template v-if="Number(form.vatPercent) > 0">
            <dt class="text-muted">TVSH {{ Number(form.vatPercent) }}%</dt>
            <dd class="text-right tabular-nums">{{ money(totals.vat) }}</dd>
          </template>
          <dt class="font-semibold text-highlighted">Totali</dt>
          <dd class="text-right font-semibold tabular-nums text-highlighted">
            {{ money(totals.total) }}
          </dd>
        </dl>

        <UFormField label="Përmbledhje e faturimit (opsionale)">
          <UTextarea
            v-model="form.summary"
            :rows="2"
            class="w-full"
            :maxlength="600"
            placeholder="p.sh. 1,100 orë × 40.00 € / orë = 44,000.00 €"
          />
        </UFormField>
        <UFormField label="Shënim në fund (opsional)">
          <UTextarea
            v-model="form.notes"
            :rows="2"
            class="w-full"
            :maxlength="1500"
          />
        </UFormField>

        <div class="flex flex-wrap justify-between gap-3">
          <UButton
            type="button"
            variant="outline"
            icon="i-lucide-eye"
            label="Shiko PDF"
            :disabled="!canSave"
            @click="emit('preview', { ...form, totals })"
          />
          <div class="flex gap-3">
            <UButton
              type="button"
              color="neutral"
              variant="ghost"
              label="Mbyll"
              @click="open = false"
            />
            <UButton
              type="submit"
              label="Ruaj draftin"
              :loading="saving"
              :disabled="!canSave"
            />
          </div>
        </div>
      </form>
    </template>
  </UModal>
</template>
