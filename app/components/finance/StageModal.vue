<script setup lang="ts">
import { formatMoney, STAGES, type Stage } from "~~/shared/utils/finance";
import type { FinanceEntry } from "~/types/finance";

const props = defineProps<{ entry: FinanceEntry | null; today: string }>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({ stage: "paid" as string, paidOn: "", reason: "" });
const saving = ref(false);
const errorMessage = ref("");
const ORDER = ["planned", "committed", "accrued", "invoiced", "paid"];
const options = computed(() =>
  Object.entries(STAGES)
    .filter(([key]) => key !== props.entry?.stage)
    .map(([value, label]) => ({ value, label })),
);
const needsReason = computed(
  () =>
    form.stage === "void" ||
    ORDER.indexOf(form.stage) < ORDER.indexOf(props.entry?.stage as Stage),
);
watch(open, (value) => {
  if (!value || !props.entry) return;
  errorMessage.value = "";
  const next = ORDER[ORDER.indexOf(props.entry.stage) + 1];
  Object.assign(form, {
    stage: next || "invoiced",
    paidOn: props.today,
    reason: "",
  });
});
async function save() {
  if (!props.entry) return;
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch(`/api/finance/entries/${props.entry.id}/stage`, {
      method: "PATCH",
      body: {
        stage: form.stage,
        paidOn: form.stage === "paid" ? form.paidOn : null,
        reason: form.reason,
        revision: props.entry.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Faza nuk u ndryshua.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal v-model:open="open" title="Ndrysho fazën">
    <template #body>
      <form v-if="entry" class="space-y-4" @submit.prevent="save">
        <p class="text-sm text-muted">
          {{ entry.description }} ·
          {{ formatMoney(entry.amount, entry.currency) }} · tani:
          {{ STAGES[entry.stage] }}
        </p>
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField label="Faza e re">
          <USelect v-model="form.stage" :items="options" class="w-full" />
        </UFormField>
        <UFormField v-if="form.stage === 'paid'" label="Paguar më" required>
          <UInput
            v-model="form.paidOn"
            type="date"
            :max="today"
            class="w-full"
          />
        </UFormField>
        <UFormField v-if="needsReason" label="Arsyeja" required>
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
