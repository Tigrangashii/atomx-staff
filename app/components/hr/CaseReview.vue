<script setup lang="ts">
import {
  actionLabels,
  allowedReviewActions,
  caseStateLabels,
  type HrCase,
  type HrEvent,
  type ReviewAction,
} from "~~/shared/types/hr";
import { equipmentLabel } from "~~/shared/utils/equipment";
import { equipmentReturnRows } from "~~/shared/utils/equipment-return";
const props = withDefaults(
  defineProps<{
    caseId: string;
    allowPrint?: boolean;
    simplified?: boolean;
  }>(),
  { allowPrint: true, simplified: false },
);
const decisionFormId = useId();
const emit = defineEmits<{ changed: []; close: [] }>();
const { config } = useHrWorkflow();
const { print, canPrint } = useHrPrint();
const item = ref<HrCase | null>(null);
const history = ref<HrEvent[]>([]);
const { page: historyPage, pageRows: pagedHistory } = useHrPagination(history);
const files = ref<{ id: string; file_name: string }[]>([]);
const action = ref<ReviewAction>("approve");
const comment = ref("");
const protocol = ref("");
const error = ref("");
const busy = ref(false);
const confirmingEscalation = ref(false);
const decisionDesign: Record<
  ReviewAction,
  { icon: string; description: string; active: string }
