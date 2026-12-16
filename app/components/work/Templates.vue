<script setup lang="ts">
import { PRIORITIES, type Priority } from "~~/shared/utils/work";

const props = defineProps<{ projectId: string }>();
const emit = defineEmits<{ created: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });

type Template = {
  id: string;
  name: string;
  priority: Priority;
  estimated_hours: number | null;
  criteria: unknown[];
};
const templates = ref<Template[] | null>(null);
const busy = ref("");
const errorMessage = ref("");

async function load() {
  errorMessage.value = "";
  try {
    templates.value = (await $fetch(
      "/api/work/templates",
    )) as unknown as Template[];
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Shabllonet nuk u ngarkuan.");
  }
}
watch(open, (isOpen) => {
  if (isOpen) load();
});

async function use(t: Template) {
  busy.value = t.id;
  errorMessage.value = "";
  try {
    await $fetch(`/api/projects/${props.projectId}/work/from-template`, {
      method: "POST",
      body: { templateId: t.id },
    });
    open.value = false;
    emit("created", `U krijua "${t.name}" në Backlog.`);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Detyra nuk u krijua.");
  } finally {
    busy.value = "";
  }
}

async function remove(t: Template) {
  if (!window.confirm(`Të fshihet shablloni "${t.name}"?`)) return;
  busy.value = t.id;
  try {
    await $fetch(`/api/work/templates/${t.id}`, { method: "DELETE" });
    await load();
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Shablloni nuk u fshi.");
  } finally {
    busy.value = "";
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Shabllonet e detyrave"
    description="Krijon një detyrë të re me të njëjtin përshkrim dhe kritere."
  >
    <template #body>
      <div class="space-y-3 text-sm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <USkeleton v-if="!templates && !errorMessage" class="h-16 w-full" />
        <p v-else-if="templates && !templates.length" class="text-muted">
          Ende pa shabllone. Hap një detyrë dhe kliko "Ruaj si shabllon".
        </p>
        <ul v-else class="divide-y divide-default">
          <li
            v-for="t in templates"
            :key="t.id"
            class="flex items-center gap-2 py-2"
          >
            <div class="min-w-0 flex-1">
              <p class="truncate text-highlighted">{{ t.name }}</p>
              <p class="text-xs text-muted">
                {{ PRIORITIES[t.priority] }} · {{ t.criteria.length }} kritere
                <span v-if="t.estimated_hours">
                  · {{ t.estimated_hours }} h</span
                >
              </p>
            </div>
            <UButton
              size="xs"
              label="Krijo"
              :loading="busy === t.id"
              :disabled="Boolean(busy)"
              @click="use(t)"
            />
            <UButton
              size="xs"
              color="neutral"
              variant="ghost"
              icon="i-lucide-trash-2"
              :aria-label="`Fshi shabllonin ${t.name}`"
              :disabled="Boolean(busy)"
              @click="remove(t)"
            />
          </li>
        </ul>
      </div>
    </template>
  </UModal>
</template>
