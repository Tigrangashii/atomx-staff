<script setup lang="ts">
import type { StrategyOverview } from "~/types/strategy";

const props = defineProps<{ company: StrategyOverview["company"] }>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({ vision: "", mission: "", reportingCurrency: "EUR" });
const saving = ref(false);
const errorMessage = ref("");
const currencies = [
  { label: "EUR (€)", value: "EUR" },
  { label: "CHF", value: "CHF" },
  { label: "USD ($)", value: "USD" },
];
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  Object.assign(form, {
    vision: props.company?.vision || "",
    mission: props.company?.mission || "",
    reportingCurrency: props.company?.reporting_currency || "EUR",
  });
});
async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/strategy/company", {
      method: "PATCH",
      body: { ...form, revision: props.company?.revision ?? 0 },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Ruajtja dështoi.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Vizioni dhe misioni"
    description="Drejtimi afatgjatë i kompanisë. Shfaqet për të gjithë stafin aktiv."
  >
    <template #body>
      <form class="space-y-4" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField label="Vizioni">
          <UTextarea
            v-model="form.vision"
            :rows="3"
            class="w-full"
            :maxlength="4000"
          />
        </UFormField>
        <UFormField label="Misioni">
          <UTextarea
            v-model="form.mission"
            :rows="3"
            class="w-full"
            :maxlength="4000"
          />
        </UFormField>
        <UFormField label="Monedha raportuese" required>
          <USelect
            v-model="form.reportingCurrency"
            :items="currencies"
            class="w-full"
          />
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
