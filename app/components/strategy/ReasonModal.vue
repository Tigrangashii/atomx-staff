<script setup lang="ts">
// Confirmation with an optional or required reason (status changes, rejections).
const props = defineProps<{
  title: string;
  description: string;
  confirmLabel: string;
  confirmColor?: "primary" | "error" | "success" | "neutral";
  reasonRequired?: boolean;
  reasonLabel?: string;
  /** Text to start from when editing something that already exists. */
  initial?: string;
  submit: (reason: string) => Promise<void>;
}>();
const open = defineModel<boolean>("open", { default: false });
const reason = ref("");
const saving = ref(false);
const errorMessage = ref("");
watch(open, (value) => {
  if (value) {
    reason.value = props.initial || "";
    errorMessage.value = "";
  }
});
async function confirm() {
  if (props.reasonRequired && reason.value.trim().length < 3) {
    errorMessage.value = "Shkruaj arsyen (të paktën 3 karaktere).";
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  try {
    await props.submit(reason.value.trim());
    open.value = false;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi dështoi.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal v-model:open="open" :title="title" :description="description">
    <template #body>
      <form class="space-y-4" @submit.prevent="confirm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField
          :label="reasonLabel || 'Arsyeja'"
          :required="reasonRequired"
          :hint="reasonRequired ? undefined : 'Opsionale'"
        >
          <UTextarea
            v-model="reason"
            :rows="3"
            class="w-full"
            :maxlength="1000"
          />
        </UFormField>
        <div class="flex justify-end gap-3">
          <UButton
            color="neutral"
            variant="ghost"
            label="Anulo"
            type="button"
            :disabled="saving"
            @click="open = false"
          />
          <UButton
            type="submit"
            :color="confirmColor || 'primary'"
            :label="confirmLabel"
            :loading="saving"
          />
        </div>
      </form>
    </template>
  </UModal>
</template>
