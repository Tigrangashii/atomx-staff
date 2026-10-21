<script setup lang="ts">
import { readAllRows } from "~~/shared/utils/read-all-rows";
import { caseStateLabels, type HrCase } from "~~/shared/types/hr";
import { disciplinaryPeriodDays } from "~~/shared/utils/disciplinary-leave";
import {
  canReportEquipmentReturn,
  canReviewEquipmentReturn,
  equipmentReturnLabels,
  equipmentReturnRows,
} from "~~/shared/utils/equipment-return";
import {
  equipmentLabel,
  equipmentOptions,
  isEquipmentPeriod,
  isEquipmentSelection,
  type EquipmentType,
} from "~~/shared/utils/equipment";
const props = defineProps<{ kind: "equipment" | "disciplinary" }>();
const workflow = useHrWorkflow();
const supabase = useSupabaseClient();
const items = ref<HrCase[]>([]);
const loading = ref(true);
const saving = ref(false);
const error = ref("");
const success = ref("");
const createOpen = ref(false);
const detailOpen = ref(false);
const selectedId = ref("");
const returnCaseId = ref("");
const returnMode = ref<"report" | "review">("report");
function openReturn(item: HrCase, mode: "report" | "review") {
  const allowed =
    mode === "report"
      ? canReportEquipmentReturn(item, workflow.config.value.actorId)
      : canReviewEquipmentReturn(
          item,
          workflow.config.value.role,
          workflow.config.value.actorId,
        );
  if (!allowed) return;
  returnMode.value = mode;
  returnCaseId.value = item.id;
}
async function returnSaved() {
  success.value =
    returnMode.value === "report"
      ? "Raporti i kthimit u dërgua për verifikim te HR."
      : "Verifikimi i kthimit u ruajt.";
  await load();
}
const employees = ref<{ id: string; full_name: string }[]>([]);
const search = ref("");
const stateFilter = ref("all");
const mine = ref(false);
const canSearchEmployees = computed(() =>
  ["owner", "manager"].includes(workflow.config.value.role),
);
const title = computed(() =>
  props.kind === "equipment" ? "Kërkesa për pajisje" : "Masat disiplinore",
);
const canCreate = computed(
  () => props.kind === "equipment" || workflow.config.value.role === "manager",
);
const form = reactive({
  equipment_types: [] as EquipmentType[],
  description: "",
  pickup_date: new Date().toLocaleDateString("en-CA"),
  return_date: "",
  reason: "",
  employee_id: "",
  action_type: "warning",
  start_date: "",
  end_date: "",
  protocol_number: "",
});
const periodDays = computed(() =>
  disciplinaryPeriodDays(form.start_date, form.end_date),
);
const typeLabels: Record<string, string> = {
  other: "Tjetër",
  warning: "Paralajmërim",
  written_warning: "Vërejtje me shkrim",
  suspension: "Suspendim",
};
function toggleEquipment(value: EquipmentType, checked: boolean) {
  form.equipment_types = checked
    ? [...new Set([...form.equipment_types, value])]
    : form.equipment_types.filter((entry) => entry !== value);
}
const filters = [
  { label: "Të gjitha statuset", value: "all" },
  ...Object.entries(caseStateLabels)
    .filter(([key]) => key !== "legacy")
    .map(([value, label]) => ({
      value,
      label:
        props.kind === "disciplinary"
          ? value === "approved"
            ? "Të caktuara"
            : `${label} (historike)`
          : label,
    })),
];
const visible = computed(() =>
  items.value.filter(
    (item) =>
      (canSearchEmployees.value ||
        item.employee_id === workflow.config.value.actorId) &&
      (!canSearchEmployees.value ||
        stateFilter.value === "all" ||
        item.state === stateFilter.value) &&
      (!mine.value || item.employee_id === workflow.config.value.actorId) &&
      (!canSearchEmployees.value ||
        `${item.employee_name} ${item.details.reason} ${item.details.description || ""}`
          .toLocaleLowerCase("sq-AL")
          .includes(search.value.toLocaleLowerCase("sq-AL"))),
  ),
);
const overview = computed(() =>
  props.kind === "disciplinary"
    ? [
        {
          label: "Masa gjithsej",
          value: items.value.length,
          icon: "i-lucide-shield-check",
        },
        {
          label: "Të caktuara nga HR",
          value: items.value.filter(
            (item) => item.details.issuance_mode === "hr_direct",
          ).length,
          icon: "i-lucide-circle-check",
          tone: "success" as const,
        },
        {
          label: "Suspendime",
          value: items.value.filter(
            (item) => item.details.action_type === "suspension",
          ).length,
          icon: "i-lucide-calendar-days",
          tone: "warning" as const,
        },
        {
          label: "Regjistrime historike",
          value: items.value.filter(
            (item) => item.details.issuance_mode !== "hr_direct",
          ).length,
          icon: "i-lucide-history",
        },
      ]
    : [
        {
          label: "Kërkesa gjithsej",
          value: items.value.length,
          icon:
            props.kind === "equipment"
              ? "i-lucide-monitor"
              : "i-lucide-shield-check",
        },
        {
          label: "Në shqyrtim",
          value: items.value.filter((item) =>
            ["submitted", "under_review"].includes(item.state),
          ).length,
          icon: "i-lucide-clock-3",
          tone: "warning" as const,
        },
        {
          label: "Të aprovuara",
          value: items.value.filter((item) => item.state === "approved").length,
          icon: "i-lucide-circle-check",
          tone: "success" as const,
        },
        {
          label: "Të refuzuara",
          value: items.value.filter((item) => item.state === "rejected").length,
          icon: "i-lucide-circle-x",
          tone: "neutral" as const,
        },
      ],
);
const { page, pageRows } = useHrPagination(visible);
const {
  selectedIds,
  selectedRows,
  allSelected,
  partiallySelected,
  toggle,
  toggleAll,
  clearSelection,
} = useHrSelection(visible, pageRows);
let loadVersion = 0;
let employeeVersion = 0;
const employeesLoading = ref(false);
let employeesPending: Promise<void> | undefined;
let employeesReady = false;
async function loadEmployees() {
  if (employeesReady) return;
  if (employeesPending) return employeesPending;
  const version = employeeVersion;
  const task = (async () => {
    employeesLoading.value = true;
    try {
      const rows = await readAllRows<{ id: string; full_name: string }>(
        (from, to) =>
          supabase
            .from("profiles")
            .select("id,full_name")
            .eq("is_active", true)
            .order("full_name")
            .order("id")
            .range(from, to),
      );
      if (version !== employeeVersion) return;
      employees.value = rows;
      employeesReady = true;
    } catch (e: any) {
      if (version === employeeVersion)
        error.value = e.message || "Punëtorët nuk u ngarkuan.";
    } finally {
      if (version === employeeVersion) employeesLoading.value = false;
    }
  })();
  employeesPending = task;
  await task;
  if (employeesPending === task) employeesPending = undefined;
}
watch(createOpen, (open) => {
  if (
    open &&
    props.kind === "disciplinary" &&
    workflow.config.value.role === "manager"
  )
    void loadEmployees();
});
onBeforeUnmount(() => {
  ++loadVersion;
  ++employeeVersion;
});
async function load() {
  const version = ++loadVersion;
  ++employeeVersion;
  employeesReady = false;
  employeesPending = undefined;
  loading.value = true;
  error.value = "";
  try {
    // Server scopes employees to their own cases, regardless of the client role.
    const [, rows] = await Promise.all([
      workflow.init(),
      workflow.cases(props.kind),
    ]);
    if (version !== loadVersion) return;
    items.value = rows;
    if (
      createOpen.value &&
      props.kind === "disciplinary" &&
      workflow.config.value.role === "manager"
    )
      void loadEmployees();
  } catch (e: any) {
    if (version === loadVersion)
      error.value = e.data?.message || e.message || "Të dhënat nuk u ngarkuan.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}
async function submit() {
  if (saving.value) return;
  if (
    props.kind === "equipment" &&
    !isEquipmentSelection(form.equipment_types)
  ) {
    error.value = "Zgjidh së paku një pajisje.";
    return;
  }
  if (props.kind === "equipment" && !isEquipmentPeriod(form)) {
    error.value =
      "Plotëso datën e marrjes dhe kthimit. Kthimi nuk mund të jetë para marrjes.";
    return;
  }
  if (props.kind === "disciplinary" && periodDays.value === null) {
    error.value =
      "Plotëso periudhën Nga–Deri. Data e fundit nuk mund të jetë para fillimit (maksimumi 366 ditë).";
    return;
  }
  saving.value = true;
  error.value = "";
  try {
    const item = await $fetch<HrCase>("/api/hr/cases", {
      method: "POST",
      body: {
        kind: props.kind,
        details:
          props.kind === "equipment"
            ? {
                equipment_types: [...form.equipment_types],
                pickup_date: form.pickup_date,
                return_date: form.return_date,
                reason: form.reason,
              }
            : {
                employee_id: form.employee_id,
                action_type: form.action_type,
                start_date: form.start_date,
                end_date: form.end_date,
                reason: form.reason,
                description: form.description,
                protocol_number: form.protocol_number,
              },
      },
    });
    createOpen.value = false;
    success.value =
      props.kind === "disciplinary"
        ? "Masa u caktua dhe punëtori u njoftua."
        : "U dërgua për shqyrtim.";
    form.reason = "";
    form.description = "";
    form.protocol_number = "";
    form.start_date = "";
    form.end_date = "";
    form.equipment_types = [];
    form.pickup_date = new Date().toLocaleDateString("en-CA");
    form.return_date = "";
    await load();
    selectedId.value = item.id;
    detailOpen.value = true;
  } catch (e: any) {
    error.value = e.data?.message || "Kërkesa nuk u ruajt.";
  } finally {
    saving.value = false;
  }
}
const { print, canPrint } = useHrPrint();
function printList() {
  if (!selectedRows.value.length) return;
  print(
    title.value,
    selectedRows.value.map((item) => ({
      title: item.employee_name,
      rows: [
        ["Punëtori", item.employee_name],
        [
          "Lloji",
          props.kind === "equipment"
            ? equipmentLabel(item.details)
            : typeLabels[item.details.action_type] || "—",
        ],
        ...(props.kind === "equipment"
          ? item.details.pickup_date
            ? [
                ["Marrja e planifikuar", item.details.pickup_date],
                ["Kthimi i planifikuar", item.details.return_date],
              ]
            : [["Data e kërkesës", item.details.request_date]]
          : [
              ...(!item.details.start_date
                ? [["Data", item.details.incident_date]]
                : []),
              [
                "Ditë për zbritje nga pushimi vjetor",
                item.details.leave_deduction_days ?? 0,
              ],
              ...(item.details.start_date
                ? [
                    [
                      "Periudha",
                      `${item.details.start_date} – ${item.details.end_date}`,
                    ],
                  ]
                : []),
            ]),
        ["Përshkrimi", item.details.description],
        ["Arsyeja", item.details.reason],
        [
          "Statusi",
          props.kind === "disciplinary" &&
          item.details.issuance_mode === "hr_direct"
            ? "E caktuar nga HR"
            : caseStateLabels[item.state],
        ],
        ...(props.kind === "equipment" && item.state === "approved"
          ? equipmentReturnRows(item.equipment_return, item.details)
          : []),
        ...(props.kind === "disciplinary"
          ? [["Nr. protokolli", item.details.protocol_number]]
          : []),
      ],
    })),
  );
}
onMounted(load);
</script>
<template>
  <section class="hr-page space-y-5">
    <UButton
      v-if="kind === 'disciplinary'"
      to="/leaves"
      label="Kthehu te pushimet"
      icon="i-lucide-arrow-left"
      color="neutral"
      variant="ghost"
    />
    <HrPageHeader
      :title="title"
      :description="
        kind === 'equipment'
          ? 'Kërko pajisjet që të duhen për punë dhe ndiq vendimin e HR.'
          : 'Vetëm HR cakton masat. Suspendimi zbret automatikisht ditët e punës nga pushimi vjetor; vërejtjet nuk zbresin ditë.'
      "
      :icon="
        kind === 'equipment' ? 'i-lucide-monitor' : 'i-lucide-shield-check'
      "
    >
      <UButton
        v-if="canCreate"
        :label="
          kind === 'equipment' ? 'Kërkesë e re' : 'Regjistro masë disiplinore'
        "
        icon="i-lucide-plus"
        @click="createOpen = true"
      />
    </HrPageHeader>
    <UAlert
      v-if="error"
      color="error"
      variant="subtle"
      :description="error"
    /><UAlert
      v-if="success"
      color="success"
      variant="subtle"
      icon="i-lucide-circle-check"
      :description="success"
    />
    <HrOverview v-if="!loading && canSearchEmployees" :items="overview" />
    <div
      v-if="canSearchEmployees"
      class="hr-filter-panel flex flex-wrap items-center gap-3 border border-default bg-default p-3 sm:p-4"
    >
      <UInput
        v-if="canSearchEmployees"
        v-model="search"
        icon="i-lucide-search"
        placeholder="Kërko punëtorin ose arsyen..."
        class="w-full sm:min-w-64 sm:flex-1"
      /><USelect
        v-model="stateFilter"
        :items="filters"
        aria-label="Filtro statusin"
        class="w-full sm:w-auto"
      /><UCheckbox
        v-if="workflow.config.value.role !== 'user'"
        v-model="mine"
        label="Vetëm të miat"
      /><UButton
        label="Rifresko"
        icon="i-lucide-refresh-cw"
        color="neutral"
        variant="ghost"
        :loading="loading"
        @click="load"
      />
    </div>
    <UCard class="hr-card"
      ><template #header
        ><div class="flex items-center gap-3">
          <span
            class="flex size-10 items-center justify-center rounded-xl bg-primary/10 text-primary"
            ><UIcon
              :name="
                kind === 'equipment'
                  ? 'i-lucide-monitor'
                  : 'i-lucide-shield-check'
              "
              class="size-5"
          /></span>
          <div>
            <h3 class="font-semibold">
              {{
                kind === "equipment"
                  ? "Kërkesat e dorëzuara"
                  : "Regjistri i masave disiplinore"
              }}
            </h3>
            <p class="text-xs text-muted">
              {{ visible.length }} regjistrime ·
              {{
                kind === "equipment"
                  ? "Shqyrtim nga HR"
                  : "Caktim direkt nga HR"
              }}
            </p>
          </div>
        </div></template
      >
      <USkeleton v-if="loading" class="h-40 w-full" />
      <div v-else class="hr-table-wrap">
        <table class="hr-data-table w-full min-w-[720px] text-left text-sm">
          <thead class="border-b border-default text-xs uppercase text-muted">
            <tr>
              <th v-if="canPrint" class="w-10 p-3">
                <UCheckbox
                  :model-value="
                    partiallySelected ? 'indeterminate' : allSelected
                  "
                  aria-label="Zgjidh të gjitha kërkesat e dukshme"
                  @update:model-value="toggleAll($event === true)"
                />
              </th>
              <th class="p-3">Punëtori</th>
              <th class="p-3">Lloji</th>
              <th class="p-3">Data / Periudha</th>
              <th class="p-3">Arsyeja</th>
              <th class="p-3">Statusi</th>
              <th v-if="kind === 'disciplinary'" class="p-3">Nr. protokolli</th>
              <th class="p-3">Veprime</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="item in pageRows"
              :key="item.id"
              class="border-b border-default transition-colors hover:bg-elevated/50 last:border-0"
              :class="{ 'bg-primary/5': selectedIds.includes(item.id) }"
            >
              <td v-if="canPrint" class="p-3">
                <UCheckbox
                  :model-value="selectedIds.includes(item.id)"
                  :aria-label="`Zgjidh kërkesën ${item.employee_name} ${item.details.reason}`"
                  @update:model-value="toggle(item.id, $event === true)"
                />
              </td>
              <td class="p-3">
                <HrPerson
                  :name="item.employee_name"
                  :employee-id="item.employee_id"
                  :photo="item.employee?.avatar_url"
                />
              </td>
              <td class="p-3">
                {{
                  kind === "equipment"
                    ? equipmentLabel(item.details)
                    : typeLabels[item.details.action_type]
                }}
              </td>
              <td class="whitespace-nowrap p-3 tabular-nums">
                <template
                  v-if="kind === 'equipment' && item.details.pickup_date"
                >
                  <span class="block"
                    >Marrja: {{ item.details.pickup_date }}</span
                  >
                  <span class="mt-1 block text-xs text-muted"
                    >Kthimi: {{ item.details.return_date }}</span
                  >
                </template>
                <template v-else>
                  {{
                    item.details.start_date
                      ? ""
                      : item.details.request_date || item.details.incident_date
                  }}
                  <span v-if="item.details.start_date" class="block">
                    {{ item.details.start_date }} – {{ item.details.end_date }}
                  </span>
                </template>
              </td>
              <td class="max-w-xs whitespace-pre-wrap p-3">
                {{ item.details.reason }}
              </td>
              <td class="p-3">
                <UBadge
                  v-if="
                    kind === 'disciplinary' &&
                    item.details.issuance_mode === 'hr_direct'
                  "
                  color="success"
                  variant="subtle"
                  label="E caktuar nga HR"
                />
                <HrStateBadge v-else :state="item.state" />
                <span
                  v-if="
                    kind === 'disciplinary' &&
                    item.details.issuance_mode !== 'hr_direct'
                  "
                  class="mt-1 block text-xs text-muted"
                  >Regjistrim historik</span
                >
                <span
                  v-if="
                    kind === 'disciplinary' &&
                    item.details.leave_deduction_days > 0
                  "
                  class="mt-2 block text-xs text-muted"
                >
                  {{ item.details.leave_deduction_days }} ditë
                  {{
                    item.state === "approved"
                      ? "të zbritura"
                      : ["rejected", "cancelled"].includes(item.state)
                        ? "të propozuara, pa zbritje"
                        : "historike, të pazbritura"
                  }}
                  nga pushimi vjetor
                </span>
                <span
                  v-if="kind === 'equipment' && item.state === 'approved'"
                  class="mt-2 block text-xs"
                  :class="
                    item.equipment_return?.state === 'confirmed'
                      ? 'text-success'
                      : 'text-muted'
                  "
                  >{{
                    equipmentReturnLabels[
                      item.equipment_return?.state || "pending"
                    ]
                  }}</span
                >
              </td>
              <td v-if="kind === 'disciplinary'" class="p-3 text-muted">
                {{ item.details.protocol_number || "—" }}
              </td>
              <td class="p-3">
                <div class="flex flex-wrap items-center gap-1.5">
                  <UButton
                    label="Shiko"
                    icon="i-lucide-eye"
                    size="xs"
                    variant="soft"
                    class="h-6 text-[11px]"
                    :ui="{ leadingIcon: 'size-3.5' }"
                    @click="
                      selectedId = item.id;
                      detailOpen = true;
                    "
                  />
                  <UButton
                    v-if="
                      canReportEquipmentReturn(
                        item,
                        workflow.config.value.actorId,
                      )
                    "
                    :label="
                      item.equipment_return?.state === 'correction_requested'
                        ? 'Plotëso raportin'
                        : 'Raporto kthimin'
                    "
                    icon="i-lucide-package-check"
                    size="xs"
                    variant="soft"
                    class="h-6 text-[11px]"
                    :ui="{ leadingIcon: 'size-3.5' }"
                    @click="openReturn(item, 'report')"
                  />
                  <UButton
                    v-else-if="
                      canReviewEquipmentReturn(
                        item,
                        workflow.config.value.role,
                        workflow.config.value.actorId,
                      )
                    "
                    label="Verifiko kthimin"
                    icon="i-lucide-clipboard-check"
                    size="xs"
                    variant="soft"
                    class="h-6 text-[11px]"
                    :ui="{ leadingIcon: 'size-3.5' }"
                    @click="openReturn(item, 'review')"
                  />
                </div>
              </td>
            </tr>
            <tr v-if="!visible.length">
              <td
                :colspan="
                  6 + (canPrint ? 1 : 0) + (kind === 'disciplinary' ? 1 : 0)
                "
                class="text-center text-muted"
              >
                <HrEmptyState />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <template #footer
        ><HrTableFooter
          v-model:page="page"
          :count="selectedRows.length"
          :total="visible.length"
          @clear="clearSelection"
          @print="printList" /></template
    ></UCard>
    <UModal
      v-model:open="createOpen"
      :title="
        kind === 'equipment'
          ? 'Kërkesë për pajisje'
          : 'Regjistro masë disiplinore'
      "
      :description="
        kind === 'equipment'
          ? 'Kërkesa dërgohet te HR.'
          : 'Masa caktohet menjëherë nga HR dhe punëtori njoftohet. Dokumentet mund t’i shtosh pasi të ruhet regjistrimi.'
      "
      ><template #body
        ><form class="space-y-4" @submit.prevent="submit">
          <UAlert v-if="error" color="error" :description="error" />
          <template v-if="kind === 'equipment'"
            ><UFormField
              label="Pajisjet"
              description="Varësisht nga kërkesa juaj, mund të zgjedhësh më shumë se një pajisje."
              required
              ><div
                role="group"
                aria-label="Pajisjet e kërkuara"
                class="grid grid-cols-2 gap-4 sm:grid-cols-4"
              >
                <UCheckbox
                  v-for="option in equipmentOptions"
                  :key="option.value"
                  :label="option.label"
                  :model-value="form.equipment_types.includes(option.value)"
                  :disabled="saving"
                  @update:model-value="
                    toggleEquipment(option.value, $event === true)
                  "
                /></div
            ></UFormField>
            <div class="grid gap-4 sm:grid-cols-2">
              <UFormField label="Marrja e planifikuar" required>
                <UInput
                  v-model="form.pickup_date"
                  type="date"
                  required
                  class="w-full"
                />
              </UFormField>
              <UFormField label="Kthimi i planifikuar" required>
                <UInput
                  v-model="form.return_date"
                  type="date"
                  :min="form.pickup_date || undefined"
                  required
                  class="w-full"
                />
              </UFormField></div
          ></template>
          <template v-else
            ><UFormField label="Punëtori" required
              ><USelect
                v-model="form.employee_id"
                :loading="employeesLoading"
                :disabled="employeesLoading"
                :items="
                  employees.map((e) => ({ label: e.full_name, value: e.id }))
                "
                placeholder="Zgjidh punëtorin"
                class="w-full" /></UFormField
            ><UFormField label="Lloji i masës" required
              ><USelect
                v-model="form.action_type"
                :items="[
                  { label: 'Paralajmërim', value: 'warning' },
                  { label: 'Vërejtje me shkrim', value: 'written_warning' },
                  { label: 'Suspendim nga puna', value: 'suspension' },
                  { label: 'Tjetër', value: 'other' },
                ]"
                class="w-full"
            /></UFormField>
            <div class="grid gap-4 sm:grid-cols-2">
              <UFormField label="Nga" required
                ><UInput
                  v-model="form.start_date"
                  type="date"
                  required
                  class="w-full" /></UFormField
              ><UFormField label="Deri (dita e fundit e masës)" required
                ><UInput
                  v-model="form.end_date"
                  type="date"
                  :min="form.start_date || undefined"
                  required
                  class="w-full"
              /></UFormField>
            </div>
            <UAlert
              :color="form.action_type === 'suspension' ? 'warning' : 'info'"
              variant="subtle"
              icon="i-lucide-calendar-days"
              :description="
                form.action_type === 'suspension'
                  ? `Zbritja automatike: ${periodDays ?? '—'} ditë pune (Hënë–Premte, të dyja datat përfshihen). Bilanci mund të bëhet negativ.`
                  : 'Kjo masë nuk zbret ditë nga pushimi vjetor.'
              " />
            <UFormField
              label="Numri i protokollit"
              description="Opsional. Masa caktohet direkt, pa aprovim."
              ><UInput
                v-model="form.protocol_number"
                class="w-full" /></UFormField
          ></template>
          <UFormField
            v-if="kind === 'disciplinary'"
            label="Përshkrimi i shkeljes"
            ><UTextarea
              v-model="form.description"
              :maxlength="10000"
              class="w-full" /></UFormField
          ><UFormField label="Arsyeja" required
            ><UTextarea
              v-model="form.reason"
              required
              :maxlength="10000"
              class="w-full"
          /></UFormField>
          <div class="flex justify-end gap-3">
            <UButton
              label="Anulo"
              color="neutral"
              variant="ghost"
              @click="createOpen = false"
            /><UButton
              type="submit"
              :label="kind === 'equipment' ? 'Dërgo kërkesën' : 'Cakto masën'"
              :loading="saving"
              :disabled="
                kind === 'disciplinary' && (employeesLoading || !employeesReady)
              "
            />
          </div></form></template
    ></UModal>
    <HrEquipmentReturnModal
      v-if="returnCaseId"
      :key="returnCaseId"
      :case-id="returnCaseId"
      :mode="returnMode"
      @close="returnCaseId = ''"
      @changed="returnSaved"
    />
    <USlideover
      v-model:open="detailOpen"
      :title="title"
      description="Detajet e kërkesës dhe vendimi."
      :ui="{
        content: 'w-full sm:max-w-2xl',
        body: 'bg-elevated/30 p-0 sm:p-0 overflow-hidden flex min-h-0 flex-col',
      }"
      ><template #body
        ><HrCaseReview
          v-if="selectedId"
          :case-id="selectedId"
          simplified
          @close="detailOpen = false"
          @changed="load" /></template
    ></USlideover>
  </section>
</template>
