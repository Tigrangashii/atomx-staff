<script setup lang="ts">
import type { HrCase, StaffRole } from "~~/shared/types/hr";
import {
  canReportEquipmentReturn,
  canReviewEquipmentReturn,
  equipmentDevices,
  equipmentReturnError,
  equipmentReturnLabels,
  equipmentToday,
  goalOutcomeLabels,
  type EquipmentReturnReport,
} from "~~/shared/utils/equipment-return";

const props = withDefaults(
  defineProps<{
    item: HrCase;
    role: StaffRole;
    actorId: string;
    mode?: "details" | "report" | "review";
  }>(),
  { mode: "details" },
);
const emit = defineEmits<{
  changed: [];
  refresh: [];
  cancel: [];
  busyChange: [value: boolean];
}>();
const formId = useId();
const busy = ref(false);
const error = ref("");
const editing = ref(false);
const reviewComment = ref("");
const today = equipmentToday();
const devices = computed(() => equipmentDevices(props.item.details));
const saved = computed(() => props.item.equipment_return);
const earliest = computed(() =>
  new Date(props.item.created_at).toLocaleDateString("en-CA", {
    timeZone: "Europe/Budapest",
  }),
);
const canSubmit = computed(
  () =>
    props.mode === "report" &&
    canReportEquipmentReturn(props.item, props.actorId),
);
const canReview = computed(
  () =>
    props.mode === "review" &&
    canReviewEquipmentReturn(props.item, props.role, props.actorId),
);
const report = reactive<EquipmentReturnReport>({
  actual_return_date: today,
  conditions: [],
  work_report: "",
  goal_outcome: "",
  goal_explanation: "",
  office_delivered: false,
});
// Parent keys this component by ID/revision: no draft can bleed into another case.
function startReport() {
  if (!canSubmit.value) return;
  const previous = saved.value?.report;
  Object.assign(report, {
    actual_return_date: previous?.actual_return_date || equipmentToday(),
    conditions: devices.value.map((device) => {
      const old = previous?.conditions.find(
        (row) => row.equipment_type === device.value,
      );
      return {
        equipment_type: device.value,
        condition: old?.condition || "",
        problem_description: old?.problem_description || "",
      };
    }),
    work_report: previous?.work_report || "",
    goal_outcome: previous?.goal_outcome || "",
    goal_explanation: previous?.goal_explanation || "",
    office_delivered: false,
  });
  error.value = "";
  editing.value = true;
}
async function save(action: "submit" | "confirm" | "request_correction") {
  if (busy.value) return;
  if (action === "submit" ? !canSubmit.value : !canReview.value) return;
  error.value =
    action === "submit"
      ? equipmentReturnError(report, props.item.details, earliest.value)
      : action === "request_correction" && !reviewComment.value.trim()
        ? "Shëno çfarë duhet plotësuar në raport."
        : "";
  if (error.value) return;
  busy.value = true;
  try {
    await $fetch(`/api/hr/cases/${props.item.id}/equipment-return`, {
      method: "PATCH",
      body: {
        revision: props.item.revision,
        action,
        ...(action === "submit"
          ? { report }
          : { comment: reviewComment.value }),
      },
    });
    editing.value = false;
    emit("changed");
  } catch (e: any) {
    error.value =
      e.data?.message ||
      "Kthimi nuk u ruajt. Provo përsëri ose rifresko detajet.";
  } finally {
    busy.value = false;
  }
}
watch(busy, (value) => emit("busyChange", value), { flush: "sync" });
watch(
  () => [props.item.id, props.item.revision, props.mode],
  () => {
    editing.value = false;
    if (canSubmit.value) startReport();
  },
  { immediate: true },
);
</script>

