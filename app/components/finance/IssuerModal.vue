<script setup lang="ts">
import type { InvoiceIssuer } from "~/types/invoices";

/** The company details printed on every invoice. */
const props = defineProps<{ issuer: InvoiceIssuer }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({
  legalName: "",
  address: "",
  taxId: "",
  vatId: "",
  bankName: "",
  iban: "",
  bic: "",
  email: "",
  phone: "",
  numberPrefix: "AX",
});
const saving = ref(false);
const errorMessage = ref("");

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const i = props.issuer;
  Object.assign(form, {
    legalName: i.legal_name || "",
    address: i.address || "",
    taxId: i.tax_id || "",
    vatId: i.vat_id || "",
    bankName: i.bank_name || "",
    iban: i.iban || "",
    bic: i.bic || "",
    email: i.email || "",
    phone: i.phone || "",
    numberPrefix: i.number_prefix || "AX",
  });
});

async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/invoices/issuer", { method: "POST", body: { ...form } });
    open.value = false;
    emit("saved", "Të dhënat e kompanisë u ruajtën.");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Të dhënat nuk u ruajtën.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Të dhënat e kompanisë për faturat"
    description="Shfaqen në krye dhe në fund të çdo fature. Faturat e lëshuara i mbajnë të dhënat siç ishin kur u lëshuan."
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
        <div class="grid gap-3 sm:grid-cols-2">
          <UFormField label="Emri ligjor i kompanisë" required>
            <UInput v-model="form.legalName" class="w-full" :maxlength="200" />
          </UFormField>
          <UFormField label="Prefiksi i numrit">
            <UInput
              v-model="form.numberPrefix"
              class="w-full"
              :maxlength="6"
              placeholder="AX"
            />
            <template #hint>p.sh. AX-2026-001</template>
          </UFormField>
          <UFormField class="sm:col-span-2" label="Adresa" required>
            <UTextarea
              v-model="form.address"
              :rows="2"
              class="w-full"
              :maxlength="500"
            />
          </UFormField>
          <UFormField label="Nr. fiskal">
            <UInput v-model="form.taxId" class="w-full" :maxlength="80" />
          </UFormField>
          <UFormField label="Nr. i TVSH-së">
            <UInput v-model="form.vatId" class="w-full" :maxlength="80" />
          </UFormField>
          <UFormField label="Banka">
            <UInput v-model="form.bankName" class="w-full" :maxlength="120" />
          </UFormField>
          <UFormField label="IBAN" required>
            <UInput v-model="form.iban" class="w-full" :maxlength="60" />
          </UFormField>
          <UFormField label="BIC / SWIFT">
            <UInput v-model="form.bic" class="w-full" :maxlength="30" />
          </UFormField>
          <UFormField label="Email">
            <UInput v-model="form.email" class="w-full" :maxlength="200" />
          </UFormField>
          <UFormField label="Telefoni">
            <UInput v-model="form.phone" class="w-full" :maxlength="60" />
          </UFormField>
        </div>
        <div class="flex justify-end gap-3">
          <UButton
            type="button"
            color="neutral"
            variant="ghost"
            label="Mbyll"
            @click="open = false"
          />
          <UButton type="submit" label="Ruaj" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
