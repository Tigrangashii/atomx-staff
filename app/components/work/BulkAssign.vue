<script setup lang="ts">
import { WORK_STATUSES } from "~~/shared/utils/work";
import type { WorkData } from "~/types/work";

const props = defineProps<{ projectId: string; data: WorkData }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";

const picked = ref<string[]>([]);
const assignee = ref(NONE);
const busy = ref(false);
const errorMessage = ref("");
watch(open, (isOpen) => {
  if (!isOpen) return;
  picked.value = [];
  assignee.value = NONE;
  errorMessage.value = "";
});

const tasks = computed(() =>
  props.data.items.filter(
    (i) => i.status !== "done" && i.status !== "cancelled",
  ),
);
const people = computed(() => [
  { value: NONE, label: "Askush" },
  ...props.data.members.map((m) => ({
    value: m.id,
    label: m.full_name || "Pa emër",
  })),
]);
const name = (id: string | null) =>
  id ? props.data.people[id] || "—" : "Pa përgjegjës";

function toggle(id: string, on: boolean) {
  picked.value = on
    ? [...picked.value, id]
    : picked.value.filter((x) => x !== id);
}
const allPicked = computed(
  () => tasks.value.length > 0 && picked.value.length === tasks.value.length,
);
function toggleAll(on: boolean) {
  picked.value = on ? tasks.value.slice(0, 100).map((t) => t.id) : [];
}
const selectUnassigned = () => {
  picked.value = tasks.value.filter((t) => !t.assignee_id).map((t) => t.id);
};

async function save() {
  busy.value = true;
  errorMessage.value = "";
  try {
    const result = await $fetch<{ updated: number }>(
      `/api/projects/${props.projectId}/work/bulk`,
      {
        method: "POST",
        body: {
          itemIds: picked.value,
          assigneeId: assignee.value === NONE ? null : assignee.value,
        },
      },
    );
    open.value = false;
    emit("saved", `U ndryshuan ${result.updated} detyra.`);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyrat nuk u caktuan.");
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Cakto në grup"
    description="Zgjidh detyrat e hapura dhe kujt t'i kalojnë."
    :ui="{ content: 'sm:max-w-xl' }"
  >
    <template #body>
      <div class="space-y-3 text-sm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <p v-if="!tasks.length" class="text-muted">Nuk ka detyra të hapura.</p>
        <template v-else>
          <div class="flex items-center justify-between gap-2">
            <UCheckbox
              :model-value="allPicked"
              label="Zgjidh të gjitha"
              @update:model-value="(v) => toggleAll(v === true)"
            />
            <UButton
              size="xs"
              color="neutral"
              variant="outline"
              label="Vetëm pa përgjegjës"
              @click="selectUnassigned"
            />
          </div>
          <ul
            class="max-h-72 space-y-2 overflow-y-auto rounded-md border border-default p-3"
          >
            <li v-for="t in tasks" :key="t.id">
              <UCheckbox
                :model-value="picked.includes(t.id)"
                :label="`#${t.number} ${t.title}`"
                :description="`${WORK_STATUSES[t.status]} · ${name(t.assignee_id)}`"
                @update:model-value="(v) => toggle(t.id, v === true)"
              />
            </li>
          </ul>
          <UFormField label="Përgjegjësi i ri">
            <USelect v-model="assignee" :items="people" class="w-full" />
          </UFormField>
          <div class="flex justify-end gap-2">
            <UButton
              color="neutral"
              variant="outline"
              label="Anulo"
              @click="open = false"
            />
            <UButton
              :label="`Cakto (${picked.length})`"
              :loading="busy"
              :disabled="!picked.length"
              @click="save"
            />
          </div>
        </template>
      </div>
    </template>
  </UModal>
</template>
