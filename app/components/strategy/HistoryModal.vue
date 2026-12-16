<script setup lang="ts">
import { formatDateTimeSq } from "~~/shared/utils/okr";
const props = defineProps<{ objectiveId: string | null; title: string }>();
const open = defineModel<boolean>("open", { default: false });
type Entry = {
  id: string;
  entityType: string;
  action: string;
  actorName: string;
  reason: string | null;
  createdAt: string;
  subject: string | null;
};
const entries = ref<Entry[]>([]);
const loading = ref(false);
const errorMessage = ref("");
const labels: Record<string, string> = {
  created: "krijoi",
  updated: "ndryshoi",
  status_active: "aprovoi / riaktivizoi",
  status_closed: "mbylli",
  status_cancelled: "anuloi",
  submitted: "dorëzoi matje",
  verify: "verifikoi matjen",
  reject: "refuzoi matjen",
};
const entities: Record<string, string> = {
  objective: "objektivin",
  key_result: "Key Result",
  key_result_measurement: "",
};
watch(open, async (value) => {
  if (!value || !props.objectiveId) return;
  loading.value = true;
  errorMessage.value = "";
  try {
    entries.value = await $fetch<Entry[]>(
      `/api/strategy/objectives/${props.objectiveId}/history`,
    );
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Historia nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
});
const when = formatDateTimeSq;
</script>

<template>
  <UModal
    v-model:open="open"
    title="Historia e ndryshimeve"
    :description="title"
  >
    <template #body>
      <UAlert
        v-if="errorMessage"
        color="error"
        variant="subtle"
        :description="errorMessage"
      />
      <div v-if="loading" class="space-y-2">
        <USkeleton v-for="i in 3" :key="i" class="h-10 w-full" />
      </div>
      <p v-else-if="!entries.length" class="text-sm text-muted">
        Nuk ka ndryshime të regjistruara.
      </p>
      <ol v-else class="space-y-3">
        <li
          v-for="e in entries"
          :key="e.id"
          class="border-l-2 border-default pl-3 text-sm"
        >
          <p>
            <span class="font-medium text-highlighted">{{ e.actorName }}</span>
            {{ labels[e.action] || e.action }}
            {{ entities[e.entityType] ?? e.entityType }}
            <span v-if="e.subject" class="text-muted">“{{ e.subject }}”</span>
          </p>
          <p v-if="e.reason" class="text-muted">Arsyeja: {{ e.reason }}</p>
          <p class="text-xs text-dimmed">{{ when(e.createdAt) }}</p>
        </li>
      </ol>
    </template>
  </UModal>
</template>
