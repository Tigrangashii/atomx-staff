<script setup lang="ts">
import { CURRENCIES, type Currency } from "~~/shared/utils/finance";
import type { ContractData } from "./Contract.vue";

const props = defineProps<{
  projectId: string;
  contract: ContractData["contract"];
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });

const form = reactive({
  clientName: "",
  contractValue: undefined as number | undefined,
  currency: "EUR" as Currency,
  signedOn: "",
  scope: "",
  estimatedHours: undefined as number | undefined,
  estimatedCost: undefined as number | undefined,
  warrantyUntil: "",
  maintenanceTerms: "",
});
const busy = ref(false);
const errorMessage = ref("");
watch(open, (isOpen) => {
  if (!isOpen) return;
  const c = props.contract;
  errorMessage.value = "";
  Object.assign(form, {
    clientName: c?.client_name || "",
    contractValue: c?.contract_value,
    currency: c?.currency || "EUR",
    signedOn: c?.signed_on || "",
    scope: c?.scope || "",
    estimatedHours: c?.estimated_hours ?? undefined,
    estimatedCost: c?.estimated_cost ?? undefined,
    warrantyUntil: c?.warranty_until || "",
    maintenanceTerms: c?.maintenance_terms || "",
  });
});

const num = (v: unknown) =>
  v === "" || v === undefined || v === null ? null : Number(v);

async function save() {
  busy.value = true;
  errorMessage.value = "";
  try {
    await $fetch(`/api/projects/${props.projectId}/contract`, {
      method: "POST",
      body: {
        ...form,
        contractValue: num(form.contractValue),
        estimatedHours: num(form.estimatedHours),
        estimatedCost: num(form.estimatedCost),
        revision: props.contract?.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Kontrata nuk u ruajt.");
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Kontrata me klientin"
    :ui="{ content: 'sm:max-w-2xl' }"
  >
    <template #body>
      <form class="grid gap-3 sm:grid-cols-2" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          class="sm:col-span-2"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField label="Klienti" required class="sm:col-span-2">
          <UInput v-model="form.clientName" class="w-full" :maxlength="200" />
        </UFormField>
        <UFormField label="Vlera e kontratës" required>
          <UInput
            v-model="form.contractValue"
            type="number"
            min="0"
            step="0.01"
            class="w-full"
          />
        </UFormField>
        <UFormField label="Monedha">
          <USelect
            v-model="form.currency"
            :items="CURRENCIES.map((c) => ({ label: c, value: c }))"
            class="w-full"
          />
        </UFormField>
        <UFormField label="Nënshkruar më">
          <UInput v-model="form.signedOn" type="date" class="w-full" />
        </UFormField>
        <UFormField label="Garancia deri më">
          <UInput v-model="form.warrantyUntil" type="date" class="w-full" />
        </UFormField>
        <UFormField label="Orët e vlerësuara">
          <UInput
            v-model="form.estimatedHours"
            type="number"
            min="0"
            step="0.5"
            class="w-full"
          />
        </UFormField>
        <UFormField label="Kostoja e vlerësuar" hint="Në monedhën e kontratës">
          <UInput
            v-model="form.estimatedCost"
            type="number"
            min="0"
            step="0.01"
            class="w-full"
          />
        </UFormField>
        <UFormField label="Çka përfshin kontrata" class="sm:col-span-2">
          <UTextarea
            v-model="form.scope"
            :rows="3"
            class="w-full"
            :maxlength="4000"
          />
        </UFormField>
        <UFormField label="Mirëmbajtja dhe mbështetja" class="sm:col-span-2">
          <UTextarea
            v-model="form.maintenanceTerms"
            :rows="2"
            class="w-full"
            :maxlength="2000"
          />
        </UFormField>
        <div class="flex justify-end gap-2 sm:col-span-2">
          <UButton
            color="neutral"
            variant="outline"
            label="Anulo"
            @click="open = false"
          />
          <UButton type="submit" label="Ruaj" :loading="busy" />
        </div>
      </form>
    </template>
  </UModal>
</template>
