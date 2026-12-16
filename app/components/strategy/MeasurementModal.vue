<script setup lang="ts">
import { formatMetric, KR_DIRECTIONS } from "~~/shared/utils/okr";
import type { KeyResultView } from "~/types/strategy";

const props = defineProps<{ keyResult: KeyResultView | null; today: string }>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({
  value: null as number | null,
  measuredOn: "",
  evidenceNote: "",
  evidenceUrl: "",
});
const saving = ref(false);
const errorMessage = ref("");
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  Object.assign(form, {
    value: null,
    measuredOn: props.today,
    evidenceNote: "",
    evidenceUrl: "",
  });
});
async function save() {
  if (!props.keyResult) return;
  if (form.value === null || (form.value as unknown) === "") {
    errorMessage.value = "Vendos vlerën e matur.";
    return;
  }
  if (form.evidenceNote.trim().length < 3) {
    errorMessage.value = "Përshkruaj burimin e të dhënës (evidencën).";
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch(
      `/api/strategy/key-results/${props.keyResult.id}/measurements`,
      {
        method: "POST",
        body: { ...form, value: Number(form.value) },
      },
    );
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Matja nuk u dorëzua.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Dorëzo matje"
    description="Vlera hyn në progres vetëm pasi Drejtori ta verifikojë."
  >
    <template #body>
      <form v-if="keyResult" class="space-y-4" @submit.prevent="save">
        <div
          class="rounded-lg border border-default bg-elevated/50 p-3 text-sm"
        >
          <p class="font-medium text-highlighted">{{ keyResult.title }}</p>
          <p class="mt-1 text-muted">
            {{ KR_DIRECTIONS[keyResult.direction] }} ·
            <template v-if="keyResult.baseline !== null"
              >baza {{ formatMetric(keyResult.baseline, keyResult) }} →
            </template>
            synimi {{ formatMetric(keyResult.target, keyResult) }}
          </p>
        </div>
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField label="Vlera e matur" required>
            <UInput
              v-model.number="form.value"
              type="number"
              step="any"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Data e matjes" required>
            <UInput
              v-model="form.measuredOn"
              type="date"
              :max="today"
              class="w-full"
            />
          </UFormField>
        </div>
        <UFormField label="Evidenca" required hint="Nga vjen kjo vlerë?">
          <UTextarea
            v-model="form.evidenceNote"
            :rows="3"
            class="w-full"
            :maxlength="2000"
            placeholder="p.sh. Raporti i pagesave nga sistemi i faturimit, gjendja më 30 nëntor."
          />
        </UFormField>
        <UFormField label="Lidhja e evidencës" hint="Opsionale, https://">
          <UInput
            v-model="form.evidenceUrl"
            type="url"
            class="w-full"
            :maxlength="500"
            placeholder="https://"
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
          <UButton
            type="submit"
            label="Dorëzo për verifikim"
            :loading="saving"
          />
        </div>
      </form>
    </template>
  </UModal>
</template>
