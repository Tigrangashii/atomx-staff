<script setup lang="ts">
import { createInvoicePdf } from "~~/shared/utils/invoice-pdf";
import {
  invoiceDate,
  invoiceMoney,
  type InvoiceDocument,
} from "~~/shared/utils/invoices";
import { formatDateSq } from "~~/shared/utils/okr";
import type { InvoiceRow, InvoicesData } from "~/types/invoices";

definePageMeta({ middleware: ["auth", "permissions"] });

const data = ref<InvoicesData | null>(null);
const loading = ref(true);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/invoices")) as unknown as InvoicesData;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Faturat nuk u ngarkuan.");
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

const invoiceOpen = ref(false);
const issuerOpen = ref(false);
const editing = ref<InvoiceRow | null>(null);
function openInvoice(invoice: InvoiceRow | null) {
  editing.value = invoice;
  invoiceOpen.value = true;
}

const STATUS = {
  draft: { label: "Draft", color: "neutral" },
  issued: { label: "E lëshuar", color: "success" },
  cancelled: { label: "E anuluar", color: "error" },
} as const;

const tab = ref("all");
const TABS = [
  { value: "all", label: "Të gjitha" },
  { value: "draft", label: "Draftet" },
  { value: "issued", label: "Të lëshuara" },
  { value: "cancelled", label: "Të anuluara" },
];
const shown = computed(() =>
  (data.value?.invoices || []).filter(
    (i) => tab.value === "all" || i.status === tab.value,
  ),
);

// ------------------------------------------------------------------ PDF
// The company logo, read once and kept as a data URL for the PDF.
let logoData = "";
async function logo() {
  if (logoData) return logoData;
  try {
    const blob = await (await fetch("/images/atomx-logo.png")).blob();
    logoData = await new Promise<string>((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(String(reader.result));
      reader.onerror = reject;
      reader.readAsDataURL(blob);
    });
  } catch {
    // The invoice is still correct without the logo.
  }
  return logoData;
}
const busy = ref<string | null>(null);
async function openPdf(doc: InvoiceDocument, download: boolean) {
  try {
    const pdf = await createInvoicePdf(doc, await logo());
    if (download)
      pdf.save(`${doc.number ? `Fatura-${doc.number}` : "Fatura-draft"}.pdf`);
    else window.open(String(pdf.output("bloburl")), "_blank");
  } catch {
    errorMessage.value = "PDF-ja nuk u krijua. Provo përsëri.";
  }
}
const documentOf = (i: InvoiceRow): InvoiceDocument => ({
  number: i.number,
  language: i.language,
  currency: i.currency,
  issue_date: i.issue_date,
  supply_date: i.supply_date,
  due_date: i.due_date,
  vat_percent: i.vat_percent,
  discount_amount: i.discount_amount,
  payment_method: i.payment_method,
  summary: i.summary,
  lines: i.lines,
  notes: i.notes,
  client_name: i.client_name,
  client_address: i.client_address,
  client_tax_id: i.client_tax_id,
  client_business_id: i.client_business_id,
  client_phone: i.client_phone,
  client_contact: i.client_contact,
  // An issued invoice keeps the company details it was issued with.
  issuer: (i.issuer || data.value!.issuer) as InvoiceDocument["issuer"],
});
async function pdfOf(i: InvoiceRow) {
  busy.value = i.id;
  await openPdf(documentOf(i), true);
  busy.value = null;
}
function previewForm(form: Record<string, any>) {
  return openPdf(
    {
      number: null,
      language: form.language,
      currency: form.currency,
      issue_date: form.issueDate,
      supply_date: form.supplyDate || null,
      due_date: form.dueDate,
      vat_percent: Number(form.vatPercent) || 0,
      discount_amount: Number(form.discount) || 0,
      payment_method: form.paymentMethod || null,
      summary: form.summary || null,
      lines: form.lines.map((l: any) => ({
        description: l.description,
        unit: l.unit || null,
        quantity: Number(l.quantity),
        unit_price: Number(l.unitPrice),
      })),
      notes: form.notes || null,
      client_name: form.clientName,
      client_address: form.clientAddress || null,
      client_tax_id: form.clientTaxId || null,
      client_business_id: form.clientBusinessId || null,
      client_phone: form.clientPhone || null,
      client_contact: form.clientContact || null,
      issuer: data.value!.issuer as InvoiceDocument["issuer"],
    },
    false,
  );
}

// -------------------------------------------------------- issue and cancel
const confirming = ref<string | null>(null);
async function act(
  url: string,
  method: "POST" | "DELETE",
  body: Record<string, unknown> | undefined,
  message: string,
) {
  busy.value = url;
  errorMessage.value = "";
  try {
    await $fetch(url, { method, body });
    confirming.value = null;
    await saved(message);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi nuk u krye.");
  } finally {
    busy.value = null;
  }
}
const issue = (i: InvoiceRow) =>
  act(
    `/api/invoices/${i.id}/issue`,
    "POST",
    { revision: i.revision },
    "Fatura u lëshua dhe u shtua te Financat. Mund ta shkarkosh PDF-në.",
  );
const remove = (i: InvoiceRow) =>
  act(`/api/invoices/${i.id}`, "DELETE", undefined, "Drafti u fshi.");

