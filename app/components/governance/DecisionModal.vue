<script setup lang="ts">
import { CURRENCIES, type Currency } from "~~/shared/utils/finance";
import type { Decision, Register } from "~/types/governance";

const props = defineProps<{ data: Register; decision: Decision | null }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  title: "",
  context: "",
  alternatives: "",
  financialImpact: undefined as number | undefined,
  currency: "EUR" as Currency,
  projectId: NONE,
  ownerId: NONE,
  evidenceUrl: "",
});
const saving = ref(false);
const errorMessage = ref("");
watch(
  () => (open.value ? (props.decision?.id ?? "new") : null),
  (id) => {
    if (!id) return;
    const d = props.decision;
    errorMessage.value = "";
    Object.assign(form, {
      title: d?.title || "",
      context: d?.context || "",
      alternatives: d?.alternatives || "",
      financialImpact: d?.financial_impact ?? undefined,
      currency: d?.currency || "EUR",
      projectId: d?.project_id || NONE,
      ownerId: d?.owner_id || NONE,
      evidenceUrl: d?.evidence_url || "",
    });
  },
);
async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/governance/save", {
      method: "POST",
      body: {
        ...form,
        action: "decision",
        id: props.decision?.id,
        revision: props.decision?.revision,
        financialImpact:
          typeof form.financialImpact === "number"
            ? form.financialImpact
            : null,
        projectId: form.projectId === NONE ? null : form.projectId,
        ownerId: form.ownerId === NONE ? null : form.ownerId,
      },
    });
    open.value = false;
    emit("saved", "Vendimi u ruajt.");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Vendimi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="decision ? 'Edito propozimin' : 'Propozo vendim'"
    description="Pasi të aprovohet ose refuzohet, nuk ndryshohet më."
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
        <UFormField label="Çfarë po vendosim?" required>
          <UInput v-model="form.title" class="w-full" :maxlength="200" />
        </UFormField>
        <UFormField label="Pse duhet vendimi?" required>
          <UTextarea v-model="form.context" :rows="3" class="w-full" />
        </UFormField>
        <UFormField label="Mundësitë tjera që u shqyrtuan">
          <UTextarea v-model="form.alternatives" :rows="2" class="w-full" />
        </UFormField>
        <div class="grid gap-3 sm:grid-cols-2">
          <UFormField label="Ndikimi financiar" hint="Bosh = i panjohur">
            <div class="flex gap-2">
              <UInput
                v-model.number="form.financialImpact"
                type="number"
                step="0.01"
                class="flex-1"
              />
              <USelect
                v-model="form.currency"
                :items="CURRENCIES.map((c) => ({ value: c, label: c }))"
                class="w-24"
                aria-label="Monedha"
              />
            </div>
          </UFormField>
          <UFormField label="Kush e zbaton">
            <USelect
              v-model="form.ownerId"
              :items="[
                { value: NONE, label: 'Askush' },
                ...data.staff.map((s) => ({
                  value: s.id,
                  label: s.full_name || 'Pa emër',
                })),
              ]"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Projekti">
            <USelect
              v-model="form.projectId"
              :items="[
                { value: NONE, label: 'Kompania' },
                ...data.projects.map((p) => ({ value: p.id, label: p.name })),
              ]"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Dëshmia" hint="https://">
            <UInput v-model="form.evidenceUrl" type="url" class="w-full" />
          </UFormField>
        </div>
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
