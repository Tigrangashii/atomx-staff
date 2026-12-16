<script setup lang="ts">
import type { ContractData } from "./Contract.vue";

/** Without `change`: a new request. With it: record the client's answer. */
const props = defineProps<{
  projectId: string;
  currency: string;
  today: string;
  change: ContractData["changes"][number] | null;
}>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });

const form = reactive({
  title: "",
  description: "",
  amount: undefined as number | undefined,
  extraHours: undefined as number | undefined,
  clientApprover: "",
  decidedOn: "",
  note: "",
});
const busy = ref(false);
const errorMessage = ref("");
watch(open, (isOpen) => {
  if (!isOpen) return;
  errorMessage.value = "";
  Object.assign(form, {
    title: "",
    description: "",
    amount: undefined,
    extraHours: undefined,
    clientApprover: "",
    decidedOn: props.today,
    note: "",
  });
});

const num = (v: unknown) =>
  v === "" || v === undefined || v === null ? null : Number(v);

async function send(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    open.value = false;
    emit("saved", done);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u ruajt.");
  } finally {
    busy.value = false;
  }
}
const base = computed(
  () => `/api/projects/${props.projectId}/contract/changes`,
);
const add = () =>
  send(
    () =>
      $fetch(base.value, {
        method: "POST",
        body: {
          title: form.title,
          description: form.description,
          amount: num(form.amount),
          extraHours: num(form.extraHours),
        },
      }),
    "Kërkesa u shtua.",
  );
const decide = (status: "approved" | "rejected") =>
  send(
    () =>
      $fetch(`${base.value}/${props.change!.id}`, {
        method: "PATCH",
        body: {
          status,
          revision: props.change!.revision,
          clientApprover: form.clientApprover,
          decidedOn: form.decidedOn,
          note: form.note,
        },
      }),
    status === "approved" ? "Ndryshimi u aprovua." : "Ndryshimi u refuzua.",
  );
</script>

<template>
  <UModal
    v-model:open="open"
    :title="change ? change.title : 'Kërkesë për ndryshim'"
    :description="
      change
        ? 'Shënoje përgjigjen e klientit. Vendimi nuk ndryshohet më pas.'
        : 'Punë shtesë jashtë kontratës fillestare.'
    "
  >
    <template #body>
      <div class="space-y-3">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <template v-if="!change">
          <UFormField label="Titulli" required>
            <UInput v-model="form.title" class="w-full" :maxlength="200" />
          </UFormField>
          <UFormField label="Përshkrimi">
            <UTextarea
              v-model="form.description"
              :rows="3"
              class="w-full"
              :maxlength="4000"
            />
          </UFormField>
          <div class="grid grid-cols-2 gap-3">
            <UFormField :label="`Shuma shtesë (${currency})`" hint="0 = falas">
              <UInput
                v-model="form.amount"
                type="number"
                min="0"
                step="0.01"
                class="w-full"
              />
            </UFormField>
            <UFormField label="Orë shtesë">
              <UInput
                v-model="form.extraHours"
                type="number"
                min="0"
                step="0.5"
                class="w-full"
              />
            </UFormField>
          </div>
          <div class="flex justify-end">
            <UButton label="Shto kërkesën" :loading="busy" @click="add" />
          </div>
        </template>
        <template v-else>
          <p v-if="change.description" class="whitespace-pre-wrap text-sm">
            {{ change.description }}
          </p>
          <div class="grid grid-cols-2 gap-3">
            <UFormField label="Kush te klienti e aprovoi">
              <UInput
                v-model="form.clientApprover"
                class="w-full"
                :maxlength="200"
              />
            </UFormField>
            <UFormField label="Data">
              <UInput v-model="form.decidedOn" type="date" class="w-full" />
            </UFormField>
          </div>
          <UFormField label="Shënim" hint="I detyrueshëm kur refuzohet">
            <UInput v-model="form.note" class="w-full" :maxlength="1000" />
          </UFormField>
          <div class="flex justify-end gap-2">
            <UButton
              color="error"
              variant="outline"
              label="Refuzo"
              :disabled="busy"
              @click="decide('rejected')"
            />
            <UButton
              label="Aprovo"
              :loading="busy"
              @click="decide('approved')"
            />
          </div>
        </template>
      </div>
    </template>
  </UModal>
</template>
