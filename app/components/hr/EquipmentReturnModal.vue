<script setup lang="ts">
import type { HrCase } from "~~/shared/types/hr";
import { equipmentLabel } from "~~/shared/utils/equipment";
import {
  canReportEquipmentReturn,
  canReviewEquipmentReturn,
} from "~~/shared/utils/equipment-return";

const props = defineProps<{ caseId: string; mode: "report" | "review" }>();
const emit = defineEmits<{ close: []; changed: [] }>();
const { config } = useHrWorkflow();
const item = ref<HrCase | null>(null);
const loading = ref(true);
const saving = ref(false);
const error = ref("");
let version = 0;
const actionable = computed(
  () =>
    item.value &&
    (props.mode === "report"
      ? canReportEquipmentReturn(item.value, config.value.actorId)
      : canReviewEquipmentReturn(
          item.value,
          config.value.role,
          config.value.actorId,
        )),
);
const title = computed(() =>
  props.mode === "review"
    ? "Verifiko kthimin"
    : item.value?.equipment_return?.state === "correction_requested"
      ? "Plotëso raportin e kthimit"
      : "Raporto kthimin",
);

async function load() {
  const current = ++version;
  loading.value = true;
  error.value = "";
  item.value = null;
  try {
    // Never open a form on the table's potentially stale revision.
    const data = await $fetch<{ item: HrCase }>(
      `/api/hr/cases/${props.caseId}`,
    );
    if (current === version) item.value = data.item;
  } catch (e: any) {
    if (current === version)
      error.value = e.data?.message || "Kërkesa nuk u ngarkua. Provo përsëri.";
  } finally {
    if (current === version) loading.value = false;
  }
}
function close() {
  if (!saving.value) emit("close");
}
function saved() {
  saving.value = false;
  emit("changed");
  emit("close");
}
watch(() => props.caseId, load, { immediate: true });
onBeforeUnmount(() => {
  version++;
});
</script>

<template>
  <UModal
    :open="true"
    :title="title"
    :description="
      mode === 'report'
        ? 'Plotëso raportin pas dorëzimit të pajisjeve në zyrë.'
        : 'Verifiko raportin dhe pranimin fizik të pajisjeve.'
    "
    :dismissible="!saving"
    :close="!saving"
    :ui="{ content: 'sm:max-w-2xl', body: 'space-y-5' }"
    @update:open="
      (value) => {
        if (!value) close();
      }
    "
  >
    <template #body>
      <USkeleton v-if="loading" class="h-56 w-full" />
      <div v-else-if="error" class="space-y-3">
        <UAlert color="error" :description="error" />
        <UButton
          label="Provo përsëri"
          icon="i-lucide-refresh-cw"
          variant="outline"
          @click="load"
        />
      </div>
      <template v-else-if="item">
        <div
          class="space-y-2 rounded-xl border border-default bg-elevated/40 p-4 text-sm"
        >
          <p class="font-semibold text-highlighted">
            {{ item.employee_name }} · {{ equipmentLabel(item.details) }}
          </p>
          <p v-if="item.details.pickup_date" class="text-xs text-muted">
            Marrja e planifikuar: {{ item.details.pickup_date }} · Kthimi i
            planifikuar: {{ item.details.return_date }}
          </p>
          <p v-else-if="item.details.request_date" class="text-xs text-muted">
            Data e kërkesës: {{ item.details.request_date }}
          </p>
          <p class="whitespace-pre-wrap break-words">
            <span class="text-muted">Arsyeja e kërkesës:</span>
            {{ item.details.reason }}
          </p>
        </div>
        <UAlert
          v-if="!actionable"
          color="info"
          title="Gjendja e kërkesës ka ndryshuar"
          description="Ky veprim nuk është më i disponueshëm. Mbylle modalin dhe rifresko listën për gjendjen e fundit."
        />
        <HrEquipmentReturn
          v-if="item.kind === 'equipment' && item.state === 'approved'"
          :key="`${item.id}:${item.revision}`"
          :item="item"
          :role="config.role"
          :actor-id="config.actorId"
          :mode="mode"
          @busy-change="saving = $event"
          @refresh="load"
          @cancel="close"
          @changed="saved"
        />
        <UButton
          v-if="!actionable"
          label="Mbyll"
          variant="outline"
          @click="close"
        />
      </template>
    </template>
  </UModal>
</template>