> = {
  approve: {
    icon: "i-lucide-circle-check",
    description: "Të dhënat janë të sakta dhe pranohen.",
    active: "border-success bg-success/5 text-success",
  },
  return: {
    icon: "i-lucide-rotate-cw",
    description: "Kthehet për plotësim dhe ridorëzim me koment.",
    active: "border-warning bg-warning/5 text-warning",
  },
  reject: {
    icon: "i-lucide-circle-x",
    description: "Nuk pranohet. Shëno arsyen e refuzimit.",
    active: "border-error bg-error/5 text-error",
  },
  escalate: {
    icon: "i-lucide-send",
    description: "Kërko shqyrtim shtesë; vendimin e merr Drejtori.",
    active: "border-primary bg-primary/5 text-primary",
  },
  start_review: {
    icon: "i-lucide-clipboard-check",
    description: "Hap shqyrtimin e këtij raporti historik.",
    active: "border-primary bg-primary/5 text-primary",
  },
};
const longFields = [
  "content",
  "completed_tasks",
  "tomorrow_plan",
  "reason",
  "description",
  "problems",
];
const metadataFields = computed(() =>
  visibleFields.value.filter(([key]) => !longFields.includes(key)),
);
const contentFields = computed(() =>
  visibleFields.value.filter(([key]) => longFields.includes(key)),
);
const lastDecision = computed(() =>
  [...history.value]
    .sort((a, b) => b.created_at.localeCompare(a.created_at))
    .find((entry) =>
      ["approve", "return", "reject", "escalate"].includes(entry.action),
    ),
);
const requiresComment = computed(() =>
  ["return", "reject", "escalate"].includes(action.value),
);
function beginDecision() {
  if (requiresComment.value && !comment.value.trim()) {
    error.value = "Shëno arsyen e vendimit.";
    return;
  }
  if (action.value === "escalate") {
    confirmingEscalation.value = true;
    return;
  }
  save();
}
watch(action, () => {
  confirmingEscalation.value = false;
});
const reviewActionLabels: Record<ReviewAction, string> = {
  start_review: "Fillo shqyrtimin",
  approve: "Aprovo",
  return: "Kthe për përmirësim",
  reject: "Refuzo",
  escalate: "Dërgo te Drejtori",
};
const edit = ref<Record<string, any> | null>(null);
const actions = computed(() =>
  item.value
    ? allowedReviewActions(item.value, config.value.role, config.value.actorId)
    : [],
);
const canResubmit = computed(
  () =>
    item.value?.state === "returned" &&
    item.value.kind !== "disciplinary" &&
    item.value.employee_id === config.value.actorId,
);
const fieldLabels: Record<string, string> = {
  project_name: "Projekti",
  report_date: "Data e raportit",
  content: "Çka punove sot?",
  completed_tasks: "Detyrat e përfunduara",
  problems: "Problemet",
  hours_worked: "Orët",
  tomorrow_plan: "Plani për nesër",
  project_status: "Statusi i projektit",
  leave_type: "Lloji i pushimit",
  start_date: "Nga",
  end_date: "Deri / kthimi",
  reason: "Arsyeja",
  equipment_type: "Pajisja",
  equipment_types: "Pajisjet",
  description: "Përshkrimi",
  request_date: "Data e kërkesës",
  pickup_date: "Marrja e planifikuar",
  return_date: "Kthimi i planifikuar",
  action_type: "Lloji i masës",
  incident_date: "Data e ngjarjes",
  protocol_number: "Numri i protokollit",
  leave_deduction_days: "Ditë për zbritje nga pushimi vjetor",
};
const valueLabels: Record<string, string> = {
  annual: "Pushim vjetor",
  sick: "Pushim mjekësor",
  unpaid: "Pa pagesë",
  other: "Tjetër",
  laptop: "Laptop",
  suspension: "Suspendim",
  warning: "Paralajmërim",
  written_warning: "Vërejtje me shkrim",
};
const visibleFields = computed(() =>
  Object.keys(fieldLabels)
    .filter(
      (key) =>
        item.value?.details[key] !== undefined &&
        item.value?.details[key] !== null &&
        item.value?.details[key] !== "" &&
        !(
          key === "request_date" &&
          item.value?.kind === "equipment" &&
          item.value.details.pickup_date
        ) &&
        !(
          key === "equipment_type" &&
          Array.isArray(item.value?.details.equipment_types)
        ),
    )
    .map((key) => [key, item.value!.details[key]] as [string, any]),
);
const editableFields = computed(() => {
  const keys =
    item.value?.kind === "report"
      ? [
          "project_name",
          "content",
          "completed_tasks",
          "problems",
          "hours_worked",
          "project_status",
          "tomorrow_plan",
        ]
      : item.value?.kind === "leave"
        ? ["leave_type", "start_date", "end_date", "reason"]
        : [];
  return keys;
});
function fieldLabel(key: string) {
  return key === "end_date" && item.value?.kind === "disciplinary"
    ? "Deri (dita e fundit e masës)"
    : fieldLabels[key];
}
function fieldValue(key: string, value: unknown) {
  return key === "equipment_type" || key === "equipment_types"
    ? equipmentLabel({ [key]: value })
    : valueLabels[String(value)] || String(value);
}
let loadVersion = 0;
async function load() {
  const version = ++loadVersion;
  error.value = "";
  try {
    const data = await $fetch<{
      item: HrCase;
      history: HrEvent[];
      files: { id: string; file_name: string }[];
    }>(`/api/hr/cases/${props.caseId}`);
    if (version !== loadVersion) return;
    item.value = data.item;
    history.value = data.history;
    files.value = data.files;
    protocol.value = data.item.details.protocol_number || "";
    action.value =
      allowedReviewActions(
        data.item,
        config.value.role,
        config.value.actorId,
      )[0] || "approve";
  } catch (e: any) {
    if (version === loadVersion)
      error.value = e.data?.message || "Detajet nuk u ngarkuan.";
  }
}
async function save() {
  if (!item.value || busy.value) return;
  if (requiresComment.value && !comment.value.trim()) {
    error.value = "Shëno arsyen e vendimit.";
    return;
  }
  busy.value = true;
  error.value = "";
  try {
    await $fetch(`/api/hr/cases/${item.value.id}/review`, {
      method: "PATCH",
      body: {
        revision: item.value.revision,
        action: action.value,
        comment: comment.value,
        protocol: protocol.value,
      },
    });
    comment.value = "";
    confirmingEscalation.value = false;
    await load();
    emit("changed");
  } catch (e: any) {
    error.value = e.data?.message || "Vendimi nuk u ruajt.";
  } finally {
    busy.value = false;
  }
}
async function resubmit() {
  if (!item.value || !edit.value || !canResubmit.value) return;
  busy.value = true;
  error.value = "";
  try {
    await $fetch(`/api/hr/cases/${item.value.id}/resubmit`, {
      method: "PATCH",
      body: { revision: item.value.revision, details: edit.value },
    });
    edit.value = null;
    await load();
    emit("changed");
  } catch (e: any) {
    error.value = e.data?.message || "Ridërgimi dështoi.";
  } finally {
    busy.value = false;
  }
}
function printCase() {
  if (!item.value || !props.allowPrint) return;
  print(
    item.value.kind === "disciplinary"
      ? "Detajet e masës disiplinore"
      : "Detajet dhe vendimi",
    [
      {
        title: item.value.employee_name,
        layout: item.value.kind === "report" ? "stacked" : undefined,
        metadata:
          item.value.kind === "report"
            ? [
                ...(item.value.state === "legacy"
                  ? []
                  : [["Statusi", caseStateLabels[item.value.state]]]),
                ["Hapi", item.value.stage === "hr" ? "HR" : "Drejtori"],
                [
                  "Vendimi i HR",
                  item.value.hr_decision
                    ? actionLabels[item.value.hr_decision]
                    : "—",
                ],
                [
                  "Vendimi i Drejtorit",
                  item.value.director_decision
                    ? actionLabels[item.value.director_decision]
                    : "—",
                ],
                ...metadataFields.value.map(([k, v]) => [
                  fieldLabel(k),
                  fieldValue(k, v),
                ]),
              ]
            : undefined,
        rows:
          item.value.kind === "report"
            ? contentFields.value.map(([k, v]) => [fieldLabel(k), String(v)])
            : [
                [
                  "Statusi",
                  item.value.kind === "disciplinary" &&
                  item.value.details.issuance_mode === "hr_direct"
                    ? "E caktuar nga HR"
                    : caseStateLabels[item.value.state],
                ],
                ...(item.value.kind !== "disciplinary"
                  ? [
                      ["Hapi", item.value.stage === "hr" ? "HR" : "Drejtori"],
                      [
                        "Vendimi i HR",
                        item.value.hr_decision
                          ? actionLabels[item.value.hr_decision]
                          : "—",
                      ],
                      [
                        "Vendimi i Drejtorit",
                        item.value.director_decision
                          ? actionLabels[item.value.director_decision]
                          : "—",
                      ],
                    ]
                  : []),
                ...visibleFields.value.map(([k, v]) => [
                  fieldLabel(k),
                  fieldValue(k, v),
                ]),
                ...(item.value.kind === "equipment" &&
                item.value.state === "approved"
                  ? equipmentReturnRows(
                      item.value.equipment_return,
                      item.value.details,
                    )
                  : []),
              ],
      },
      {
        title: "Historiku i shqyrtimit",
        headers: ["Data", "Nga", "Veprimi", "Komenti"],
        rows: history.value.map((e) => [
          new Date(e.created_at).toLocaleString("sq-AL"),
          e.actor_name,
          actionLabels[e.action] || e.action,
          e.comment,
        ]),
      },
    ],
  );
}
async function upload(event: Event) {
  const file = (event.target as HTMLInputElement).files?.[0];
  if (!file || !item.value) return;
  busy.value = true;
  error.value = "";
  try {
    const body = new FormData();
    body.append("file", file);
    await $fetch(`/api/hr/cases/${item.value.id}/files`, {
      method: "POST",
      body,
    });
    await load();
  } catch (e: any) {
    error.value = e.data?.message || "Ngarkimi dështoi.";
  } finally {
    busy.value = false;
  }
}
async function openFile(id: string) {
  try {
    const data = await $fetch<{ url: string }>(`/api/hr/files/${id}`);
    window.open(data.url, "_blank", "noopener,noreferrer");
  } catch (e: any) {
    error.value = e.data?.message || "Dokumenti nuk u hap.";
  }
}
watch(
  () => props.caseId,
  () => {
    edit.value = null;
    comment.value = "";
    confirmingEscalation.value = false;
    item.value = null;
    error.value = "";
    load();
  },
  { immediate: true },
);
</script>
<template>
  <div class="hr-review flex h-full min-h-0 flex-col">
    <div class="min-h-0 flex-1 space-y-5 overflow-y-auto p-4 sm:p-6">
      <div v-if="error" class="space-y-2">
        <UAlert color="error" :description="error" /><UButton
          label="Rifresko detajet"
          icon="i-lucide-refresh-cw"
          variant="ghost"
          :disabled="busy"
          @click="load"
        />
      </div>
      <USkeleton v-if="!item && !error" class="h-48 w-full" />
      <template v-else-if="item">
        <UAlert
          v-if="item.state === 'returned' && item.kind !== 'disciplinary'"
          color="warning"
          variant="subtle"
          icon="i-lucide-rotate-cw"
          title="Kthyer për përmirësim"
          :description="
            canResubmit
              ? 'Lexo arsyen e vendimit, përmirëso të dhënat dhe ridërgo të njëjtin raport/kërkesë. Versioni dhe komenti i mëparshëm ruhen në historik.'
              : 'Në pritje që autori të korrigjojë të dhënat dhe t’i ridërgojë për shqyrtim.'
          "
        />
        <div class="flex flex-wrap items-center justify-between gap-3">
          <UBadge
            v-if="
              item.kind === 'disciplinary' &&
              item.details.issuance_mode === 'hr_direct'
            "
            color="success"
            variant="subtle"
            label="E caktuar nga HR"
          />
          <HrStateBadge v-else :state="item.state" /><UButton
            v-if="canPrint && allowPrint"
            icon="i-lucide-printer"
            label="Print"
            variant="outline"
            @click="printCase"
          />
        </div>
        <UAlert
          v-if="
            item.kind === 'disciplinary' &&
            item.details.issuance_mode !== 'hr_direct'
          "
          color="info"
          variant="subtle"
          icon="i-lucide-history"
          title="Regjistrim historik"
          description="Kjo masë vjen nga procesi i vjetër. Historiku dhe zbritjet ekzistuese ruhen pa ndryshim; aprovimi dhe ridërgimi nuk janë më të disponueshme."
        />
        <UAlert
          v-if="
            !actions.length &&
            item.kind !== 'disciplinary' &&
            ['submitted', 'under_review'].includes(item.state)
          "
          color="info"
          variant="subtle"
          icon="i-lucide-clock-3"
          :title="
            item.stage === 'director'
              ? 'Në pritje te Drejtori'
              : 'Në pritje te HR'
          "
          :description="
            item.stage === 'director'
              ? 'Kërkesa është dërguar te Drejtori për vendim. HR nuk e merr vendimin në këtë hap.'
              : 'Kërkesa pret shqyrtimin nga HR. Punëtori do të njoftohet për vendimin.'
          "
        />
        <div
          :class="
            simplified
              ? 'space-y-5 rounded-xl border border-default bg-default p-4 sm:p-5'
              : 'space-y-5'
          "
        >
          <div
            :class="
              simplified
                ? ''
                : 'rounded-xl border border-default bg-default p-4 sm:p-5'
            "
          >
            <dl class="grid grid-cols-2 gap-5">
              <div class="col-span-2">
                <dt class="text-xs text-muted">Punëtori</dt>
                <dd class="mt-1 font-semibold text-highlighted">
                  <HrPerson
                    :name="item.employee_name"
                    :employee-id="item.employee_id"
                    :photo="item.employee?.avatar_url"
                  />
                </dd>
              </div>
              <div
                v-for="[key, value] in metadataFields"
                :key="key"
                :class="
                  key === 'project_name' ? 'col-span-2 sm:col-span-1' : ''
                "
              >
                <dt class="text-xs font-medium text-muted">
                  {{ fieldLabel(key) }}
                </dt>
                <dd
                  class="mt-1 whitespace-pre-wrap break-words text-sm font-medium text-highlighted"
                >
                  {{ fieldValue(key, value) }}
                </dd>
              </div>
            </dl>
            <div
              v-if="!simplified && item.kind !== 'disciplinary'"
              class="mt-5 flex flex-wrap items-center justify-between gap-3 border-t border-default pt-4"
            >
              <span class="text-xs text-muted">Hapi i aprovimit</span
              ><HrApprovalSteps :item="item" />
            </div>
          </div>
          <div
            v-if="contentFields.length"
            :class="
              simplified
                ? 'space-y-4 border-t border-default pt-5'
                : 'space-y-4 rounded-xl border border-default bg-default p-4 sm:p-5'
            "
          >
            <h4 class="flex items-center gap-2 font-semibold text-highlighted">
              <UIcon name="i-lucide-file-text" class="size-4 text-primary" />{{
                item.kind === "report"
                  ? "Përmbajtja e raportit"
                  : "Përmbajtja e kërkesës"
              }}
            </h4>
            <div
              :class="
                simplified
                  ? 'space-y-4'
                  : 'max-h-80 space-y-4 overflow-y-auto rounded-lg bg-elevated/50 p-4'
              "
            >
              <div v-for="[key, value] in contentFields" :key="key">
                <p class="mb-1 text-xs font-semibold text-muted">
                  {{ fieldLabel(key) }}
                </p>
                <p
                  class="whitespace-pre-wrap break-words text-sm leading-relaxed text-highlighted"
                >
                  {{ value }}
                </p>
              </div>
            </div>
          </div>
        </div>
        <div
          v-if="lastDecision"
          class="rounded-xl border bg-default p-4"
          :class="
            lastDecision.action === 'approve'
              ? 'border-success/30'
              : lastDecision.action === 'reject'
                ? 'border-error/30'
                : 'border-warning/30'
          "
        >
          <p class="text-xs font-medium text-muted">
            Vendimi i fundit i regjistruar
          </p>
          <p class="flex items-center gap-2 font-semibold">
            <UIcon
              :name="decisionDesign[lastDecision.action as ReviewAction].icon"
              class="size-5"
              :class="
                lastDecision.action === 'approve'
                  ? 'text-success'
                  : lastDecision.action === 'reject'
                    ? 'text-error'
                    : 'text-warning'
              "
            />{{ actionLabels[lastDecision.action] }}
          </p>
          <p class="mt-2 text-xs text-muted">
            {{ lastDecision.actor_name }} ·
            {{ new Date(lastDecision.created_at).toLocaleString("sq-AL") }}
          </p>
          <p
            v-if="lastDecision.comment"
            class="mt-2 whitespace-pre-wrap break-words text-sm"
          >
            {{ lastDecision.comment }}
          </p>
        </div>
        <div
          v-if="
            files.length ||
            (item.kind === 'disciplinary' &&
              config.role === 'manager' &&
              ['submitted', 'returned', 'approved'].includes(item.state))
          "
          class="space-y-3 rounded-xl border border-default bg-default p-4"
        >
          <h4 class="font-semibold">Dokumentet mbështetëse</h4>
          <UButton
            v-for="file in files"
            :key="file.id"
            icon="i-lucide-file"
            :label="file.file_name"
            variant="soft"
            @click="openFile(file.id)"
          /><input
            v-if="
              config.role === 'manager' &&
              item.kind === 'disciplinary' &&
              ['submitted', 'returned', 'approved'].includes(item.state)
            "
            type="file"
            class="block w-full rounded-lg border border-dashed border-default bg-elevated/40 p-3 text-xs text-muted file:mr-3 file:cursor-pointer file:rounded-md file:border-0 file:bg-primary/10 file:px-3 file:py-2 file:text-xs file:font-medium file:text-primary"
            accept="application/pdf,image/png,image/jpeg"
            :disabled="busy"
            aria-label="Ngarko dokument mbështetës, maksimumi 10MB"
            @change="upload"
          />
          <p class="text-xs text-muted">PDF, JPG, PNG · maksimumi 10MB</p>
        </div>
        <HrEquipmentReturn
          v-if="item.kind === 'equipment' && item.state === 'approved'"
          :key="`${item.id}:${item.revision}`"
          :item="item"
          :role="config.role"
          :actor-id="config.actorId"
          mode="details"
        />
        <form
          v-if="actions.length"
          :id="decisionFormId"
          class="space-y-4 rounded-xl border border-default bg-default p-4 sm:p-5"
          @submit.prevent="beginDecision"
        >
          <h4 class="font-semibold text-highlighted">
            Vendimi i {{ config.role === "manager" ? "HR-së" : "Drejtorit" }}
          </h4>
          <label
            v-for="option in actions"
            :key="option"
            class="flex cursor-pointer items-start gap-3 rounded-xl border p-4 transition-colors"
            :class="
              action === option
                ? decisionDesign[option].active
                : 'border-default hover:bg-elevated/50'
            "
            ><input
              v-model="action"
              type="radio"
              :value="option"
              :disabled="busy"
              class="mt-1 accent-blue-600"
            /><UIcon
              :name="decisionDesign[option].icon"
              class="mt-0.5 size-5 shrink-0"
            /><span
              ><span class="block text-sm font-semibold">{{
                item.kind === "equipment"
                  ? option === "approve"
                    ? "PO — Mirato kërkesën"
                    : "JO — Refuzo kërkesën"
                  : reviewActionLabels[option]
              }}</span
              ><span class="mt-1 block text-xs leading-relaxed text-muted">{{
                decisionDesign[option].description
              }}</span></span
            ></label
          ><UFormField label="Komenti / arsyeja" :required="requiresComment"
            ><UTextarea
              v-model="comment"
              :maxlength="2000"
              :required="requiresComment"
              :rows="3"
              :placeholder="
                requiresComment
                  ? 'Shëno arsyen që do t’i shfaqet punëtorit...'
                  : 'Komenti është opsional për aprovim...'
              "
              class="w-full"
            />
            <p class="mt-1 text-right text-xs text-muted">
              {{ comment.length }}/2000
            </p></UFormField
          >
          <div
            v-if="confirmingEscalation"
            class="space-y-3 rounded-xl border border-primary/30 bg-primary/5 p-4"
          >
            <p class="flex items-center gap-2 font-semibold text-primary">
              <UIcon name="i-lucide-send" />Dërgo te Drejtori për shqyrtim
            </p>
            <p class="text-sm text-muted">
              {{ item.employee_name }} · Kjo nuk e aprovon kërkesën. Drejtori do
              të njoftohet dhe do të marrë vendimin.
            </p>
            <p
              class="whitespace-pre-wrap break-words rounded-lg bg-default p-3 text-sm"
            >
              {{ comment }}
            </p>
          </div>
        </form>
        <UButton
          v-if="canResubmit && !edit"
          label="Përmirëso dhe ridërgo"
          icon="i-lucide-pencil"
          @click="edit = { ...item.details }"
        />
        <form
          v-if="edit && canResubmit"
          class="space-y-4 rounded-xl border border-default bg-default p-4"
          @submit.prevent="resubmit"
        >
          <h4 class="font-semibold">Përmirëso të dhënat</h4>
          <template v-for="key in editableFields" :key="key"
            ><UFormField v-if="key !== 'report_date'" :label="fieldLabel(key)"
              ><USelect
                v-if="key === 'project_status'"
                v-model="edit[key]"
                :items="[
                  { value: 'completed', label: 'Completed' },
                  { value: 'in_progress', label: 'In Progress' },
                  { value: 'waiting', label: 'Waiting' },
                  { value: 'blocked', label: 'Blocked' },
                ]"
                class="w-full" /><USelect
                v-else-if="key === 'leave_type'"
                v-model="edit[key]"
                :items="[
                  { label: 'Pushim vjetor', value: 'annual' },
                  { label: 'Pushim mjekësor', value: 'sick' },
                  { label: 'Pa pagesë', value: 'unpaid' },
                  { label: 'Tjetër', value: 'other' },
                ]"
                class="w-full" /><UInput
                v-else-if="key.endsWith('_date') || key === 'hours_worked'"
                v-model="edit[key]"
                :type="key === 'hours_worked' ? 'number' : 'date'"
                class="w-full" /><UTextarea
                v-else
                v-model="edit[key]"
                class="w-full" /></UFormField
          ></template>
          <div class="flex gap-3">
            <UButton
              type="submit"
              label="Ridërgo për shqyrtim"
              :loading="busy"
            /><UButton label="Anulo" variant="ghost" @click="edit = null" />
          </div>
        </form>
        <div
          v-if="!simplified"
          class="space-y-3 rounded-xl border border-default bg-default p-4"
        >
          <h4 class="font-semibold">Historiku i shqyrtimit</h4>
          <div class="overflow-x-auto">
            <table
              class="w-full text-left text-xs"
              aria-label="Historiku i shqyrtimit"
            >
              <thead class="border-b border-default text-muted">
                <tr>
                  <th class="p-2">Data / Ora</th>
                  <th class="p-2">Veprimi / Nga</th>
                  <th class="p-2">Komenti</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="entry in pagedHistory"
                  :key="entry.id"
                  class="border-b border-default align-top last:border-0"
                >
                  <td class="p-2 text-muted">
                    {{ new Date(entry.created_at).toLocaleString("sq-AL") }}
                  </td>
                  <td class="p-2">
                    <strong>{{
                      actionLabels[entry.action] || entry.action
                    }}</strong>
                    <p class="text-muted">
                      {{ entry.actor_name }} ·
                      {{
                        entry.actor_role === "owner"
                          ? "Drejtor"
                          : entry.actor_role === "manager"
                            ? "HR"
                            : entry.actor_role === "user"
                              ? "Punëtor"
                              : "Sistemi"
                      }}
                    </p>
                  </td>
                  <td class="max-w-56 whitespace-pre-wrap break-words p-2">
                    {{ entry.comment || "—" }}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <HrTableFooter
            v-model:page="historyPage"
            :total="history.length"
            :printing="false"
            test-id="case-history-footer"
          />
        </div>
      </template>
    </div>
    <div
      v-if="item && actions.length && !edit"
      class="flex shrink-0 gap-3 border-t border-default bg-default p-4 pb-[max(1rem,env(safe-area-inset-bottom))] sm:px-6"
    >
      <UButton
        :label="confirmingEscalation ? 'Kthehu' : 'Anulo'"
        color="neutral"
        variant="soft"
        class="flex-1 justify-center"
        :disabled="busy"
        @click="
          confirmingEscalation ? (confirmingEscalation = false) : emit('close')
        "
      />
      <UButton
        v-if="confirmingEscalation"
        label="Konfirmo dërgimin te Drejtori"
        icon="i-lucide-send"
        class="flex-1 justify-center"
        :loading="busy"
        @click="save"
      />
      <UButton
        v-else
        :form="decisionFormId"
        type="submit"
        :label="action === 'escalate' ? 'Vazhdo te dërgimi' : 'Ruaj vendimin'"
        :icon="
          action === 'escalate' ? 'i-lucide-arrow-right' : 'i-lucide-check'
        "
        class="flex-1 justify-center"
        :loading="busy"
      />
    </div>
  </div>
</template>