const reason = reactive({
  open: false,
  title: "",
  submit: async (_: string) => {},
});
function cancel(i: InvoiceRow) {
  Object.assign(reason, {
    open: true,
    title: `Anulo faturën ${i.number}`,
    submit: async (text: string) => {
      await $fetch(`/api/invoices/${i.id}/cancel`, {
        method: "POST",
        body: { reason: text },
      });
      await saved("Fatura u anulua. Numri i saj nuk përdoret më.");
    },
  });
}
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Faturat"
      description="Krijo faturë për një projekt, lëshoje dhe shkarko PDF-në. Hyn vetë te Financat."
      icon="i-lucide-receipt"
    >
      <UButton
        variant="outline"
        icon="i-lucide-building-2"
        label="Të dhënat e kompanisë"
        :disabled="!data"
        @click="issuerOpen = true"
      />
      <UButton
        icon="i-lucide-plus"
        label="Faturë e re"
        :disabled="!data"
        @click="openInvoice(null)"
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
        v-if="!data.ready"
        color="warning"
        variant="subtle"
        icon="i-lucide-triangle-alert"
        title="Plotëso të dhënat e kompanisë"
        description="Para se të lëshosh faturë të duhen emri ligjor, adresa dhe IBAN i kompanisë. Mund të bësh drafte para kësaj."
      >
        <template #actions>
          <UButton
            size="sm"
            label="Plotëso tani"
            color="warning"
            variant="soft"
            @click="issuerOpen = true"
          />
        </template>
      </UAlert>

      <UTabs v-model="tab" :items="TABS" :content="false" variant="link" />

      <p
        v-if="!shown.length"
        class="rounded-xl border border-default bg-default p-8 text-center text-sm text-muted"
      >
        {{
          data.invoices.length
            ? "Asnjë faturë këtu."
            : 'Ende pa fatura. Kliko "Faturë e re" për të filluar.'
        }}
      </p>
      <ul v-else class="space-y-3">
        <li
          v-for="i in shown"
          :key="i.id"
          class="rounded-2xl border border-default bg-default p-4"
        >
          <div class="flex flex-wrap items-start gap-4">
            <div class="min-w-0 flex-1">
              <p class="font-semibold text-highlighted">
                {{ i.number || "Draft pa numër" }}
                <span class="font-normal text-muted"
                  >· {{ i.client_name }}</span
                >
              </p>
              <p class="text-xs text-muted">
                {{ i.projectName }} · data {{ formatDateSq(i.issue_date) }} ·
                afati {{ formatDateSq(i.due_date) }}
              </p>
              <p v-if="i.cancel_reason" class="mt-1 text-xs text-muted">
                Arsyeja e anulimit: {{ i.cancel_reason }}
              </p>
            </div>
            <div class="text-right">
              <p class="font-semibold tabular-nums text-highlighted">
                {{
                  invoiceMoney(
                    i.total_amount ??
                      i.lines.reduce(
                        (n, l) => n + l.quantity * l.unit_price,
                        0,
                      ),
                    i.currency,
                  )
                }}
              </p>
              <p v-if="i.vat_percent > 0" class="text-xs text-muted">
                me TVSH {{ i.vat_percent }}%
              </p>
            </div>
            <UBadge :color="STATUS[i.status].color" variant="subtle">{{
              STATUS[i.status].label
            }}</UBadge>
          </div>

          <div class="mt-3 flex flex-wrap items-center gap-2">
            <template v-if="i.status === 'draft'">
              <UButton
                size="sm"
                variant="outline"
                icon="i-lucide-pencil"
                label="Edito"
                @click="openInvoice(i)"
              />
              <UButton
                size="sm"
                variant="outline"
                icon="i-lucide-eye"
                label="Shiko PDF"
                :loading="busy === i.id"
                @click="openPdf(documentOf(i), false)"
              />
              <template v-if="confirming === i.id">
                <UButton
                  size="sm"
                  icon="i-lucide-send"
                  label="Po, lëshoje (merr numër)"
                  :loading="busy?.endsWith('/issue')"
                  @click="issue(i)"
                />
                <UButton
                  size="sm"
                  color="neutral"
                  variant="ghost"
                  label="Jo ende"
                  @click="confirming = null"
                />
              </template>
              <UButton
                v-else
                size="sm"
                icon="i-lucide-send"
                label="Lësho"
                :disabled="!data.ready"
                @click="confirming = i.id"
              />
              <UButton
                size="sm"
                color="error"
                variant="ghost"
                icon="i-lucide-trash-2"
                label="Fshi draftin"
                @click="remove(i)"
              />
            </template>
            <template v-else>
              <UButton
                size="sm"
                icon="i-lucide-download"
                label="Shkarko PDF"
                :loading="busy === i.id"
                @click="pdfOf(i)"
              />
              <UButton
                v-if="i.status === 'issued'"
                size="sm"
                color="error"
                variant="ghost"
                label="Anulo"
                @click="cancel(i)"
              />
            </template>
          </div>
        </li>
      </ul>

      <FinanceInvoiceModal
        v-model:open="invoiceOpen"
        :data="data"
        :invoice="editing"
        @saved="saved"
        @preview="previewForm"
      />
      <FinanceIssuerModal
        v-model:open="issuerOpen"
        :issuer="data.issuer"
        @saved="saved"
      />
      <StrategyReasonModal
        v-model:open="reason.open"
        :title="reason.title"
        description="Fatura e anuluar mbetet në histori dhe numri i saj nuk përdoret më. Nëse ka pagesa të regjistruara, hiqi ato së pari."
        confirm-label="Anulo faturën"
        confirm-color="error"
        :reason-required="true"
        :submit="reason.submit"
      />
    </template>
  </section>
</template>