<template>
  <section
    v-if="item.kind === 'equipment' && item.state === 'approved'"
    class="space-y-4"
    :class="
      mode === 'details'
        ? 'rounded-xl border border-default bg-default p-4 sm:p-5'
        : ''
    "
  >
    <div class="space-y-1">
      <h4 class="flex items-center gap-2 font-semibold text-highlighted">
        <UIcon
          name="i-lucide-package-check"
          class="size-5 text-primary"
        />Kthimi i pajisjeve
      </h4>
      <p
        class="text-sm"
        :class="saved?.state === 'confirmed' ? 'text-success' : 'text-muted'"
      >
        {{ equipmentReturnLabels[saved?.state || "pending"] }}
      </p>
      <p v-if="!saved" class="text-xs text-muted">
        Pas dorëzimit në zyrë, punëtori raporton kthimin dhe HR verifikon
        pranimin. Aprovimi i kërkesës mbetet i pandryshuar.
      </p>
    </div>
    <div v-if="error" class="space-y-2">
      <UAlert color="error" :description="error" />
      <UButton
        label="Rifresko detajet"
        variant="ghost"
        :disabled="busy"
        @click="emit('refresh')"
      />
    </div>
    <UAlert
      v-if="saved?.state === 'correction_requested'"
      color="warning"
      title="Plotëso raportin e kthimit"
      :description="saved.review_comment || ''"
    />
    <div v-if="saved && !editing" class="space-y-4 text-sm">
      <dl class="space-y-3">
        <div>
          <dt class="text-xs text-muted">Data reale e kthimit</dt>
          <dd class="mt-1 font-medium">
            {{ saved.report.actual_return_date }}
          </dd>
        </div>
        <div
          v-for="row in saved.report.conditions"
          :key="row.equipment_type"
          class="rounded-lg border border-default p-3"
        >
          <dt class="font-medium">
            {{
              devices.find((device) => device.value === row.equipment_type)
                ?.label || row.equipment_type
            }}
          </dt>
          <dd
            class="mt-1"
            :class="
              row.condition === 'problem' ? 'text-warning' : 'text-success'
            "
          >
            {{ row.condition === "good" ? "Në rregull" : "Me problem" }}
          </dd>
          <dd
            v-if="row.problem_description"
            class="mt-1 whitespace-pre-wrap break-words"
          >
            {{ row.problem_description }}
          </dd>
        </div>
        <div>
          <dt class="text-xs text-muted">Çfarë pune realizove me pajisjet?</dt>
          <dd class="mt-1 whitespace-pre-wrap break-words">
            {{ saved.report.work_report }}
          </dd>
        </div>
        <div>
          <dt class="text-xs text-muted">A e përmbushe qëllimin e kërkesës?</dt>
          <dd class="mt-1">
            {{ goalOutcomeLabels[saved.report.goal_outcome] }}
          </dd>
          <dd
            v-if="saved.report.goal_explanation"
            class="mt-1 whitespace-pre-wrap break-words"
          >
            {{ saved.report.goal_explanation }}
          </dd>
        </div>
        <div>
          <dt class="text-xs text-muted">Deklarimi i punëtorit</dt>
          <dd class="mt-1">Pajisjet e listuara janë dorëzuar në zyrë.</dd>
        </div>
        <div v-if="saved.reviewer_name">
          <dt class="text-xs text-muted">Shqyrtuar nga HR</dt>
          <dd class="mt-1">
            {{ saved.reviewer_name }} ·
            {{
              saved.reviewed_at
                ? new Date(saved.reviewed_at).toLocaleString("sq-AL")
                : ""
            }}
          </dd>
          <dd
            v-if="
              saved.review_comment && saved.state !== 'correction_requested'
            "
            class="mt-1 whitespace-pre-wrap break-words"
          >
            {{ saved.review_comment }}
          </dd>
        </div>
      </dl>
      <p v-if="saved.state === 'submitted'" class="text-xs text-muted">
        Raporti është ruajtur. Kthimi ende nuk është konfirmuar nga HR.
      </p>
    </div>
    <form
      v-if="canSubmit && editing"
      class="space-y-4"
      @submit.prevent="save('submit')"
    >
      <fieldset :disabled="busy" class="space-y-4">
        <UFormField label="Data reale e kthimit" required
          ><UInput
            v-model="report.actual_return_date"
            type="date"
            :min="earliest"
            :max="today"
            required
            class="w-full"
        /></UFormField>
        <fieldset
          v-for="(row, index) in report.conditions"
          :key="row.equipment_type"
          class="space-y-3 rounded-lg border border-default p-3"
        >
          <legend class="px-1 text-sm font-semibold">
            {{
              devices.find((device) => device.value === row.equipment_type)
                ?.label
            }}
            *
          </legend>
          <div class="flex flex-wrap gap-4">
            <label class="flex cursor-pointer items-center gap-2 text-sm"
              ><input
                v-model="row.condition"
                type="radio"
                :name="`${formId}-condition-${index}`"
                value="good"
                required
                class="accent-blue-600"
              />Në rregull</label
            >
            <label class="flex cursor-pointer items-center gap-2 text-sm"
              ><input
                v-model="row.condition"
                type="radio"
                :name="`${formId}-condition-${index}`"
                value="problem"
                required
                class="accent-blue-600"
              />Me problem</label
            >
          </div>
          <UFormField
            v-if="row.condition === 'problem'"
            label="Përshkrimi i problemit"
            required
            ><UTextarea
              v-model="row.problem_description"
              :rows="2"
              :maxlength="2000"
              required
              class="w-full"
          /></UFormField>
        </fieldset>
        <UFormField label="Çfarë pune realizove me pajisjet?" required
          ><UTextarea
            v-model="report.work_report"
            :rows="4"
            :maxlength="4000"
            required
            class="w-full"
        /></UFormField>
        <fieldset class="space-y-2">
          <legend class="mb-2 text-sm font-medium">
            A e përmbushe qëllimin e kërkesës? *
          </legend>
          <div class="flex flex-wrap gap-4">
            <label
              v-for="(label, value) in goalOutcomeLabels"
              :key="value"
              class="flex cursor-pointer items-center gap-2 text-sm"
              ><input
                v-model="report.goal_outcome"
                type="radio"
                :name="`${formId}-goal`"
                :value="value"
                required
                class="accent-blue-600"
              />{{ label }}</label
            >
          </div>
        </fieldset>
        <UFormField
          v-if="report.goal_outcome && report.goal_outcome !== 'yes'"
          label="Shpjego çfarë mbeti pa u realizuar dhe pse"
          required
          ><UTextarea
            v-model="report.goal_explanation"
            :rows="3"
            :maxlength="2000"
            required
            class="w-full"
        /></UFormField>
        <UCheckbox
          v-model="report.office_delivered"
          label="Konfirmoj se pajisjet e listuara i kam dorëzuar në zyrë"
          required
        />
      </fieldset>
      <div class="flex flex-wrap justify-end gap-2">
        <UButton
          label="Anulo"
          variant="ghost"
          :disabled="busy"
          @click="emit('cancel')"
        /><UButton
          type="submit"
          label="Dërgo raportin e kthimit"
          :loading="busy"
        />
      </div>
    </form>
    <form
      v-if="canReview"
      class="space-y-3 border-t border-default pt-4"
      @submit.prevent="save('confirm')"
    >
      <p class="text-sm font-medium">Verifikimi nga HR</p>
      <p class="text-xs text-muted">
        Konfirmo vetëm pasi t’i kesh pranuar pajisjet dhe verifikuar raportin,
        përfshirë problemet e deklaruara.
      </p>
      <UFormField
        label="Komenti i HR"
        description="I detyrueshëm kur kërkon plotësim."
        ><UTextarea
          v-model="reviewComment"
          :maxlength="2000"
          :rows="3"
          :disabled="busy"
          class="w-full"
      /></UFormField>
      <div class="flex flex-wrap gap-2">
        <UButton
          label="Kërko plotësim"
          color="warning"
          variant="soft"
          :disabled="busy"
          @click="save('request_correction')"
        /><UButton
          type="submit"
          label="Konfirmo pranimin dhe mbyll kthimin"
          :loading="busy"
        />
      </div>
    </form>
  </section>
</template>
