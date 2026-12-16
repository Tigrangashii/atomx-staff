<script setup lang="ts">
import type { Deliverable } from "~/types/lifecycle";

const props = defineProps<{
  projectId: string;
  deliverable: Deliverable | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({ note: "", url: "" });
const saving = ref(false);
const errorMessage = ref("");
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  Object.assign(form, { note: "", url: "" });
});
async function save() {
  if (!props.deliverable) return;
  if (form.note.trim().length < 3) {
    errorMessage.value = "Përshkruaj evidencën që dorëzimi është kryer.";
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch(
      `/api/projects/${props.projectId}/deliverables/${props.deliverable.id}`,
      {
        method: "PATCH",
        body: { ...form, done: true, revision: props.deliverable.revision },
      },
    );
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Dorëzimi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Shëno dorëzimin si të kryer"
    :description="deliverable?.title"
  >
    <template #body>
      <form class="space-y-4" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField label="Evidenca" required hint="Çfarë e dëshmon?">
          <UTextarea
            v-model="form.note"
            :rows="3"
            class="w-full"
            :maxlength="2000"
          />
        </UFormField>
        <UFormField label="Lidhja e evidencës" hint="Opsionale, https://">
          <UInput
            v-model="form.url"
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
          <UButton type="submit" label="Shëno si të kryer" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
