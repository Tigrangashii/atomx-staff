<script setup lang="ts">
import { PRIORITIES, WORK_TYPES } from "~~/shared/utils/work";
import type { WorkData, WorkItem } from "~/types/work";

const props = defineProps<{
  projectId: string;
  data: WorkData;
  item: WorkItem | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  itemType: "task",
  category: "development",
  priority: "medium",
  title: "",
  description: "",
  parentId: NONE,
  milestoneId: NONE,
  assigneeId: NONE,
  reviewerId: NONE,
  estimatedHours: null as number | null,
  plannedStart: "",
  dueDate: "",
  dependsOn: [] as string[],
});
const saving = ref(false);
const errorMessage = ref("");
const options = (record: Record<string, string>) =>
  Object.entries(record).map(([value, label]) => ({ value, label }));
const people = computed(() => [
  { value: NONE, label: "Askush" },
  ...props.data.members.map((m) => ({
    value: m.id,
    label: m.full_name || "Pa emër",
  })),
]);
const milestoneOptions = computed(() => [
  { value: NONE, label: "Pa milestone" },
  ...props.data.milestones.map((m) => ({ value: m.id, label: m.title })),
]);
const others = computed(() =>
  props.data.items.filter(
    (i) => i.id !== props.item?.id && i.status !== "cancelled",
  ),
);
const RANK = ["epic", "feature", "task", "subtask"];
const parents = computed(() => [
  { value: NONE, label: "Pa prind" },
  ...others.value
    .filter((i) =>
      form.itemType === "subtask"
        ? i.item_type === "task"
        : RANK.indexOf(i.item_type) < RANK.indexOf(form.itemType),
    )
    .map((i) => ({ value: i.id, label: `#${i.number} ${i.title}` })),
]);
watch(
  () => form.itemType,
  () => {
    if (!parents.value.some((p) => p.value === form.parentId))
      form.parentId = NONE;
  },
);

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const i = props.item;
  Object.assign(form, {
    itemType: i?.item_type || "task",
    category: i?.category || "development",
    priority: i?.priority || "medium",
    title: i?.title || "",
    description: i?.description || "",
    parentId: i?.parent_id || NONE,
    milestoneId: i?.milestone_id || NONE,
    assigneeId: i?.assignee_id || NONE,
    reviewerId: i?.reviewer_id || NONE,
    estimatedHours: i?.estimated_hours ?? null,
    plannedStart: i?.planned_start || "",
    dueDate: i?.due_date || "",
    dependsOn: [...(i?.dependsOn || [])],
  });
});
const orNull = (v: string) => (v === NONE ? null : v);
function toggle(id: string, on: boolean) {
  form.dependsOn = on
    ? [...form.dependsOn, id]
    : form.dependsOn.filter((d) => d !== id);
}
async function save() {
  saving.value = true;
  errorMessage.value = "";
  const base = `/api/projects/${props.projectId}/work`;
  const hours = form.estimatedHours as unknown;
  try {
    await $fetch(props.item ? `${base}/${props.item.id}` : base, {
      method: props.item ? "PATCH" : "POST",
      body: {
        ...form,
        parentId: orNull(form.parentId),
        milestoneId: orNull(form.milestoneId),
        assigneeId: orNull(form.assigneeId),
        reviewerId: orNull(form.reviewerId),
        estimatedHours:
          hours === null || hours === "" ? null : Number(form.estimatedHours),
        revision: props.item?.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyra nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="item ? `Edito #${item.number}` : 'Detyrë e re'"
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
        <div class="grid gap-4 sm:grid-cols-3">
          <UFormField label="Lloji">
            <USelect
              v-model="form.itemType"
              :items="options(WORK_TYPES)"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Kategoria">
            <USelect
              v-model="form.category"
              :items="
                data.categories.map((c) => ({ value: c.code, label: c.label }))
              "
              class="w-full"
            />
          </UFormField>
          <UFormField label="Prioriteti">
            <USelect
              v-model="form.priority"
              :items="options(PRIORITIES)"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Përgjegjësi">
            <USelect v-model="form.assigneeId" :items="people" class="w-full" />
          </UFormField>
          <UFormField label="Shqyrtuesi">
            <USelect v-model="form.reviewerId" :items="people" class="w-full" />
          </UFormField>
          <UFormField label="Orët e vlerësuara">
            <UInput
              v-model="form.estimatedHours"
              type="number"
              min="0"
              step="0.25"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Fillimi">
            <UInput v-model="form.plannedStart" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Afati">
            <UInput v-model="form.dueDate" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Milestone">
            <USelect
              v-model="form.milestoneId"
              :items="milestoneOptions"
              class="w-full"
            />
          </UFormField>
        </div>
        <UFormField label="Prindi">
          <USelect v-model="form.parentId" :items="parents" class="w-full" />
        </UFormField>
        <fieldset v-if="others.length">
          <legend class="mb-1 text-sm font-medium">Varet nga</legend>
          <div
            class="max-h-32 space-y-1 overflow-y-auto rounded-lg border border-default p-2"
          >
            <UCheckbox
              v-for="o in others"
              :key="o.id"
              :model-value="form.dependsOn.includes(o.id)"
              :label="`#${o.number} ${o.title}`"
              @update:model-value="(v) => toggle(o.id, v === true)"
            />
          </div>
        </fieldset>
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
