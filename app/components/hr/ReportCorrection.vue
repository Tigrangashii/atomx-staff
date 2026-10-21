<script setup lang="ts">
import type { HrCase, HrEvent } from "~~/shared/types/hr";
import {
  reportFields,
  reportProjectStatuses,
} from "~~/shared/utils/personal-reports";
import { formatReportSubmission } from "~~/shared/utils/report-submission";

const props = defineProps<{ caseId: string }>();
const emit = defineEmits<{ changed: [] }>();
const { config } = useHrWorkflow();
const item = ref<HrCase | null>(null);
const history = ref<HrEvent[]>([]);
const loading = ref(true);
const busy = ref(false);
const error = ref("");
const form = reactive<Record<string, string>>({});
const canCorrect = computed(
  () =>
    item.value?.kind === "report" &&
    item.value.state === "returned" &&
    item.value.employee_id === config.value.actorId,
);
const returnEvent = computed(
  () =>
    [...history.value]
      .filter((event) => event.action === "return")
      .sort(
        (a, b) =>
          Number(b.snapshot.revision || 0) - Number(a.snapshot.revision || 0) ||
          Date.parse(b.created_at) - Date.parse(a.created_at),
      )[0],
);
let version = 0;
async function load() {
  if (busy.value) return;
  const current = ++version;
  loading.value = true;
  error.value = "";
  item.value = null;
  try {
    const data = await $fetch<{ item: HrCase; history: HrEvent[] }>(
      `/api/hr/cases/${props.caseId}`,
    );
    if (current !== version) return;
    if (
      data.item.kind !== "report" ||
      data.item.employee_id !== config.value.actorId
    )
      throw new Error("Raporti nuk u gjet.");
    item.value = data.item;
    history.value = data.history;
    for (const field of reportFields)
      form[field.key] = String(data.item.details[field.key] ?? "");
  } catch (e: any) {
    if (current === version)
      error.value = e.data?.message || e.message || "Raporti nuk u ngarkua.";
  } finally {
    if (current === version) loading.value = false;
  }
}
async function resubmit() {
  if (busy.value || !canCorrect.value || !item.value) return;
  error.value = "";
  if (
    reportFields.some((field) => field.required && !form[field.key]?.trim()) ||
    !Number.isFinite(Number(form.hours_worked)) ||
    Number(form.hours_worked) < 0 ||
    Number(form.hours_worked) > 24 ||
    !reportProjectStatuses.some(
      (status) => status.value === form.project_status,
    )
  ) {
    error.value = "Plotëso fushat e detyrueshme dhe orët 0–24.";
    return;
  }
  busy.value = true;
  try {
    // Correction only: keep the source ID/date/actor and existing revision-controlled RPC.
    await $fetch(`/api/hr/cases/${item.value.id}/resubmit`, {
      method: "PATCH",
      body: {
        revision: item.value.revision,
        details: {
          ...Object.fromEntries(
            reportFields.map((field) => [field.key, form[field.key]!.trim()]),
          ),
          hours_worked: Number(form.hours_worked),
        },
      },
    });
    emit("changed");
  } catch (e: any) {
    error.value =
      e.data?.message ||
      "Ridërgimi dështoi. Përgjigjet e tua mbeten në formular.";
  } finally {
    busy.value = false;
  }
}
watch(() => props.caseId, load, { immediate: true });
onBeforeUnmount(() => {
  version++;
});
</script>

<template>
  <UCard :id="`report-${caseId}`" class="hr-card scroll-mt-6">
    <USkeleton v-if="loading" class="h-64 w-full" />
    <div v-else class="space-y-5">
      <div v-if="error" class="space-y-2">
        <UAlert color="error" :description="error" /><UButton
          label="Rifresko raportin"
          variant="outline"
          :disabled="busy"
          @click="load"
        />
      </div>
      <template v-if="item">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <h3 class="font-semibold text-highlighted">
              {{ item.details.report_date }} · {{ item.details.project_name }}
            </h3>
            <p class="mt-1 text-xs text-muted">
              Dorëzuar më {{ formatReportSubmission(item.created_at) }} · Data e
              raportit mbetet e pandryshuar.
            </p>
          </div>
          <HrStateBadge :state="item.state" />
        </div>
        <template v-if="canCorrect">
          <UAlert
            color="warning"
            title="Çfarë duhet përmirësuar?"
            :description="
              returnEvent?.comment ||
              'Komenti i kthimit nuk është i disponueshëm. Kontakto HR-në për sqarim.'
            "
          />
          <p v-if="returnEvent" class="text-xs text-muted">
            {{ returnEvent.actor_name }} ·
            {{ formatReportSubmission(returnEvent.created_at) }}
          </p>
          <form class="space-y-5" @submit.prevent="resubmit">
            <fieldset :disabled="busy" class="grid gap-5 sm:grid-cols-2">
              <UFormField label="Data e raportit"
                ><UInput
                  :model-value="item.details.report_date"
                  readonly
                  class="w-full"
              /></UFormField>
              <UFormField
                v-for="field in reportFields"
                :key="field.key"
                :label="field.label"
                :required="field.required"
                :class="field.long ? 'sm:col-span-2' : ''"
              >
                <UTextarea
                  v-if="field.long"
                  v-model="form[field.key]"
                  :rows="3"
                  :required="field.required"
                  class="w-full"
                />
                <USelect
                  v-else-if="field.key === 'project_status'"
                  v-model="form[field.key]"
                  :items="reportProjectStatuses"
                  class="w-full"
                />
                <UInput
                  v-else-if="field.key === 'hours_worked'"
                  v-model="form[field.key]"
                  type="number"
                  min="0"
                  max="24"
                  step="0.5"
                  required
                  class="w-full"
                />
                <UInput
                  v-else
                  v-model="form[field.key]"
                  :required="field.required"
                  class="w-full"
                />
              </UFormField>
            </fieldset>
            <div class="flex justify-end">
              <UButton
                type="submit"
                label="Ridërgo për shqyrtim"
                icon="i-lucide-send"
                :loading="busy"
              />
            </div>
          </form>
        </template>
        <UAlert
          v-else
          color="info"
          title="Ky raport nuk pret më përmirësim"
          description="Gjendja ka ndryshuar. Hape te Raportet e fundit për të ndjekur vendimin."
        />
      </template>
    </div>
  </UCard>
</template>
